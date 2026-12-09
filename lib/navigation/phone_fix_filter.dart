import 'dart:math' as math;

import 'vehicle_position.dart';

/// Сглаживание сырого GPS телефона: Калман по координате с учётом точности
/// и скорости, отсев телепортов, «якорь» на стоянке (без дрейфа).
///
/// Чистая логика без плагинов — один экземпляр на один поток позиций.
class PhoneFixFilter {
  PhoneFixFilter({
    this.maxAccuracyM = 60,
    this.maxSpeedMps = 70,
    this.maxGapSeconds = 12,
  });

  /// Фикс с худшей точностью отбрасывается.
  final double maxAccuracyM;

  /// Скорость выше — телепорт, не движение.
  final double maxSpeedMps;

  /// Пауза длиннее — фильтр начинает заново (после тоннеля и т.п.).
  final double maxGapSeconds;

  static const double _metersPerDeg = 111320.0;

  double _lat = 0;
  double _lon = 0;
  double _vN = 0;
  double _vE = 0;
  double _variance = 0;
  double _speed = 0;
  double? _course;
  DateTime? _at;
  bool _ready = false;
  bool _still = false;
  int _rejects = 0;
  int _leaveStill = 0;

  bool get hasState => _ready;
  bool get stationary => _still;

  void reset() {
    _ready = false;
    _still = false;
    _rejects = 0;
    _leaveStill = 0;
    _vN = 0;
    _vE = 0;
    _speed = 0;
    _course = null;
    _at = null;
  }

