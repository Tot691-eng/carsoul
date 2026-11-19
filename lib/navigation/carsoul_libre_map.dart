import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import 'carsoul_map_style.dart';
import 'drive_camera.dart';
import 'map_camera_bridge.dart';
import 'navigation_motion.dart';
import 'route_plan.dart';
import 'route_traffic_colors.dart';
import 'vehicle_position.dart';

/// Линия маршрута/трека на 3D-карте.
class CarsoulMapTrack {
  const CarsoulMapTrack({
    required this.points,
    required this.color,
    this.width = 5,
  });

  /// Пары (lat, lon).
  final List<({double lat, double lon})> points;
  final Color color;
  final double width;

  String get _hex {
    final v = color.toARGB32() & 0xFFFFFF;
    return '#${v.toRadixString(16).padLeft(6, '0')}';
  }

  List<ml.LatLng> get _latLngs => [
        for (final p in points) ml.LatLng(p.lat, p.lon),
      ];
}

/// 3D-режим существующей карты. Яндекс и OSM этим виджетом не заменяются навсегда.
class CarsoulLibreMap extends StatefulWidget {
  const CarsoulLibreMap({
    super.key,
    required this.choice,
    required this.follow,
    required this.onUserMoved,
    required this.onLeave,
    this.mapActive = true,
    this.tracks = const [],
    this.chaseRoute = const [],
    this.followEpoch = 0,
    this.onLongPressAt,
    this.navigationMotion,
    this.navigationPlan,
    this.cameraBridge,
    this.manualBearingDeg,
    this.manualTiltDeg,
  });

  final VehiclePositionChoice choice;
  final bool follow;

  /// Вкладка карты видима — иначе пауза smooth-ticker (IndexedStack keep-alive).
  final bool mapActive;
  final VoidCallback onUserMoved;
  final VoidCallback onLeave;
  final List<CarsoulMapTrack> tracks;

  /// Выбранный маршрут навигации (lat/lon) — курс камеры «за спиной» по ленте.
  final List<({double lat, double lon})> chaseRoute;

  /// Инкремент с кнопки «К машине» — принудительный snap к авто.
  final int followEpoch;

  /// Долгое нажатие — как на 2D (маршрут / место).
  final void Function(double lat, double lon)? onLongPressAt;

  /// Общая map-matched поза: стрелка без второго сглаживания поверх GPS.
  final NavigationMotion? navigationMotion;

  /// Активный план — лента режется на каждом тике motion (синхронно со стрелкой).
  final RoutePlan? navigationPlan;

  final MapCameraBridge? cameraBridge;

  /// Ручной bearing/tilt с Camera Control Orb (null = авто chase-cam).
  final double? manualBearingDeg;
  final double? manualTiltDeg;

  @override
  State<CarsoulLibreMap> createState() => _CarsoulLibreMapState();
}

