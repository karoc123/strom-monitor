import 'dart:typed_data';

import '../protocol/bms_basic_info.dart';
import '../protocol/jbd_command.dart';
import '../protocol/jbd_frame_builder.dart';
import '../protocol/jbd_frame_reassembler.dart';
import '../protocol/jbd_telemetry_parser.dart';
import '../protocol/wattcycle/wattcycle_command.dart';
import '../protocol/wattcycle/wattcycle_frame_builder.dart';
import '../protocol/wattcycle/wattcycle_frame_reassembler.dart';
import '../protocol/wattcycle/wattcycle_telemetry_parser.dart';

/// Telemetry decoded from one response frame. Unset fields are unchanged.
class BmsTelemetryUpdate {
  final BmsBasicInfo? basicInfo;
  final List<double>? cellVoltages;

  const BmsTelemetryUpdate({this.basicInfo, this.cellVoltages});
}

/// Wire protocol of a supported BMS: GATT characteristics, poll requests
/// and decoding of notification bytes. Instances hold per-connection state.
abstract class BmsProtocol {
  /// Human readable protocol name.
  String get name;

  /// 128-bit UUID of the characteristic delivering responses.
  String get notifyCharUuid;

  /// 128-bit UUID of the characteristic accepting requests.
  String get writeCharUuid;

  /// Requests of one poll cycle. The first one yields the basic info.
  List<Uint8List> get pollRequests;

  /// Feeds notification bytes and returns the telemetry decoded from them.
  List<BmsTelemetryUpdate> processBytes(List<int> bytes);

  /// Expands a 16-bit UUID to the Bluetooth base UUID form.
  static String uuid128(String short) =>
      '0000$short-0000-1000-8000-00805f9b34fb';

  /// Creates the protocol matching the GATT [characteristicUuids] (128-bit
  /// form) of a connected device, or `null` if the device is unsupported.
  static BmsProtocol? detect(Iterable<String> characteristicUuids) {
    final uuids = characteristicUuids.map((u) => u.toLowerCase()).toSet();
    for (final protocol in <BmsProtocol>[
      JbdBmsProtocol(),
      WattcycleBmsProtocol(),
    ]) {
      if (uuids.contains(protocol.notifyCharUuid) &&
          uuids.contains(protocol.writeCharUuid)) {
        return protocol;
      }
    }
    return null;
  }
}

/// JBD / Xiaoxiang protocol (characteristics FF01 / FF02).
class JbdBmsProtocol extends BmsProtocol {
  final JbdFrameReassembler _reassembler = JbdFrameReassembler();

  @override
  String get name => 'JBD';

  @override
  String get notifyCharUuid => BmsProtocol.uuid128('ff01');

  @override
  String get writeCharUuid => BmsProtocol.uuid128('ff02');

  @override
  List<Uint8List> get pollRequests => [
    JbdFrameBuilder.buildBasicInfoRequest(),
    JbdFrameBuilder.buildCellVoltagesRequest(),
  ];

  @override
  List<BmsTelemetryUpdate> processBytes(List<int> bytes) {
    final updates = <BmsTelemetryUpdate>[];
    for (final frame in _reassembler.processBytes(bytes)) {
      if (!frame.isSuccess) continue;

      if (frame.command == JbdCommand.readBasicInfo) {
        final basicInfo = JbdTelemetryParser.parseBasicInfo(frame.payload);
        if (basicInfo != null) {
          updates.add(BmsTelemetryUpdate(basicInfo: basicInfo));
        }
      } else if (frame.command == JbdCommand.readCellVoltages) {
        final cells = JbdTelemetryParser.parseCellVoltages(frame.payload);
        if (cells.isNotEmpty) {
          updates.add(BmsTelemetryUpdate(cellVoltages: cells));
        }
      }
    }
    return updates;
  }
}

/// Wattcycle (TDT) protocol (characteristics FFF1 / FFF2).
class WattcycleBmsProtocol extends BmsProtocol {
  final WattcycleFrameReassembler _reassembler = WattcycleFrameReassembler();

  /// Latest warning info; merged into the next basic info.
  WattcycleWarningInfo? _warningInfo;

  @override
  String get name => 'Wattcycle';

  @override
  String get notifyCharUuid => BmsProtocol.uuid128('fff1');

  @override
  String get writeCharUuid => BmsProtocol.uuid128('fff2');

  @override
  List<Uint8List> get pollRequests => [
    WattcycleFrameBuilder.buildAnalogQuantityRequest(),
    WattcycleFrameBuilder.buildWarningInfoRequest(),
  ];

  @override
  List<BmsTelemetryUpdate> processBytes(List<int> bytes) {
    final updates = <BmsTelemetryUpdate>[];
    for (final frame in _reassembler.processBytes(bytes)) {
      if (!frame.isSuccess) continue;

      if (frame.command == WattcycleCommand.readAnalogQuantity) {
        final analog = WattcycleTelemetryParser.parseAnalogQuantity(
          frame.payload,
        );
        if (analog != null) {
          updates.add(
            BmsTelemetryUpdate(
              basicInfo: _toBasicInfo(analog),
              cellVoltages: analog.cellVoltages,
            ),
          );
        }
      } else if (frame.command == WattcycleCommand.readWarningInfo) {
        _warningInfo =
            WattcycleTelemetryParser.parseWarningInfo(frame.payload) ??
            _warningInfo;
      }
    }
    return updates;
  }

  BmsBasicInfo _toBasicInfo(WattcycleAnalogData analog) {
    final warning = _warningInfo;
    final temps = analog.temperatures;
    final balance = warning?.balanceStatus ?? 0;

    return BmsBasicInfo(
      voltage: analog.voltage,
      current: analog.current,
      power: analog.voltage * analog.current,
      remainingCapacityAh: analog.remainingCapacityAh,
      nominalCapacityAh: analog.fullCapacityAh,
      cycleCount: analog.cycleCount,
      soc: analog.soc,
      // Assumed enabled until the first warning info has been received.
      chargeFetEnabled: warning?.chargeFetEnabled ?? true,
      dischargeFetEnabled: warning?.dischargeFetEnabled ?? true,
      cellCount: analog.cellVoltages.length,
      temperatures: temps,
      tempBms: temps.isNotEmpty ? temps[0] : null,
      // Sensors 0 and 1 sit on the BMS board; cell sensors follow.
      tempCells: temps.length > 2
          ? temps[2]
          : (temps.length > 1 ? temps[1] : null),
      protectionStatus: warning?.protectionStatus ?? 0,
      activeProtections: warning?.activeProtections ?? const {},
      balanceStatusLow: balance & 0xFFFF,
      balanceStatusHigh: (balance >> 16) & 0xFFFF,
      softwareVersion: 0,
    );
  }
}
