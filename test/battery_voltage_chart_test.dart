import 'package:car_soul_flutter/services/battery_voltage_history.dart';
import 'package:car_soul_flutter/widgets/battery_voltage_chart.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
