import 'package:car_soul_flutter/navigation/navigation_motion.dart';
import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_traffic_colors.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('progressFraction advances with map-matched GPS', () {
    final motion = NavigationMotion();
    motion.setRoute(const [
      (lat: 55.7500, lon: 37.6000),
      (lat: 55.7510, lon: 37.6000),
      (lat: 55.7520, lon: 37.6000),
      (lat: 55.7530, lon: 37.6000),
    ]);
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7500,
        lon: 37.6000,
        at: DateTime.utc(2026, 1, 1, 12),
        source: PositionSourceKind.phone,
        speedMps: 8,
        courseDeg: 0,
        accuracyM: 5,
      ),
    );
    expect(motion.progressFraction, lessThan(0.2));
    expect(motion.rawGpsFix, isNotNull);
    expect(motion.displayFix, isNotNull);
    // Display на ленте, не обязан совпадать с сырым lon шумом.
    expect(motion.displayFix!.lon, closeTo(37.6000, 1e-4));

    final before = motion.progressFraction;
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7508,
        lon: 37.6000,
        at: DateTime.utc(2026, 1, 1, 12, 0, 1),
        source: PositionSourceKind.phone,
        speedMps: 12,
        courseDeg: 0,
        accuracyM: 5,
      ),
    );
    // GPS двигает только target; display догоняет кадрами (~1 с).
    for (var i = 1; i <= 70; i++) {
      motion.debugAdvanceForTest(Duration(milliseconds: 16 * i));
    }
    expect(motion.progressFraction, greaterThan(before));
    expect(motion.progressFraction, greaterThan(0.08));
    expect(motion.displayFix!.lat, greaterThan(55.7500));
    motion.dispose();
  });

  test('coloredSegments fraction trims behind the progress pin', () {
    RouteTrafficColors.resetProgress();
    final plan = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.7500, lon: 37.6000),
        RouteLatLon(lat: 55.7510, lon: 37.6000),
        RouteLatLon(lat: 55.7520, lon: 37.6000),
        RouteLatLon(lat: 55.7530, lon: 37.6000),
      ],
      distanceM: 333,
      durationS: 60,
    );
    final mid = RouteTrafficColors.coloredSegments(
      plan,
      trimFraction: 0.5,
      pinStartLat: 55.7515,
      pinStartLon: 37.6000,
      softBlends: false,
      smoothIterations: 0,
    );
    expect(mid, isNotEmpty);
    expect(mid.first.points.first.lat, closeTo(55.7515, 1e-4));
    // Не должно начинаться у старта маршрута (хвост позади).
    expect(mid.first.points.first.lat, greaterThan(55.7505));
  });
}
