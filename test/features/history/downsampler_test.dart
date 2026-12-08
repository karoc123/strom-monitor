import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/database/models/battery_reading.dart';
import 'package:jbd_battery_monitor/features/history/data/downsampler.dart';

void main() {
  group('Downsampler', () {
    test('returns original list if size is below or equal target count', () {
      final list = [
        BatteryReading(
          timestamp: 100,
          soc: 50,
          voltage: 13.0,
          current: 0,
          power: 0,
        ),
        BatteryReading(
          timestamp: 200,
          soc: 60,
          voltage: 13.2,
          current: 1,
          power: 13.2,
        ),
      ];

      final downsampled = Downsampler.downsampleByBuckets(
        list,
        targetCount: 10,
      );
      expect(downsampled.length, equals(2));
      expect(downsampled, equals(list));
    });

    test('averages readings into target number of uniform buckets', () {
      final list = <BatteryReading>[];
      // Create 100 points
      for (int i = 0; i < 100; i++) {
        list.add(
          BatteryReading(
            timestamp: i * 1000,
            soc: i,
            voltage: 12.0 + (i * 0.02),
            current: (i % 2 == 0) ? 2.0 : -2.0,
            power: (12.0 + (i * 0.02)) * ((i % 2 == 0) ? 2.0 : -2.0),
          ),
        );
      }

      final downsampled = Downsampler.downsampleByBuckets(
        list,
        targetCount: 10,
      );
      expect(downsampled.length, equals(10));

      // Check first bucket average (i: 0..9) -> avg soc = 4.5 -> 5, avg voltage = 12.09
      expect(downsampled.first.soc, inInclusiveRange(4, 5));
      expect(downsampled.first.voltage, closeTo(12.09, 0.01));
    });

    test('handles empty list gracefully', () {
      final downsampled = Downsampler.downsampleByBuckets([], targetCount: 10);
      expect(downsampled, isEmpty);
    });
  });

  group('Downsampler DC-DC charger', () {
    BatteryReading reading(int index, {int? dcDcState, double? inputVoltage}) {
      return BatteryReading(
        timestamp: index * 1000,
        soc: 80,
        voltage: 13.3,
        current: 0,
        power: 0,
        dcDcState: dcDcState,
        dcDcInputVoltage: inputVoltage,
      );
    }

    test('averages voltages and keeps a charging state within a bucket', () {
      final readings = [
        reading(0, dcDcState: 0, inputVoltage: 12.0),
        reading(1, dcDcState: 3, inputVoltage: 14.0),
        reading(2, dcDcState: 0, inputVoltage: 13.0),
        reading(3, dcDcState: 0, inputVoltage: 12.6),
        reading(4, dcDcState: 0, inputVoltage: 12.6),
        reading(5, dcDcState: 0, inputVoltage: 12.6),
      ];

      final downsampled = Downsampler.downsampleByBuckets(
        readings,
        targetCount: 2,
      );

      expect(downsampled.length, equals(2));
      expect(downsampled[0].dcDcState, equals(3));
      expect(downsampled[0].dcDcInputVoltage, closeTo(13.0, 0.001));
      expect(downsampled[1].dcDcState, equals(0));
      expect(downsampled[1].dcDcInputVoltage, closeTo(12.6, 0.001));
    });

    test('leaves DC-DC fields empty without charger data', () {
      final downsampled = Downsampler.downsampleByBuckets([
        for (var i = 0; i < 4; i++) reading(i),
      ], targetCount: 2);

      expect(downsampled.first.dcDcState, isNull);
      expect(downsampled.first.dcDcInputVoltage, isNull);
    });
  });
}
