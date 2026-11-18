import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_traffic_colors.dart';
import 'package:flutter_test/flutter_test.dart';

List<RouteLatLon> _line(int n, {double startLat = 55.75}) {
  return [
    for (var i = 0; i <= n; i++)
      RouteLatLon(lat: startLat + i * 0.0004, lon: 37.60),
  ];
}

void main() {
  test('softBlends keep multiple colors after trim (no coalesce kill)', () {
    final freeGeom = _line(30);
    final heavyGeom = _line(30, startLat: freeGeom.last.lat);
    final all = [...freeGeom, ...heavyGeom.skip(1)];

    final plan = RoutePlan(
      profile: 'car',
      geometry: all,
      distanceM: 8000,
      durationS: 900,
      trafficSegments: [
        RouteTrafficSegmentDto(
          geometry: freeGeom,
          level: 'free',
          dataKind: 'provider_traffic_level',
        ),
        RouteTrafficSegmentDto(
          geometry: heavyGeom,
          level: 'heavy',
          dataKind: 'provider_traffic_level',
        ),
      ],
    );

    final full = RouteTrafficColors.coloredSegments(
      plan,
      softBlends: true,
      smoothIterations: 1,
      blendSteps: 12,
    );
    final colorsFull = full.map((s) => s.color.toARGB32()).toSet();
    expect(colorsFull.length, greaterThan(2),
        reason: 'softBlends must create intermediate colors');

    final mid = freeGeom[freeGeom.length ~/ 2];
    final trimmed = RouteTrafficColors.coloredSegments(
      plan,
      trimLat: mid.lat,
      trimLon: mid.lon,
      softBlends: true,
      smoothIterations: 1,
      blendSteps: 12,
    );
    final colorsTrim = trimmed.map((s) => s.color.toARGB32()).toSet();
    expect(colorsTrim.length, greaterThan(1),
        reason: 'trim must not collapse traffic gradient to one color');
  });
}
