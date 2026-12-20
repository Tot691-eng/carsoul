import 'package:car_soul_flutter/services/battery_voltage_history.dart';
import 'package:car_soul_flutter/ui/hub_theme.dart';
import 'package:car_soul_flutter/widgets/battery_voltage_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('parked 12V below 10.5 is critical', () {
    expect(
      BatteryVoltageHistory.bandFor(
        voltageV: 10.3,
        supplyV: 12,
        running: false,
      ),
      VoltageBand.critical,
    );
  });

  test('running 12V 13.8 is ok', () {
    expect(
      BatteryVoltageHistory.bandFor(
        voltageV: 13.8,
        supplyV: 12,
        running: true,
      ),
      VoltageBand.ok,
    );
  });

  test('critical periods merge nearby warn samples', () {
    final t0 = DateTime(2026, 12, 19, 10);
    final samples = [
      VoltageSample(at: t0, voltageV: 12.4, running: false),
      VoltageSample(
        at: t0.add(const Duration(minutes: 5)),
        voltageV: 10.8,
        running: false,
      ),
      VoltageSample(
        at: t0.add(const Duration(minutes: 12)),
        voltageV: 10.7,
        running: false,
      ),
      VoltageSample(
        at: t0.add(const Duration(minutes: 40)),
        voltageV: 12.5,
        running: false,
      ),
    ];
    final periods = BatteryVoltageHistory.criticalPeriods(
      samples,
      supplyV: 12,
    );
    expect(periods, hasLength(1));
    expect(periods.first.band, VoltageBand.warn);
    expect(periods.first.minV, closeTo(10.7, 0.001));
  });

  test('viewport zoom and pan stay inside full range', () {
    final t0 = DateTime(2026, 12, 19, 8);
    final samples = [
      for (var i = 0; i < 10; i++)
        VoltageSample(
          at: t0.add(Duration(hours: i)),
          voltageV: 12.4,
          running: false,
        ),
    ];
    final full = VoltageChartViewport.full(samples);
    final zoomed = full.zoomAround(full: full, factor: 2, focusT: 0.5);
    expect(zoomed.spanMs, lessThan(full.spanMs));
    expect(zoomed.startMs, greaterThanOrEqualTo(full.startMs));
    expect(zoomed.endMs, lessThanOrEqualTo(full.endMs));
    final panned = zoomed.panByFraction(full, 0.4);
    expect(panned.startMs, greaterThanOrEqualTo(full.startMs));
    expect(panned.endMs, lessThanOrEqualTo(full.endMs + 0.1));
  });

  testWidgets('на узком экране «Весь срок» целиком внутри карточки', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final t0 = DateTime(2026, 12, 19, 8);
    final samples = [
      for (var i = 0; i < 12; i++)
        VoltageSample(
          at: t0.add(Duration(minutes: i * 20)),
          voltageV: i == 4 ? 10.4 : 12.4,
          running: false,
        ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: HubTheme.primary),
          textTheme: HubTheme.airyTextTheme(ThemeData.light().textTheme),
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: BatteryVoltageChartCard(
              samples: samples,
              supplyVoltageV: 12,
              hours: 24,
              loading: false,
              onHoursChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Весь срок'), findsOneWidget);
    await tester.tap(find.byTooltip('Приблизить'));
    await tester.pumpAndSettle();

    final label = tester.getRect(find.text('Весь срок'));
    expect(label.right, lessThanOrEqualTo(360));
    expect(label.left, greaterThanOrEqualTo(0));
    expect(tester.takeException(), isNull);

    final chip = tester.getRect(find.text('30 дней'));
    expect(chip.right, lessThanOrEqualTo(360));
  });
}
