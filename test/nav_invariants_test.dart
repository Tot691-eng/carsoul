import 'dart:math' as math;

import 'package:car_soul_flutter/navigation/nav_follow_camera.dart';
import 'package:car_soul_flutter/navigation/navigation_motion.dart';
import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_ribbon.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:car_soul_flutter/navigation/yandex_nav_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

const _mPerDeg = 111320.0;
const _lat0 = 55.75;
const _lon0 = 37.60;
final _mPerDegLon = _mPerDeg * math.cos(_lat0 * math.pi / 180);

({double lat, double lon}) _pt(double northM, double eastM) => (
      lat: _lat0 + northM / _mPerDeg,
      lon: _lon0 + eastM / _mPerDegLon,
    );

RouteTrafficSegmentDto _seg(List<RouteLatLon> g, String level) =>
    RouteTrafficSegmentDto(
      geometry: g,
      level: level,
      dataKind: 'provider_traffic_level',
    );

/// Г-образный маршрут с пробками и softBlends.
RoutePlan _cornerPlan() {
  final pts = <RouteLatLon>[
    for (var i = 0; i <= 40; i++)
      RouteLatLon(lat: _lat0 + i * 0.00045, lon: _lon0),
    for (var i = 1; i <= 35; i++)
      RouteLatLon(
        lat: _lat0 + 40 * 0.00045,
        lon: _lon0 + i * 0.0007,
      ),
  ];
  final segs = <RouteTrafficSegmentDto>[];
  for (var i = 0; i < pts.length - 1; i++) {
    final level = switch (i % 5) {
      0 => 'free',
      1 => 'moderate',
      2 => 'heavy',
      3 => 'severe',
      _ => 'free',
    };
    segs.add(_seg([pts[i], pts[i + 1]], level));
  }
  return RoutePlan(
    profile: 'car',
    geometry: pts,
    distanceM: 5500,
    durationS: 600,
    trafficSegments: segs,
  );
}

double _polyLen(ym.PolylineMapObject line) {
  final pts = line.polyline.points;
  var s = 0.0;
  for (var i = 1; i < pts.length; i++) {
    s += RouteRibbon.haversineM(
      pts[i - 1].latitude,
      pts[i - 1].longitude,
      pts[i].latitude,
      pts[i].longitude,
    );
  }
  return s;
}

bool _isColorRouteId(String id) =>
    id == YandexRibbonLayer.colorHeadId ||
    id == YandexRibbonLayer.colorBodyId ||
    id.startsWith('nav_route_selected_seg_') ||
    id.startsWith(YandexRibbonLayer.colorBodySegPrefix);

({ym.Point? headFirst, double drawn}) _colorDrawn(List<ym.MapObject> objects) {
  ym.Point? first;
  var s = 0.0;
  for (final o in objects) {
    if (o is! ym.PolylineMapObject) continue;
    final id = o.mapId.value;
    if (!_isColorRouteId(id)) continue;
    if (id == YandexRibbonLayer.colorHeadId) {
      first = o.polyline.points.first;
    }
    s += _polyLen(o);
  }
  return (headFirst: first, drawn: s);
}

