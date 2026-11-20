import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../utils/power_diagnostics.dart';
import 'drive_camera.dart';
import 'vehicle_position.dart';

/// Плавное ведение по маршруту: GPS телефона → map-match → интерполяция.
///
/// Разделение источников:
/// - [rawGpsFix] — фактический GPS (off-route, reroute, accuracy);
/// - [displayFix] / [progressMeters] — только визуал и trim ленты;
/// - кадры двигают display вдоль геометрии между GPS-пакетами.
class NavigationMotion extends ChangeNotifier {
  NavigationMotion();

  List<({double lat, double lon})> _route = const [];
  List<double> _cum = const [];
  double _routeLen = 0;

  double _displayM = 0;
  double _targetM = 0;
  double _speedMps = 0;
  double _bearing = 0;
  DateTime? _lastGpsAt;
  Duration _lastFrame = Duration.zero;
  bool _offRoute = false;
  bool _running = false;
  bool _hasPose = false;

  /// Ячейка для лёгких UI-тиков маркера (~1.5 м вдоль ленты).
  int _trimCell = -1;
  static const double trimCellMeters = 1.5;

  /// Более грубая ячейка для пересборки polyline на Yandex (~8 м).
  /// Мельче ячейка — лента убирается ближе к стрелке при движении.
  static const double routeTrimCellMeters = 4;

  GeoFix? _displayFix;
  GeoFix? _rawGpsFix;
  int? _frameCallbackId;

  /// Визуальная поза на ленте (не сырой GPS).
  GeoFix? get displayFix => _displayFix;

  /// Последний фактический GPS — для отклонения / reroute, не для маркера.
  GeoFix? get rawGpsFix => _rawGpsFix;

  bool get offRoute => _offRoute;
  bool get hasPose => _hasPose;
  double get progressMeters => _displayM;
  double get routeLengthMeters => _routeLen;
  int get trimCell => _trimCell;
  int get routeTrimCell =>
      _routeLen <= 0 ? -1 : (_displayM / routeTrimCellMeters).floor();
  bool get isRunning => _running;

  /// Доля пути 0..1 по сырой геометрии motion (для clip сглаженной ленты).
  double get progressFraction {
    if (_routeLen <= 1) return 0;
    return (_displayM / _routeLen).clamp(0.0, 1.0);
  }

  void setRoute(List<({double lat, double lon})> geometry) {
    _route = List.of(geometry);
    _rebuildCum();
    _displayM = 0;
    _targetM = 0;
    _speedMps = 0;
    _offRoute = false;
    _hasPose = false;
    _displayFix = null;
    _rawGpsFix = null;
    _trimCell = -1;
    _lastGpsAt = null;
    notifyListeners();
  }

  void clear() {
    stop();
    _route = const [];
    _cum = const [];
    _routeLen = 0;
    _displayM = 0;
    _targetM = 0;
    _speedMps = 0;
    _offRoute = false;
    _hasPose = false;
    _displayFix = null;
    _rawGpsFix = null;
    _trimCell = -1;
    _lastGpsAt = null;
    notifyListeners();
  }

  void start() {
    if (_running) return;
    _running = true;
    _lastFrame = Duration.zero;
    PowerDiagnostics.noteNavRunning(true);
    _wakeFrames();
  }

  void stop() {
    _running = false;
    PowerDiagnostics.noteNavRunning(false);
    PowerDiagnostics.noteMotionIdle();
    final id = _frameCallbackId;
    if (id != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
      _frameCallbackId = null;
    }
  }

  /// Кадры только пока есть работа (догон цели / движение). Стоянка не крутит 60 fps.
  void _wakeFrames() {
    if (!_running) return;
    if (_frameCallbackId != null) return;
    PowerDiagnostics.noteMotionWake();
    _scheduleFrame();
  }

  bool get _needsAnimation {
    if (!_running || !_hasPose) return false;
    if (_targetM > _displayM + 0.05) return true;
    if (_speedMps > 0.25 && !_offRoute) return true;
    return false;
  }

