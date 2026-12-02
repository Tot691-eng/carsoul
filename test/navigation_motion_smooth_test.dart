import 'dart:math' as math;

import 'package:car_soul_flutter/navigation/navigation_motion.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:flutter_test/flutter_test.dart';

const _mPerDeg = 111320.0;
const _lat0 = 55.75;
const _lon0 = 37.60;
final _mPerDegLon = _mPerDeg * math.cos(_lat0 * math.pi / 180);

({double lat, double lon}) _pt(double northM, double eastM) => (
      lat: _lat0 + northM / _mPerDeg,
      lon: _lon0 + eastM / _mPerDegLon,
    );

GeoFix _fix(
  double northM,
  double eastM,
  int ms, {
  double speed = 15,
  double? course = 0,
}) {
  final p = _pt(northM, eastM);
  return GeoFix(
    lat: p.lat,
    lon: p.lon,
    at: DateTime.utc(2026, 1, 1, 12).add(Duration(milliseconds: ms)),
    source: PositionSourceKind.phone,
    accuracyM: 5,
    speedMps: speed,
    courseDeg: course,
  );
}

double _distM(GeoFix a, GeoFix b) {
  final dN = (a.lat - b.lat) * _mPerDeg;
  final dE = (a.lon - b.lon) * _mPerDegLon;
  return math.sqrt(dN * dN + dE * dE);
}

/// Прогоняет кадры ~60 fps; возвращает номер последнего кадра.
int _frames(
  NavigationMotion motion,
  int from,
  int count,
  void Function() each,
) {
  var frame = from;
  for (var i = 0; i < count; i++) {
    frame++;
    motion.debugAdvanceForTest(Duration(microseconds: 16667 * frame));
    each();
  }
  return frame;
}

