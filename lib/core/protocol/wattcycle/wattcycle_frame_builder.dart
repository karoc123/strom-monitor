import 'dart:typed_data';

import 'wattcycle_command.dart';
import 'wattcycle_crc.dart';

/// Helper to build raw Wattcycle request frames.
class WattcycleFrameBuilder {
  const WattcycleFrameBuilder._();

  /// Builds a read request for the given [command].
  ///
  /// Structure:
  /// [0x7E, 0x00, 0x01, 0x03, 0x00, command, 0x00, 0x00, crc_hi, crc_lo, 0x0D]
  static Uint8List buildReadCommand(int command) {
    final header = [
      WattcycleCommand.startByte,
      WattcycleCommand.requestVersion,
      WattcycleCommand.deviceAddress,
      WattcycleCommand.readFunction,
      0x00,
      command,
      0x00,
      0x00,
    ];
    return Uint8List.fromList([
      ...header,
      ...WattcycleCrc.calculateBytes(header),
      WattcycleCommand.stopByte,
    ]);
  }

  /// Builds the request for analog quantities (0x8C).
  static Uint8List buildAnalogQuantityRequest() {
    return buildReadCommand(WattcycleCommand.readAnalogQuantity);
  }

  /// Builds the request for warning info (0x8D).
  static Uint8List buildWarningInfoRequest() {
    return buildReadCommand(WattcycleCommand.readWarningInfo);
  }
}
