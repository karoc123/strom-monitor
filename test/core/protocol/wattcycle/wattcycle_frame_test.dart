import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/protocol/wattcycle/wattcycle_command.dart';
import 'package:jbd_battery_monitor/core/protocol/wattcycle/wattcycle_crc.dart';
import 'package:jbd_battery_monitor/core/protocol/wattcycle/wattcycle_frame_builder.dart';
import 'package:jbd_battery_monitor/core/protocol/wattcycle/wattcycle_frame_reassembler.dart';

import 'wattcycle_vectors.dart';

void main() {
  group('WattcycleCrc', () {
    test('calculates CRC-16/MODBUS of a request header', () {
      final header = hexToBytes('7e00010300920000');
      expect(WattcycleCrc.calculate(header), equals(0x9F22));
      expect(WattcycleCrc.calculateBytes(header), equals([0x9F, 0x22]));
    });

    test('verifies frames captured from a real BMS', () {
      expect(WattcycleCrc.verifyFrame(analogFrame), isTrue);
      expect(WattcycleCrc.verifyFrame(warningFrame), isTrue);
    });

    test('rejects corrupted and truncated frames', () {
      final corrupted = Uint8List.fromList(analogFrame)..[20] ^= 0x01;
      expect(WattcycleCrc.verifyFrame(corrupted), isFalse);
      expect(WattcycleCrc.verifyFrame(Uint8List(5)), isFalse);
    });
  });

  group('WattcycleFrameBuilder', () {
    test('builds the read requests accepted by a real BMS', () {
      expect(
        WattcycleFrameBuilder.buildAnalogQuantityRequest(),
        equals(hexToBytes('7e000103008c000099420d')),
      );
      expect(
        WattcycleFrameBuilder.buildWarningInfoRequest(),
        equals(hexToBytes('7e000103008d000059130d')),
      );
      expect(
        WattcycleFrameBuilder.buildReadCommand(
          WattcycleCommand.readProductInfo,
        ),
        equals(hexToBytes('7e000103009200009f220d')),
      );
    });
  });

  group('WattcycleFrameReassembler', () {
    late WattcycleFrameReassembler reassembler;

    setUp(() => reassembler = WattcycleFrameReassembler());

    test('extracts a frame delivered in a single notification', () {
      final frames = reassembler.processBytes(analogFrame);

      expect(frames.length, equals(1));
      expect(frames.first.command, equals(0x8C));
      expect(frames.first.isSuccess, isTrue);
      expect(frames.first.payload.length, equals(50));
      expect(frames.first.payload, equals(analogFrame.sublist(8, 58)));
    });

    test('reassembles a frame split into 20-byte chunks', () {
      final frames = <WattcycleResponseFrame>[];
      for (int i = 0; i < analogFrame.length; i += 20) {
        final end = (i + 20).clamp(0, analogFrame.length);
        frames.addAll(reassembler.processBytes(analogFrame.sublist(i, end)));
      }

      expect(frames.length, equals(1));
      expect(frames.first.command, equals(0x8C));
    });

    test('extracts consecutive frames and skips leading garbage', () {
      final frames = reassembler.processBytes([
        0x00,
        0x7E,
        0xFF,
        ...analogFrame,
        ...warningFrame,
      ]);

      expect(frames.map((f) => f.command), equals([0x8C, 0x8D]));
      expect(frames.last.payload.length, equals(26));
    });

    test('drops a frame with invalid CRC and recovers afterwards', () {
      final corrupted = Uint8List.fromList(analogFrame)..[20] ^= 0x01;

      expect(reassembler.processBytes(corrupted), isEmpty);
      final frames = reassembler.processBytes(warningFrame);
      expect(frames.map((f) => f.command), equals([0x8D]));
    });

    test('reports error responses as unsuccessful', () {
      final header = hexToBytes('7e000186008c0000');
      final frame = [...header, ...WattcycleCrc.calculateBytes(header), 0x0D];

      final frames = reassembler.processBytes(frame);
      expect(frames.length, equals(1));
      expect(frames.first.isSuccess, isFalse);
    });

    test('reset discards a partially received frame', () {
      reassembler.processBytes(analogFrame.sublist(0, 30));
      reassembler.reset();

      expect(reassembler.processBytes(analogFrame.sublist(30)), isEmpty);
      expect(reassembler.processBytes(analogFrame).length, equals(1));
    });
  });
}
