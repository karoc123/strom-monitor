import 'dart:typed_data';

import 'wattcycle_command.dart';

/// CRC-16/MODBUS calculation and verification for Wattcycle frames.
///
/// The CRC covers every byte before the CRC itself and is transmitted
/// high byte first.
class WattcycleCrc {
  const WattcycleCrc._();

  /// Calculates the CRC-16/MODBUS (poly 0xA001 reflected, init 0xFFFF).
  static int calculate(List<int> data) {
    int crc = 0xFFFF;
    for (final byte in data) {
      crc ^= byte & 0xFF;
      for (int bit = 0; bit < 8; bit++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1;
      }
    }
    return crc & 0xFFFF;
  }

  /// Calculates the 2-byte big-endian representation of the CRC.
  static List<int> calculateBytes(List<int> data) {
    final crc = calculate(data);
    return [(crc >> 8) & 0xFF, crc & 0xFF];
  }

  /// Verifies the CRC of a complete frame (start byte through stop byte).
  static bool verifyFrame(Uint8List frame) {
    if (frame.length < WattcycleCommand.frameOverhead) {
      return false;
    }
    final crcOffset = frame.length - 3;
    final expected = (frame[crcOffset] << 8) | frame[crcOffset + 1];
    return calculate(frame.sublist(0, crcOffset)) == expected;
  }
}
