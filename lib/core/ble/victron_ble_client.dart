import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../protocol/victron/victron_dcdc_data.dart';
import '../protocol/victron/victron_dcdc_parser.dart';
import '../protocol/victron/victron_mppt_data.dart';
import '../protocol/victron/victron_mppt_parser.dart';

/// A paired Victron device: its address and Instant Readout encryption key.
class VictronTarget {
  final String mac;
  final String encryptionKey;

  const VictronTarget({required this.mac, required this.encryptionKey});

  bool matches(String remoteId) => remoteId.toLowerCase() == mac.toLowerCase();
}

/// Telemetry decoded from the Victron advertisements seen during one scan.
typedef VictronTelemetry = ({VictronMpptData? solar, VictronDcDcData? dcDc});

/// BLE Client dedicated to capturing and decoding Victron BLE Instant Readout
/// advertisements of the paired solar charger and DC-DC charger.
class VictronBleClient {
  static const Duration _maxDataAge = Duration(seconds: 30);

  StreamSubscription<List<ScanResult>>? _scanSubscription;
  final _solarController = StreamController<VictronMpptData>.broadcast();
  final _dcDcController = StreamController<VictronDcDcData>.broadcast();
  Stream<VictronMpptData> get solarStream => _solarController.stream;
  Stream<VictronDcDcData> get dcDcStream => _dcDcController.stream;

  VictronMpptData? _latestData;
  VictronMpptData? get latestData {
    final data = _latestData;
    if (data == null || _isOutdated(data.timestamp)) return null;
    return data;
  }

  VictronDcDcData? _latestDcDcData;
  VictronDcDcData? get latestDcDcData {
    final data = _latestDcDcData;
    if (data == null || _isOutdated(data.timestamp)) return null;
    return data;
  }

  static bool _isOutdated(DateTime timestamp) =>
      DateTime.now().difference(timestamp) > _maxDataAge;

  VictronTarget? _solarTarget;
  VictronTarget? _dcDcTarget;
  bool _isListening = false;
  bool get isListening => _isListening;

  bool get isStale {
    if (_latestData == null) return true;
    return DateTime.now().difference(_latestData!.timestamp) >
        const Duration(seconds: 15);
  }

  /// Starts listening for BLE advertisements from the configured Victron
  /// devices. Both devices are served by the same scan.
  Future<void> startListening({
    VictronTarget? solar,
    VictronTarget? dcDc,
    bool forceRestart = false,
  }) async {
    _solarTarget = solar;
    _dcDcTarget = dcDc;

    if (_isListening && !forceRestart) {
      // If we intended to be listening, but the scan stopped (e.g. Android scan limits/timeout),
      // restart the scan!
      if (!FlutterBluePlus.isScanningNow) {
        try {
          await FlutterBluePlus.startScan(
            timeout: const Duration(minutes: 60),
            androidUsesFineLocation: false,
            continuousUpdates: true,
          );
        } catch (_) {}
      }
      return;
    }

    if (forceRestart) {
      await stopListening();
    }

    _isListening = true;

    // Check adapter state
    try {
      final adapterState = await FlutterBluePlus.adapterState.first;
      if (adapterState != BluetoothAdapterState.on) {
        return;
      }

      // Listen to scan results stream
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        _processScanResults(results);
      });

      // Start continuous low-latency scan if not already scanning
      if (!FlutterBluePlus.isScanningNow) {
        await FlutterBluePlus.startScan(
          timeout: const Duration(minutes: 60),
          androidUsesFineLocation: false,
          continuousUpdates: true,
        );
      }
    } catch (_) {
      // Ignored for transient scan start errors
    }
  }

  void _processScanResults(List<ScanResult> results) {
    final telemetry = _decode(results, solar: _solarTarget, dcDc: _dcDcTarget);

    final solarData = telemetry.solar;
    if (solarData != null) {
      _latestData = solarData;
      if (!_solarController.isClosed) _solarController.add(solarData);
    }

    final dcDcData = telemetry.dcDc;
    if (dcDcData != null) {
      _latestDcDcData = dcDcData;
      if (!_dcDcController.isClosed) _dcDcController.add(dcDcData);
    }
  }

  /// Decodes the advertisements of the given targets found in [results].
  static VictronTelemetry _decode(
    List<ScanResult> results, {
    VictronTarget? solar,
    VictronTarget? dcDc,
  }) {
    VictronMpptData? solarData;
    VictronDcDcData? dcDcData;

    for (final r in results) {
      final remoteId = r.device.remoteId.str;
      final manufacturerData = r.advertisementData.manufacturerData;

      if (solar != null && solar.matches(remoteId)) {
        solarData =
            VictronMpptParser.parseAdvertisement(
              manufacturerData: manufacturerData,
              encryptionKeyHex: solar.encryptionKey,
            ) ??
            solarData;
      }
      if (dcDc != null && dcDc.matches(remoteId)) {
        dcDcData =
            VictronDcDcParser.parseAdvertisement(
              manufacturerData: manufacturerData,
              encryptionKeyHex: dcDc.encryptionKey,
            ) ??
            dcDcData;
      }
    }

    return (solar: solarData, dcDc: dcDcData);
  }

  /// Stops the active advertisement listener and cancels active BLE scan.
  Future<void> stopListening() async {
    _isListening = false;
    _latestData = null;
    _latestDcDcData = null;
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    try {
      if (FlutterBluePlus.isScanningNow) {
        await FlutterBluePlus.stopScan();
      }
    } catch (_) {}
  }

  /// One-shot BLE scan query designed for the WorkManager background task.
  ///
  /// Completes as soon as every given target has been decoded, or with what
  /// has been received when [timeout] elapses.
  static Future<VictronTelemetry> fetchOneShotTelemetry({
    VictronTarget? solar,
    VictronTarget? dcDc,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    VictronMpptData? solarData;
    VictronDcDcData? dcDcData;
    if (solar == null && dcDc == null) return (solar: null, dcDc: null);

    StreamSubscription<List<ScanResult>>? sub;
    try {
      final completer = Completer<void>();

      sub = FlutterBluePlus.scanResults.listen((results) {
        final telemetry = _decode(results, solar: solar, dcDc: dcDc);
        solarData = telemetry.solar ?? solarData;
        dcDcData = telemetry.dcDc ?? dcDcData;

        final isComplete =
            (solar == null || solarData != null) &&
            (dcDc == null || dcDcData != null);
        if (isComplete && !completer.isCompleted) completer.complete();
      });

      if (!FlutterBluePlus.isScanningNow) {
        await FlutterBluePlus.startScan(
          timeout: timeout,
          androidUsesFineLocation: false,
        );
      }

      await completer.future.timeout(timeout, onTimeout: () {});
    } catch (_) {
      // Return whatever has been received so far.
    } finally {
      await sub?.cancel();
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    }

    return (solar: solarData, dcDc: dcDcData);
  }

  void dispose() {
    stopListening();
    _solarController.close();
    _dcDcController.close();
  }
}
