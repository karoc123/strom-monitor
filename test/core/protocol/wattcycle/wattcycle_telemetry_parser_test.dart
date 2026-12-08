import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/protocol/bms_protection.dart';
import 'package:jbd_battery_monitor/core/protocol/wattcycle/wattcycle_telemetry_parser.dart';

import 'wattcycle_vectors.dart';

void main() {
  group('WattcycleTelemetryParser.parseAnalogQuantity', () {
    test('parses a payload captured from a real BMS', () {
      final data = WattcycleTelemetryParser.parseAnalogQuantity(analogPayload);

      expect(data, isNotNull);
      expect(data!.cellVoltages, equals([3.331, 3.330, 3.330, 3.330]));
      expect(data.temperatures.length, equals(4));
      expect(data.temperatures[0], closeTo(10.4, 0.001));
      expect(data.temperatures[1], closeTo(9.7, 0.001));
      expect(data.temperatures[3], closeTo(9.8, 0.001));
      expect(data.current, equals(0.0));
      expect(data.voltage, closeTo(13.32, 0.001));
      expect(data.remainingCapacityAh, closeTo(208.5, 0.001));
      expect(data.fullCapacityAh, closeTo(314.0, 0.001));
      expect(data.cycleCount, equals(0));
      expect(data.soc, equals(66));
    });

    /// Replaces the current field (offset 18 for 4 cells / 4 sensors).
    Uint8List withCurrent(int high, int low) {
      return Uint8List.fromList(analogPayload)
        ..[18] = high
        ..[19] = low;
    }

    test('decodes charging current in 0.1 A units', () {
      final data = WattcycleTelemetryParser.parseAnalogQuantity(
        withCurrent(0x40, 0x7B),
      );
      expect(data!.current, closeTo(12.3, 0.001));
    });

    test('decodes discharging current as negative', () {
      final data = WattcycleTelemetryParser.parseAnalogQuantity(
        withCurrent(0xC1, 0x00),
      );
      expect(data!.current, closeTo(-25.6, 0.001));
    });

    test('decodes current in whole amperes without decimal flag', () {
      final data = WattcycleTelemetryParser.parseAnalogQuantity(
        withCurrent(0x80, 0x05),
      );
      expect(data!.current, closeTo(-5.0, 0.001));
    });

    test('decodes temperatures below freezing', () {
      final payload = Uint8List.fromList(analogPayload)
        ..[10] = 0x0A
        ..[11] = 0x46; // 2630 -> -10.0 °C
      final data = WattcycleTelemetryParser.parseAnalogQuantity(payload);
      expect(data!.temperatures[0], closeTo(-10.0, 0.001));
    });

    test('returns null for empty or truncated payloads', () {
      expect(
        WattcycleTelemetryParser.parseAnalogQuantity(Uint8List(0)),
        isNull,
      );
      expect(
        WattcycleTelemetryParser.parseAnalogQuantity(
          analogPayload.sublist(0, 5),
        ),
        isNull,
      );
      expect(
        WattcycleTelemetryParser.parseAnalogQuantity(
          analogPayload.sublist(0, 25),
        ),
        isNull,
      );
    });
  });

  group('WattcycleTelemetryParser.parseWarningInfo', () {
    test('parses a payload captured from a real BMS', () {
      final info = WattcycleTelemetryParser.parseWarningInfo(warningPayload);

      expect(info, isNotNull);
      expect(info!.statusRegister1, equals(0));
      expect(info.statusRegister2, equals(0));
      expect(info.statusRegister3, equals(0x02));
      expect(info.statusRegister5, equals(0));
      expect(info.protectionStatus, equals(0));
      expect(info.balanceStatus, equals(0));
      expect(info.activeProtections, isEmpty);
      expect(info.chargeFetEnabled, isTrue);
      expect(info.dischargeFetEnabled, isFalse);
    });

    test('extracts protection registers and balancing bits', () {
      final payload = Uint8List.fromList(warningPayload)
        ..[16] =
            0x01 // cell overcharge
        ..[17] =
            0x04 // charge low temperature
        ..[18] =
            0x06 // both MOSFETs enabled
        ..[20] =
            0x08 // temperature sensor fault
        ..[25] = 0x05; // cells 1 and 3 balancing
      final info = WattcycleTelemetryParser.parseWarningInfo(payload)!;

      expect(info.protectionStatus, equals(0x0104));
      expect(info.chargeFetEnabled, isTrue);
      expect(info.dischargeFetEnabled, isTrue);
      expect(info.balanceStatus, equals(0x05));
      expect(
        info.activeProtections,
        equals({
          BmsProtection.cellOvervoltage,
          BmsProtection.chargeUndertemperature,
          BmsProtection.temperatureSensorFault,
        }),
      );
    });

    test('returns null for empty or truncated payloads', () {
      expect(WattcycleTelemetryParser.parseWarningInfo(Uint8List(0)), isNull);
      expect(
        WattcycleTelemetryParser.parseWarningInfo(
          warningPayload.sublist(0, 20),
        ),
        isNull,
      );
    });
  });
}
