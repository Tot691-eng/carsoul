import 'package:car_soul_flutter/navigation/route_remaining.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('trim keeps only the route ahead of the vehicle', () {
    final geom = <({double lat, double lon})>[
      (lat: 55.7500, lon: 37.6000),
      (lat: 55.7510, lon: 37.6000),
      (lat: 55.7520, lon: 37.6000),
      (lat: 55.7530, lon: 37.6000),
    ];
    final left = RouteRemaining.trim(
      geometry: geom,
      lat: 55.7510,
      lon: 37.6000,
    );
    expect(left.first.lat, closeTo(55.7510, 1e-5));
    expect(left.last.lat, closeTo(55.7530, 1e-5));
    expect(left.length, lessThan(geom.length));
  });

  test('trim leaves full geometry when far from the line', () {
    final geom = <({double lat, double lon})>[
      (lat: 55.7500, lon: 37.6000),
      (lat: 55.7520, lon: 37.6000),
    ];
    final left = RouteRemaining.trim(
      geometry: geom,
      lat: 55.7500,
      lon: 37.6200,
      maxSnapM: 90,
    );
    // Далеко от ленты — резинка: точка машины + полная геометрия.
    expect(left.length, geom.length + 1);
    expect(left.first.lon, closeTo(37.6200, 1e-6));
  });
}