class _CarsoulLibreMapState extends State<CarsoulLibreMap>
    with SingleTickerProviderStateMixin {
  static const _arrowImage = 'carsoul_nav_arrow';
  static const _phoneImage = 'carsoul_phone';
  /// Полужизнь сглаживания позиции стрелки (сек) — без рывков GPS.
  static const double _smoothHalfLifeSec = 0.34;
  /// Ниже этого скорости (м/с) курс не крутим — шум GPS на месте.
  static const double _minCourseSpeedMps = 1.1;

  final _style = CarsoulMapStyle.build(VectorMapSource.temporaryOpenFreeMap);
  ml.MapLibreMapController? _controller;
  ml.Symbol? _arrow;
  ml.Symbol? _phone;
  final List<ml.Line> _trackLines = [];
  final List<ml.Line> _navRibbonLines = [];
  bool _styleReady = false;
  bool _tilesFailed = false;
  bool _moving = false;
  bool _programmatic = false;
  bool _paintingMarkers = false;
  bool _markersAgain = false;
  bool _paintingTracks = false;
  bool _paintingNavRibbon = false;
  bool _navRibbonAgain = false;
  double _lastRibbonProgressM = -1;
  bool _followQueued = false;
  bool _followSnapQueued = false;
  /// Пользовательский зум (pinch) — follow его не затирает, только «К машине».
  double? _userZoom;
  bool _gestureActive = false;
  /// Локальный отцеп follow до следующего followEpoch («К машине»).
  bool _locallyDetached = false;
  /// Цель последней programmatic-камеры — ловим ручной pan даже во время animate.
  ml.LatLng? _expectedLook;
  /// Пока >0, idle/move от animateCamera не считаем жестом пользователя.
  int _programmaticDepth = 0;
  Timer? _tracksDebounce;
  static const _tracksMinInterval = Duration(milliseconds: 400);
  String _tracksSig = '';
  Timer? _tilesWatch;
  Ticker? _smoothTicker;
  Duration _lastTick = Duration.zero;
  Duration _lastFollowPush = Duration.zero;
  Duration _lastMarkersPush = Duration.zero;
  Timer? _markersFlushTimer;
  static const _markersMinInterval = Duration(milliseconds: 100);
  static const _followMinInterval = Duration(milliseconds: 320);
  double _bearing = 0;
  double? _dispLat;
  double? _dispLon;
  double? _dispBearing;
  double? _tgtLat;
  double? _tgtLon;
  double? _tgtBearing;

  @override
  void initState() {
    super.initState();
    _tilesWatch = Timer(const Duration(seconds: 12), () {
      if (!mounted || _styleReady) return;
      setState(() => _tilesFailed = true);
    });
    widget.navigationMotion?.addListener(_onNavMotion);
    _bindCameraBridge();
    _smoothTicker = createTicker(_onSmoothTick);
    _syncSmoothTicker();
    _captureTarget(snap: true);
  }

  void _syncSmoothTicker() {
    final t = _smoothTicker;
    if (t == null) return;
    if (widget.mapActive) {
      if (!t.isActive) t.start();
    } else if (t.isActive) {
      t.stop();
    }
  }

  void _bindCameraBridge() {
    final b = widget.cameraBridge;
    if (b == null) return;
    b.zoomBy = _zoomBy;
    b.nudgePose = _nudgePose;
    b.resetDrivePose = _resetDrivePose;
    b.resetNorth = _resetNorth;
    b.currentZoom = () => _controller?.cameraPosition?.zoom ?? _userZoom;
    b.currentBearing = () =>
        widget.manualBearingDeg ??
        _controller?.cameraPosition?.bearing ??
        _bearing;
    b.currentTilt = () =>
        widget.manualTiltDeg ??
        _controller?.cameraPosition?.tilt ??
        DriveCamera.tiltDeg;
  }

  Future<void> _resetNorth() async {
    final c = _controller;
    if (c == null || !_styleReady) return;
    final cam = c.cameraPosition;
    if (cam == null) return;
    _beginProgrammatic();
    try {
      await c.animateCamera(
        ml.CameraUpdate.newCameraPosition(
          ml.CameraPosition(
            target: cam.target,
            zoom: cam.zoom,
            bearing: 0,
            tilt: cam.tilt,
          ),
        ),
        duration: const Duration(milliseconds: 280),
      );
    } catch (_) {}
  }

  Future<void> _zoomBy(double delta) async {
    final c = _controller;
    if (c == null || !_styleReady) return;
    final cam = c.cameraPosition;
    if (cam == null) return;
    final next = (cam.zoom + delta).clamp(3.0, 20.0);
    _userZoom = next;
    _beginProgrammatic();
    try {
      await c.animateCamera(
        ml.CameraUpdate.zoomTo(next),
        duration: const Duration(milliseconds: 220),
      );
    } catch (_) {}
  }

  Future<void> _nudgePose({
    double bearingDelta = 0,
    double tiltDelta = 0,
  }) async {
    final c = _controller;
    if (c == null || !_styleReady) return;
    final cam = c.cameraPosition;
    if (cam == null) return;
    final bearing = ((cam.bearing + bearingDelta) % 360 + 360) % 360;
    final tilt = (cam.tilt + tiltDelta).clamp(0.0, 85.0);
    _beginProgrammatic();
    try {
      await c.moveCamera(
        ml.CameraUpdate.newCameraPosition(
          ml.CameraPosition(
            target: cam.target,
            zoom: cam.zoom,
            bearing: bearing,
            tilt: tilt,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> _resetDrivePose() async {
    _userZoom = null;
    await _follow(snap: true);
  }

  @override
  void didUpdateWidget(CarsoulLibreMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mapActive != widget.mapActive) {
      _syncSmoothTicker();
    }
    if (oldWidget.cameraBridge != widget.cameraBridge) {
      oldWidget.cameraBridge?.clear();
      _bindCameraBridge();
    }
    if (oldWidget.navigationMotion != widget.navigationMotion) {
      oldWidget.navigationMotion?.removeListener(_onNavMotion);
      widget.navigationMotion?.addListener(_onNavMotion);
    }
    final planChanged = RouteTrafficColors.fingerprint(oldWidget.navigationPlan) !=
        RouteTrafficColors.fingerprint(widget.navigationPlan);
    if (planChanged) {
      // Сброс gate по progress — иначе смена альтернативы не перерисовывает ленту.
      _lastRibbonProgressM = -1;
      if (widget.navigationPlan == null) {
        unawaited(_clearNavRibbon());
      } else {
        unawaited(_syncNavRibbonLive(force: true));
      }
    }
    final focusAsked = widget.followEpoch != oldWidget.followEpoch;
    final chaseAppeared = oldWidget.chaseRoute.length < 2 &&
        widget.chaseRoute.length >= 2;
    _captureTarget(snap: focusAsked || chaseAppeared);
    if (!_styleReady) return;
    final tracksChanged = _signature(widget.tracks) != _tracksSig;
    if (tracksChanged) {
      _scheduleSyncTracks(fit: !widget.follow);
    }
    final followOn = widget.follow && !oldWidget.follow;
    if (focusAsked || followOn) {
      // «К машине» / повторное включение follow — снова chase-cam.
      if (focusAsked) _userZoom = null;
      _gestureActive = false;
      _locallyDetached = false;
    }
    if (widget.follow &&
        !_locallyDetached &&
        (focusAsked || followOn || chaseAppeared)) {
      // «К машине» / появление маршрута — snap: камера сразу за спиной.
      _moving = false;
      _followQueued = false;
      unawaited(_follow(snap: true));
    } else if (widget.follow && !_locallyDetached && !_gestureActive) {
      unawaited(_follow());
    } else if (!widget.follow && tracksChanged) {
      // Не fit при каждом trim во время поездки — только маркеры.
      unawaited(_markers());
    } else if (!widget.follow) {
      unawaited(_markers());
    }
  }

  @override
  void dispose() {
    widget.navigationMotion?.removeListener(_onNavMotion);
    if (identical(widget.cameraBridge?.zoomBy, _zoomBy)) {
      widget.cameraBridge?.clear();
    }
    _tilesWatch?.cancel();
    _tracksDebounce?.cancel();
    _markersFlushTimer?.cancel();
    _smoothTicker?.dispose();
    super.dispose();
  }

  /// Поза уже на ленте — не накладываем второй фильтр GPS→arrow.
  void _onNavMotion() {
    final motion = widget.navigationMotion;
    final fix = motion?.displayFix;
    if (!mounted || motion == null || fix == null || !motion.hasPose) return;
    _dispLat = fix.lat;
    _dispLon = fix.lon;
    _tgtLat = fix.lat;
    _tgtLon = fix.lon;
    if (fix.courseDeg != null) {
      _dispBearing = fix.courseDeg;
      _tgtBearing = fix.courseDeg;
      _bearing = fix.courseDeg!;
    }
    _requestMarkers(elapsed: _lastTick);
    // Лента «съедается» на том же тике, что и стрелка.
    unawaited(_syncNavRibbonLive());
    if (widget.follow &&
        !_locallyDetached &&
        !_moving &&
        !_gestureActive &&
        (_lastTick - _lastFollowPush) >= _followMinInterval) {
      _lastFollowPush = _lastTick;
      unawaited(_follow());
    }
  }

  Future<void> _clearNavRibbon() async {
    final c = _controller;
    for (final line in _navRibbonLines) {
      try {
        if (c != null) await c.removeLine(line);
      } catch (_) {}
    }
    _navRibbonLines.clear();
    _lastRibbonProgressM = -1;
  }

  Future<void> _syncNavRibbonLive({bool force = false}) async {
    final c = _controller;
    final plan = widget.navigationPlan;
    final motion = widget.navigationMotion;
    if (c == null || !_styleReady || plan == null || motion == null) {
      await _clearNavRibbon();
      return;
    }
    if (!motion.hasPose) return;
    final fix = motion.displayFix;
    if (fix == null) return;
    final progress = motion.progressMeters;
    // Не чаще ~0.4 м — иначе flood updateLine.
    if (!force &&
        _lastRibbonProgressM >= 0 &&
        (progress - _lastRibbonProgressM).abs() < 0.4 &&
        _navRibbonLines.isNotEmpty) {
      return;
    }
    if (_paintingNavRibbon) {
      _navRibbonAgain = true;
      return;
    }
    _paintingNavRibbon = true;
    try {
      do {
        _navRibbonAgain = false;
        // fraction motion + pin displayFix: лента без хвоста, старт у стрелки.
        final segments = RouteTrafficColors.coloredSegments(
          plan,
          trimFraction: motion.progressFraction,
          pinStartLat: fix.lat,
          pinStartLon: fix.lon,
          softBlends: true,
          smoothIterations: 1,
          blendSteps: 12,
        );
        final tracks = <CarsoulMapTrack>[];
        final casingPts = <({double lat, double lon})>[];
        for (final seg in segments) {
          for (final p in seg.points) {
            if (casingPts.isEmpty ||
                (casingPts.last.lat - p.lat).abs() > 1e-9 ||
                (casingPts.last.lon - p.lon).abs() > 1e-9) {
              casingPts.add(p);
            }
          }
        }
        // Те же ширины, что у статического 3D-трека.
        const casingW = 10.5;
        const routeW = 7.5;
        if (casingPts.length >= 2) {
          tracks.add(
            CarsoulMapTrack(
              points: casingPts,
              color: RouteTrafficColors.casing,
              width: casingW,
            ),
          );
        }
        for (final seg in segments) {
          if (seg.points.length < 2) continue;
          tracks.add(
            CarsoulMapTrack(
              points: seg.points,
              color: seg.color,
              width: routeW,
            ),
          );
        }
        var updatedInPlace = false;
        if (_navRibbonLines.length == tracks.length && tracks.isNotEmpty) {
          updatedInPlace = true;
          for (var i = 0; i < tracks.length; i++) {
            try {
              await c.updateLine(
                _navRibbonLines[i],
                ml.LineOptions(
                  geometry: tracks[i]._latLngs,
                  lineColor: tracks[i]._hex,
                  lineWidth: tracks[i].width,
                ),
              );
            } catch (_) {
              updatedInPlace = false;
              break;
            }
          }
        }
        if (!updatedInPlace) {
          for (final line in _navRibbonLines) {
            try {
              await c.removeLine(line);
            } catch (_) {}
          }
          _navRibbonLines.clear();
          for (final track in tracks) {
            try {
              final line = await c.addLine(
                ml.LineOptions(
                  geometry: track._latLngs,
                  lineColor: track._hex,
                  lineWidth: track.width,
                  lineOpacity: 0.98,
                  lineJoin: 'bevel',
                  lineBlur: 1.15,
                ),
              );
              _navRibbonLines.add(line);
            } catch (_) {}
          }
        }
        _lastRibbonProgressM = progress;
      } while (_navRibbonAgain);
    } catch (_) {
      _navRibbonLines.clear();
    } finally {
      _paintingNavRibbon = false;
    }
  }

  void _requestMarkers({Duration elapsed = Duration.zero}) {
    final since = elapsed == Duration.zero
        ? _markersMinInterval
        : elapsed - _lastMarkersPush;
    if (since >= _markersMinInterval) {
      _markersFlushTimer?.cancel();
      _lastMarkersPush = elapsed == Duration.zero
          ? _lastTick + _markersMinInterval
          : elapsed;
      unawaited(_markers());
      return;
    }
    if (_markersFlushTimer?.isActive == true) return;
    final wait = _markersMinInterval - since;
    _markersFlushTimer = Timer(wait, () {
      if (!mounted) return;
      _lastMarkersPush = _lastTick;
      unawaited(_markers());
    });
  }

  void _scheduleSyncTracks({bool fit = false}) {
    if (fit) {
      _tracksDebounce?.cancel();
      unawaited(_syncTracks(fit: true));
      return;
    }
    _tracksDebounce?.cancel();
    _tracksDebounce = Timer(_tracksMinInterval, () {
      if (!mounted) return;
      unawaited(_syncTracks());
    });
  }

  void _captureTarget({bool snap = false}) {
    final guide = widget.choice.guidance ?? widget.choice.car;
    if (guide == null) {
      _tgtLat = null;
      _tgtLon = null;
      _tgtBearing = null;
      if (snap) {
        _dispLat = null;
        _dispLon = null;
        _dispBearing = null;
      }
      return;
    }
    _tgtLat = guide.lat;
    _tgtLon = guide.lon;
    final speed = guide.speedMps ?? 0;
    final holdCourse = !snap &&
        speed < _minCourseSpeedMps &&
        (_dispBearing != null || _tgtBearing != null);
    final resolved = holdCourse
        ? (_dispBearing ?? _tgtBearing ?? _bearing)
        : _resolveBearing(
            lat: guide.lat,
            lon: guide.lon,
            courseDeg: guide.courseDeg,
          );
    _tgtBearing = resolved;
    _bearing = resolved;
    if (snap || _dispLat == null || _dispLon == null) {
      _dispLat = guide.lat;
      _dispLon = guide.lon;
      _dispBearing = resolved;
    }
  }

  /// Приоритет: курс вдоль маршрута (chase-cam) → GPS course → прошлый bearing.
  double _resolveBearing({
    required double lat,
    required double lon,
    double? courseDeg,
  }) {
    final alongRoute = DriveCamera.routeForwardBearing(
      route: widget.chaseRoute,
      lat: lat,
      lon: lon,
    );
    if (alongRoute != null) {
      if (courseDeg == null) return alongRoute;
      // Устаревший course «вбок» от ленты — держим камеру по маршруту.
      final delta = _bearingDelta(courseDeg, alongRoute).abs();
      if (delta > 28) return alongRoute;
      // Мягко тянем к маршруту, чтобы стрелка и лента совпадали.
      return (courseDeg + _bearingDelta(courseDeg, alongRoute) * 0.65 + 360) %
          360;
    }
    if (courseDeg != null) return courseDeg;
    return _tgtBearing ?? _bearing;
  }

  void _onSmoothTick(Duration elapsed) {
    if (!widget.mapActive || !_styleReady || !mounted) {
      _lastTick = elapsed;
      return;
    }
    final dtMs = (elapsed - _lastTick).inMilliseconds;
    _lastTick = elapsed;
    if (dtMs <= 0 || dtMs > 250) return;
    // Во время навигации поза идёт из NavigationMotion — ticker только follow.
    if (widget.navigationMotion?.hasPose == true) {
      if (widget.follow &&
          !_locallyDetached &&
          !_moving &&
          !_gestureActive &&
          (elapsed - _lastFollowPush) >= _followMinInterval) {
        _lastFollowPush = elapsed;
        unawaited(_follow());
      }
      return;
    }
    final tgtLat = _tgtLat;
    final tgtLon = _tgtLon;
    if (tgtLat == null || tgtLon == null) return;

    final dt = dtMs / 1000.0;
    // На высокой скорости чуть быстрее догоняем GPS, на низкой — мягче.
    final speed = _vehicle?.speedMps ?? 0;
    final halfLife = speed > 12
        ? 0.22
        : speed > 4
            ? _smoothHalfLifeSec
            : 0.42;
    final alpha = 1.0 - math.exp(-dt / halfLife);
    final dLat = _dispLat ?? tgtLat;
    final dLon = _dispLon ?? tgtLon;
    final nLat = dLat + (tgtLat - dLat) * alpha;
    final nLon = dLon + (tgtLon - dLon) * alpha;
    final moved =
        (nLat - dLat).abs() > 1e-9 || (nLon - dLon).abs() > 1e-9;

    var bearingChanged = false;
    final tgtBr = _tgtBearing;
    if (tgtBr != null) {
      final cur = _dispBearing ?? tgtBr;
      final delta = _bearingDelta(cur, tgtBr);
      if (delta.abs() > 0.05) {
        _dispBearing = (cur + delta * alpha + 360.0) % 360.0;
        _bearing = _dispBearing!;
        bearingChanged = true;
      }
    }

    if (moved || bearingChanged) {
      _dispLat = nLat;
      _dispLon = nLon;
      // Не чаще ~10 FPS — platform channel updateSymbol на каждый кадр греет CPU/GPU.
      _requestMarkers(elapsed: elapsed);
    }
    // Камера следует за сглаженной стрелкой, а не только за редкими GPS-тиками.
    // После ручного pan/rotate follow молчит до «К машине».
    if (widget.follow &&
        !_locallyDetached &&
        !_moving &&
        !_gestureActive &&
        (elapsed - _lastFollowPush) >= _followMinInterval) {
      _lastFollowPush = elapsed;
      unawaited(_follow());
    }
  }

  static double _bearingDelta(double from, double to) {
    var d = (to - from) % 360.0;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }

  Future<void> _onStyle() async {
    _tilesWatch?.cancel();
    if (!mounted) return;
    setState(() {
      _styleReady = true;
      _tilesFailed = false;
    });
    _arrow = null;
    _phone = null;
    _trackLines.clear();
    _navRibbonLines.clear();
    _tracksSig = '';
    _lastRibbonProgressM = -1;
    _captureTarget(snap: true);
    await _paintImages();
    await _syncTracks(fit: !widget.follow);
    await _syncNavRibbonLive();
    if (widget.follow) {
      await _follow(snap: true);
    } else {
      await _markers();
    }
  }

  Future<void> _paintImages() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.addImage(_arrowImage, await _arrowPng());
      await c.addImage(_phoneImage, await _dot(const Color(0xFF2457C5)));
      await c.symbolManager?.setIconAllowOverlap(true);
      await c.symbolManager?.setIconIgnorePlacement(true);
    } catch (_) {}
  }

  static Future<Uint8List> _dot(Color color) async {
    const size = 64.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      22,
      Paint()..color = color,
    );
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      22,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  /// Грубее, чем каждая GPS-точка: меньше полной перерисовки линий.
  static String _signature(List<CarsoulMapTrack> tracks) {
    final b = StringBuffer();
    for (final t in tracks) {
      b.write('${t.points.length}:${t.color.toARGB32()}:${t.width};');
      if (t.points.isNotEmpty) {
        final a = t.points.first;
        final z = t.points.last;
        b.write(
          '${a.lat.toStringAsFixed(5)},${a.lon.toStringAsFixed(5)}->'
          '${z.lat.toStringAsFixed(5)},${z.lon.toStringAsFixed(5)};',
        );
      }
    }
    return b.toString();
  }

  Future<void> _syncTracks({bool fit = false}) async {
    final c = _controller;
    if (c == null || !_styleReady) return;
    if (_paintingTracks) return;
    final sig = _signature(widget.tracks);
    if (!fit && sig == _tracksSig) return;
    _paintingTracks = true;
    try {
      for (final line in _trackLines) {
        try {
          await c.removeLine(line);
        } catch (_) {}
      }
      _trackLines.clear();
      for (final track in widget.tracks) {
        if (track.points.length < 2) continue;
        try {
          final line = await c.addLine(
            ml.LineOptions(
              geometry: track._latLngs,
              lineColor: track._hex,
              lineWidth: track.width,
              lineOpacity: 0.98,
              // bevel + лёгкий blur — без «бусин» round-join на стыках цвета.
              lineJoin: 'bevel',
              lineBlur: 1.15,
            ),
          );
          _trackLines.add(line);
        } catch (_) {}
      }
      _tracksSig = sig;
      if (fit) await _fitTracks();
    } finally {
      _paintingTracks = false;
    }
  }

  Future<void> _fitTracks() async {
    final c = _controller;
    if (c == null || !_styleReady) return;
    final pts = <ml.LatLng>[
      for (final t in widget.tracks)
        if (t.points.length >= 2) ...t._latLngs,
    ];
    if (pts.isEmpty) return;
    double west = pts.first.longitude;
    double east = pts.first.longitude;
    double south = pts.first.latitude;
    double north = pts.first.latitude;
    for (final p in pts) {
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
    }
    _beginProgrammatic();
    _moving = true;
    try {
      if ((east - west).abs() < 0.00005 && (north - south).abs() < 0.00005) {
        await c.animateCamera(
          ml.CameraUpdate.newCameraPosition(
            ml.CameraPosition(
              target: pts.first,
              zoom: 15,
              tilt: 0,
              bearing: 0,
            ),
          ),
          duration: const Duration(milliseconds: 500),
        );
      } else {
        await c.animateCamera(
          ml.CameraUpdate.newLatLngBounds(
            ml.LatLngBounds(
              southwest: ml.LatLng(south, west),
              northeast: ml.LatLng(north, east),
            ),
            left: 48,
            top: 120,
            right: 72,
            bottom: 96,
          ),
          duration: const Duration(milliseconds: 550),
        );
      }
    } catch (_) {
    } finally {
      _moving = false;
    }
  }

  void _beginProgrammatic() {
    _programmaticDepth++;
    _programmatic = true;
    _gestureActive = false;
  }

  void _detachFollow() {
    _gestureActive = true;
    _followQueued = false;
    _followSnapQueued = false;
    final z = _controller?.cameraPosition?.zoom;
    if (z != null) _userZoom = z;
    if (_locallyDetached) return;
    _locallyDetached = true;
    widget.onUserMoved();
  }

  Future<void> _follow({bool snap = false}) async {
    final c = _controller;
    final guide = widget.choice.guidance ?? widget.choice.car;
    if (c == null || guide == null || !widget.follow) return;
    if (_locallyDetached && !snap) return;
    if (_gestureActive && !snap) return;
    if (snap) _locallyDetached = false;
    if (_moving) {
      _followQueued = true;
      _followSnapQueued = _followSnapQueued || snap;
      return;
    }
    final lat = snap ? guide.lat : (_dispLat ?? guide.lat);
    final lon = snap ? guide.lon : (_dispLon ?? guide.lon);
    // Во время навигации камера и стрелка — один курс с ленты (motion),
    // иначе chase и iconRotate расходятся → визуально «еду задом».
    final autoBearing = (widget.navigationMotion?.hasPose == true &&
            (_dispBearing ?? guide.courseDeg) != null)
        ? (_dispBearing ?? guide.courseDeg)!
        : _resolveBearing(
            lat: lat,
            lon: lon,
            courseDeg: guide.courseDeg,
          );
    // Ручной orb: не перебиваем bearing/tilt авто-follow (кроме snap).
    final bearing = (!snap && widget.manualBearingDeg != null)
        ? widget.manualBearingDeg!
        : autoBearing;
    final tilt = (!snap && widget.manualTiltDeg != null)
        ? widget.manualTiltDeg!
        : (c.cameraPosition?.tilt ?? DriveCamera.tiltDeg);
    final kmh = (guide.speedMps ?? 0) * 3.6;
    final autoZoom = DriveCamera.zoomForKmh(kmh);
    // Pinch-зум пользователя сохраняем; авто-зум только на snap («К машине»).
    final zoom = snap
        ? autoZoom
        : (_userZoom ?? c.cameraPosition?.zoom ?? autoZoom);
    if (snap) _userZoom = null;
    _bearing = bearing;
    _tgtBearing = bearing;
    if (snap) _dispBearing = bearing;
    final view = MediaQuery.sizeOf(context).height;
    final ahead = DriveCamera.aheadMeters(
      zoom: zoom,
      lat: lat,
      viewHeight: view,
    );
    final look = DriveCamera.lookAhead(
      lat: lat,
      lon: lon,
      bearingDeg: bearing,
      meters: ahead,
    );
    _expectedLook = ml.LatLng(look.lat, look.lon);
    _beginProgrammatic();
    _moving = true;
    try {
      final camera = ml.CameraPosition(
        target: ml.LatLng(look.lat, look.lon),
        zoom: zoom,
        bearing: bearing,
        tilt: tilt,
      );
      final update = ml.CameraUpdate.newCameraPosition(camera);
      if (snap) {
        await c.moveCamera(update);
      } else {
        // Короче, чем шаг GPS — камера догоняет без рывка после паузы.
        await c.animateCamera(
          update,
          duration: const Duration(milliseconds: 220),
        );
      }
      await _markers();
    } catch (_) {
      if (mounted && !_styleReady) setState(() => _tilesFailed = true);
    } finally {
      _moving = false;
      if (_followQueued &&
          widget.follow &&
          !_locallyDetached &&
          !_gestureActive) {
        final nextSnap = _followSnapQueued;
        _followQueued = false;
        _followSnapQueued = false;
        unawaited(_follow(snap: nextSnap));
      } else {
        _followQueued = false;
        _followSnapQueued = false;
      }
    }
  }

  GeoFix? get _vehicle => widget.choice.guidance ?? widget.choice.car;

  /// MapLibre Symbol layer: iconRotationAlignment = 'map'.
  /// iconRotate — азимут относительно севера карты, не экрана.
  /// Вычитание mapBearing давало «еду задним ходом» в chase-cam.
  double _arrowRotate() {
    final heading = _dispBearing ?? _vehicle?.courseDeg ?? _bearing;
    var rotate = heading % 360.0;
    if (rotate < 0) rotate += 360.0;
    return rotate;
  }

  Future<void> _markers() async {
    final c = _controller;
    if (c == null || !_styleReady) return;
    if (_paintingMarkers) {
      _markersAgain = true;
      return;
    }
    _paintingMarkers = true;
    try {
      do {
        _markersAgain = false;
        final vehicle = _vehicle;
        final phoneFix = widget.choice.phone;
        if (vehicle == null) {
          if (_arrow != null) {
            await c.removeSymbol(_arrow!);
            _arrow = null;
          }
        } else {
          final lat = _dispLat ?? vehicle.lat;
          final lon = _dispLon ?? vehicle.lon;
          final options = ml.SymbolOptions(
            geometry: ml.LatLng(lat, lon),
            iconImage: _arrowImage,
            iconSize: 1.15,
            iconRotate: _arrowRotate(),
            iconAnchor: 'center',
          );
          if (_arrow == null) {
            _arrow = await c.addSymbol(options);
          } else {
            await c.updateSymbol(_arrow!, options);
          }
        }
        // Активная навигация / любой motion: только стрелка — сырой GPS не рисуем.
        final hideRawPhone = widget.navigationMotion != null ||
            widget.navigationPlan != null ||
            phoneFix == null;
        final sameSpot = phoneFix != null &&
            vehicle != null &&
            (phoneFix.lat - vehicle.lat).abs() <= 0.00005 &&
            (phoneFix.lon - vehicle.lon).abs() <= 0.00005;
        if (hideRawPhone || sameSpot) {
          if (_phone != null) {
            await c.removeSymbol(_phone!);
            _phone = null;
          }
        } else {
          final options = ml.SymbolOptions(
            geometry: ml.LatLng(phoneFix.lat, phoneFix.lon),
            iconImage: _phoneImage,
            iconSize: 0.45,
            iconAnchor: 'center',
          );
          if (_phone == null) {
            _phone = await c.addSymbol(options);
          } else {
            await c.updateSymbol(_phone!, options);
          }
        }
      } while (_markersAgain);
    } catch (_) {
      _arrow = null;
      _phone = null;
    } finally {
      _paintingMarkers = false;
    }
  }

  /// Стрелка навигатором вверх: её крутит курс относительно поворота карты.
  static Future<Uint8List> _arrowPng() async {
    const size = 160.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final path = Path()
      ..moveTo(size * 0.50, size * 0.06)
      ..lineTo(size * 0.88, size * 0.76)
      ..lineTo(size * 0.50, size * 0.58)
      ..lineTo(size * 0.12, size * 0.76)
      ..close();
    canvas.drawPath(
      path.shift(const Offset(0, 6)),
      Paint()..color = const Color(0x55000000),
    );
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFFFFF));
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(
      path.shift(const Offset(0, 7)),
      Paint()..color = const Color(0xFF1A56DB),
    );
    canvas.restore();
    final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    final guide = widget.choice.guidance ?? widget.choice.car;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ml.MapLibreMap(
          styleString: _style,
          initialCameraPosition: ml.CameraPosition(
            target: ml.LatLng(guide?.lat ?? 55.751244, guide?.lon ?? 37.618423),
            zoom: 16,
            tilt: DriveCamera.tiltDeg,
          ),
          // Нативный компас MapLibre периодически всплывает и клипается FAB/оверлеями.
          // Полностью гасим + уводим за край; север — только Flutter MapCompassButton.
          compassEnabled: false,
          compassViewPosition: ml.CompassViewPosition.topLeft,
          compassViewMargins: const math.Point(-120, -120),
          logoEnabled: false,
          logoViewMargins: const math.Point(-80, -80),
          attributionButtonPosition: ml.AttributionButtonPosition.bottomRight,
          attributionButtonMargins: const math.Point(8, 8),
          rotateGesturesEnabled: true,
          tiltGesturesEnabled: true,
          trackCameraPosition: true,
          onMapCreated: (c) => _controller = c,
          onStyleLoadedCallback: () => unawaited(_onStyle()),
          onMapLongClick: (point, latLng) {
            widget.onLongPressAt?.call(latLng.latitude, latLng.longitude);
          },
          onCameraMove: (pos) {
            if (!_styleReady) return;
            // Даже во время нашей анимации: сильный увод камеры = жест пользователя.
            if ((_programmaticDepth > 0 || _moving || _programmatic) &&
                widget.follow &&
                !_locallyDetached) {
              final exp = _expectedLook;
              if (exp != null) {
                final dLat = (pos.target.latitude - exp.latitude).abs();
                final dLon = (pos.target.longitude - exp.longitude).abs();
                // ~12–15 м — не шум анимации, а ручной pan.
                if (dLat > 0.00012 || dLon > 0.00012) {
                  _detachFollow();
                }
              }
              unawaited(_markers());
              return;
            }
            if (!_programmatic && widget.follow && !_locallyDetached) {
              _detachFollow();
            } else if (!_programmatic) {
              _gestureActive = true;
              final z = _controller?.cameraPosition?.zoom;
              if (z != null) _userZoom = z;
            }
            unawaited(_markers());
          },
          onCameraIdle: () {
            if (!_styleReady) return;
            unawaited(_markers());
            if (_programmaticDepth > 0 || _programmatic) {
              _programmaticDepth = 0;
              _programmatic = false;
              if (_locallyDetached) {
                _gestureActive = false;
                return;
              }
              _gestureActive = false;
              return;
            }
            final wasGesture = _gestureActive || _locallyDetached;
            _gestureActive = false;
            if (wasGesture && widget.follow && !_locallyDetached) {
              _detachFollow();
            } else if (wasGesture && !widget.follow) {
              final z = _controller?.cameraPosition?.zoom;
              if (z != null) _userZoom = z;
            }
          },
        ),
        Positioned(
          left: 12,
          bottom: 12,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xF0FFFFFF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                '© OpenStreetMap, OpenFreeMap',
                style: TextStyle(fontSize: 11, color: Color(0xFF333333)),
              ),
            ),
          ),
        ),
        if (_tilesFailed)
          Positioned.fill(
            child: ColoredBox(
              color: const Color(0xEEF4F1EC),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        '3D-подложка сейчас недоступна. Яндекс и обычная карта на месте.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: widget.onLeave,
                        child: const Text('К обычной карте'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
