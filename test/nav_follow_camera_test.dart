import 'dart:math' as math;

import 'package:car_soul_flutter/navigation/nav_follow_camera.dart';
import 'package:car_soul_flutter/navigation/nav_marker_morph.dart';
import 'package:car_soul_flutter/navigation/route_ribbon.dart';
import 'package:flutter_test/flutter_test.dart';

const _dt = 1 / 60;

double _dist(NavCameraPose a, NavCameraPose b) =>
    RouteRibbon.haversineM(a.lat, a.lon, b.lat, b.lon);

/// Машина едет на север со скоростью [speed] м/с; возвращает позы камеры.
List<NavCameraPose> _drive(
  NavFollowCamera cam, {
  required int frames,
  double speed = 15,
  double startLat = 55.75,
  double bearing = 0,
  double tilt = 55,
  double anchor = 180,
  bool flat = false,
}) {
  final out = <NavCameraPose>[];
  var lat = startLat;
  for (var i = 0; i < frames; i++) {
    lat += speed * _dt / 111320.0;
    out.add(
      cam.update(
        dt: _dt,
        lat: lat,
        lon: 37.6,
        bearingDeg: bearing,
        speedMps: speed,
        targetTilt: tilt,
        anchorBelowCenterPx: anchor,
        flat: flat,
      ),
    );
  }
  return out;
}