  /// Сырой GPS телефона (единственный вход координат при активной навигации).
  void onPhoneGps(GeoFix phone) {
    _rawGpsFix = phone;
    if (_route.length < 2) {
      // Без маршрута визуал = GPS (интерполировать некуда).
      _displayFix = phone;
      _hasPose = true;
      _lastGpsAt = phone.at;
      _speedMps = (phone.speedMps ?? 0).clamp(0.0, 55.0);
      if (phone.courseDeg != null) _bearing = phone.courseDeg!;
      notifyListeners();
      return;
    }

    final gpsSpeed0 = (phone.speedMps ?? 0).clamp(0.0, 55.0);
    // Курс GPS надёжен только на ходу — иначе не фильтруем сегменты.
    final courseForMatch =
        (phone.courseDeg != null && gpsSpeed0 >= 1.0) ? phone.courseDeg : null;
    final match = _match(
      lat: phone.lat,
      lon: phone.lon,
      courseDeg: courseForMatch,
      accuracyM: phone.accuracyM,
    );
    final prevGpsAt = _lastGpsAt;
    _lastGpsAt = phone.at;
    final gpsSpeed = gpsSpeed0;

    if (!match.ok) {
      _offRoute = true;
      // Не прыгаем к сырой точке — держим last on-route display.
      if (gpsSpeed < 0.6) _speedMps = 0;
      notifyListeners();
      return;
    }

    _offRoute = false;
    // Монотонный прогресс: не откатываем цель назад из‑за шума GPS.
    final floor = (_displayM - 6).clamp(0.0, _routeLen);
    _targetM = math.max(floor, match.progressM);

    // Остановка / дрейф: не разгоняем display.
    if (gpsSpeed < 0.45 && (_targetM - _displayM).abs() < 4) {
      _speedMps = 0;
      _targetM = math.max(_displayM, math.min(_targetM, _displayM + 1.5));
    } else {
      final dt = prevGpsAt == null
          ? 0.0
          : phone.at.difference(prevGpsAt).inMilliseconds / 1000.0;
      final gap = (_targetM - _displayM).clamp(0.0, 80.0);
      if (dt > 0.15 && dt < 8) {
        final along = (gap / dt).clamp(0.0, 45.0);
        _speedMps = (gpsSpeed * 0.6 + along * 0.4).clamp(0.0, 50.0);
      } else {
        _speedMps = gpsSpeed;
      }
    }

    if (!_hasPose) {
      _displayM = _targetM;
      _publishPose(at: phone.at, snapBearing: match.bearingDeg);
    } else {
      // Heading с ленты приоритетнее шумного GPS course.
      _bearing = _blendBearing(_bearing, match.bearingDeg, 0.28);
      notifyListeners();
      if (_needsAnimation) _wakeFrames();
    }
  }

  void _scheduleFrame() {
    if (!_running) return;
    if (_frameCallbackId != null) return;
    _frameCallbackId = SchedulerBinding.instance.scheduleFrameCallback((ts) {
      _frameCallbackId = null;
      if (!_running) return;
      PowerDiagnostics.noteMotionFrame();
      _onFrame(ts);
      // Не крутим кадры на стоянке / без догона — экономия батареи.
      if (_needsAnimation) {
        _scheduleFrame();
      } else {
        PowerDiagnostics.noteMotionIdle();
      }
    });
  }

  void _onFrame(Duration elapsed) {
    if (!_hasPose && _displayFix == null) {
      _lastFrame = elapsed;
      return;
    }
    final dtMs = _lastFrame == Duration.zero
        ? 16
        : (elapsed - _lastFrame).inMilliseconds;
    _lastFrame = elapsed;
    if (dtMs <= 0 || dtMs > 250) return;
    final dt = dtMs / 1000.0;

    final gpsAt = _lastGpsAt;
    final stale = gpsAt == null ||
        DateTime.now().toUtc().difference(gpsAt) > const Duration(seconds: 4);

    if (stale && _speedMps < 0.8) {
      _speedMps = 0;
      return;
    }

    // Догоняем цель на ленте + лёгкий dead-reckoning (не телепорт).
    var next = _displayM;
    if (_targetM > _displayM + 0.02) {
      final gap = _targetM - _displayM;
      // Плавный catch-up ~0.7–1.1 с; потолок по скорости чтобы не «выстреливать».
      final base = math.max(_speedMps, 1.2);
      final catchUp = (gap / 0.85).clamp(base * 0.55, base * 1.55);
      next += catchUp * dt;
      if (next > _targetM) next = _targetM;
    } else if (!stale && _speedMps > 0.35 && !_offRoute) {
      // Между GPS — ползём вдоль ленты с текущей скоростью (короткий lead).
      final lead = (_targetM + _speedMps * 0.28) - _displayM;
      if (lead > 0) {
        next += math.min(_speedMps * dt, lead);
      }
    }

    if (stale) {
      // Без свежего GPS не уезжаем далеко вперёд от цели.
      next = math.min(next, _targetM + 1.0);
      _speedMps = math.max(0, _speedMps - 3.0 * dt);
    }

    next = next.clamp(0.0, _routeLen);
    if ((next - _displayM).abs() < 0.015 && _speedMps < 0.12) return;

    _displayM = next;
    final along = _pointAt(_displayM);
    _bearing = _blendBearing(_bearing, along.bearing, 0.18);
    _publishPose(at: DateTime.now().toUtc(), snapBearing: along.bearing);
  }

