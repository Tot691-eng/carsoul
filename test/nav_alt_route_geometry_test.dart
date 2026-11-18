import 'dart:math' as math;

import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// Локальная копия hit-test геометрии (как в MapScreen) — без UI.
double _haversineMeters(double aLat, double aLon, double bLat, double bLon) {
  const r = 6371000.0;
  final dLat = (bLat - aLat) * math.pi / 180.0;
  final dLon = (bLon - aLon) * math.pi / 180.0;
  final la1 = aLat * math.pi / 180.0;
  final la2 = bLat * math.pi / 180.0;
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(la1) * math.cos(la2) * math.sin(dLon / 2) * math.sin(dLon / 2);
  return 2 * r * math.asin(math.sqrt(h));
}

double _distancePointToSegmentM(
  double pLat,
  double pLon,
  double aLat,
  double aLon,
  double bLat,
  double bLon,
) {
  final midLat = (aLat + bLat) / 2.0;
  final mPerDegLat = 111320.0;
  final mPerDegLon = 111320.0 * math.cos(midLat * math.pi / 180.0);
  final ax = (aLon - pLon) * mPerDegLon;
  final ay = (aLat - pLat) * mPerDegLat;
  final bx = (bLon - pLon) * mPerDegLon;
  final by = (bLat - pLat) * mPerDegLat;
  final abx = bx - ax;
  final aby = by - ay;
  final apx = -ax;
  final apy = -ay;
  final ab2 = abx * abx + aby * aby;
  if (ab2 < 1e-6) return math.sqrt(ax * ax + ay * ay);
  var t = (apx * abx + apy * aby) / ab2;
  t = t.clamp(0.0, 1.0);
  final cx = ax + abx * t;
  final cy = ay + aby * t;
  return math.sqrt(cx * cx + cy * cy);
}

double minDistanceToGeometryM(double lat, double lon, List<RouteLatLon> geom) {
  if (geom.isEmpty) return double.infinity;
  if (geom.length == 1) {
    return _haversineMeters(lat, lon, geom.first.lat, geom.first.lon);
  }
  var minD = double.infinity;
  for (var i = 0; i < geom.length - 1; i++) {
    final a = geom[i];
    final b = geom[i + 1];
    final d = _distancePointToSegmentM(lat, lon, a.lat, a.lon, b.lat, b.lon);
    if (d < minD) minD = d;
  }
  return minD;
}

int? nearestAltIndex({
  required double lat,
  required double lon,
  required List<List<RouteLatLon>> routes,
  required int selected,
  double maxMeters = 90,
}) {
  var bestI = -1;
  var bestD = maxMeters;
  for (var i = 0; i < routes.length; i++) {
    if (i == selected) continue;
    final d = minDistanceToGeometryM(lat, lon, routes[i]);
    if (d < bestD) {
      bestD = d;
      bestI = i;
    }
  }
  return bestI >= 0 ? bestI : null;
}

void main() {
  test('tap near alt polyline selects that index', () {
    final main = [
      const RouteLatLon(lat: 55.7500, lon: 37.6000),
      const RouteLatLon(lat: 55.7600, lon: 37.6000),
    ];
    final alt = [
      const RouteLatLon(lat: 55.7500, lon: 37.6100),
      const RouteLatLon(lat: 55.7600, lon: 37.6100),
    ];
    final hit = nearestAltIndex(
      lat: 55.7550,
      lon: 37.61005,
      routes: [main, alt],
      selected: 0,
    );
    expect(hit, 1);
  });

  test('tap far from alts returns null', () {
    final main = [
      const RouteLatLon(lat: 55.7500, lon: 37.6000),
      const RouteLatLon(lat: 55.7600, lon: 37.6000),
    ];
    final alt = [
      const RouteLatLon(lat: 55.7500, lon: 37.6100),
      const RouteLatLon(lat: 55.7600, lon: 37.6100),
    ];
    final hit = nearestAltIndex(
      lat: 55.7550,
      lon: 37.6500,
      routes: [main, alt],
      selected: 0,
      maxMeters: 90,
    );
    expect(hit, isNull);
  });
}
