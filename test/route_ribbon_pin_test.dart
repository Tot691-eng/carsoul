import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_ribbon.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('remaining pin starts ribbon at arrow pose', () {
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
    const pin = (lat: 55.7600, lon: 37.6100);
    final rem = ribbon.remaining(m, pin: pin);
    expect(rem, isNotEmpty);
    expect(rem.first.points.first.lat, closeTo(pin.lat, 1e-9));
    expect(rem.first.points.first.lon, closeTo(pin.lon, 1e-9));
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
    expect(rem.first.points.first.lat, closeTo(pin.lat, 1e-9));
    // Вторая точка не должна быть позади pin вдоль маршрута.
    final second = rem.first.points[1];
    final secondM = ribbon.projectNear(second, aroundM: ahead);
    expect(secondM, isNotNull);
    expect(secondM!, greaterThanOrEqualTo(ahead - 2));
  });
}
