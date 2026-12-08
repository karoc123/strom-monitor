import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/ble/bms_protocol.dart';

import '../protocol/wattcycle/wattcycle_vectors.dart';

void main() {
  group('BmsProtocol.detect', () {
    test('detects JBD by characteristics FF01 / FF02', () {
      final protocol = BmsProtocol.detect([
        '00002a00-0000-1000-8000-00805f9b34fb',
        '0000ff01-0000-1000-8000-00805f9b34fb',
        '0000ff02-0000-1000-8000-00805f9b34fb',
      ]);
      expect(protocol, isA<JbdBmsProtocol>());
    });

    test('detects Wattcycle by characteristics FFF1 / FFF2', () {
      final protocol = BmsProtocol.detect([
        '0000FA01-0000-1000-8000-00805F9B34FB',
        '0000FFF1-0000-1000-8000-00805F9B34FB',
        '0000FFF2-0000-1000-8000-00805F9B34FB',
      ]);
      expect(protocol, isA<WattcycleBmsProtocol>());
    });

    test('returns null for unsupported or incomplete devices', () {
      expect(BmsProtocol.detect(const []), isNull);
      expect(
        BmsProtocol.detect(['0000fff1-0000-1000-8000-00805f9b34fb']),
        isNull,
      );
      expect(
        BmsProtocol.detect([
          '0000ff01-0000-1000-8000-00805f9b34fb',
          '0000fff2-0000-1000-8000-00805f9b34fb',
        ]),
        isNull,
      );
    });
  });

  group('JbdBmsProtocol', () {
    test('polls basic info first, then cell voltages', () {
      final requests = JbdBmsProtocol().pollRequests;
      expect(requests.length, equals(2));
      expect(requests[0], equals([0xDD, 0xA5, 0x03, 0x00, 0xFF, 0xFD, 0x77]));
      expect(requests[1], equals([0xDD, 0xA5, 0x04, 0x00, 0xFF, 0xFC, 0x77]));
    });

    test('decodes a cell voltage frame', () {
      final updates = JbdBmsProtocol().processBytes([
        0xDD, 0x04, 0x00, 0x04, //
        0x0D, 0x03, 0x0D, 0x02, //
        0xFF, 0xDD, 0x77,
      ]);
      expect(updates.length, equals(1));
      expect(updates.first.basicInfo, isNull);
      expect(updates.first.cellVoltages, equals([3.331, 3.330]));
    });
  });

  group('WattcycleBmsProtocol', () {
    late WattcycleBmsProtocol protocol;

    setUp(() => protocol = WattcycleBmsProtocol());

    test('polls analog quantities first, then warning info', () {
      final requests = protocol.pollRequests;
      expect(requests.length, equals(2));
      expect(requests[0][5], equals(0x8C));
      expect(requests[1][5], equals(0x8D));
    });

    test('maps an analog frame to basic info and cell voltages', () {
      final updates = protocol.processBytes(analogFrame);

      expect(updates.length, equals(1));
      final info = updates.first.basicInfo!;
      expect(info.voltage, closeTo(13.32, 0.001));
      expect(info.current, equals(0.0));
      expect(info.power, equals(0.0));
      expect(info.soc, equals(66));
      expect(info.remainingCapacityAh, closeTo(208.5, 0.001));
      expect(info.nominalCapacityAh, closeTo(314.0, 0.001));
      expect(info.cycleCount, equals(0));
      expect(info.cellCount, equals(4));
      expect(info.tempBms, closeTo(10.4, 0.001));
      expect(info.tempCells, closeTo(9.7, 0.001));
      expect(info.balanceStatusLow, equals(0));
      expect(updates.first.cellVoltages, equals([3.331, 3.330, 3.330, 3.330]));
    });

    test('warning info alone yields no update', () {
      expect(protocol.processBytes(warningFrame), isEmpty);
    });

    test('merges the latest warning info into the next basic info', () {
      protocol.processBytes(warningFrame);
      final info = protocol.processBytes(analogFrame).first.basicInfo!;
      expect(info.chargeFetEnabled, isTrue);
      expect(info.dischargeFetEnabled, isFalse);
      expect(info.protectionStatus, equals(0));
    });
  });
}
