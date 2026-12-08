import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/ble/ble_client.dart';
import 'package:jbd_battery_monitor/core/protocol/bms_basic_info.dart';
import 'package:jbd_battery_monitor/core/protocol/bms_protection.dart';
import 'package:jbd_battery_monitor/features/dashboard/presentation/providers/live_telemetry_provider.dart';
import 'package:jbd_battery_monitor/features/dashboard/presentation/widgets/bms_status_dialog.dart';

void main() {
  BatterySnapshot snapshotWith({
    Set<BmsProtection> protections = const {},
    bool chargeFet = true,
  }) {
    return BatterySnapshot(
      basicInfo: BmsBasicInfo(
        voltage: 13.32,
        current: 0,
        power: 0,
        remainingCapacityAh: 208.5,
        nominalCapacityAh: 314,
        cycleCount: 7,
        soc: 66,
        chargeFetEnabled: chargeFet,
        dischargeFetEnabled: true,
        cellCount: 4,
        temperatures: const [10.4, 9.7, -2.5],
        protectionStatus: 0,
        activeProtections: protections,
        balanceStatusLow: 0,
        balanceStatusHigh: 0,
        softwareVersion: 0,
      ),
      cellVoltages: const [3.33, 3.33, 3.33, 3.33],
      timestamp: DateTime.now(),
    );
  }

  Future<void> pumpDialog(
    WidgetTester tester,
    BatterySnapshot? snapshot,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveTelemetryProvider.overrideWith(
            (ref) => snapshot == null
                ? const Stream.empty()
                : Stream.value(snapshot),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: BmsStatusDialog())),
      ),
    );
    await tester.pump();
  }

  group('BmsStatusDialog', () {
    testWidgets('shows switches, sensors and no active protection', (
      tester,
    ) async {
      await pumpDialog(tester, snapshotWith());

      expect(find.text('Charging: enabled'), findsOneWidget);
      expect(find.text('Discharging: enabled'), findsOneWidget);
      expect(find.text('None active'), findsOneWidget);
      expect(find.text('Sensor 1: 10.4 °C'), findsOneWidget);
      expect(find.text('Sensor 3: -2.5 °C'), findsOneWidget);
      expect(find.text('Cycles: 7'), findsOneWidget);
    });

    testWidgets('lists active protections and disabled charging', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        snapshotWith(
          chargeFet: false,
          protections: {
            BmsProtection.chargeUndertemperature,
            BmsProtection.cellOvervoltage,
          },
        ),
      );

      expect(find.text('Charging: disabled'), findsOneWidget);
      expect(find.text('Too cold to charge'), findsOneWidget);
      expect(find.text('Cell overvoltage'), findsOneWidget);
      expect(find.text('None active'), findsNothing);
    });

    testWidgets('shows placeholder without telemetry', (tester) async {
      await pumpDialog(tester, null);

      expect(find.text('No telemetry available.'), findsOneWidget);
    });
  });
}
