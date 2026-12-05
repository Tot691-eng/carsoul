import 'package:car_soul_flutter/navigation/navigation_motion.dart';
import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_ribbon.dart';
import 'package:car_soul_flutter/navigation/route_traffic_colors.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:flutter_test/flutter_test.dart';

RouteTrafficSegmentDto _seg(List<RouteLatLon> g, String level) =>
    RouteTrafficSegmentDto(
      geometry: g,
      level: level,
      dataKind: 'provider_traffic_level',
    );

/// «Г»-образный маршрут: ~445 м на север, затем ~630 м на восток.
RoutePlan _cornerPlan({bool traffic = true}) {
  const a = RouteLatLon(lat: 55.7500, lon: 37.6000);
  const b = RouteLatLon(lat: 55.7520, lon: 37.6000);
  const c = RouteLatLon(lat: 55.7540, lon: 37.6000);
  const d = RouteLatLon(lat: 55.7540, lon: 37.6050);
  const e = RouteLatLon(lat: 55.7540, lon: 37.6100);
  return RoutePlan(
    profile: 'car',
    geometry: const [a, b, c, d, e],
    distanceM: 1070,
    durationS: 120,
    trafficSegments: traffic
        ? [
            _seg(const [a, b], 'free'),
            _seg(const [b, c], 'heavy'),
            _seg(const [c, d], 'severe'),
            _seg(const [d, e], 'free'),
          ]
        : const [],
  );
}

double _len(List<RibbonPoint> pts) {
  var s = 0.0;
  for (var i = 1; i < pts.length; i++) {
    s += RouteRibbon.haversineM(
      pts[i - 1].lat,
      pts[i - 1].lon,
      pts[i].lat,
      pts[i].lon,
    );
  }
  return s;
}