void main() {
  test('steady drive moves every frame without stop-and-go or jumps', () {
    final motion = NavigationMotion()
      ..setRoute([_pt(0, 0), _pt(1500, 0), _pt(3000, 0)]);
    var frame = 0;
    final steps = <double>[];
    for (var s = 0; s < 30; s++) {
      // Шум вдоль маршрута ±3 м — как у реального GPS.
      final noise = (s % 3 - 1) * 3.0;
      motion.onPhoneGps(_fix(15.0 * s + noise, 0, s * 1000));
      var prev = motion.progressMeters;
      frame = _frames(motion, frame, 60, () {
        final now = motion.progressMeters;
        if (s >= 5) steps.add(now - prev);
        prev = now;
      });
      // Визуал не убегает и не отстаёт от реальной позиции (упреждение GPS ~0.28 с).
      expect((motion.progressMeters - 15.0 * (s + 1)).abs(), lessThan(10));
    }
    const nominal = 15.0 / 60.0;
    for (final step in steps) {
      // Ни одной остановки и ни одного рывка между фиксами.
      expect(step, greaterThan(nominal * 0.4));
      expect(step, lessThan(nominal * 1.6));
    }
    // Соседние кадры отличаются плавно (нет ступенек скорости).
    for (var i = 1; i < steps.length; i++) {
      expect((steps[i] - steps[i - 1]).abs(), lessThan(nominal * 0.25));
    }
    motion.dispose();
  });

  test('bearing turns smoothly through a corner and never snaps', () {
    // Плавная дуга на 90° радиусом 30 м после 200 м прямой.
    final route = <({double lat, double lon})>[_pt(0, 0), _pt(200, 0)];
    for (var a = 5; a <= 90; a += 5) {
      final r = a * math.pi / 180;
      route.add(_pt(200 + 30 * math.sin(r), 30 * (1 - math.cos(r))));
    }
    route.add(_pt(230, 330));
    final motion = NavigationMotion()..setRoute(route);
    var frame = 0;
    var maxTurn = 0.0;
    var maxCamTurn = 0.0;
    double? prevBearing;
    double? prevCam;
    for (var s = 0; s < 40; s++) {
      final d = 10.0 * s;
      // Истинная позиция вдоль той же геометрии.
      double n;
      double e;
      double course;
      const arc = 30 * math.pi / 2;
      if (d <= 200) {
        n = d;
        e = 0;
        course = 0;
      } else if (d <= 200 + arc) {
        final r = (d - 200) / 30;
        n = 200 + 30 * math.sin(r);
        e = 30 * (1 - math.cos(r));
        course = r * 180 / math.pi;
      } else {
        n = 230;
        e = 30 + (d - 200 - arc);
        course = 90;
      }
      motion.onPhoneGps(_fix(n, e, s * 1000, speed: 10, course: course));
      frame = _frames(motion, frame, 60, () {
        final b = motion.bearingDeg;
        final c = motion.cameraBearingDeg;
        if (prevBearing != null) {
          var db = (b - prevBearing!) % 360;
          if (db > 180) db -= 360;
          maxTurn = math.max(maxTurn, db.abs());
          var dc = (c - prevCam!) % 360;
          if (dc > 180) dc -= 360;
          maxCamTurn = math.max(maxCamTurn, dc.abs());
        }
        prevBearing = b;
        prevCam = c;
      });
    }
    // 90° за ~4.7 с = ~0.32°/кадр; со сглаживанием — без щелчков.
    expect(maxTurn, lessThan(2.0));
    expect(maxCamTurn, lessThan(1.2));
    expect(motion.bearingDeg, closeTo(90, 2));
    expect(motion.cameraBearingDeg, closeTo(90, 2));
    expect(motion.offRoute, isFalse);
    motion.dispose();
  });

  test('standstill noise does not move or rotate the arrow', () {
    final motion = NavigationMotion()
      ..setRoute([_pt(0, 0), _pt(500, 0), _pt(500, 500)]);
    var frame = 0;
    motion.onPhoneGps(_fix(100, 0, 0, speed: 0, course: null));
    frame = _frames(motion, frame, 30, () {});
    final p0 = motion.progressMeters;
    final b0 = motion.bearingDeg;
    for (var s = 1; s < 20; s++) {
      final jitter = (s.isEven ? 1 : -1) * 2.5;
      motion.onPhoneGps(
        _fix(100 + jitter, jitter, s * 1000, speed: 0.2, course: s * 47.0),
      );
      frame = _frames(motion, frame, 60, () {});
      expect(motion.progressMeters, closeTo(p0, 0.01));
      expect(motion.bearingDeg, closeTo(b0, 0.01));
    }
    motion.dispose();
  });

  test('lost GPS eases to a stop instead of running away', () {
    final motion = NavigationMotion()..setRoute([_pt(0, 0), _pt(5000, 0)]);
    var frame = 0;
    for (var s = 0; s < 5; s++) {
      motion.onPhoneGps(_fix(20.0 * s, 0, s * 1000, speed: 20));
      frame = _frames(motion, frame, 60, () {});
    }
    final atLoss = motion.progressMeters;
    // 30 секунд без единого фикса.
    frame = _frames(motion, frame, 60 * 30, () {});
    final coasted = motion.progressMeters - atLoss;
    // Немного катимся по инерции (тоннель), но не уезжаем на сотни метров.
    expect(coasted, greaterThan(20));
    expect(coasted, lessThan(260));
    final stopped = motion.progressMeters;
    _frames(motion, frame, 120, () {});
    expect(motion.progressMeters, closeTo(stopped, 0.01));
    motion.dispose();
  });

  test('urban GPS near houses stays snapped to the road', () {
    final motion = NavigationMotion()..setRoute([_pt(0, 0), _pt(3000, 0)]);
    var frame = 0;
    var ms = 0;
    for (var s = 0; s < 5; s++, ms += 1000) {
      motion.onPhoneGps(_fix(15.0 * s, 0, ms));
      frame = _frames(motion, frame, 60, () {});
    }
    // GPS «на дворе» в 55–80 м от улицы — стрелка остаётся на асфальте.
    for (var s = 1; s <= 6; s++, ms += 1000) {
      motion.onPhoneGps(_fix(60 + 15.0 * s, 55.0 + s * 4, ms, course: 5));
      frame = _frames(motion, frame, 60, () {});
      expect(motion.offRoute, isFalse);
      final fix = motion.displayFix!;
      expect((fix.lon - _lon0).abs() * _mPerDegLon, lessThan(3.0));
    }
    motion.dispose();
  });

  test('leaving the route follows GPS, returning rejoins without a jump', () {
    final motion = NavigationMotion()..setRoute([_pt(0, 0), _pt(3000, 0)]);
    var frame = 0;
    var maxStep = 0.0;
    GeoFix? prev;
    void track() {
      final cur = motion.displayFix!;
      if (prev != null) maxStep = math.max(maxStep, _distM(cur, prev!));
      prev = cur;
    }

    var ms = 0;
    for (var s = 0; s < 5; s++, ms += 1000) {
      motion.onPhoneGps(_fix(15.0 * s, 0, ms));
      frame = _frames(motion, frame, 60, track);
    }
    // Съезд далеко (> softSnap): только тогда уходим в free GPS.
    for (var s = 1; s <= 14; s++, ms += 1000) {
      motion.onPhoneGps(_fix(60, 15.0 * s, ms, course: 90));
      frame = _frames(motion, frame, 60, track);
    }
    expect(motion.offRoute, isTrue);
    // Стрелка едет за телефоном, а не висит на ленте.
    final off = motion.displayFix!;
    final truth = _pt(60, 210);
    expect((off.lon - truth.lon).abs() * _mPerDegLon, lessThan(35));
    expect(motion.bearingDeg, closeTo(90, 8));

    // Возврат на ленту дальше по маршруту.
    for (var s = 1; s <= 12; s++, ms += 1000) {
      motion.onPhoneGps(
        _fix(60 + 15.0 * s, math.max(0, 210 - 18.0 * s), ms, course: 315),
      );
      frame = _frames(motion, frame, 60, track);
    }
    for (var s = 1; s <= 5; s++, ms += 1000) {
      motion.onPhoneGps(_fix(240 + 15.0 * s, 0, ms));
      frame = _frames(motion, frame, 60, track);
    }
    expect(motion.offRoute, isFalse);
    expect(motion.progressMeters, greaterThan(250));
    final back = motion.displayFix!;
    expect((back.lon - _lon0).abs() * _mPerDegLon, lessThan(1.5));
    // Без телепортов: на входе/выходе из free шаг больше, чем на ленте.
    expect(maxStep, lessThan(10.0));
    motion.dispose();
  });
}
