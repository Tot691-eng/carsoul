import 'package:car_soul_flutter/navigation/navigation_motion.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('map-matches phone GPS onto route and advances monotonically', () {
    final motion = NavigationMotion();
    motion.setRoute(const [
      (lat: 55.7500, lon: 37.6000),
      (lat: 55.7510, lon: 37.6000),
      (lat: 55.7520, lon: 37.6000),
      (lat: 55.7530, lon: 37.6000),
    ]);

    motion.onPhoneGps(
      GeoFix(
        lat: 55.75005,
        lon: 37.60002,
        at: DateTime.utc(2026, 1, 1, 12, 0, 0),
        source: PositionSourceKind.phone,
        speedMps: 8,
        courseDeg: 0,
        accuracyM: 8,
      ),
    );
    expect(motion.hasPose, isTrue);
    expect(motion.displayFix!.lat, closeTo(55.7500, 0.0003));
    final p0 = motion.progressMeters;

    motion.onPhoneGps(
      GeoFix(
        lat: 55.7515,
        lon: 37.60001,
        at: DateTime.utc(2026, 1, 1, 12, 0, 2),
        source: PositionSourceKind.phone,
        speedMps: 10,
        courseDeg: 0,
        accuracyM: 8,
      ),
    );
    expect(motion.progressMeters, greaterThanOrEqualTo(p0));
    expect(motion.offRoute, isFalse);
    motion.dispose();
  });

  test('rejects far GPS as off-route without teleport', () {
    final motion = NavigationMotion();
    motion.setRoute(const [
      (lat: 55.7500, lon: 37.6000),
      (lat: 55.7520, lon: 37.6000),
    ]);
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7500,
        lon: 37.6000,
        at: DateTime.utc(2026, 1, 1, 12),
        source: PositionSourceKind.phone,
        speedMps: 5,
        courseDeg: 0,
      ),
    );
    final before = motion.displayFix!;
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7500,
        lon: 37.6200,
        at: DateTime.utc(2026, 1, 1, 12, 0, 1),
        source: PositionSourceKind.phone,
        speedMps: 5,
        courseDeg: 90,
      ),
    );
    expect(motion.offRoute, isTrue);
    expect(motion.displayFix!.lat, closeTo(before.lat, 1e-6));
    motion.dispose();
  });
}
