import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/database/models/battery_reading.dart';
import 'package:jbd_battery_monitor/features/history/data/dcdc_active_periods.dart';

void main() {
  const minute = 60 * 1000;
  const off = 0;
  const bulk = 3;
  const float = 5;

  BatteryReading reading(int minutes, int? dcDcState) => BatteryReading(
    timestamp: minutes * minute,
    soc: 80,
    voltage: 13.3,
    current: 0,
    power: 0,
    dcDcState: dcDcState,
  );

  group('DcDcActivePeriods', () {
    test('returns no periods without DC-DC charger data', () {
      final periods = DcDcActivePeriods.compute([
        reading(0, null),
        reading(5, null),
      ]);

      expect(periods, isEmpty);
    });

    test('spans consecutive charging readings across state changes', () {
      final periods = DcDcActivePeriods.compute([
        reading(0, off),
        reading(5, bulk),
        reading(10, bulk),
        reading(15, float),
        reading(20, off),
      ]);

      expect(periods, [(startMs: 5 * minute, endMs: 15 * minute)]);
    });

    test('separates periods interrupted by an inactive reading', () {
      final periods = DcDcActivePeriods.compute([
        reading(0, bulk),
        reading(5, bulk),
        reading(10, off),
        reading(15, bulk),
        reading(20, bulk),
      ]);

      expect(periods, [
        (startMs: 0, endMs: 5 * minute),
        (startMs: 15 * minute, endMs: 20 * minute),
      ]);
    });

    test('does not bridge gaps in the recording', () {
      final periods = DcDcActivePeriods.compute([
        reading(0, bulk),
        reading(10, bulk),
        reading(120, bulk),
        reading(130, bulk),
      ]);

      expect(periods, [
        (startMs: 0, endMs: 10 * minute),
        (startMs: 120 * minute, endMs: 130 * minute),
      ]);
    });

    test('keeps a period open until the end of the readings', () {
      final periods = DcDcActivePeriods.compute([
        reading(0, off),
        reading(5, bulk),
        reading(10, bulk),
      ]);

      expect(periods, [(startMs: 5 * minute, endMs: 10 * minute)]);
    });

    test('ignores a single isolated charging reading', () {
      final periods = DcDcActivePeriods.compute([
        reading(0, off),
        reading(5, bulk),
        reading(10, off),
      ]);

      expect(periods, isEmpty);
    });
  });
}
