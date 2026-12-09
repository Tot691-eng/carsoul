import 'dart:math' as math;

import 'drive_camera.dart';

/// Поза камеры карты (движок-независимо).
class NavCameraPose {
  const NavCameraPose({
    required this.lat,
    required this.lon,
    required this.zoom,
    required this.azimuth,
    required this.tilt,
  });

  final double lat;
  final double lon;
  final double zoom;
  final double azimuth;
  final double tilt;

  /// Заметно ли отличие на экране (чтобы не слать одинаковые кадры).
  bool closeTo(NavCameraPose o) =>
      (lat - o.lat).abs() < 2e-8 &&
      (lon - o.lon).abs() < 2e-8 &&
      (zoom - o.zoom).abs() < 5e-4 &&
      NavFollowCamera.arc(azimuth, o.azimuth).abs() < 0.02 &&
      (tilt - o.tilt).abs() < 0.02;
}

/// Камера ведения: считает позу на каждый кадр из позы стрелки.
///
/// Зум и наклон доезжают плавно, вход в ведение — подлёт от текущей камеры,
/// стрелка держится в одной точке экрана ниже центра (точка «впереди»
/// вдоль азимута камеры, длина подстраивается по замеру с карты).
class NavFollowCamera {
  double _zoom = 17;
  double _tilt = 0;
  bool _engaged = false;
  NavCameraPose? _last;

  NavCameraPose? _blendFrom;
  double _blendT = 0;
  double _blendDur = 0;

  double _aheadScale = 1;
  double _aheadScaleTarget = 1;

  /// Ручная поправка зума (кнопки +/−) поверх зума по скорости.
  double zoomBias = 0;

  bool get engaged => _engaged;
  bool get blending => _blendFrom != null;
  NavCameraPose? get lastPose => _last;
  double get aheadScale => _aheadScale;

  /// Ещё есть что доанимировать, даже если стрелка стоит.
  bool get animating => blending || _easing;
  bool _easing = false;

  /// Ведение отпущено (жест, выход из 3D): следующий вход начнётся с подлёта.
  void release() {
    _engaged = false;
    _blendFrom = null;
    _last = null;
    _easing = false;
    _steady = false;
    _flatZoom = null;
  }

  /// Позу камеры узнать не удалось — встаём на ведение без подлёта.
  void engageNow() {
    _blendFrom = null;
    _engaged = true;
    _snapNext = true;
  }

  /// Плавный подлёт от позы [from] к позе ведения.
  void beginBlend(NavCameraPose from, {double? seconds}) {
    _engaged = true;
    _blendFrom = from;
    _blendT = 0;
    _blendDur = seconds ?? 0.9;
    _snapNext = true;
  }

  /// Смена режима на ходу (ручной поворот ↔ авто): без рывка от последней позы.
  void blendFromLast({double seconds = 0.45}) {
    final last = _last;
    if (!_engaged || last == null) return;
    _blendFrom = last;
    _blendT = 0;
    _blendDur = seconds;
  }

  bool _snapNext = false;
  double _anchor = 0;
  double _lastBearingIn = 0;
  double? _flatZoom;

  /// Текущая (сглаженная) точка стрелки, px ниже центра вида.
  double get anchorPx => _anchor;

  /// Зум/наклон/точка стрелки доехали — замер с карты можно сравнивать.
  bool get steady => !blending && _steady;
  bool _steady = false;