  void _publishPose({required DateTime at, required double snapBearing}) {
    final p = _pointAt(_displayM);
    _bearing = snapBearing;
    _hasPose = true;
    _displayFix = GeoFix(
      lat: p.lat,
      lon: p.lon,
      at: at,
      source: PositionSourceKind.phone,
      accuracyM: 5,
      speedMps: _speedMps,
      courseDeg: _bearing,
    );
    final cell = (_displayM / trimCellMeters).floor();
    _trimCell = cell;
    notifyListeners();
  }

  /// Тестовый шаг интерполяции без SchedulerBinding.
  @visibleForTesting
  void debugAdvanceForTest(Duration elapsed) {
    _onFrame(elapsed);
  }

  /// Оставшиеся метры по кешированной длине маршрута.
  double remainingMeters() {
    if (_routeLen <= 0) return 0;
    return (_routeLen - _displayM).clamp(0.0, _routeLen);
  }

  /// Геометрия хвоста с той же точки, что и стрелка ([progressMeters]).
  List<({double lat, double lon})> remainingGeometry() {
    if (_route.length < 2) return List.of(_route);
    if (!_hasPose) return List.of(_route);
    final along = _pointAt(_displayM);
    final out = <({double lat, double lon})>[
      (lat: along.lat, lon: along.lon),
    ];
    var i = 0;
    while (i < _cum.length - 1 && _cum[i + 1] < _displayM) {
      i++;
    }
    for (var j = i + 1; j < _route.length; j++) {
      final p = _route[j];
      final prev = out.last;
      if ((p.lat - prev.lat).abs() < 1e-9 &&
          (p.lon - prev.lon).abs() < 1e-9) {
        continue;
      }
      out.add(p);
    }
    if (out.length < 2) out.add(_route.last);
    return out;
  }

  /// GPS старше этого — поза predicted / остановлена (см. _onFrame).
  bool get gpsStale {
    final at = _lastGpsAt;
    if (at == null) return true;
    return DateTime.now().toUtc().difference(at) > const Duration(seconds: 4);
  }

  bool get isPredicted => gpsStale && _speedMps >= 0.8 && !_offRoute;

  void _rebuildCum() {
    if (_route.length < 2) {
      _cum = const [];
      _routeLen = 0;
      return;
    }
    final cum = List<double>.filled(_route.length, 0);
    var total = 0.0;
    for (var i = 1; i < _route.length; i++) {
      total += _haversineM(
        _route[i - 1].lat,
        _route[i - 1].lon,
        _route[i].lat,
        _route[i].lon,
      );
      cum[i] = total;
    }
    _cum = cum;
    _routeLen = total;
  }

  ({double lat, double lon, double bearing}) _pointAt(double meters) {
    if (_route.isEmpty) {
      return (lat: 0, lon: 0, bearing: _bearing);
    }
    if (_route.length == 1 || _routeLen <= 0) {
      final p = _route.first;
      return (lat: p.lat, lon: p.lon, bearing: _bearing);
    }
    final m = meters.clamp(0.0, _routeLen);
    var i = 0;
    while (i < _cum.length - 1 && _cum[i + 1] < m) {
      i++;
    }
    if (i >= _route.length - 1) {
      final a = _route[_route.length - 2];
      final b = _route.last;
      return (
        lat: b.lat,
        lon: b.lon,
        bearing: DriveCamera.bearingDeg(a.lat, a.lon, b.lat, b.lon),
      );
    }
    final a = _route[i];
    final b = _route[i + 1];
    final segStart = _cum[i];
    final segLen = (_cum[i + 1] - segStart).clamp(0.05, double.infinity);
    final t = ((m - segStart) / segLen).clamp(0.0, 1.0);
    return (
      lat: a.lat + (b.lat - a.lat) * t,
      lon: a.lon + (b.lon - a.lon) * t,
      bearing: DriveCamera.bearingDeg(a.lat, a.lon, b.lat, b.lon),
    );
  }

