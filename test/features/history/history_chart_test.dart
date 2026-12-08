import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/database/models/battery_reading.dart';
import 'package:jbd_battery_monitor/features/history/domain/time_window.dart';
import 'package:jbd_battery_monitor/features/history/presentation/providers/history_provider.dart';
import 'package:jbd_battery_monitor/features/history/presentation/widgets/history_chart.dart';

void main() {
  group('HistoryChart Widget Tests', () {
    final sampleReadings = [
      BatteryReading(
        timestamp: DateTime(2026, 8, 18, 12, 0).millisecondsSinceEpoch,
        soc: 80,
        voltage: 13.3,
        current: 5.0,
        power: 66.5,
        solarPower: 80.0,
        solarYieldToday: 500.0,
      ),
      BatteryReading(
        timestamp: DateTime(2026, 8, 19, 12, 0).millisecondsSinceEpoch,
        soc: 90,
        voltage: 13.5,
        current: 6.0,
        power: 81.0,
        solarPower: 120.0,
        solarYieldToday: 950.0,
      ),
    ];

    testWidgets('renders LineChart for battery and solar power metrics', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistoryChart(
              readings: sampleReadings,
              metric: HistoryMetric.soc,
            ),
          ),
        ),
      );

      expect(find.byType(LineChart), findsOneWidget);
      expect(find.byType(BarChart), findsNothing);

      // Also test solar power (instantaneous W -> line chart)
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistoryChart(
              readings: sampleReadings,
              metric: HistoryMetric.solarPower,
            ),
          ),
        ),
      );

      expect(find.byType(LineChart), findsOneWidget);
      expect(find.byType(BarChart), findsNothing);
    });

    testWidgets('renders BarChart for solar yield metric (daily bar chart)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistoryChart(
              readings: sampleReadings,
              metric: HistoryMetric.solarYield,
            ),
          ),
        ),
      );

      expect(find.byType(BarChart), findsOneWidget);
      expect(find.byType(LineChart), findsNothing);
    });

    testWidgets('renders empty state message when no data is provided', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HistoryChart(readings: [], metric: HistoryMetric.soc),
          ),
        ),
      );

      expect(find.text('No data recorded for this time range'), findsOneWidget);
      expect(find.byType(LineChart), findsNothing);
      expect(find.byType(BarChart), findsNothing);
    });

    testWidgets(
      'renders dedicated solar empty state when readings have no solar data',
      (tester) async {
        final bmsOnlyReadings = [
          BatteryReading(
            timestamp: DateTime(2026, 8, 18, 12, 0).millisecondsSinceEpoch,
            soc: 80,
            voltage: 13.3,
            current: 5.0,
            power: 66.5,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HistoryChart(
                readings: bmsOnlyReadings,
                metric: HistoryMetric.solarPower,
              ),
            ),
          ),
        );

        expect(
          find.text('No solar power recorded for this time range'),
          findsOneWidget,
        );
        expect(find.byType(LineChart), findsNothing);
      },
    );

    testWidgets(
      'renders LineChart with timeWindow for 24h and 7d and handles gaps',
      (tester) async {
        final readingsWithGap = [
          BatteryReading(
            timestamp: DateTime(2026, 8, 18, 10, 0).millisecondsSinceEpoch,
            soc: 80,
            voltage: 13.3,
            current: 5.0,
            power: 66.5,
            solarPower: 50.0,
          ),
          // 4 hours gap (> 20 min threshold)
          BatteryReading(
            timestamp: DateTime(2026, 8, 18, 14, 0).millisecondsSinceEpoch,
            soc: 85,
            voltage: 13.4,
            current: 5.5,
            power: 73.7,
            solarPower: 150.0,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HistoryChart(
                readings: readingsWithGap,
                metric: HistoryMetric.solarPower,
                timeWindow: TimeWindow.hours24,
              ),
            ),
          ),
        );

        expect(find.byType(LineChart), findsOneWidget);

        // Verify LineChartBarData contains a nullSpot to represent the gap
        final lineChart = tester.widget<LineChart>(find.byType(LineChart));
        final spots = lineChart.data.lineBarsData.first.spots;
        expect(spots.any((s) => s.isNull()), isTrue);

        // Test 7-day window
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HistoryChart(
                readings: readingsWithGap,
                metric: HistoryMetric.solarPower,
                timeWindow: TimeWindow.days7,
              ),
            ),
          ),
        );

        expect(find.byType(LineChart), findsOneWidget);
      },
    );
  });

  group('HistoryChart DC-DC charger', () {
    BatteryReading reading(int minute, int dcDcState) => BatteryReading(
      timestamp: DateTime(2026, 8, 18, 12, minute).millisecondsSinceEpoch,
      soc: 80,
      voltage: 13.3,
      current: 5.0,
      power: 66.5,
      dcDcState: dcDcState,
      dcDcInputVoltage: 12.6 + dcDcState * 0.5,
    );

    final readings = [
      reading(0, 0),
      reading(5, 3),
      reading(10, 3),
      reading(15, 0),
    ];

    Future<void> pumpChart(
      WidgetTester tester,
      HistoryMetric metric,
      List<BatteryReading> readings,
    ) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HistoryChart(readings: readings, metric: metric),
            ),
          ),
        ),
      );
    }

    LineChartData chartData(WidgetTester tester) =>
        tester.widget<LineChart>(find.byType(LineChart)).data;

    testWidgets('highlights charging periods in the current chart', (
      tester,
    ) async {
      await pumpChart(tester, HistoryMetric.current, readings);

      final annotations = chartData(tester)
          .rangeAnnotations
          .verticalRangeAnnotations;
      expect(annotations.length, equals(1));
      expect(annotations.single.x2 - annotations.single.x1, equals(300.0));
      expect(find.text('DC-DC charging'), findsOneWidget);
    });

    testWidgets('renders the starter battery voltage', (tester) async {
      await pumpChart(tester, HistoryMetric.starterVoltage, readings);

      final spots = chartData(tester).lineBarsData.single.spots;
      expect(spots.map((s) => s.y), equals([12.6, 14.1, 14.1, 12.6]));
      expect(find.text('DC-DC charging'), findsOneWidget);
    });

    testWidgets('does not highlight the state of charge chart', (tester) async {
      await pumpChart(tester, HistoryMetric.soc, readings);

      expect(
        chartData(tester).rangeAnnotations.verticalRangeAnnotations,
        isEmpty,
      );
      expect(find.text('DC-DC charging'), findsNothing);
    });

    testWidgets('shows no legend without charging periods', (tester) async {
      await pumpChart(tester, HistoryMetric.current, [
        reading(0, 0),
        reading(5, 0),
      ]);

      expect(find.text('DC-DC charging'), findsNothing);
    });
  });
}
