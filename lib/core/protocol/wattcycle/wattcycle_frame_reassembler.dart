import 'dart:typed_data';

import 'wattcycle_command.dart';
import 'wattcycle_crc.dart';

/// Represents a complete, CRC-verified Wattcycle response frame.
class WattcycleResponseFrame {
  /// The echoed command (e.g. 0x8C for analog quantities).
  final int command;

  /// Function code (0x03 for a successful read).
  final int function;

  /// Error byte (0x00 indicates success).
  final int error;

  /// The data section of the frame.
  final Uint8List payload;

  const WattcycleResponseFrame({
    required this.command,
    required this.function,
    required this.error,
    required this.payload,
  });

  bool get isSuccess =>
      function == WattcycleCommand.readFunction && error == 0x00;

  @override
  String toString() =>
      'WattcycleResponseFrame(command: 0x${command.toRadixString(16)}, function: $function, error: $error, payloadLength: ${payload.length})';
}

/// Accumulates incoming BLE chunks and reassembles complete, validated
/// [WattcycleResponseFrame]s.
class WattcycleFrameReassembler {
  /// Upper bound for the data length; larger values indicate a false start.
  static const int maxDataLength = 512;

  final List<int> _buffer = [];

  /// Processes newly received bytes from a BLE GATT notification and returns
  /// any complete, verified frames found.
  List<WattcycleResponseFrame> processBytes(List<int> incomingBytes) {
    _buffer.addAll(incomingBytes);
    final frames = <WattcycleResponseFrame>[];

    while (true) {
      final startIndex = _buffer.indexOf(WattcycleCommand.startByte);
      if (startIndex == -1) {
        _buffer.clear();
        break;
      }
      if (startIndex > 0) {
        _buffer.removeRange(0, startIndex);
      }

      if (_buffer.length < WattcycleCommand.headerLength) {
        break;
      }

      final dataLength = (_buffer[6] << 8) | _buffer[7];
      if (_buffer[2] != WattcycleCommand.deviceAddress ||
          dataLength > maxDataLength) {
        // Not a frame header: discard start byte and search again
        _buffer.removeAt(0);
        continue;
      }

      final totalFrameLength = dataLength + WattcycleCommand.frameOverhead;
      if (_buffer.length < totalFrameLength) {
        break;
      }

      final frameBytes = Uint8List.fromList(
        _buffer.sublist(0, totalFrameLength),
      );

      if (frameBytes.last != WattcycleCommand.stopByte ||
          !WattcycleCrc.verifyFrame(frameBytes)) {
        // Invalid frame: discard start byte and search again
        _buffer.removeAt(0);
        continue;
      }

      frames.add(
        WattcycleResponseFrame(
          command: frameBytes[5],
          function: frameBytes[3],
          error: frameBytes[4],
          payload: Uint8List.sublistView(
            frameBytes,
            WattcycleCommand.headerLength,
            WattcycleCommand.headerLength + dataLength,
          ),
        ),
      );

      _buffer.removeRange(0, totalFrameLength);
    }

    return frames;
  }

  /// Resets and clears the internal buffer.
  void reset() {
    _buffer.clear();
  }
}
