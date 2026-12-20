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

  /// Оценка «где машина сейчас»: match последнего фикса + пробег после него.
  double _predM = 0;
  double _predV = 0;
  double _accel = 0;
  double _lastMatchM = 0;

  /// Скорость самого визуала (догоняет [_predM] без рывков).
  double _dispSpeed = 0;

  /// Секунды (по кадрам) с последнего фикса — не зависит от часов телефона.
  double _sinceGpsS = 0;
  bool _settled = true;

  /// Курс камеры: сглажен сильнее стрелки и смотрит дальше по ленте.
  double _camBearing = 0;

  /// Смещение визуала от ленты, м (сход с маршрута / плавный возврат).
  double _offN = 0;
  double _offE = 0;
  bool _free = false;
  double _freeLat = 0;
  double _freeLon = 0;
  double _freeVN = 0;
  double _freeVE = 0;

  /// Поза до смены маршрута — чтобы стрелка не прыгала при перестроении.
  ({double lat, double lon})? _carry;

  /// Пол для Pac-Man trim: даже в free/off-route двигается по soft-проекции,
  /// не трогая [_displayM] (иначе рывок стрелки при съезде).
  double _trimFloorM = 0;

  /// Без фикса дольше — считаем GPS потерянным и плавно тормозим визуал.
  static const double staleSeconds = 3.0;

  /// Визуальная поза на ленте (не сырой GPS).
  GeoFix? get displayFix => _displayFix;

  /// Курс для камеры ведения (градусы, 0 — север).
  double get cameraBearingDeg => _camBearing;

  /// Курс стрелки (градусы, 0 — север).
  double get bearingDeg => _bearing;

  /// Оценка текущей скорости машины, м/с.
  double get speedMps => _offRoute ? _speedMps : _predV;

  /// Последний фактический GPS — для отклонения / reroute, не для маркера.
  GeoFix? get rawGpsFix => _rawGpsFix;

  bool get offRoute => _offRoute;
  bool get hasPose => _hasPose;
  double get progressMeters => _displayM;

  /// Метр обрезки ленты: не отстаёт от стрелки в free/off-route.
  double get trimProgressMeters =>
      math.max(_displayM, _trimFloorM).clamp(0.0, _routeLen <= 0 ? 0.0 : _routeLen);

  double get routeLengthMeters => _routeLen;
  int get trimCell => _trimCell;
  int get routeTrimCell =>
      _routeLen <= 0 ? -1 : (trimProgressMeters / routeTrimCellMeters).floor();
  bool get isRunning => _running;

  /// Доля пути 0..1 по сырой геометрии motion (для clip сглаженной ленты).
  double get progressFraction {
    if (_routeLen <= 1) return 0;
    return (_displayM / _routeLen).clamp(0.0, 1.0);
  }

  /// [resumeProgressM] — восстановить прогресс после recreate/кэша
  /// (не начинать ленту с нуля и не показывать пройденный хвост).
  void setRoute(
    List<({double lat, double lon})> geometry, {
    double? resumeProgressM,
  }) {
    final prev = _displayFix;
    _carry = (_hasPose && prev != null) ? (lat: prev.lat, lon: prev.lon) : null;
    _route = List.of(geometry);
    _rebuildCum();
    _resetKinematics();
    if (resumeProgressM != null &&
        resumeProgressM.isFinite &&
        resumeProgressM > 0 &&
        _routeLen > 1) {
      final m = resumeProgressM.clamp(0.0, _routeLen);
      _displayM = m;
      _trimFloorM = m;
      _predM = m;
      _lastMatchM = m;
      _hasPose = true;
      _publishPose(at: DateTime.now().toUtc());
      return;
    }
    notifyListeners();
  }

  void clear() {
    stop();
    _carry = null;
    _route = const [];
    _cum = const [];
    _routeLen = 0;
    _resetKinematics();
    notifyListeners();
  }

  void _resetKinematics() {
    _displayM = 0;
    _trimFloorM = 0;
    _speedMps = 0;
    _predM = 0;
    _predV = 0;
    _accel = 0;
    _lastMatchM = 0;
    _dispSpeed = 0;
    _sinceGpsS = 0;
    _settled = true;
    _offN = 0;
    _offE = 0;
    _free = false;
    _offRoute = false;
    _hasPose = false;
    _displayFix = null;
    _rawGpsFix = null;
    _trimCell = -1;
    _lastGpsAt = null;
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
    // Новая серия кадров: пауза простоя не должна попасть в dt.
    _lastFrame = Duration.zero;
    _scheduleFrame();
  }

  bool get _needsAnimation => _running && _hasPose && !_settled;

  /// После фона / длинной паузы: сразу к текущему GPS на ленте и trim
  /// всего пройденного (как в Яндекс.Навигаторе). Без плавного догона
  /// с прежней точки и без анти-телепорта на 300 м.
  ///
  /// Возвращает `true`, если поза на маршруте; `false` — съехали, стрелка
  /// на телефоне, trim по soft-проекции если она есть.
  bool snapAfterGap(
    GeoFix phone, {
    double softSnapM = 220,
  }) {
    _rawGpsFix = phone;
    _lastGpsAt = phone.at;
    _sinceGpsS = 0;
    _settled = false;
    _carry = null;

    if (_route.length < 2) {
      _displayFix = phone;
      _hasPose = true;
      _speedMps = (phone.speedMps ?? 0).clamp(0.0, 55.0);
      if (phone.courseDeg != null) {
        _bearing = phone.courseDeg!;
        _camBearing = phone.courseDeg!;
      }
      notifyListeners();
      return true;
    }

    final gpsSpeed = (phone.speedMps ?? 0).clamp(0.0, 55.0);
    final courseForMatch =
        (phone.courseDeg != null && gpsSpeed >= 1.0) ? phone.courseDeg : null;
    final soft = softSnapM.clamp(130.0, 400.0);
    final maxSnap = (phone.accuracyM != null && phone.accuracyM! > 25)
        ? math.max(100.0, soft * 0.55)
        : math.max(70.0, soft * 0.45);
    // Ищем по всему остатку маршрута вперёд от текущей позы.
    final fromM = (_displayM - 50).clamp(0.0, _routeLen);
    final match = _matchRange(
      lat: phone.lat,
      lon: phone.lon,
      courseDeg: courseForMatch,
      maxSnap: maxSnap,
      softSnap: soft,
      fromM: fromM,
      toM: _routeLen,
      allowRewindM: 40,
    );

    if (match.ok ||
        (match.distM.isFinite && match.distM <= soft && match.progressM.isFinite)) {
      final m = match.progressM.clamp(0.0, _routeLen);
      // После паузы только вперёд: не откатываем trim/стрелку.
      final progressed = math.max(math.max(_displayM, _trimFloorM), m);
      _displayM = progressed;
      _predM = progressed;
      _trimFloorM = progressed;
      _lastMatchM = progressed;
      _offRoute = false;
      _free = false;
      _offN = 0;
      _offE = 0;
      _speedMps = gpsSpeed;
      _predV = gpsSpeed;
      _dispSpeed = gpsSpeed;
      _accel = 0;
      _bearing = _chordBearing(_displayM, 8);
      _camBearing = _chordBearing(_displayM, 45);
      _publishPose(at: phone.at);
      if (_needsAnimation) _wakeFrames();
      return true;
    }

    // Далеко от ленты: стрелка на актуальном GPS, без блокировки «>300 м».
    _offRoute = true;
    _free = true;
    _freeLat = phone.lat;
    _freeLon = phone.lon;
    if (gpsSpeed >= 1.0 && phone.courseDeg != null) {
      final rad = phone.courseDeg! * math.pi / 180.0;
      _freeVN = gpsSpeed * math.cos(rad);
      _freeVE = gpsSpeed * math.sin(rad);
    } else {
      _freeVN = 0;
      _freeVE = 0;
    }
    _speedMps = gpsSpeed < 0.6 ? 0 : gpsSpeed;
    _predV = 0;
    _accel = 0;
    _dispSpeed = 0;
    // Soft-проекция для Pac-Man, если ещё «рядом» с дорогой.
    if (match.distM.isFinite &&
        match.distM <= 400 &&
        match.progressM.isFinite &&
        match.progressM > _trimFloorM) {
      _trimFloorM = match.progressM.clamp(0.0, _routeLen);
    }
    _hasPose = true;
    _displayFix = phone;
    if (phone.courseDeg != null && gpsSpeed >= 1.0) {
      _bearing = phone.courseDeg!;
      _camBearing = phone.courseDeg!;
    }
    notifyListeners();
    if (_needsAnimation) _wakeFrames();
    return false;
  }

  /// Сырой GPS телефона (единственный вход координат при активной навигации).
  void onPhoneGps(GeoFix phone) {
    // Тот же фикс повторно (таймер записи, смена настроек) — не новый замер:
    // иначе сбросилось бы счисление пути между фиксами.
    final prevRaw = _rawGpsFix;
    if (_hasPose &&
        prevRaw != null &&
        !phone.at.isAfter(prevRaw.at) &&
        phone.lat == prevRaw.lat &&
        phone.lon == prevRaw.lon) {
      return;
    }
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

    final gpsSpeed = (phone.speedMps ?? 0).clamp(0.0, 55.0);
    // Курс GPS надёжен только на ходу — иначе не фильтруем сегменты.
    final courseForMatch =
        (phone.courseDeg != null && gpsSpeed >= 1.0) ? phone.courseDeg : null;
    final match = _match(
      lat: phone.lat,
      lon: phone.lon,
      courseDeg: courseForMatch,
      accuracyM: phone.accuracyM,
    );
    final prevGpsAt = _lastGpsAt;
    _lastGpsAt = phone.at;
    _sinceGpsS = 0;
    _settled = false;

    if (!match.ok) {
      // Большой скачок GPS (фон / туннель): hard-snap, не морозим стрелку.
      final cur = _displayFix;
      if (_hasPose &&
          cur != null &&
          _haversineM(cur.lat, cur.lon, phone.lat, phone.lon) > 300) {
        snapAfterGap(phone);
        return;
      }
      _offRoute = true;
      _speedMps = gpsSpeed < 0.6 ? 0 : gpsSpeed;
      _predV = 0;
      _accel = 0;
      _dispSpeed = 0;
      // Trim-пол для ленты (не двигаем _displayM — иначе рывок стрелки).
      // Даже при большом боковом уходе: иначе progress у старта, а стрелка
      // уже впереди → красный хвост на весь пройденный путь.
      if (match.distM.isFinite &&
          match.distM <= 450 &&
          match.progressM.isFinite) {
        _trimFloorM = math.max(_trimFloorM, match.progressM);
      }
      _enterFree(phone, gpsSpeed);
      if (!_hasPose) {
        // Первая поза вне ленты: стрелка на телефоне; ленту режем по trimFloor.
        if (match.distM.isFinite &&
            match.distM <= 450 &&
            match.progressM.isFinite &&
            match.progressM > 1) {
          _trimFloorM = math.max(_trimFloorM, match.progressM);
        }
        _snapFreeOffset();
        _bearing = courseForMatch ?? _chordBearing(0, 8);
        _camBearing = _bearing;
        _publishPose(at: phone.at);
      } else {
        notifyListeners();
      }
      if (_needsAnimation) _wakeFrames();
      return;
    }

    final wasOff = _offRoute;
    _offRoute = false;
    _free = false;
    _trimFloorM = math.max(_trimFloorM, match.progressM);

    final dt = prevGpsAt == null
        ? 0.0
        : phone.at.difference(prevGpsAt).inMicroseconds / 1e6;
    // Длинная пауза на маршруте: сразу к match (Pac-Man), без догона кадрами.
    if (_hasPose &&
        !wasOff &&
        dt >= 2.0 &&
        match.progressM - _displayM > 40) {
      final m = math.max(math.max(_displayM, _trimFloorM), match.progressM)
          .clamp(0.0, _routeLen);
      _displayM = m;
      _predM = m;
      _trimFloorM = m;
      _lastMatchM = m;
      _speedMps = gpsSpeed;
      _predV = gpsSpeed;
      _dispSpeed = gpsSpeed;
      _accel = 0;
      _offN = 0;
      _offE = 0;
      _bearing = _chordBearing(_displayM, 8);
      _camBearing = _chordBearing(_displayM, 45);
      _publishPose(at: phone.at);
      if (_needsAnimation) _wakeFrames();
      return;
    }
    var v = gpsSpeed;
    if (_hasPose && !wasOff && dt > 0.15 && dt < 8) {
      // Доплер точнее; разность match'ей — подстраховка, когда скорости нет.
      final along = ((match.progressM - _lastMatchM) / dt).clamp(0.0, 55.0);
      v = phone.speedMps == null ? along : gpsSpeed * 0.75 + along * 0.25;
      final a = ((v - _speedMps) / dt).clamp(-5.0, 3.5);
      _accel = _accel * 0.4 + a * 0.6;
    } else {
      _accel = 0;
    }
    _lastMatchM = match.progressM;

    if (!_hasPose || wasOff) {
      // Старт или возврат на ленту: визуал остаётся на месте,
      // смещение от ленты плавно гаснет кадрами — без прыжка.
      final from = _hasPose ? _displayFix : null;
      final keep = from != null ? (lat: from.lat, lon: from.lon) : _carry;
      _carry = null;
      _displayM = match.progressM;
      _predM = _displayM;
      _speedMps = v;
      _predV = v;
      _dispSpeed = v;
      _offN = 0;
      _offE = 0;
      if (keep != null) _setOffsetFrom(keep.lat, keep.lon, maxMeters: 150);
      if (!_hasPose) {
        _bearing = _chordBearing(_displayM, 8);
        _camBearing = _chordBearing(_displayM, 45);
      }
      _publishPose(at: phone.at);
      if (_needsAnimation) _wakeFrames();
      return;
    }

    // Монотонный прогресс: не откатываем цель назад из‑за шума GPS.
    final floor = (_displayM - 6).clamp(0.0, _routeLen);
    final target = math.max(floor, match.progressM);
    if (gpsSpeed < 0.45 && (target - _displayM).abs() < 4) {
      // Стоянка / дрейф: визуал не ползёт за шумом.
      _speedMps = 0;
      _accel = 0;
      _predV = 0;
      _predM = _displayM;
    } else {
      _speedMps = v;
      _predV = v;
      // Фикс приходит с задержкой — чуть упреждаем по скорости.
      final meas = math.min(target + v * _fixLatencyS, _routeLen);
      // Скорость (доплер) точнее координаты: фикс правит прогноз наполовину,
      // иначе шум GPS вдоль дороги дёргал бы скорость стрелки.
      final gap = meas - _predM;
      _predM = gap.abs() > 25 ? meas : _predM + gap * 0.5;
    }
    notifyListeners();
    if (_needsAnimation) _wakeFrames();
  }

  /// Типичная задержка фикса телефона (приём + фильтр), с.
  static const double _fixLatencyS = 0.28;
  static const double _metersPerDeg = 111320.0;

  /// Свободная поза вне ленты; дальний «телепорт» не принимаем.
  void _enterFree(GeoFix phone, double speed) {
    final cur = _displayFix;
    if (_hasPose &&
        cur != null &&
        _haversineM(cur.lat, cur.lon, phone.lat, phone.lon) > 300) {
      _free = false;
      return;
    }
    _free = true;
    _freeLat = phone.lat;
    _freeLon = phone.lon;
    final c = phone.courseDeg;
    if (speed >= 1.0 && c != null) {
      final rad = c * math.pi / 180.0;
      _freeVN = speed * math.cos(rad);
      _freeVE = speed * math.sin(rad);
    } else {
      _freeVN = 0;
      _freeVE = 0;
    }
  }

  ({double n, double e}) _freeTarget() {
    final p = _pointAt(_displayM);
    final cosLat = math.cos(p.lat * math.pi / 180.0).clamp(0.2, 1.0);
    final ext = math.min(_sinceGpsS, 1.5);
    return (
      n: (_freeLat - p.lat) * _metersPerDeg + _freeVN * ext,
      e: (_freeLon - p.lon) * _metersPerDeg * cosLat + _freeVE * ext,
    );
  }

  void _snapFreeOffset() {
    if (!_free) return;
    final t = _freeTarget();
    _offN = t.n;
    _offE = t.e;
  }

  /// Смещение так, чтобы визуал остался в ([lat], [lon]) при новой позе ленты.
  void _setOffsetFrom(double lat, double lon, {required double maxMeters}) {
    final p = _pointAt(_displayM);
    final cosLat = math.cos(p.lat * math.pi / 180.0).clamp(0.2, 1.0);
    final n = (lat - p.lat) * _metersPerDeg;
    final e = (lon - p.lon) * _metersPerDeg * cosLat;
    if (n * n + e * e > maxMeters * maxMeters) return;
    _offN = n;
    _offE = e;
  }

  /// Курс хорды ленты от [m] на [look] метров вперёд (у финиша — назад).
  double _chordBearing(double m, double look) {
    if (_route.length < 2 || _routeLen <= 0) return _bearing;
    var a = m.clamp(0.0, _routeLen);
    var b = a + look;
    if (b > _routeLen) {
      b = _routeLen;
      a = math.max(0.0, b - look);
    }
    if (b - a < 0.5) return _bearing;
    final pa = _pointAt(a);
    final pb = _pointAt(b);
    return DriveCamera.bearingDeg(pa.lat, pa.lon, pb.lat, pb.lon);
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
    if (!_hasPose) {
      _lastFrame = elapsed;
      return;
    }
    final dtUs = _lastFrame == Duration.zero
        ? 16000
        : (elapsed - _lastFrame).inMicroseconds;
    _lastFrame = elapsed;
    if (dtUs <= 0) return;
    if (dtUs > 250000) {
      // Фриз/пауза: не прыгаем на весь пропущенный интервал.
      _sinceGpsS += 0.25;
      return;
    }
    final dt = dtUs / 1e6;
    _sinceGpsS += dt;
    final stale = _sinceGpsS > staleSeconds;
    var changed = false;

    if (_route.length >= 2 && !_offRoute) {
      // Счисление пути между фиксами: машина едет с оценённой скоростью,
      // визуал мягко сводит ошибку к нулю — без «догнал и встал».
      if (stale) {
        _predV = math.max(0.0, _predV - 2.0 * dt);
      } else if (_sinceGpsS <= 1.2 && _accel != 0) {
        _predV = (_predV + _accel * dt).clamp(0.0, 60.0);
      }
      _predM = math.min(_predM + _predV * dt, _routeLen);
      final err = _predM - _displayM;
      if (err > 35) {
        // Только огромный разрыв (туннель/фон) — сразу к прогнозу.
        // Раньше порог 22 давал рывки стрелки на обычных поворотах.
        _displayM = _predM;
        _dispSpeed = _predV;
        changed = true;
      } else {
        // Мягкий догон: лента и стрелка едут вместе без скачков.
        var want = _predV + err / 0.22;
        final cap = _predV * 2.2 + 10;
        if (want > cap) want = cap;
        if (want < 0) want = 0;
        if (_predV < 0.3 && err.abs() < 0.3) want = 0;
        final aMax = (9.0 + err.abs() * 2.2) * dt;
        _dispSpeed += (want - _dispSpeed).clamp(-aMax * 1.6, aMax);
        if (want == 0 && _dispSpeed < 0.03) _dispSpeed = 0;
        if (_dispSpeed > 0 || err > 0.05) {
          final catchUp = err > 0 ? err * (1 - math.exp(-dt / 0.16)) : 0.0;
          final next = math.min(
            _displayM + math.max(_dispSpeed * dt, catchUp),
            _routeLen,
          );
          if (next > _displayM) {
            _displayM = next;
            changed = true;
          }
        }
      }
    } else {
      _dispSpeed = 0;
    }

    // Смещение от ленты: вне маршрута тянемся к GPS, на маршруте — к нулю.
    if (_free || !_offRoute) {
      var tgtN = 0.0;
      var tgtE = 0.0;
      if (_free) {
        final t = _freeTarget();
        tgtN = t.n;
        tgtE = t.e;
      }
      final dN = tgtN - _offN;
      final dE = tgtE - _offE;
      if (dN.abs() + dE.abs() > 0.03) {
        final k = 1 - math.exp(-dt / (_free ? 0.35 : 0.3));
        _offN += dN * k;
        _offE += dE * k;
        changed = true;
      } else if (dN != 0 || dE != 0) {
        _offN = tgtN;
        _offE = tgtE;
        changed = true;
      }
    }

    // Один курс для стрелки и камеры — иначе при heading-up стрелка «боком».
    var courseTo = _camBearing;
    if (_free) {
      // Вне ленты — по GPS; на малой скорости курс шумит, не крутим.
      if (_freeVN * _freeVN + _freeVE * _freeVE >= 2.25) {
        courseTo =
            (math.atan2(_freeVE, _freeVN) * 180.0 / math.pi + 360.0) % 360.0;
      }
    } else if (!_offRoute && _route.length >= 2) {
      final v = math.min(_predV, 30.0);
      courseTo = _chordBearing(_displayM, 28.0 + v * 1.6);
    }
    final dc = _bearingDelta(_camBearing, courseTo);
    if (dc.abs() > 0.05) {
      final k = 1 - math.exp(-dt / 0.38);
      _camBearing = (_camBearing + dc * k + 360.0) % 360.0;
      _bearing = _camBearing;
      changed = true;
    } else if ((_bearing - _camBearing).abs() > 0.01) {
      _bearing = _camBearing;
      changed = true;
    }

    if (!changed) {
      // Анимировать нечего — кадры не крутим до следующего фикса.
      _settled = _predV < 0.05 || _offRoute || _displayM >= _routeLen - 0.01;
      return;
    }
    _settled = false;
    _publishPose(at: DateTime.now().toUtc());
  }

  void _publishPose({required DateTime at}) {
    final p = _pointAt(_displayM);
    var lat = p.lat;
    var lon = p.lon;
    if (_offN != 0 || _offE != 0) {
      final cosLat = math.cos(lat * math.pi / 180.0).clamp(0.2, 1.0);
      lat += _offN / _metersPerDeg;
      lon += _offE / (_metersPerDeg * cosLat);
    }
    _hasPose = true;
    _displayFix = GeoFix(
      lat: lat,
      lon: lon,
      at: at,
      source: PositionSourceKind.phone,
      accuracyM: 5,
      speedMps: speedMps,
      courseDeg: _bearing,
    );
    _trimCell = (_displayM / trimCellMeters).floor();
    // Как route.position в Я.Навигаторе: съеденные метры = проекция
    // ВИЗУАЛЬНОЙ позы (со смещением) на ленту, не только _displayM.
    // Иначе стрелка уезжает вперёд/вбок, а красный хвост остаётся.
    _trimFloorM = math.max(_trimFloorM, _displayM);
    final along = _closestProgressOnRoute(lat, lon, maxDistM: 800);
    if (along != null && along > _trimFloorM) {
      _trimFloorM = along;
    }
    notifyListeners();
  }

  /// Ближайший метр на геометрии motion (PolylineIndex.closest у MapKit).
  double? _closestProgressOnRoute(
    double lat,
    double lon, {
    double maxDistM = 400,
  }) {
    if (_route.length < 2 || _routeLen <= 0) return null;
    final around = math.max(_trimFloorM, _displayM);
    final window = _scanClosest(
      lat,
      lon,
      fromM: (around - 40).clamp(0.0, _routeLen),
      toM: (around + 700).clamp(0.0, _routeLen),
    );
    if (window != null && window.distM <= 220) {
      if (window.distM > maxDistM) return null;
      return window.m.clamp(0.0, _routeLen);
    }
    final full = _scanClosest(lat, lon, fromM: 0, toM: _routeLen);
    if (full == null || full.distM > maxDistM) return null;
    return full.m.clamp(0.0, _routeLen);
  }

  ({double m, double distM})? _scanClosest(
    double lat,
    double lon, {
    required double fromM,
    required double toM,
  }) {
    if (_route.length < 2 || _cum.length < 2) return null;
    var bestD = double.infinity;
    var bestM = fromM;
    final start = _segAt(fromM);
    for (var i = start; i < _route.length - 1; i++) {
      if (_cum[i] > toM + 1) break;
      final a = _route[i];
      final b = _route[i + 1];
      final hit = _project(lat, lon, a.lat, a.lon, b.lat, b.lon);
      if (hit.distM < bestD) {
        bestD = hit.distM;
        bestM = _cum[i] + hit.t * (_cum[i + 1] - _cum[i]);
      }
    }
    if (!bestD.isFinite) return null;
    return (m: bestM, distM: bestD);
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
    final i = _segAt(_displayM);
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

  bool get isPredicted => gpsStale && _predV >= 0.8 && !_offRoute;

  /// Индекс сегмента, содержащего метр [m] (бинарный поиск по [_cum]).
  int _segAt(double m) {
    if (_cum.length < 2) return 0;
    var lo = 0;
    var hi = _cum.length - 2;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_cum[mid + 1] < m) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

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
    final i = _segAt(m);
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
    // Жёсткий snap — обычный городской GPS; soft — «на доме рядом с улицей».
    final maxSnap = (accuracyM != null && accuracyM > 25) ? 100.0 : 70.0;
    final softSnap = (accuracyM != null && accuracyM > 25) ? 170.0 : 130.0;

    // Ищем вперёд от текущего прогресса (−30 м), не скачем назад по параллели.
    final searchFromM = (_displayM - 30).clamp(0.0, _routeLen);
    // Сначала окно рядом с позой: петля/параллельный участок дальше по
    // маршруту не должен «перетянуть» стрелку вперёд.
    final ahead = math.max(_predM, _displayM) +
        math.max(180.0, _speedMps * 12 + 100);
    final near = _matchRange(
      lat: lat,
      lon: lon,
      courseDeg: courseDeg,
      maxSnap: maxSnap,
      softSnap: softSnap,
      fromM: searchFromM,
      toM: ahead,
    );
    if (near.ok || ahead >= _routeLen) return near;
    final far = _matchRange(
      lat: lat,
      lon: lon,
      courseDeg: courseDeg,
      maxSnap: maxSnap,
      softSnap: softSnap,
      fromM: searchFromM,
      toM: _routeLen,
    );
    return far.ok ? far : near;
  }

  ({bool ok, double progressM, double bearingDeg, double distM}) _matchRange({
    required double lat,
    required double lon,
    required double? courseDeg,
    required double maxSnap,
    required double softSnap,
    required double fromM,
    required double toM,
    double allowRewindM = 25,
  }) {
    final startIdx = _segAt(fromM);

    var bestDist = double.infinity;
    var bestProgress = _displayM;
    var bestBearing = _bearing;
    var bestAligned = false;

    for (var i = startIdx; i < _route.length - 1; i++) {
      if (_cum[i] > toM) break;
      final a = _route[i];
      final b = _route[i + 1];
      final hit = _project(lat, lon, a.lat, a.lon, b.lat, b.lon);
      // Заведомо далёкий сегмент — без тригонометрии курса.
      if (hit.distM > softSnap + 20 && hit.distM >= bestDist) continue;
      final routeBr = DriveCamera.bearingDeg(a.lat, a.lon, b.lat, b.lon);
      var aligned = true;
      if (courseDeg != null) {
        final d = _bearingDelta(courseDeg, routeBr).abs();
        aligned = d <= 85;
        // Обратный курс на соседней полосе — штраф, но не выкидываем ближние.
        if (d > 150 && hit.distM > 35) continue;
      }
      final penalty = aligned ? 0.0 : 12.0;
      final score = hit.distM + penalty;
      // Не уезжаем назад больше чем на [allowRewindM] по ленте.
      final progress = _cum[i] + hit.t * (_cum[i + 1] - _cum[i]);
      if (progress + allowRewindM < _displayM) continue;
      if (score < bestDist) {
        bestDist = score;
        bestProgress = progress;
        bestBearing = routeBr;
        bestAligned = aligned || courseDeg == null;
      }
    }

    if (!bestDist.isFinite) {
      return (
        ok: false,
        progressM: _displayM,
        bearingDeg: _bearing,
        distM: bestDist,
      );
    }
    // Дальше soft-коридора — действительно съехали (не «дом у улицы»).
    if (bestDist > softSnap) {
      return (
        ok: false,
        progressM: bestProgress.clamp(0.0, _routeLen),
        bearingDeg: bestBearing,
        distM: bestDist,
      );
    }
    // В soft-зоне держим стрелку на асфальте, даже если GPS ушёл во двор.
    if (bestDist > maxSnap) {
      return (
        ok: true,
        progressM: bestProgress.clamp(0.0, _routeLen),
        bearingDeg: bestBearing,
        distM: bestDist,
      );
    }
    // После съезда проще вернуться на линию: курс GPS часто шумит.
    final rejoinOk = _offRoute
        ? (bestAligned || bestDist < 48)
        : (bestAligned || bestDist < 28);
    return (
      ok: rejoinOk || bestDist <= maxSnap,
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

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
