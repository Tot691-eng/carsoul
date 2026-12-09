import 'package:car_soul_flutter/navigation/navigation_motion.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:flutter_test/flutter_test.dart';

/// После фона / паузы: hard-snap к текущему GPS, trim пройденного.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<({double lat, double lon})> _northRoute() => const [
        (lat: 55.7500, lon: 37.6000),
        (lat: 55.7510, lon: 37.6000),
        (lat: 55.7520, lon: 37.6000),
        (lat: 55.7530, lon: 37.6000),
        (lat: 55.7540, lon: 37.6000),
        (lat: 55.7550, lon: 37.6000),
      ];

  test('snapAfterGap jumps ~500m ahead and trims traveled ribbon', () {
    final motion = NavigationMotion();
    motion.setRoute(_northRoute());
    motion.start();

    // Старт у начала маршрута.
    motion.onPhoneGps(
      GeoFix(
        lat: 55.75005,
        lon: 37.60001,
        at: DateTime.utc(2026, 1, 1, 12, 0, 0),
        source: PositionSourceKind.phone,
        speedMps: 8,
        courseDeg: 0,
        accuracyM: 8,
      ),
    );
    expect(motion.progressMeters, lessThan(80));
    expect(motion.trimProgressMeters, lessThan(80));

    // «Проехали» ~450–550 м на север (без промежуточных фиксов = фон).
    final ok = motion.snapAfterGap(
      GeoFix(
        lat: 55.7545,
        lon: 37.60002,
        at: DateTime.utc(2026, 1, 1, 12, 2, 0),
        source: PositionSourceKind.phone,
        speedMps: 14,
        courseDeg: 0,
        accuracyM: 10,
      ),
    );
    expect(ok, isTrue);
    expect(motion.offRoute, isFalse);
    expect(motion.progressMeters, greaterThan(400));
    expect(motion.trimProgressMeters, greaterThan(400));
    expect(
      motion.trimProgressMeters,
      closeTo(motion.progressMeters, 1.0),
    );
    expect(motion.displayFix!.lat, greaterThan(55.7538));
    motion.dispose();
  });

  test('snapAfterGap ignores anti-teleport and does not stay at start', () {
    final motion = NavigationMotion();
    motion.setRoute(_northRoute());
    motion.start();
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7500,
        lon: 37.6000,
        at: DateTime.utc(2026, 1, 1, 12),
        source: PositionSourceKind.phone,
        speedMps: 5,
        courseDeg: 0,
        accuracyM: 8,
      ),
    );
    final startLat = motion.displayFix!.lat;

    // Обычный onPhoneGps с большим скачком мог бы застрять; snap — нет.
    motion.snapAfterGap(
      GeoFix(
        lat: 55.7548,
        lon: 37.6000,
        at: DateTime.utc(2026, 1, 1, 12, 3),
        source: PositionSourceKind.phone,
        speedMps: 12,
        courseDeg: 0,
        accuracyM: 12,
      ),
    );
    expect(motion.displayFix!.lat, isNot(closeTo(startLat, 0.0005)));
    expect(motion.trimProgressMeters, greaterThan(450));
    motion.dispose();
  });

  test('snapAfterGap far off-route puts arrow on phone but may trim soft', () {
    final motion = NavigationMotion();
    motion.setRoute(_northRoute());
    motion.start();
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

    final ok = motion.snapAfterGap(
      GeoFix(
        lat: 55.7500,
        lon: 37.6200, // далеко на восток
        at: DateTime.utc(2026, 1, 1, 12, 1),
        source: PositionSourceKind.phone,
        speedMps: 8,
        courseDeg: 90,
        accuracyM: 15,
      ),
      softSnapM: 220,
    );
    expect(ok, isFalse);
    expect(motion.offRoute, isTrue);
    expect(motion.displayFix!.lon, closeTo(37.6200, 1e-5));
    motion.dispose();
  });

  test('on-route GPS after long gap hard-advances display and trim', () {
    final motion = NavigationMotion();
    motion.setRoute(_northRoute());
    motion.start();
    motion.onPhoneGps(
      GeoFix(
        lat: 55.75005,
        lon: 37.60001,
        at: DateTime.utc(2026, 1, 1, 12, 0, 0),
        source: PositionSourceKind.phone,
        speedMps: 8,
        courseDeg: 0,
        accuracyM: 8,
      ),
    );
    expect(motion.progressMeters, lessThan(80));

    // 90 с паузы, фикс на ~450 м впереди по ленте.
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7545,
        lon: 37.60002,
        at: DateTime.utc(2026, 1, 1, 12, 1, 30),
        source: PositionSourceKind.phone,
        speedMps: 12,
        courseDeg: 0,
        accuracyM: 10,
      ),
    );
    expect(motion.offRoute, isFalse);
    expect(motion.progressMeters, greaterThan(400));
    expect(motion.trimProgressMeters, greaterThan(400));
    motion.dispose();
  });

  test('ordinary onPhoneGps still rejects far teleport without snap', () {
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