void main() {
  test('chunks cover the ribbon without gaps or overlaps', () {
    final ribbon = RouteRibbon.build(_cornerPlan());
    expect(ribbon.isEmpty, isFalse);
    for (final chunks in [ribbon.colorChunks, ribbon.casingChunks]) {
      expect(chunks.first.startM, 0);
      expect(chunks.last.endM, closeTo(ribbon.length, 1e-6));
      for (var i = 1; i < chunks.length; i++) {
        expect(chunks[i].startM, closeTo(chunks[i - 1].endM, 1e-9));
        // Общая точка стыка — без «дырок» между кусками.
        expect(
          chunks[i].points.first.lat,
          closeTo(chunks[i - 1].points.last.lat, 1e-9),
        );
        expect(
          chunks[i].points.first.lon,
          closeTo(chunks[i - 1].points.last.lon, 1e-9),
        );
      }
      final sum = chunks.fold<double>(0, (s, c) => s + _len(c.points));
      expect(sum, closeTo(ribbon.length, 0.5));
    }
  });

  test('remaining starts exactly at the progress point and only shrinks', () {
    final ribbon = RouteRibbon.build(_cornerPlan());
    var prevLen = double.infinity;
    for (var m = 0.0; m < ribbon.length - 1; m += 7.3) {
      final rem = ribbon.remaining(m);
      final at = ribbon.pointAt(m);
      expect(rem, isNotEmpty);
      expect(rem.first.points.first.lat, closeTo(at.lat, 1e-9));
      expect(rem.first.points.first.lon, closeTo(at.lon, 1e-9));
      final len = rem.fold<double>(0, (s, p) => s + _len(p.points));
      // Съедено ровно столько, сколько проехали.
      expect(len, closeTo(ribbon.length - m, 0.6));
      expect(len, lessThan(prevLen));
      prevLen = len;
      // Подложка съедается синхронно с цветом.
      final casing = ribbon.remainingLine(m);
      expect(casing.first.lat, closeTo(at.lat, 1e-9));
      expect(_len(casing), closeTo(ribbon.length - m, 0.6));
    }
    expect(ribbon.remaining(ribbon.length), isEmpty);
    expect(ribbon.remainingLine(ribbon.length), isEmpty);
  });

  test('traffic colours survive smoothing and trimming', () {
    final ribbon = RouteRibbon.build(_cornerPlan(), softBlends: false);
    final all = ribbon.remaining(0);
    expect(all.map((s) => s.color).toList(), [
      RouteTrafficColors.free,
      RouteTrafficColors.heavy,
      RouteTrafficColors.severe,
      RouteTrafficColors.free,
    ]);
    // Граница free→heavy осталась около 222 м (сырой стык).
    expect(_len(all.first.points), closeTo(222, 12));
    // Проехали первый кусок — зелёный исчез, порядок остальных тот же.
    final later = ribbon.remaining(300);
    expect(later.first.color, RouteTrafficColors.heavy);
    expect(later.map((s) => s.color).toList(), [
      RouteTrafficColors.heavy,
      RouteTrafficColors.severe,
      RouteTrafficColors.free,
    ]);
  });

  test('soft blends add ramp steps without overlapping pieces', () {
    final hard = RouteRibbon.build(_cornerPlan(), softBlends: false);
    final soft = RouteRibbon.build(_cornerPlan(), softBlends: true);
    expect(soft.colorChunks.length, greaterThan(hard.colorChunks.length));
    final colours = soft.colorChunks.map((c) => c.color).toSet();
    expect(colours.length, greaterThan(3));
    for (final c in soft.colorChunks) {
      expect(c.endM, greaterThan(c.startM));
    }
    expect(soft.length, closeTo(hard.length, 1e-6));
  });

  test('plan without traffic gives one grey ribbon', () {
    final ribbon = RouteRibbon.build(_cornerPlan(traffic: false));
    expect(ribbon.colorChunks.map((c) => c.color).toSet(), {
      RouteTrafficColors.unknown,
    });
  });

  test('arrow and ribbon share geometry through a smoothed corner', () {
    final ribbon = RouteRibbon.build(_cornerPlan());
    final motion = NavigationMotion()..setRoute(ribbon.points);
    expect(motion.routeLengthMeters, closeTo(ribbon.length, 1e-6));

    // Едем 15 м/с вдоль сырой геометрии: север, потом восток.
    final start = DateTime.utc(2026, 1, 1, 12);
    var frame = 0;
    var prevProgress = -1.0;
    for (var s = 0; s < 60; s++) {
      final d = 15.0 * s;
      final north = d < 445;
      final lat = north ? 55.7500 + d / 111320.0 : 55.7540;
      final lon = north ? 37.6000 : 37.6000 + (d - 445) / 62650.0;
      motion.onPhoneGps(
        GeoFix(
          lat: lat,
          lon: lon,
          at: start.add(Duration(seconds: s)),
          source: PositionSourceKind.phone,
          speedMps: 15,
          courseDeg: north ? 0 : 90,
          accuracyM: 5,
        ),
      );
      for (var f = 0; f < 60; f++) {
        frame++;
        motion.debugAdvanceForTest(Duration(microseconds: 16667 * frame));
        final fix = motion.displayFix!;
        final progress = motion.progressMeters;
        // Лента никогда не «отрастает» назад.
        expect(progress, greaterThanOrEqualTo(prevProgress));
        prevProgress = progress;
        final rem = ribbon.remaining(progress);
        if (rem.isEmpty) continue;
        // Начало остатка = поза стрелки, и на повороте тоже.
        final head = rem.first.points.first;
        final gap = RouteRibbon.haversineM(
          head.lat,
          head.lon,
          fix.lat,
          fix.lon,
        );
        expect(gap, lessThan(0.05));
      }
    }
    expect(motion.offRoute, isFalse);
    expect(motion.progressMeters, greaterThan(700));
    motion.dispose();
  });

  test('off-route near the road advances trim floor without jumping the arrow', () {
    final ribbon = RouteRibbon.build(_cornerPlan(), softBlends: false);
    final motion = NavigationMotion()..setRoute(ribbon.points);
    final start = DateTime.utc(2026, 1, 1, 12);
    // Сначала матч на ленте ~200 м.
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7500 + 200 / 111320.0,
        lon: 37.6000,
        at: start,
        source: PositionSourceKind.phone,
        speedMps: 12,
        courseDeg: 0,
        accuracyM: 8,
      ),
    );
    expect(motion.hasPose, isTrue);
    expect(motion.offRoute, isFalse);
    final matched = motion.progressMeters;
    expect(matched, greaterThan(150));
    final arrowBefore = motion.displayFix!;

    // Уходим во двор (~145 м в сторону) — дальше softSnap, free-режим.
    motion.onPhoneGps(
      GeoFix(
        lat: 55.7500 + 280 / 111320.0,
        lon: 37.6000 + 145 / 62650.0,
        at: start.add(const Duration(seconds: 4)),
        source: PositionSourceKind.phone,
        speedMps: 10,
        courseDeg: 0,
        accuracyM: 12,
      ),
    );
    expect(motion.offRoute, isTrue);
    // Визуал не телепортируется; trim-пол растёт для Pac-Man.
    expect(motion.trimProgressMeters, greaterThanOrEqualTo(matched));
    final arrowAfter = motion.displayFix!;
    final jump = RouteRibbon.haversineM(
      arrowBefore.lat,
      arrowBefore.lon,
      arrowAfter.lat,
      arrowAfter.lon,
    );
    expect(jump, lessThan(5));
    motion.dispose();
  });
}
