import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/protocol/victron/victron_dcdc_data.dart';
import 'package:jbd_battery_monitor/core/protocol/victron/victron_mppt_data.dart';
import 'package:jbd_battery_monitor/features/dashboard/presentation/widgets/dcdc_card.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, VictronDcDcData? data) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DcDcCard(data: data, deviceName: 'Orion Test'),
        ),
      ),
    );
  }

  VictronDcDcData buildData({
    int rawState = 3,
    VictronChargerError error = VictronChargerError.noError,
    double? inputVoltage = 14.21,
    double? outputVoltage = 13.85,
    double? outputCurrent,
    Set<VictronOffReason> offReasons = const {},
  }) {
    return VictronDcDcData(
      deviceState: VictronDeviceState.fromCode(rawState),
      chargerError: error,
      inputVoltage: inputVoltage,
      outputVoltage: outputVoltage,
      outputCurrent: outputCurrent,
      offReasons: offReasons,
      timestamp: DateTime(2026, 1, 1),
      rawState: rawState,
      rawError: error.code,
    );
  }

  group('DcDcCard', () {
    testWidgets('shows a waiting state before the first advertisement', (
      tester,
    ) async {
      await pumpCard(tester, null);

      expect(find.text('Orion Test'), findsOneWidget);
      expect(find.text('Waiting...'), findsOneWidget);
    });

    testWidgets('shows both voltages while charging', (tester) async {
      await pumpCard(tester, buildData());

      expect(find.text('Bulk'), findsOneWidget);
      expect(find.text('14.21 V'), findsOneWidget);
      expect(find.text('13.85 V'), findsOneWidget);
      expect(find.textContaining(' A'), findsNothing);
    });

    testWidgets('shows current and power when the device reports them', (
      tester,
    ) async {
      await pumpCard(
        tester,
        buildData(outputVoltage: 14.0, outputCurrent: 30.0),
      );

      expect(find.text('30.0 A · 420 W'), findsOneWidget);
    });

    testWidgets('collapses to off reason and starter voltage when off', (
      tester,
    ) async {
      await pumpCard(
        tester,
        buildData(
          rawState: 0,
          inputVoltage: 12.64,
          outputVoltage: null,
          offReasons: {VictronOffReason.engineShutdown},
        ),
      );

      expect(find.text('Off'), findsOneWidget);
      expect(find.text('Engine off'), findsOneWidget);
      expect(find.text('Starter 12.64 V'), findsOneWidget);
      expect(find.text('House'), findsNothing);
    });

    testWidgets('shows the charger error', (tester) async {
      await pumpCard(
        tester,
        buildData(
          rawState: 2,
          error: VictronChargerError.chargerTemperatureHigh,
        ),
      );

      expect(find.text('Charger temperature too high'), findsOneWidget);
    });
  });
}
