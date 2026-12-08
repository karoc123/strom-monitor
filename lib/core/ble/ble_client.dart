import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../protocol/bms_basic_info.dart';
import 'ble_connection_state.dart';
import 'ble_device_info.dart';
import 'bms_protocol.dart';

/// Telemetry snapshot containing both basic info and cell voltages.
class BatterySnapshot {
  final BmsBasicInfo basicInfo;
  final List<double> cellVoltages;
  final DateTime timestamp;

  const BatterySnapshot({
    required this.basicInfo,
    required this.cellVoltages,
    required this.timestamp,
  });

  @override
  String toString() =>
      'BatterySnapshot(time: $timestamp, soc: ${basicInfo.soc}%, voltage: ${basicInfo.voltage}V, current: ${basicInfo.current}A, cells: $cellVoltages)';
}

/// Protocol and GATT characteristics resolved for a connected BMS.
typedef _BmsLink = ({
  BmsProtocol protocol,
  BluetoothCharacteristic notify,
  BluetoothCharacteristic write,
});

/// BLE Client managing GATT connections, characteristic subscriptions,
/// and BMS polling. The protocol is detected from the GATT characteristics.
class BleClient {
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _writeCharacteristic;
  BluetoothCharacteristic? _notifyCharacteristic;

  StreamSubscription<List<int>>? _notifySubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionStateSubscription;
  Timer? _pollingTimer;

  BmsProtocol? _protocol;

  final _stateController = StreamController<BleState>.broadcast();
  Stream<BleState> get stateStream => _stateController.stream;
  BleState _currentState = const BleState();
  BleState get currentState => _currentState;

  final _telemetryController = StreamController<BatterySnapshot>.broadcast();
  Stream<BatterySnapshot> get telemetryStream => _telemetryController.stream;

  BmsBasicInfo? _latestBasicInfo;
  List<double> _latestCellVoltages = const [];
  DateTime? _lastTelemetryReceived;
  DateTime? get lastTelemetryReceived => _lastTelemetryReceived;

  /// Returns true if connected but no telemetry packets have arrived within 8 seconds.
  bool get isStale {
    if (!_currentState.isConnected) return false;
    if (_lastTelemetryReceived == null) return false;
    return DateTime.now().difference(_lastTelemetryReceived!) >
        const Duration(seconds: 8);
  }

  void _updateState(BleState newState) {
    _currentState = newState;
    if (!_stateController.isClosed) {
      _stateController.add(newState);
    }
  }

  /// Scans for BLE devices and yields an updated list of [BleDeviceInfo].
  Stream<List<BleDeviceInfo>> scanDevices({
    Duration timeout = const Duration(seconds: 6),
  }) async* {
    final devicesMap = <String, BleDeviceInfo>{};

    // Check adapter state
    final adapterState = await FlutterBluePlus.adapterState.first;
    if (adapterState != BluetoothAdapterState.on) {
      _updateState(
        _currentState.copyWith(
          status: BleConnectionStatus.error,
          errorMessage: 'Bluetooth is turned off.',
        ),
      );
      yield [];
      return;
    }

    _updateState(_currentState.copyWith(status: BleConnectionStatus.scanning));

    try {
      await FlutterBluePlus.startScan(
        timeout: timeout,
        androidUsesFineLocation: false,
      );

      await for (final results in FlutterBluePlus.scanResults) {
        for (final r in results) {
          final name = r.device.platformName.isNotEmpty
              ? r.device.platformName
              : r.advertisementData.advName;
          final id = r.device.remoteId.str;
          devicesMap[id] = BleDeviceInfo(
            id: id,
            name: name.isNotEmpty ? name : 'Unknown Device',
            rssi: r.rssi,
            manufacturerData: r.advertisementData.manufacturerData,
          );
        }
        yield devicesMap.values.toList();
      }
    } catch (e) {
      _updateState(
        _currentState.copyWith(
          status: BleConnectionStatus.error,
          errorMessage: 'Scan failed: $e',
        ),
      );
    } finally {
      await FlutterBluePlus.stopScan();
      if (_currentState.status == BleConnectionStatus.scanning) {
        _updateState(
          _currentState.copyWith(status: BleConnectionStatus.disconnected),
        );
      }
    }
  }

