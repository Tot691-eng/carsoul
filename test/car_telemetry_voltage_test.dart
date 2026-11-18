import 'package:car_soul_flutter/services/car_telemetry_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CarTelemetryCache voltage', () {
    test('board 12 V + tracker battery 10.5 V → display and alert use 12 V', () {
      final merged = {
        'inputs': {
          'power_voltage_v': 12.0,
          'battery_voltage_v': 10.5,
        },
        'sensors': [
          {
            'sensor_type': 'power_voltage',
            'value': 12.0,
            'config': {'source_key': 'power_voltage_v'},
          },
          {
            'sensor_type': 'battery_voltage',
            'value': 10.5,
            'config': {'source_key': 'battery_voltage_v'},
          },
        ],
      };
      expect(CarTelemetryCache.resolveVoltage(merged), 12.0);
      expect(CarTelemetryCache.resolveAlertVoltage(merged), 12.0);
    });

    test('DTM-style internal tracker ~4.2 V ignored when external 12.37 V', () {
      final merged = {
        'inputs': {
          'battery_voltage_v': 4.206,
          'power_voltage_v': 12.372,
        },
      };
      expect(CarTelemetryCache.resolveVoltage(merged), closeTo(12.372, 0.001));
      expect(CarTelemetryCache.resolveAlertVoltage(merged), closeTo(12.372, 0.001));
    });

    test('only plausible car battery channel when no power', () {
      final merged = {
        'inputs': {'battery_voltage_v': 11.8},
      };
      expect(CarTelemetryCache.resolveAlertVoltage(merged), 11.8);
    });
  });
}