  ({bool ok, double progressM, double bearingDeg, double distM}) _match({
    required double lat,
    required double lon,
    double? courseDeg,
    double? accuracyM,
  }) {
    final maxSnap = (accuracyM != null && accuracyM > 25)
        ? 70.0
        : 45.0;

    // Ищем вперёд от текущего прогресса (−30 м), не скачем назад по параллели.
    final searchFromM = (_displayM - 30).clamp(0.0, _routeLen);
    var startIdx = 0;
    while (startIdx < _cum.length - 1 && _cum[startIdx + 1] < searchFromM) {
      startIdx++;
    }

    var bestDist = double.infinity;
    var bestProgress = _displayM;
    var bestBearing = _bearing;
    var bestAligned = false;

    for (var i = startIdx; i < _route.length - 1; i++) {
      final a = _route[i];
      final b = _route[i + 1];
      final hit = _project(lat, lon, a.lat, a.lon, b.lat, b.lon);
      final routeBr = DriveCamera.bearingDeg(a.lat, a.lon, b.lat, b.lon);
      var aligned = true;
      if (courseDeg != null) {
        final d = _bearingDelta(courseDeg, routeBr).abs();
        aligned = d <= 75;
        // Против шерсти / соседняя полоса с обратным курсом — сильно штрафуем.
        if (d > 120) continue;
      }
      final penalty = aligned ? 0.0 : 18.0;
      final score = hit.distM + penalty;
      // Не уезжаем назад больше чем на 25 м по ленте.
      final progress = _cum[i] + hit.t * (_cum[i + 1] - _cum[i]);
      if (progress + 25 < _displayM) continue;
      if (score < bestDist) {
        bestDist = score;
        bestProgress = progress;
        bestBearing = routeBr;
        bestAligned = aligned || courseDeg == null;
      }
    }

    if (bestDist > maxSnap) {
      return (
        ok: false,
        progressM: _displayM,
        bearingDeg: _bearing,
        distM: bestDist,
      );
    }
    return (
      ok: bestAligned || bestDist < 20,
      progressM: bestProgress.clamp(0.0, _routeLen),
      bearingDeg: bestBearing,
      distM: bestDist,
    );
  }

  static ({double lat, double lon, double t, double distM}) _project(
    double lat,
    double lon,
    double aLat,
    double aLon,
    double bLat,
    double bLon,
  ) {
    final cosLat = math.cos(aLat * math.pi / 180.0).clamp(0.2, 1.0);
    final bx = (bLon - aLon) * cosLat;
    final by = bLat - aLat;
    final px = (lon - aLon) * cosLat;
    final py = lat - aLat;
    final denom = bx * bx + by * by;
    var t = denom <= 1e-18 ? 0.0 : ((px * bx + py * by) / denom);
    if (t < 0) t = 0;
    if (t > 1) t = 1;
    final qLat = aLat + t * by;
    final qLon = aLon + (t * bx) / cosLat;
    final distDeg = math.sqrt(
      math.pow(px - t * bx, 2) + math.pow(py - t * by, 2),
    );
    return (lat: qLat, lon: qLon, t: t, distM: distDeg * 111320.0);
  }

  static double _haversineM(
    double aLat,
    double aLon,
    double bLat,
    double bLon,
  ) {
    const r = 6371000.0;
    final dLat = (bLat - aLat) * math.pi / 180.0;
    final dLon = (bLon - aLon) * math.pi / 180.0;
    final la1 = aLat * math.pi / 180.0;
    final la2 = bLat * math.pi / 180.0;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(la1) * math.cos(la2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(h));
  }

  static double _bearingDelta(double from, double to) {
    var d = (to - from) % 360.0;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }

  static double _blendBearing(double from, double to, double t) {
    return (from + _bearingDelta(from, to) * t.clamp(0.0, 1.0) + 360) % 360;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