  /// Connects to a specific BLE device by [deviceId].
  Future<bool> connect(String deviceId) async {
    await disconnect();

    _updateState(
      _currentState.copyWith(
        status: BleConnectionStatus.connecting,
        connectedDeviceId: deviceId,
        errorMessage: null,
      ),
    );

    try {
      final device = BluetoothDevice.fromId(deviceId);
      _connectedDevice = device;

      // Monitor connection state
      _connectionStateSubscription = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _updateState(
            const BleState(status: BleConnectionStatus.disconnected),
          );
          _cleanupConnectionResources();
        }
      });

      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 10),
        autoConnect: false,
      );

      // Discover GATT services and detect the BMS protocol
      final link = _resolveLink(await device.discoverServices());
      if (link == null) {
        throw Exception('No supported BMS (JBD or Wattcycle) found.');
      }
      _protocol = link.protocol;
      _notifyCharacteristic = link.notify;
      _writeCharacteristic = link.write;

      // Subscribe to notifications
      await _notifyCharacteristic!.setNotifyValue(true);

      _notifySubscription = _notifyCharacteristic!.onValueReceived.listen((
        data,
      ) {
        _handleIncomingBytes(data);
      });

      _updateState(
        BleState(
          status: BleConnectionStatus.connected,
          connectedDeviceId: deviceId,
          connectedDeviceName: device.platformName,
        ),
      );

      return true;
    } catch (e) {
      _updateState(
        BleState(
          status: BleConnectionStatus.error,
          errorMessage: 'Connection error: $e',
        ),
      );
      await disconnect();
      return false;
    }
  }

  /// Finds the supported protocol and its characteristics in [services].
  static _BmsLink? _resolveLink(List<BluetoothService> services) {
    final characteristics = <String, BluetoothCharacteristic>{
      for (final service in services)
        for (final characteristic in service.characteristics)
          characteristic.uuid.str128.toLowerCase(): characteristic,
    };
    final protocol = BmsProtocol.detect(characteristics.keys);
    if (protocol == null) return null;
    return (
      protocol: protocol,
      notify: characteristics[protocol.notifyCharUuid]!,
      write: characteristics[protocol.writeCharUuid]!,
    );
  }

  void _handleIncomingBytes(List<int> bytes) {
    final updates = _protocol?.processBytes(bytes) ?? const [];
    for (final update in updates) {
      _latestBasicInfo = update.basicInfo ?? _latestBasicInfo;
      _latestCellVoltages = update.cellVoltages ?? _latestCellVoltages;
      _emitSnapshot();
    }
  }

  void _emitSnapshot() {
    if (_latestBasicInfo != null) {
      _lastTelemetryReceived = DateTime.now();
      final snapshot = BatterySnapshot(
        basicInfo: _latestBasicInfo!,
        cellVoltages: _latestCellVoltages,
        timestamp: _lastTelemetryReceived!,
      );
      if (!_telemetryController.isClosed) {
        _telemetryController.add(snapshot);
      }
    }
  }

  /// Starts polling the connected BMS at the given [interval].
  void startPolling({Duration interval = const Duration(seconds: 1)}) {
    _pollingTimer?.cancel();
    if (_currentState.isConnected) {
      _updateState(_currentState.copyWith(status: BleConnectionStatus.polling));
    }

    _pollOnce();
    _pollingTimer = Timer.periodic(interval, (_) => _pollOnce());
  }

  /// Stops the active polling loop.
  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    if (_currentState.status == BleConnectionStatus.polling) {
      _updateState(
        _currentState.copyWith(status: BleConnectionStatus.connected),
      );
    }
  }

  Future<void> _pollOnce() async {
    final protocol = _protocol;
    if (_writeCharacteristic == null || protocol == null) return;

    // Check for stale connection (no telemetry for > 8s despite active polling)
    if (isStale) {
      _updateState(
        _currentState.copyWith(
          status: BleConnectionStatus.error,
          errorMessage: 'Connection lost (heartbeat timeout).',
        ),
      );
      _cleanupConnectionResources();
      return;
    }

    try {
      final requests = protocol.pollRequests;
      for (int i = 0; i < requests.length; i++) {
        if (i > 0) {
          // Small pause between commands for BMS processing
          await Future.delayed(const Duration(milliseconds: 150));
        }
        await _writeCharacteristic?.write(requests[i], withoutResponse: true);
      }
    } catch (_) {
      // Ignored for transient write drops; polling timer will re-attempt
    }
  }

  /// Executes a standalone, headless one-shot telemetry query.
  /// Designed for the WorkManager background task.
  static Future<BatterySnapshot?> fetchOneShotTelemetry({
    required String deviceId,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    BluetoothDevice? device;
    StreamSubscription<List<int>>? sub;

    try {
      device = BluetoothDevice.fromId(deviceId);
      await device.connect(
        license: License.nonprofit,
        timeout: timeout,
        autoConnect: false,
      );

      final link = _resolveLink(await device.discoverServices());
      if (link == null) {
        return null;
      }

      await link.notify.setNotifyValue(true);

      final completer = Completer<BatterySnapshot?>();

      sub = link.notify.onValueReceived.listen((bytes) {
        for (final update in link.protocol.processBytes(bytes)) {
          final basicInfo = update.basicInfo;
          if (basicInfo != null && !completer.isCompleted) {
            completer.complete(
              BatterySnapshot(
                basicInfo: basicInfo,
                cellVoltages: update.cellVoltages ?? const [],
                timestamp: DateTime.now(),
              ),
            );
          }
        }
      });

      // Request the basic info only
      await link.write.write(
        link.protocol.pollRequests.first,
        withoutResponse: true,
      );

      // Timeout safety
      final result = await completer.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () => null,
      );

      return result;
    } catch (_) {
      return null;
    } finally {
      await sub?.cancel();
      try {
        await device?.disconnect();
      } catch (_) {}
    }
  }

  void _cleanupConnectionResources() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _notifySubscription?.cancel();
    _notifySubscription = null;
    _connectionStateSubscription?.cancel();
    _connectionStateSubscription = null;
    _writeCharacteristic = null;
    _notifyCharacteristic = null;
    _connectedDevice = null;
    _latestBasicInfo = null;
    _latestCellVoltages = const [];
    _lastTelemetryReceived = null;
    _protocol = null;
  }

  /// Disconnects from the currently connected device and releases resources.
  Future<void> disconnect() async {
    try {
      if (_notifyCharacteristic != null) {
        await _notifyCharacteristic!.setNotifyValue(false);
      }
    } catch (_) {}

    try {
      await _connectedDevice?.disconnect();
    } catch (_) {}

    _cleanupConnectionResources();
    _updateState(const BleState(status: BleConnectionStatus.disconnected));
  }

  void dispose() {
    disconnect();
    _stateController.close();
    _telemetryController.close();
  }
}