  /// Сглаженный фикс или null, если сырой отброшен.
  GeoFix? filter(GeoFix raw) {
    if (!raw.lat.isFinite || !raw.lon.isFinite) return null;
    final acc = _accuracy(raw);
    if (acc > maxAccuracyM) return null;

    final prevAt = _at;
    if (!_ready || prevAt == null) return _init(raw, acc);

    final dt = raw.at.difference(prevAt).inMicroseconds / 1e6;
    if (dt <= 0.02) return null;
    if (dt > maxGapSeconds) return _init(raw, acc);

    final cosLat = math.cos(_lat * math.pi / 180.0).clamp(0.2, 1.0);
    // Расстояние от прошлой оценки до нового измерения.
    final dN = (raw.lat - _lat) * _metersPerDeg;
    final dE = (raw.lon - _lon) * _metersPerDeg * cosLat;
    final jump = math.sqrt(dN * dN + dE * dE);

    // Телепорт: скорость между фиксами нереальна даже с учётом погрешности.
    final slack = acc + math.sqrt(_variance) + 10;
    if (jump > maxSpeedMps * dt + slack) {
      _rejects++;
      // Три «телепорта» подряд — значит, врала старая оценка.
      if (_rejects >= 3) return _init(raw, acc);
      return null;
    }
    _rejects = 0;

    final s0 = raw.speedMps;
    final c0 = raw.courseDeg;
    final double? doppler = (s0 != null && s0.isFinite && s0 >= 0) ? s0 : null;
    final double? rawCourse = (c0 != null && c0.isFinite) ? c0 : null;
    final speedNow = doppler ?? jump / dt;

    // Стоянка: GPS «гуляет» на метры — держим якорь, медленно усредняя.
    final stillNow = doppler != null
        ? doppler < 0.5
        : (speedNow < 0.6 && jump < math.max(acc, 6.0));
    if (stillNow && jump < math.max(acc * 2.5, 12.0)) {
      _leaveStill = 0;
      _still = true;
    } else if (_still) {
      // Выход со стоянки — только по двум фиксам подряд (не по одному шуму).
      _leaveStill++;
      if (_leaveStill >= 2 || (doppler != null && doppler >= 1.5)) {
        _still = false;
        _leaveStill = 0;
      }
    }

    if (_still) {
      const k = 0.06;
      _lat += dN * k / _metersPerDeg;
      _lon += dE * k / (_metersPerDeg * cosLat);
      _vN = 0;
      _vE = 0;
      _speed = 0;
      _variance = math.max(4.0, _variance * 0.9);
      _at = raw.at;
      return _emit(raw, acc);
    }

    // Прогноз по скорости (постоянная скорость между фиксами).
    final predLat = _lat + _vN * dt / _metersPerDeg;
    final predLon = _lon + _vE * dt / (_metersPerDeg * cosLat);
    // Шум процесса: чем быстрее едем, тем больше возможное ускорение.
    final q = 1.2 + 0.08 * _speed;
    _variance += (q * dt) * (q * dt);

    final r = acc * acc;
    final k = _variance / (_variance + r);
    final innN = (raw.lat - predLat) * _metersPerDeg;
    final innE = (raw.lon - predLon) * _metersPerDeg * cosLat;
    _lat = predLat + innN * k / _metersPerDeg;
    _lon = predLon + innE * k / (_metersPerDeg * cosLat);
    _variance = (1 - k) * _variance;

    // Скорость: доплер телефона точнее разности координат.
    if (doppler != null && doppler >= 1.0 && rawCourse != null) {
      final c = rawCourse * math.pi / 180.0;
      final mN = doppler * math.cos(c);
      final mE = doppler * math.sin(c);
      _vN = _vN * 0.3 + mN * 0.7;
      _vE = _vE * 0.3 + mE * 0.7;
    } else {
      final mN = dN / dt;
      final mE = dE / dt;
      final gain = doppler != null ? 0.25 : 0.45;
      _vN = _vN * (1 - gain) + mN * gain;
      _vE = _vE * (1 - gain) + mE * gain;
      if (doppler != null) {
        // Модуль — из доплера, направление — из координат.
        final v = math.sqrt(_vN * _vN + _vE * _vE);
        if (v > 0.05) {
          _vN = _vN / v * doppler;
          _vE = _vE / v * doppler;
        }
      }
    }

    _speed = _speed * 0.35 + speedNow.clamp(0.0, maxSpeedMps) * 0.65;
    if (_speed >= 1.5) {
      final measured = (doppler != null && rawCourse != null)
          ? rawCourse
          : (math.atan2(_vE, _vN) * 180.0 / math.pi + 360.0) % 360.0;
      final prev = _course;
      _course = prev == null ? measured : _blendDeg(prev, measured, 0.55);
    }
    _at = raw.at;
    return _emit(raw, acc);
  }

  GeoFix _init(GeoFix raw, double acc) {
    _lat = raw.lat;
    _lon = raw.lon;
    _variance = acc * acc;
    _at = raw.at;
    _ready = true;
    _rejects = 0;
    _leaveStill = 0;
    final s = raw.speedMps;
    final c = raw.courseDeg;
    _speed = (s != null && s.isFinite && s > 0) ? s : 0;
    _still = _speed < 0.5;
    if (_speed >= 1.0 && c != null && c.isFinite) {
      final rad = c * math.pi / 180.0;
      _vN = _speed * math.cos(rad);
      _vE = _speed * math.sin(rad);
      _course = c;
    } else {
      _vN = 0;
      _vE = 0;
      _course = null;
    }
    return _emit(raw, acc);
  }

  GeoFix _emit(GeoFix raw, double acc) {
    return GeoFix(
      lat: _lat,
      lon: _lon,
      at: raw.at,
      source: raw.source,
      accuracyM: math.sqrt(_variance).clamp(2.0, math.max(2.0, acc)),
      speedMps: _still ? 0 : _speed,
      courseDeg: _course,
    );
  }

  static double _accuracy(GeoFix raw) {
    final a = raw.accuracyM;
    if (a == null || !a.isFinite || a <= 0) return 15;
    return a < 3 ? 3 : a;
  }

  static double _blendDeg(double from, double to, double t) {
    var d = (to - from) % 360.0;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return (from + d * t + 360.0) % 360.0;
  }
}
