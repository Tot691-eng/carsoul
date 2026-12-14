import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_ribbon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('near pin starts ribbon at arrow pose', () {
    final plan = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.7500, lon: 37.6000),
        RouteLatLon(lat: 55.7510, lon: 37.6000),
        RouteLatLon(lat: 55.7520, lon: 37.6000),
        RouteLatLon(lat: 55.7530, lon: 37.6000),
      ],
      distanceM: 400,
      durationS: 60,
    );
    final ribbon = RouteRibbon.build(plan, softBlends: false, smoothIterations: 0);
    expect(ribbon.length, greaterThan(100));
    final m = ribbon.length * 0.4;
    final onRoad = ribbon.pointAt(m);
    // ~10 м восточнее ленты — ещё в допуске pin.
    final pin = (lat: onRoad.lat, lon: onRoad.lon + 0.00012);
    final rem = ribbon.remaining(m, pin: pin);
    expect(rem, isNotEmpty);
    final trim = ribbon.trimStartM(m, pin: pin);
    expect(trim, closeTo(m, 15));
    // Старт на дороге у position+clear (без хорды pin→дорога).
    final want = ribbon.pointAt(trim + RouteRibbon.arrowBodyClearMeters);
    expect(rem.first.points.first.lat, closeTo(want.lat, 1e-5));
    expect(rem.first.points.first.lon, closeTo(want.lon, 1e-5));
  });

  test('far pin does not draw straight chord across map', () {
    final plan = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.7500, lon: 37.6000),
        RouteLatLon(lat: 55.7510, lon: 37.6000),
        RouteLatLon(lat: 55.7520, lon: 37.6000),
        RouteLatLon(lat: 55.7530, lon: 37.6000),
      ],
      distanceM: 400,
      durationS: 60,
    );
    final ribbon = RouteRibbon.build(plan, softBlends: false, smoothIterations: 0);
    final m = ribbon.length * 0.4;
    // Километр в стороне — прямая через поле запрещена.
    const pin = (lat: 55.7600, lon: 37.6100);
    final rem = ribbon.remaining(m, pin: pin);
    expect(rem, isNotEmpty);
    final head = rem.first.points.first;
    expect(head.lat, isNot(closeTo(pin.lat, 1e-5)));
    expect(head.lon, isNot(closeTo(pin.lon, 1e-5)));
  });

  test('pin ahead of progress drops behind vertices', () {
    final plan = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.7500, lon: 37.6000),
        RouteLatLon(lat: 55.7510, lon: 37.6000),
        RouteLatLon(lat: 55.7520, lon: 37.6000),
        RouteLatLon(lat: 55.7530, lon: 37.6000),
        RouteLatLon(lat: 55.7540, lon: 37.6000),
      ],
      distanceM: 500,
      durationS: 60,
    );
    final ribbon = RouteRibbon.build(
      plan,
      softBlends: false,
      smoothIterations: 0,
    );
    final behind = ribbon.length * 0.2;
    final ahead = ribbon.length * 0.55;
    final pin = ribbon.pointAt(ahead);
    final rem = ribbon.remaining(behind, pin: pin);
    expect(rem, isNotEmpty);
    final trim = ribbon.trimStartM(behind, pin: pin);
    expect(trim, closeTo(ahead, 2));
    final want = ribbon.pointAt(ahead + RouteRibbon.arrowBodyClearMeters);
    expect(rem.first.points.first.lat, closeTo(want.lat, 1e-5));
    expect(rem.first.points.first.lon, closeTo(want.lon, 1e-5));
    final second = rem.first.points[1];
    final secondM = ribbon.projectNear(
      second,
      aroundM: ahead + RouteRibbon.arrowBodyClearMeters,
    );
    expect(secondM, isNotNull);
    expect(secondM!, greaterThanOrEqualTo(ahead - 1));
  });

  test('projection does not snap onto the road already passed', () {
    final plan = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.7500, lon: 37.6000),
        RouteLatLon(lat: 55.7510, lon: 37.6000),
        RouteLatLon(lat: 55.7520, lon: 37.6000),
        RouteLatLon(lat: 55.7530, lon: 37.6000),
        RouteLatLon(lat: 55.7540, lon: 37.6000),
      ],
      distanceM: 500,
      durationS: 60,
    );
    final ribbon = RouteRibbon.build(
      plan,
      softBlends: false,
      smoothIterations: 0,
    );
    final center = ribbon.length * 0.55;
    final passed = ribbon.pointAt(ribbon.length * 0.15);
    final hit = ribbon.projectNear(passed, aroundM: center, behindM: 16);
    expect(hit == null || hit >= center - 16.5, isTrue);
  });
}