GeoFix _gps(
  double northM,
  double eastM,
  int ms, {
  double speed = 12,
  double? course = 0,
  double accuracy = 8,
}) {
  final p = _pt(northM, eastM);
  return GeoFix(
    lat: p.lat,
    lon: p.lon,
    at: DateTime.utc(2026, 6, 1, 12).add(Duration(milliseconds: ms)),
    source: PositionSourceKind.phone,
    accuracyM: accuracy,
    speedMps: speed,
    courseDeg: course,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Pac-Man: no tail and no gap under any trim circumstance', () {
    late RouteRibbon ribbon;

    setUp(() {
      RouteRibbon.resetCache();
      ribbon = RouteRibbon.build(
        _cornerPlan(),
        softBlends: true,
        smoothIterations: 2,
      );
      expect(ribbon.length, greaterThan(800));
    });

    void expectCleanTrim(double progressM, {RibbonPoint? pin}) {
      final layer = YandexRibbonLayer();
      final out = <ym.MapObject>[];
      layer.appendTo(
        out,
        ribbon,
        progressM,
        colorWidth: 6.5,
        casingWidth: 9,
        pinLat: pin?.lat,
        pinLon: pin?.lon,
      );
      final trim = ribbon.trimStartM(progressM, pin: pin);
      final d = _colorDrawn(out);
      final want = ribbon.length - trim;
      if (want < 1.5) {
        expect(d.drawn, lessThan(2.0), reason: 'near end should be empty');
        return;
      }
      expect(d.headFirst, isNotNull, reason: 'm=$progressM trim=$trim');
      // Без хвоста: остаток + короткая pin-хорда, не пройденная дорога.
      expect(
        d.drawn,
        lessThan(want + RouteRibbon.maxPinChordMeters + 2.0),
        reason: 'TAIL at progress=$progressM trim=$trim drawn=${d.drawn}',
      );
      // Без пробела впереди: почти весь остаток на месте (clear под стрелкой).
      expect(
        d.drawn,
        greaterThan(want - RouteRibbon.arrowBodyClearMeters - 2.0),
        reason: 'GAP at progress=$progressM trim=$trim drawn=${d.drawn}',
      );
      if (pin != null) {
        final onRoad = ribbon.pointAt(trim);
        final headToRoad = RouteRibbon.haversineM(
          onRoad.lat,
          onRoad.lon,
          d.headFirst!.latitude,
          d.headFirst!.longitude,
        );
        final pinM = ribbon.projectAnywhere(
          pin,
          maxDistM: RouteRibbon.trimAnywhereMaxMeters,
        );
        if (pinM != null && pinM >= trim - 1.0) {
          // Navigator: старт на дороге у position+clear — не позади вдоль ленты.
          expect(
            headToRoad,
            lessThan(RouteRibbon.arrowBodyClearMeters + 2.5),
            reason: 'head must sit on-road at/just ahead of trim',
          );
          // При боковом GPS headToPin ≈ lateral; важен метр вдоль ленты.
          final headM = ribbon.projectAnywhere(
            (lat: d.headFirst!.latitude, lon: d.headFirst!.longitude),
            maxDistM: RouteRibbon.trimAnywhereMaxMeters,
          );
          expect(headM, isNotNull);
          expect(headM!, greaterThanOrEqualTo(trim - 0.5),
              reason: 'head must not sit behind trim along the route');
        } else {
          expect(headToRoad, lessThan(2.5),
              reason: 'pin behind/far: head stays on-road at trim');
        }
        expect(trim, greaterThanOrEqualTo(progressM - 0.5));
      }
    }

    test('dense progress sweep — pin on road', () {
      for (var m = 5.0; m < ribbon.length - 20; m += 17.3) {
        expectCleanTrim(m, pin: ribbon.pointAt(m));
      }
    });

    test('lagging progress with pin ahead — no catch-up tail', () {
      for (final frac in [0.08, 0.2, 0.35, 0.5, 0.65, 0.8, 0.92]) {
        final m = ribbon.length * frac;
        expectCleanTrim(m - 35, pin: ribbon.pointAt(m));
      }
    });

    test('lateral GPS offset up to 100 m still eats the tail', () {
      for (final offsetM in [0.0, 25.0, 55.0, 80.0, 100.0]) {
        final m = ribbon.length * 0.42;
        final on = ribbon.pointAt(m);
        final pin = (lat: on.lat, lon: on.lon + offsetM / _mPerDegLon);
        expectCleanTrim(m - 20, pin: pin);
      }
    });

    test('progress frozen at start with pin ahead (free-mode style)', () {
      final m = ribbon.length * 0.25;
      expectCleanTrim(0, pin: ribbon.pointAt(m));
      expectCleanTrim(2, pin: ribbon.pointAt(m));
    });

    test('remaining() / remainingLine() never grow and start at trim', () {
      var prev = double.infinity;
      for (var m = 0.0; m < ribbon.length - 5; m += 23) {
        final pin = ribbon.pointAt(math.min(m + 12, ribbon.length));
        final rem = ribbon.remaining(m, pin: pin);
        final line = ribbon.remainingLine(m, pin: pin);
        final trim = ribbon.trimStartM(m, pin: pin);
        if (trim >= ribbon.length - 1) {
          expect(rem, isEmpty);
          expect(line, isEmpty);
          continue;
        }
        expect(rem, isNotEmpty);
        final len = rem.fold<double>(
          0,
          (s, seg) =>
              s +
              [
                for (var i = 1; i < seg.points.length; i++)
                  RouteRibbon.haversineM(
                    seg.points[i - 1].lat,
                    seg.points[i - 1].lon,
                    seg.points[i].lat,
                    seg.points[i].lon,
                  ),
              ].fold<double>(0, (a, b) => a + b),
        );
        expect(len, lessThanOrEqualTo(prev + 0.01));
        prev = len;
        expect(line, isNotEmpty);
        // Первая точка — дорога у position+clear (Navigator cut).
        final want = ribbon.pointAt(trim + RouteRibbon.arrowBodyClearMeters);
        expect(rem.first.points.first.lat, closeTo(want.lat, 1e-5));
        expect(rem.first.points.first.lon, closeTo(want.lon, 1e-5));
      }
    });

    test('hairpin behind the arrow does not roll trim backward', () {
      final m = ribbon.length * 0.55;
      final behind = ribbon.pointAt(m - 40);
      final trim = ribbon.trimStartM(m, pin: behind);
      expect(trim, closeTo(m, 1.5));
      expectCleanTrim(m, pin: behind);
    });
  });

  group('Arrow motion: smooth, no jumps; road always up', () {
    test('progress and display move every frame without teleport', () {
      final ribbon = RouteRibbon.build(_cornerPlan(), softBlends: false);
      final motion = NavigationMotion()..setRoute(ribbon.points)..start();
      var frame = 0;
      GeoFix? prev;
      var maxStep = 0.0;
      for (var s = 0; s < 25; s++) {
        final along = 14.0 * s;
        // Едем по первой ноге (север).
        motion.onPhoneGps(_gps(along, 0, s * 1000, speed: 14));
        for (var f = 0; f < 60; f++) {
          frame++;
          motion.debugAdvanceForTest(Duration(microseconds: 16667 * frame));
          final cur = motion.displayFix!;
          if (prev != null) {
            final d = RouteRibbon.haversineM(
              prev!.lat,
              prev!.lon,
              cur.lat,
              cur.lon,
            );
            maxStep = math.max(maxStep, d);
            // ~14 м/с / 60 ≈ 0.23 м/кадр; с catch-up — чуть больше, без телепорта.
            expect(d, lessThan(2.5), reason: 'jump at s=$s f=$f d=$d');
          }
          prev = cur;
        }
        // Камера и стрелка смотрят вдоль дороги (heading-up = bearing).
        expect(motion.bearingDeg, closeTo(motion.cameraBearingDeg, 0.05));
        expect(motion.cameraBearingDeg, closeTo(0, 12));
      }
      expect(maxStep, lessThan(2.5));
      expect(motion.progressMeters, greaterThan(200));
      motion.dispose();
    });

    test('camera azimuth equals course — road points up on screen', () {
      for (final course in [0.0, 45.0, 90.0, 180.0, 270.0, 350.0]) {
        final cam = NavFollowCamera()..engageNow();
        // Несколько кадров — после engage азимут = курс (heading-up).
        NavCameraPose? pose;
        for (var i = 0; i < 5; i++) {
          pose = cam.update(
            dt: 1 / 60,
            lat: _lat0,
            lon: _lon0,
            bearingDeg: course,
            speedMps: 12,
            targetTilt: 55,
            anchorBelowCenterPx: 180,
          );
        }
        expect(pose!.azimuth, closeTo(course % 360, 0.05));
      }
    });

    test('re-engage after release snaps heading-up without stuck preparing', () {
      final cam = NavFollowCamera();
      // Как после превью: камера где-то north-up далеко.
      cam.beginBlend(
        const NavCameraPose(
          lat: 55.80,
          lon: 37.70,
          zoom: 12,
          azimuth: 0,
          tilt: 0,
        ),
        seconds: 0.5,
      );
      for (var i = 0; i < 40; i++) {
        cam.update(
          dt: 1 / 60,
          lat: _lat0,
          lon: _lon0,
          bearingDeg: 90,
          speedMps: 10,
          targetTilt: 55,
          anchorBelowCenterPx: 180,
        );
      }
      expect(cam.engaged, isTrue);
      // «Поехали»: release + engageNow + мгновенный update (hard snap).
      cam.release();
      expect(cam.engaged, isFalse);
      cam.engageNow();
      final pose = cam.update(
        dt: 1 / 60,
        lat: _lat0,
        lon: _lon0,
        bearingDeg: 90,
        speedMps: 10,
        targetTilt: 55,
        anchorBelowCenterPx: 180,
      );
      expect(cam.engaged, isTrue);
      expect(cam.blending, isFalse);
      expect(pose.azimuth, closeTo(90, 0.05));
      expect(pose.tilt, closeTo(55, 0.05));
    });

    test('off-route near road keeps ribbon trim advancing with motion', () {
      final ribbon = RouteRibbon.build(_cornerPlan(), softBlends: false);
      final motion = NavigationMotion()..setRoute(ribbon.points)..start();
      var frame = 0;
      // Набираем прогресс на ленте.
      for (var s = 0; s < 8; s++) {
        motion.onPhoneGps(_gps(18.0 * s, 0, s * 1000, speed: 18));
        for (var f = 0; f < 60; f++) {
          frame++;
          motion.debugAdvanceForTest(Duration(microseconds: 16667 * frame));
        }
      }
      final matched = motion.progressMeters;
      expect(matched, greaterThan(80));
      // Уходим за softSnap (~145 м в сторону) — free; trim-пол растёт.
      motion.onPhoneGps(
        _gps(matched + 40, 145, 9000, speed: 12, course: 0, accuracy: 15),
      );
      expect(motion.offRoute, isTrue);
      expect(motion.trimProgressMeters, greaterThanOrEqualTo(matched));
      final pin = (
        lat: motion.displayFix!.lat,
        lon: motion.displayFix!.lon,
      );
      final trim = ribbon.trimStartM(motion.trimProgressMeters, pin: pin);
      final layer = YandexRibbonLayer();
      final out = <ym.MapObject>[];
      layer.appendTo(
        out,
        ribbon,
        motion.trimProgressMeters,
        colorWidth: 6.5,
        casingWidth: 9,
        pinLat: pin.lat,
        pinLon: pin.lon,
      );
      final d = _colorDrawn(out);
      // Хвост не на всю ленту.
      expect(d.drawn, lessThan(ribbon.length - matched + 40));
      expect(trim, greaterThanOrEqualTo(matched - 5));
      motion.dispose();
    });
  });
}