void main() {
  // Переход стрелки планирует кадры через SchedulerBinding.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NavFollowCamera', () {
    test('camera looks ahead of the vehicle along its course', () {
      final cam = NavFollowCamera();
      final pose = cam.update(
        dt: _dt,
        lat: 55.75,
        lon: 37.6,
        bearingDeg: 0,
        speedMps: 10,
        targetTilt: 55,
        anchorBelowCenterPx: 180,
      );
      // Центр кадра впереди машины → сама она ниже центра экрана.
      expect(pose.lat, greaterThan(55.75));
      expect(pose.lon, closeTo(37.6, 1e-9));
      expect(pose.tilt, 55);
      expect(cam.engaged, isTrue);
    });

    test('steady driving moves the camera by the same step every frame', () {
      final cam = NavFollowCamera();
      // Разгон фильтров зума, затем замер.
      _drive(cam, frames: 600);
      final poses = _drive(cam, frames: 120, startLat: 55.75 + 600 * 15 * _dt / 111320.0);
      final steps = [
        for (var i = 1; i < poses.length; i++) _dist(poses[i - 1], poses[i]),
      ];
      final mean = steps.reduce((a, b) => a + b) / steps.length;
      expect(mean, closeTo(15 * _dt, 0.01));
      for (final s in steps) {
        // Без рывков: шаг камеры не гуляет от кадра к кадру.
        expect((s - mean).abs(), lessThan(0.01));
      }
    });

    test('zoom eases with speed instead of stepping', () {
      final cam = NavFollowCamera();
      _drive(cam, frames: 300, speed: 3);
      final slow = cam.lastPose!.zoom;
      final poses = _drive(cam, frames: 240, speed: 25);
      var maxStep = 0.0;
      var prev = slow;
      for (final p in poses) {
        maxStep = math.max(maxStep, (p.zoom - prev).abs());
        prev = p.zoom;
      }
      expect(poses.last.zoom, lessThan(slow));
      // За кадр зум меняется на сотые доли уровня, а не ступенькой.
      expect(maxStep, lessThan(0.02));
    });

    test('entry blends from the current camera without a jump', () {
      final cam = NavFollowCamera();
      const from = NavCameraPose(
        lat: 55.80,
        lon: 37.70,
        zoom: 11,
        azimuth: 350,
        tilt: 0,
      );
      cam.beginBlend(from, seconds: 1.0);
      final poses = _drive(cam, frames: 90, bearing: 20);
      // Первый кадр почти не отличается от исходной позы.
      expect(_dist(from, poses.first), lessThan(5));
      expect((poses.first.zoom - from.zoom).abs(), lessThan(0.01));
      expect(cam.blending, isFalse);
      // Кратчайшая дуга 350° → 20° идёт через север, а не назад через 180°.
      for (final p in poses.take(59)) {
        final az = p.azimuth;
        expect(az >= 349.9 || az <= 20.1, isTrue, reason: 'azimuth $az');
      }
      // После подлёта камера — ровно на ведении.
      final free = NavFollowCamera();
      final target = _drive(free, frames: 90, bearing: 20).last;
      expect(_dist(poses.last, target), lessThan(0.5));
      expect(poses.last.tilt, closeTo(55, 1e-6));
      // Посадка мягкая: последние кадры подлёта — без скачка.
      for (var i = 50; i < 62; i++) {
        expect(_dist(poses[i - 1], poses[i]), lessThan(3));
      }
    });

    test('zooming in lands the centre before the zoom finishes', () {
      const from = NavCameraPose(
        lat: 55.80,
        lon: 37.70,
        zoom: 11,
        azimuth: 0,
        tilt: 0,
      );
      const to = NavCameraPose(
        lat: 55.75,
        lon: 37.60,
        zoom: 18,
        azimuth: 0,
        tilt: 55,
      );
      final mid = NavFollowCamera.blendPose(from, to, 0.5);
      final posDone = (mid.lat - from.lat) / (to.lat - from.lat);
      final zoomDone = (mid.zoom - from.zoom) / (to.zoom - from.zoom);
      expect(zoomDone, closeTo(0.5, 1e-9));
      expect(posDone, greaterThan(0.9));
      expect(NavFollowCamera.blendPose(from, to, 0).lat, from.lat);
      expect(NavFollowCamera.blendPose(from, to, 1).zoom, to.zoom);
    });

    test('calibration moves the look-ahead toward the wanted screen point', () {
      final cam = NavFollowCamera();
      _drive(cam, frames: 5);
      final before = cam.aheadScale;
      // Стрелка оказалась ниже, чем нужно → вынос надо уменьшить.
      cam.calibrate(measuredBelowCenterPx: 260, wantedBelowCenterPx: 180);
      _drive(cam, frames: 240);
      expect(cam.aheadScale, lessThan(before));
      final afterDown = cam.aheadScale;
      cam.calibrate(measuredBelowCenterPx: 120, wantedBelowCenterPx: 180);
      _drive(cam, frames: 240);
      expect(cam.aheadScale, greaterThan(afterDown));
      // Мусорный замер (другой знак, почти ноль) ничего не ломает.
      final keep = cam.aheadScale;
      cam.calibrate(measuredBelowCenterPx: -40, wantedBelowCenterPx: 180);
      cam.calibrate(measuredBelowCenterPx: 2, wantedBelowCenterPx: 180);
      cam.calibrate(measuredBelowCenterPx: double.nan, wantedBelowCenterPx: 180);
      _drive(cam, frames: 60);
      expect(cam.aheadScale, closeTo(keep, 1e-3));
    });

    test('repeated calibration converges for a linear projection', () {
      final cam = NavFollowCamera();
      _drive(cam, frames: 5);
      // «Карта», у которой пиксель вдвое крупнее формулы.
      for (var i = 0; i < 12; i++) {
        final measured = 180 * cam.aheadScale * 2;
        cam.calibrate(measuredBelowCenterPx: measured, wantedBelowCenterPx: 180);
        _drive(cam, frames: 120);
      }
      expect(cam.aheadScale, closeTo(0.5, 0.02));
    });

    test('flat mode keeps the zoom the map already had', () {
      final cam = NavFollowCamera();
      cam.beginBlend(
        const NavCameraPose(
          lat: 55.7501,
          lon: 37.6,
          zoom: 16.2,
          azimuth: 0,
          tilt: 0,
        ),
        seconds: 0.3,
      );
      final poses = _drive(cam, frames: 200, speed: 30, tilt: 0, flat: true, anchor: 0);
      expect(poses.last.zoom, closeTo(16.2, 1e-6));
      expect(poses.last.tilt, 0);
      // Точка стрелки в центре: камера стоит ровно над машиной.
      expect(poses.last.lon, closeTo(37.6, 1e-9));
      cam.zoomBias = 1;
      final zoomed = _drive(cam, frames: 600, speed: 30, tilt: 0, flat: true, anchor: 0);
      expect(zoomed.last.zoom, closeTo(17.2, 0.01));
    });

    test('a sharp course change turns smoothly', () {
      final cam = NavFollowCamera();
      _drive(cam, frames: 60, bearing: 0);
      final poses = _drive(cam, frames: 40, bearing: 90);
      expect(poses.first.azimuth, lessThan(5));
      expect(poses.last.azimuth, closeTo(90, 0.5));
    });

    test('the arrow point clears the bottom panels', () {
      // Обычный экран: нижняя треть.
      final normal = NavFollowCamera.anchorBelowCenter(
        viewHeight: 800,
        bottomChrome: 90,
      );
      expect(normal, closeTo(400 - 216, 1e-9));
      // Высокая панель маршрута поднимает стрелку над собой.
      final tall = NavFollowCamera.anchorBelowCenter(
        viewHeight: 800,
        bottomChrome: 300,
      );
      expect(tall, closeTo(400 - 396, 1e-9));
      expect(tall, lessThan(normal));
    });

    test('release forgets the pose so the next entry blends again', () {
      final cam = NavFollowCamera();
      _drive(cam, frames: 10);
      cam.release();
      expect(cam.engaged, isFalse);
      expect(cam.lastPose, isNull);
      expect(cam.animating, isFalse);
    });
  });

  group('NavMarkerMorph', () {
    test('morphs to the arrow and back with complementary opacity', () {
      final morph = NavMarkerMorph(seconds: 0.4);
      var ticks = 0;
      morph.addListener(() => ticks++);
      expect(morph.value, 0);
      expect(morph.avatarOpacity, 1);

      morph.setArrow(true);
      expect(morph.animating, isTrue);
      var prev = 0.0;
      for (var i = 0; i < 40; i++) {
        morph.advance(_dt);
        expect(morph.value, greaterThanOrEqualTo(prev));
        expect(morph.arrowOpacity + morph.avatarOpacity, closeTo(1, 1e-9));
        prev = morph.value;
      }
      expect(morph.value, 1);
      expect(morph.animating, isFalse);
      expect(ticks, greaterThan(10));

      // Выход из 3D: стрелка так же плавно уступает аватару.
      morph.setArrow(false);
      morph.advance(0.1);
      morph.advance(0.1);
      expect(morph.value, closeTo(0.5, 1e-9));
      for (var i = 0; i < 3; i++) {
        morph.advance(0.1);
      }
      expect(morph.value, 0);
      expect(morph.animating, isFalse);
      morph.dispose();
    });

    test('non-animated switch lands immediately', () {
      final morph = NavMarkerMorph();
      morph.setArrow(true, animate: false);
      expect(morph.value, 1);
      expect(morph.arrowScale, 1);
      morph.setArrow(false, animate: false);
      expect(morph.value, 0);
      morph.dispose();
    });
  });
}
