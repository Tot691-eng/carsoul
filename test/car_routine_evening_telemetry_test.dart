import 'package:car_soul_flutter/services/car_routine_engagement_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('evening telemetry OK when tracker timestamp missing', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(
      CarRoutineEngagementService.debugTelemetryFreshEnough(prefs, 7),
      isTrue,
    );
  });

  test('stale telemetry older than 6h blocks evening', () async {
    final old = DateTime.now().subtract(const Duration(hours: 7)).toIso8601String();
    SharedPreferences.setMockInitialValues({
      'car_7_last_telemetry_ts': old,
    });
    final prefs = await SharedPreferences.getInstance();
    expect(
      CarRoutineEngagementService.debugTelemetryFreshEnough(prefs, 7),
      isFalse,
    );
  });
}
