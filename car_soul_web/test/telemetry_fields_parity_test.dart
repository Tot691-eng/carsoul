import 'dart:io';

import 'package:car_soul_web/utils/telemetry_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('resolveVoltage prefers inputs.power_voltage_v', () {
    final v = TelemetryFields.resolveVoltage({
      'battery_voltage_v': 4.1,
      'inputs': {'power_voltage_v': 12.6},
    });
    expect(v, closeTo(12.6, 0.01));
  });

  test('resolveSpeed reads inputs.speed (Galileo)', () {
    final s = TelemetryFields.resolveSpeed({
      'inputs': {'speed': 42},
    });
    expect(s, 42);
  });

  test('resolveIgnition from DTM pin mask', () {
    expect(
      TelemetryFields.resolveIgnition({
        'inputs': {'pin': 1},
      }),
      isTrue,
    );
    expect(
      TelemetryFields.resolveIgnition({
        'inputs': {'pin': 0},
      }),
      isFalse,
    );
  });

  test('ApiClient has command status endpoint', () {
    final src = File('lib/api_client.dart').readAsStringSync();
    expect(src, contains('/commands/\$commandId'));
    expect(src, contains('getTelemetryCommandStatus'));
    final drive =
        File('lib/widgets/drive_controls_sheet.dart').readAsStringSync();
    expect(drive, contains('getTelemetryCommandStatus'));
    expect(drive, contains('_pollCommandStatus'));
  });
}
