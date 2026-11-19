import 'package:car_soul_flutter/navigation/navigation_motion.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stationary pose settles without chasing progress', () {
    final motion = NavigationMotion();
    motion.setRoute(const [
      (lat: 55.7500, lon: 37.6000),
      (lat: 55.7520, lon: 37.6000),
    ]);
    // Без start(): проверяем map-match/display на стоянке без SchedulerBinding.
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7500,
        lon: 37.6000,
        at: DateTime.utc(2026, 1, 1, 12),
        source: PositionSourceKind.phone,
        speedMps: 0,
        courseDeg: 0,
        accuracyM: 5,
      ),
    );
    expect(motion.hasPose, isTrue);
    final before = motion.progressMeters;
    motion.debugAdvanceForTest(const Duration(milliseconds: 16));
    motion.debugAdvanceForTest(const Duration(milliseconds: 32));
    // На стоянке display не «ползёт» вперёд по маршруту.
    expect(motion.progressMeters, closeTo(before, 0.5));
    expect(motion.progressMeters, lessThan(5));
    motion.dispose();
  });
}
