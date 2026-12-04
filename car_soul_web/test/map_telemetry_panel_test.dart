import 'dart:io';

import 'package:car_soul_web/utils/telemetry_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TelemetryFields still resolve speed/volt/ignition for panel', () {
    final merged = TelemetryFields.merge(
      {
        'timestamp': '2026-12-04T10:00:00Z',
        'latitude': 55.75,
        'longitude': 37.62,
        'speed': 42,
      },
      {
        'inputs': {'power_voltage_v': 12.4, 'pin': 5},
      },
    );
    expect(TelemetryFields.resolveSpeed(merged), 42);
    expect(TelemetryFields.resolveVoltage(merged), closeTo(12.4, 0.01));
    expect(TelemetryFields.resolveIgnition(merged), isTrue);
  });

  test('Map wires sensors FAB to MapTelemetryPanel', () {
    final map = File('lib/screens/map_screen.dart').readAsStringSync();
    expect(map, contains('MapTelemetryPanel'));
    expect(map, contains('_openTelemetryPanel'));
    expect(map, contains('Icons.sensors_outlined'));

    final panel =
        File('lib/widgets/map_telemetry_panel.dart').readAsStringSync();
    expect(panel, contains('carLocation'));
    expect(panel, contains('carSensors'));
    expect(panel, contains('Без демо-строк'));
    expect(panel, contains('/telemetry'));
  });
}