  /// [flat] — 2D: зум не зависит от скорости (держим тот, что был у карты).
  NavCameraPose update({
    required double dt,
    required double lat,
    required double lon,
    required double bearingDeg,
    required double speedMps,
    required double targetTilt,
    required double anchorBelowCenterPx,
    bool flat = false,
    double tiltTau = 0.4,
  }) {
    final step = dt.isFinite ? dt.clamp(0.0, 0.1) : 0.0;
    if (!flat) {
      _flatZoom = null;
    } else {
      _flatZoom ??= (_blendFrom?.zoom ?? (_engaged ? _zoom : 16.5))
          .clamp(15.0, 19.0);
    }
    final wantZoom = ((_flatZoom ??
                DriveCamera.zoomForKmhSmooth(speedMps * 3.6)) +
            zoomBias)
        .clamp(3.0, 20.0);
    if (!_engaged || _snapNext) {
      // Во время подлёта цель — сразу конечная: blend сам сгладит.
      _zoom = wantZoom;
      _tilt = targetTilt;
      _anchor = anchorBelowCenterPx;
      _engaged = true;
      _snapNext = false;
    } else {
      // Резкая смена курса (север, сброс позы) — доворот, а не скачок.
      if (!blending && arc(_lastBearingIn, bearingDeg).abs() > 25) {
        blendFromLast();
      }
      _zoom += (wantZoom - _zoom) * (1 - math.exp(-step / 1.4));
      _tilt += (targetTilt - _tilt) * (1 - math.exp(-step / tiltTau));
      _anchor +=
          (anchorBelowCenterPx - _anchor) * (1 - math.exp(-step / 0.3));
      if ((wantZoom - _zoom).abs() < 1e-3) _zoom = wantZoom;
      if ((targetTilt - _tilt).abs() < 0.02) _tilt = targetTilt;
      if ((anchorBelowCenterPx - _anchor).abs() < 0.3) {
        _anchor = anchorBelowCenterPx;
      }
    }
    _lastBearingIn = bearingDeg;
    _aheadScale +=
        (_aheadScaleTarget - _aheadScale) * (1 - math.exp(-step / 0.5));
    _steady = (wantZoom - _zoom).abs() <= 1e-3 &&
        (targetTilt - _tilt).abs() <= 0.02 &&
        (anchorBelowCenterPx - _anchor).abs() <= 0.3;
    _easing = !_steady || (_aheadScaleTarget - _aheadScale).abs() > 0.004;

    final ahead = aheadMeters(
      belowCenterPx: _anchor,
      zoom: _zoom,
      lat: lat,
      tiltDeg: _tilt,
      scale: _aheadScale,
    );
    final look = ahead.abs() < 0.05
        ? (lat: lat, lon: lon)
        : DriveCamera.lookAhead(
            lat: lat,
            lon: lon,
            bearingDeg: ahead >= 0 ? bearingDeg : bearingDeg + 180,
            meters: ahead.abs(),
          );
    var pose = NavCameraPose(
      lat: look.lat,
      lon: look.lon,
      zoom: _zoom,
      azimuth: (bearingDeg % 360 + 360) % 360,
      tilt: _tilt,
    );

    final from = _blendFrom;
    if (from != null) {
      _blendT += step;
      final u = _blendDur <= 0 ? 1.0 : (_blendT / _blendDur).clamp(0.0, 1.0);
      if (u >= 1) {
        _blendFrom = null;
      } else {
        pose = blendPose(from, pose, u);
      }
    }
    _last = pose;
    return pose;
  }

  /// Поза на доле [u] (0..1) подлёта от [from] к [to].
  static NavCameraPose blendPose(NavCameraPose from, NavCameraPose to, double u) {
    final t = u.clamp(0.0, 1.0);
    // smootherstep: мягкий старт и мягкая посадка на стрелку.
    final e = t * t * t * (t * (t * 6 - 15) + 10);
    // Подлёт с приближением: центр доезжает раньше зума, иначе у земли
    // остаток пути пролетал бы по экрану рывком.
    final dz = (to.zoom - from.zoom).clamp(0.0, 6.0);
    final ep = 1 - math.pow(1 - e, 1 + dz * 0.5).toDouble();
    return NavCameraPose(
      lat: from.lat + (to.lat - from.lat) * ep,
      lon: from.lon + (to.lon - from.lon) * ep,
      zoom: from.zoom + (to.zoom - from.zoom) * e,
      azimuth:
          ((from.azimuth + arc(from.azimuth, to.azimuth) * e) % 360 + 360) %
              360,
      tilt: from.tilt + (to.tilt - from.tilt) * e,
    );
  }

  /// Замер с карты: где стрелка реально оказалась относительно центра кадра.
  /// Подстраивает длину выноса, чтобы она встала в заданную точку экрана.
  void calibrate({
    required double measuredBelowCenterPx,
    required double wantedBelowCenterPx,
  }) {
    if (blending) return;
    final want = wantedBelowCenterPx;
    final got = measuredBelowCenterPx;
    if (!want.isFinite || !got.isFinite) return;
    if (want.abs() < 12 || got.abs() < 6) return;
    if ((want > 0) != (got > 0)) return;
    final ratio = (want / got).clamp(0.5, 2.0);
    // Неполный шаг: проекция нелинейна, полный шаг раскачал бы камеру.
    _aheadScaleTarget =
        (_aheadScale * math.pow(ratio, 0.7)).clamp(0.15, 8.0).toDouble();
  }

  /// Вынос точки камеры вперёд, м (знак — вперёд/назад по азимуту).
  static double aheadMeters({
    required double belowCenterPx,
    required double zoom,
    required double lat,
    required double tiltDeg,
    double scale = 1,
  }) {
    final metresPerPixel =
        156543.03392 * math.cos(lat * math.pi / 180.0) / math.pow(2.0, zoom);
    // Наклон сжимает землю по вертикали кадра.
    final cosTilt = math.max(0.35, math.cos(tiltDeg * math.pi / 180.0));
    return (belowCenterPx * metresPerPixel / cosTilt * scale)
        .clamp(-4000.0, 4000.0);
  }

  /// Точка экрана для стрелки: px ниже центра вида (может быть < 0,
  /// если нижние панели закрывают больше половины карты).
  static double anchorBelowCenter({
    required double viewHeight,
    required double bottomChrome,
    double fromBottomFraction = 0.27,
    double gapAboveChrome = 96,
  }) {
    final h = viewHeight < 80 ? 640.0 : viewHeight;
    final fromBottom = math.max(
      h * fromBottomFraction,
      bottomChrome + gapAboveChrome,
    ).clamp(0.0, h * 0.62);
    return h / 2 - fromBottom;
  }

  /// Кратчайшая дуга from → to, градусы (−180..180].
  static double arc(double from, double to) {
    var d = (to - from) % 360.0;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }
}
