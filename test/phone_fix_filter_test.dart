import 'dart:math' as math;

import 'package:car_soul_flutter/navigation/phone_fix_filter.dart';
import 'package:car_soul_flutter/navigation/vehicle_position.dart';
import 'package:flutter_test/flutter_test.dart';

const _mPerDeg = 111320.0;

GeoFix _fix(
  double northM,
  double eastM,
  int ms, {
  double? speed,
  double? course,
  double acc = 6,
}) {
  const lat0 = 55.75;
  const lon0 = 37.60;
  return GeoFix(
    lat: lat0 + northM / _mPerDeg,
    lon: lon0 + eastM / (_mPerDeg * math.cos(lat0 * math.pi / 180)),
    at: DateTime.utc(2026, 1, 1, 12).add(Duration(milliseconds: ms)),
    source: PositionSourceKind.phone,
    accuracyM: acc,
    speedMps: speed,
    courseDeg: course,
  );
}

double _northM(GeoFix f) => (f.lat - 55.75) * _mPerDeg;
double _eastM(GeoFix f) =>
    (f.lon - 37.60) * _mPerDeg * math.cos(55.75 * math.pi / 180);

void main() {
  test('rejects poor accuracy and non-increasing timestamps', () {
    final f = PhoneFixFilter();
    expect(f.filter(_fix(0, 0, 0, acc: 120)), isNull);
    expect(f.filter(_fix(0, 0, 0, speed: 0)), isNotNull);
    expect(f.filter(_fix(1, 0, 0, speed: 0)), isNull);
  });

  test('standstill jitter does not move the fix or spin the course', () {
    final f = PhoneFixFilter();
    final rnd = math.Random(7);
    f.filter(_fix(0, 0, 0, speed: 0));
    var maxDrift = 0.0;
    GeoFix? last;
    for (var i = 1; i <= 60; i++) {
      final out = f.filter(
        _fix(
          (rnd.nextDouble() - 0.5) * 12,
          (rnd.nextDouble() - 0.5) * 12,
          i * 1000,
          speed: rnd.nextDouble() * 0.3,
          course: rnd.nextDouble() * 360,
        ),
      );
      expect(out, isNotNull);
      last = out;
      final drift = math.sqrt(
        math.pow(_northM(out!), 2) + math.pow(_eastM(out), 2),
      );
      if (drift > maxDrift) maxDrift = drift;
      expect(out.speedMps, 0);
    }
    // Сырой шум ±6 м, якорь уезжает не больше пары метров.
    expect(maxDrift, lessThan(2.5));
    expect(f.stationary, isTrue);
    expect(last!.courseDeg, isNull);
  });

  test('teleport is rejected, real relocation accepted after three fixes', () {
    final f = PhoneFixFilter();
    f.filter(_fix(0, 0, 0, speed: 10, course: 0));
    f.filter(_fix(10, 0, 1000, speed: 10, course: 0));
    // 2 км за секунду — выброс.
    expect(f.filter(_fix(2000, 0, 2000, speed: 10, course: 0)), isNull);
    final ok = f.filter(_fix(30, 0, 3000, speed: 10, course: 0));
    expect(ok, isNotNull);
    expect(_northM(ok!), closeTo(30, 6));

    // Три подряд «далёких» фикса — значит, реально переехали.
    expect(f.filter(_fix(5000, 0, 4000, speed: 10, course: 0)), isNull);
    expect(f.filter(_fix(5010, 0, 5000, speed: 10, course: 0)), isNull);
    final moved = f.filter(_fix(5020, 0, 6000, speed: 10, course: 0));
    expect(moved, isNotNull);
    expect(_northM(moved!), closeTo(5020, 1));
  });

  test('noisy drive is smoothed and does not lag behind the truth', () {
    final f = PhoneFixFilter();
    final rnd = math.Random(3);
    var rawErr = 0.0;
    var outErr = 0.0;
    var n = 0;
    // 15 м/с строго на север, шум ±8 м поперёк и вдоль.
    for (var i = 0; i <= 80; i++) {
      final truth = 15.0 * i;
      final nN = (rnd.nextDouble() - 0.5) * 16;
      final nE = (rnd.nextDouble() - 0.5) * 16;
      final out = f.filter(
        _fix(truth + nN, nE, i * 1000, speed: 15, course: 0, acc: 8),
      );
      expect(out, isNotNull);
      if (i < 10) continue;
      rawErr += math.sqrt(nN * nN + nE * nE);
      final eN = _northM(out!) - truth;
      final eE = _eastM(out);
      outErr += math.sqrt(eN * eN + eE * eE);
      n++;
      // Без систематического отставания вдоль курса.
      expect(eN.abs(), lessThan(8));
      expect(out.speedMps, closeTo(15, 0.5));
      expect(out.courseDeg, closeTo(0, 1e-6));
    }
    expect(outErr / n, lessThan(rawErr / n * 0.7));
  });

  test('long gap restarts the filter at the new position', () {
    final f = PhoneFixFilter();
    f.filter(_fix(0, 0, 0, speed: 12, course: 0));
    f.filter(_fix(12, 0, 1000, speed: 12, course: 0));
    final out = f.filter(_fix(900, 0, 60000, speed: 12, course: 0));
    expect(out, isNotNull);
    expect(_northM(out!), closeTo(900, 0.5));
  });

  test('leaves standstill when the car really starts moving', () {
    final f = PhoneFixFilter();
    f.filter(_fix(0, 0, 0, speed: 0));
    f.filter(_fix(0.5, 0, 1000, speed: 0.1));
    expect(f.stationary, isTrue);
    GeoFix? out;
    var pos = 0.0;
    for (var i = 2; i < 10; i++) {
      pos += 5;
      out = f.filter(_fix(pos, 0, i * 1000, speed: 5, course: 0));
    }
    expect(f.stationary, isFalse);
    expect(_northM(out!), closeTo(pos, 4));
    expect(out.speedMps, closeTo(5, 0.5));
  });
}
