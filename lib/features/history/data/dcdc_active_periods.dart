import '../../../core/database/models/battery_reading.dart';
import '../../../core/protocol/victron/victron_dcdc_data.dart';

/// A time span during which the DC-DC charger was charging.
typedef DcDcActivePeriod = ({int startMs, int endMs});

/// Derives the periods in which the DC-DC charger was charging from the
/// recorded readings.
class DcDcActivePeriods {
  const DcDcActivePeriods._();

  /// Computes the charging periods of [sortedReadings] (ascending by time).
  ///
  /// A period spans consecutive readings that report a charging state. It is
  /// closed when a reading reports the charger as inactive or when readings
  /// are more than [maxGap] apart, as the state in between is unknown.
  static List<DcDcActivePeriod> compute(
    List<BatteryReading> sortedReadings, {
    Duration maxGap = const Duration(minutes: 20),
  }) {
    final periods = <DcDcActivePeriod>[];
    int? startMs;
    int? lastActiveMs;

    void close() {
      if (startMs != null && lastActiveMs! > startMs!) {
        periods.add((startMs: startMs!, endMs: lastActiveMs!));
      }
      startMs = null;
      lastActiveMs = null;
    }

    for (final reading in sortedReadings) {
      final isActive = VictronDcDcData.isActiveState(reading.dcDcState);
      final isAfterGap =
          lastActiveMs != null &&
          reading.timestamp - lastActiveMs! > maxGap.inMilliseconds;

      if (!isActive || isAfterGap) close();
      if (isActive) {
        startMs ??= reading.timestamp;
        lastActiveMs = reading.timestamp;
      }
    }
    close();

    return periods;
  }
}
