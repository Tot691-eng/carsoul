import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_ribbon.dart';
import 'package:car_soul_flutter/navigation/route_traffic_colors.dart';
import 'package:flutter_test/flutter_test.dart';

RouteTrafficSegmentDto _seg(List<RouteLatLon> g, String level) =>
    RouteTrafficSegmentDto(
      geometry: g,
      level: level,
      dataKind: 'provider_traffic_level',
    );

RoutePlan _plan(String level) {
  const a = RouteLatLon(lat: 55.7500, lon: 37.6000);
  const b = RouteLatLon(lat: 55.7520, lon: 37.6000);
  const c = RouteLatLon(lat: 55.7540, lon: 37.6000);
  return RoutePlan(
    profile: 'car',
    geometry: const [a, b, c],
    distanceM: 450,
    durationS: 60,
    trafficSegments: [_seg(const [a, b, c], level)],
  );
}

void main() {
  setUp(RouteRibbon.resetCache);

  test('traffic-only refresh reuses geometry points', () {
    final a = RouteRibbon.forPlan(_plan('free'));
    final b = RouteRibbon.forPlan(_plan('heavy'));
    expect(identical(a.points, b.points), isTrue);
    expect(identical(a.cum, b.cum), isTrue);
    expect(a.geomKey, b.geomKey);
    expect(a.signature, isNot(b.signature));
    expect(a.colorChunks.first.color, RouteTrafficColors.free);
    expect(b.colorChunks.first.color, RouteTrafficColors.heavy);
  });

  test('near pin eats tail; far pin does not chord', () {
    final ribbon = RouteRibbon.forPlan(_plan('free'));
    final mid = ribbon.length * 0.4;
    final onRoad = ribbon.pointAt(mid);
    final rem = ribbon.remaining(mid * 0.5, pin: onRoad);
    expect(rem, isNotEmpty);
    final head = rem.first.points.first;
    expect(head.lat, closeTo(onRoad.lat, 1e-5));

    const far = (lat: 55.7700, lon: 37.6500);
    final remFar = ribbon.remaining(mid, pin: far);
    expect(remFar, isNotEmpty);
    expect(remFar.first.points.first.lat, isNot(closeTo(far.lat, 1e-4)));
  });
}
