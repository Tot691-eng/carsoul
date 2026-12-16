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
import 'nav_arrow_painter.dart';
import 'nav_follow_camera.dart';
import 'navigation_motion.dart';
import 'route_plan.dart';
import 'route_ribbon.dart';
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

  /// Лента маршрута кусками (индекс куска → линия): на кадр меняется только
  /// «голова» под стрелкой, съеденные куски удаляются.
  RouteRibbon? _ribbonDrawn;
  final Map<int, ml.Line> _ribbonCasing = {};
  final Map<int, ml.Line> _ribbonColor = {};

  /// Камера ведения идёт за стрелкой каждый кадр motion.
  bool _navFollowOn = false;
  bool _navCamBusy = false;
  NavCameraPose? _navBlendFrom;
  DateTime? _navBlendAt;
  int _pointers = 0;
  Offset? _pointerStart;
  DateTime? _lastPointerDownAt;
  bool _styleReady = false;
  bool _tilesFailed = false;
  bool _moving = false;
  bool _programmatic = false;
  bool _paintingMarkers = false;
  bool _markersAgain = false;
  bool _paintingTracks = false;
  bool _paintingNavRibbon = false;
  /// Пока идёт async updateLine — копим самый свежий прогресс/pin.
  double? _pendingRibbonM;
  RibbonPoint? _pendingRibbonPin;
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
    // Один курс со follow-камерой — стрелка не «кривится» боком.
    final bearing = motion.cameraBearingDeg;
    _dispBearing = bearing;
    _tgtBearing = bearing;
    _bearing = bearing;
    // Стрелка, лента и камера — от одной позы на каждом кадре motion:
    // вызовы сами выстраиваются в очередь и не копятся.
    unawaited(_markers());
    unawaited(_syncNavRibbonLive());
    _followNavTick(motion, fix);
  }

  /// Камера ведения без анимаций «вдогонку»: поза считается на кадр.
  void _followNavTick(NavigationMotion motion, GeoFix fix) {
    final c = _controller;
    if (c == null || !_styleReady || !widget.mapActive) return;
    if (!widget.follow ||
        _locallyDetached ||
        _gestureActive ||
        _moving ||
        _pointers > 0) {
      _navFollowOn = false;
      return;
    }
    if (_navCamBusy) return;
    final cam = c.cameraPosition;
    final bearing = widget.manualBearingDeg ?? motion.cameraBearingDeg;
    // Зум и наклон — как выставил пользователь или последний «К машине».
    final tilt = widget.manualTiltDeg ?? cam?.tilt ?? DriveCamera.tiltDeg;
    final zoom = _userZoom ??
        cam?.zoom ??
        DriveCamera.zoomForKmh(motion.speedMps * 3.6);
    final ahead = DriveCamera.aheadMeters(
      zoom: zoom,
      lat: fix.lat,
      viewHeight: MediaQuery.sizeOf(context).height,
    );
    final look = DriveCamera.lookAhead(
      lat: fix.lat,
      lon: fix.lon,
      bearingDeg: bearing,
      meters: ahead,
    );
    var pose = NavCameraPose(
      lat: look.lat,
      lon: look.lon,
      zoom: zoom,
      azimuth: (bearing % 360 + 360) % 360,
      tilt: tilt,
    );
    final now = DateTime.now();
    if (!_navFollowOn) {
      _navFollowOn = true;
      // Перехват камеры (после подлёта, тапа) — доводим до стрелки без рывка.
      _navBlendFrom = cam == null
          ? null
          : NavCameraPose(
              lat: cam.target.latitude,
              lon: cam.target.longitude,
              zoom: cam.zoom,
              azimuth: cam.bearing,
              tilt: cam.tilt,
            );
      _navBlendAt = now;
    }
    final from = _navBlendFrom;
    final since = _navBlendAt;
    if (from != null && since != null) {
      final u = now.difference(since).inMicroseconds / 450000.0;
      if (u >= 1) {
        _navBlendFrom = null;
      } else {
        pose = NavFollowCamera.blendPose(from, pose, u);
      }
    }
    _expectedLook = ml.LatLng(pose.lat, pose.lon);
    _navCamBusy = true;
    c
        .moveCamera(
          ml.CameraUpdate.newCameraPosition(
            ml.CameraPosition(
              target: ml.LatLng(pose.lat, pose.lon),
              zoom: pose.zoom,
              bearing: pose.azimuth,
              tilt: pose.tilt,
            ),
          ),
        )
        .then<void>((_) {}, onError: (Object _) {})
        .whenComplete(() => _navCamBusy = false);
  }

  void _onPointerDown(PointerDownEvent e) {
    final now = DateTime.now();
    final last = _lastPointerDownAt;
    _lastPointerDownAt = now;
    _pointers++;
    final doubleTap = last != null &&
        now.difference(last) < const Duration(milliseconds: 350);
    // Второй палец или двойной тап — это зум/поворот, не случайное касание.
    if (_pointers > 1 || doubleTap) {
      _pointerStart = null;
      _userTookCamera();
      return;
    }
    _pointerStart = e.position;
  }

  void _onPointerMove(PointerMoveEvent e) {
    final start = _pointerStart;
    if (start == null) return;
    if ((e.position - start).distance > 10) {
      _pointerStart = null;
      _userTookCamera();
    }
  }

  void _onPointerEnd(PointerEvent e) {
    if (_pointers > 0) _pointers--;
    if (_pointers == 0) _pointerStart = null;
  }

  /// Пользователь взялся за карту: ведение отпускает камеру сразу,
  /// не дожидаясь, пока жест «перетянет» покадровое следование.
  void _userTookCamera() {
    if (widget.follow && !_locallyDetached) _detachFollow();
  }

  void _forgetNavRibbon() {
    _ribbonDrawn = null;
    _ribbonCasing.clear();
    _ribbonColor.clear();
    _lastRibbonProgressM = -1;
    _pendingRibbonM = null;
    _pendingRibbonPin = null;
  }

  Future<void> _clearNavRibbon() async {
    final c = _controller;
    final lines = [..._ribbonCasing.values, ..._ribbonColor.values];
    _forgetNavRibbon();
    if (c == null || lines.isEmpty) return;
    try {
      await c.removeLines(lines);
    } catch (_) {}
  }

  static List<ml.LatLng> _ribbonLatLngs(List<RibbonPoint> pts) => [
        for (final p in pts) ml.LatLng(p.lat, p.lon),
      ];

  static String _hexOf(Color color) {
    final v = color.toARGB32() & 0xFFFFFF;
    return '#${v.toRadixString(16).padLeft(6, '0')}';
  }

  /// Рисует куски ленты от прогресса [m]: сначала подложка, потом цвет.
  Future<void> _addRibbonChunks(
    ml.MapLibreMapController c,
    RouteRibbon ribbon,
    double m, {
    RibbonPoint? pin,
  }) async {
    // Те же ширины, что были у 3D-ленты.
    const casingW = 10.5;
    const routeW = 7.5;
    final options = <ml.LineOptions>[];
    final slots = <(bool casing, int index)>[];
    void collect(List<RouteRibbonChunk> chunks, {required bool casing}) {
      final first = RouteRibbon.firstChunkAt(chunks, m);
      for (var i = first; i < chunks.length; i++) {
        final pts = i == first
            ? ribbon.headPoints(chunks[i], m, pin: pin)
            : chunks[i].points;
        if (pts.length < 2) continue;
        options.add(
          ml.LineOptions(
            geometry: _ribbonLatLngs(pts),
            lineColor: _hexOf(
              casing ? RouteTrafficColors.casing : chunks[i].color,
            ),
            lineWidth: casing ? casingW : routeW,
            lineOpacity: 0.98,
            lineJoin: 'bevel',
            lineBlur: 1.15,
          ),
        );
        slots.add((casing, i));
      }
    }

    collect(ribbon.casingChunks, casing: true);
    collect(ribbon.colorChunks, casing: false);
    if (options.isEmpty) return;
    final lines = await c.addLines(options);
    for (var i = 0; i < lines.length && i < slots.length; i++) {
      final slot = slots[i];
      (slot.$1 ? _ribbonCasing : _ribbonColor)[slot.$2] = lines[i];
    }
  }

  /// Убирает съеденные куски и подрезает «голову» под стрелку.
  /// false — нужного куска уже нет (прогресс ушёл назад): перерисовать всё.
  Future<bool> _eatRibbon(
    ml.MapLibreMapController c,
    RouteRibbon ribbon,
    List<RouteRibbonChunk> chunks,
    Map<int, ml.Line> lines,
    double m, {
    RibbonPoint? pin,
  }) async {
    final first = RouteRibbon.firstChunkAt(chunks, m);
    final eaten = [
      for (final e in lines.entries)
        if (e.key < first) e.value,
    ];
    if (eaten.isNotEmpty) {
      lines.removeWhere((i, _) => i < first);
      await c.removeLines(eaten);
    }
    if (first >= chunks.length) return true;
    final head = lines[first];
    if (head == null) return false;
    final pts = ribbon.headPoints(chunks[first], m, pin: pin);
    if (pts.length < 2) return true;
    await c.updateLine(head, ml.LineOptions(geometry: _ribbonLatLngs(pts)));
    return true;
  }

  Future<void> _syncNavRibbonLive({bool force = false}) async {
    final c = _controller;
    final plan = widget.navigationPlan;
    final motion = widget.navigationMotion;
    if (c == null || !_styleReady || plan == null || motion == null) {
      await _clearNavRibbon();
      return;
    }
    final fix = motion.displayFix;
    final progress = motion.hasPose ? motion.trimProgressMeters : 0.0;
    // Линия начинается в иконке. Хорда через поле режется maxPinChordMeters.
    final pin = fix == null ? null : (lat: fix.lat, lon: fix.lon);
    // Тот же smoothIterations:1, что у Yandex/motion — иначе pin-trim врёт.
    final ribbonPreview = RouteRibbon.forPlan(
      plan,
      softBlends: true,
      smoothIterations: 1,
    );
    final m = ribbonPreview.isEmpty
        ? progress
        : ribbonPreview.drawCutM(progress, pin: pin);
    // Не теряем кадры: пока идёт await updateLine — копим последний прогресс.
    _pendingRibbonM = m;
    _pendingRibbonPin = pin;
    if (_paintingNavRibbon) return;
    _paintingNavRibbon = true;
    try {
      while (mounted && _pendingRibbonM != null) {
        final applyM = _pendingRibbonM!;
        final applyPin = _pendingRibbonPin;
        _pendingRibbonM = null;
        _pendingRibbonPin = null;
        final ribbon = RouteRibbon.forPlan(
          plan,
          softBlends: true,
          smoothIterations: 1,
        );
        if (!identical(ribbon, _ribbonDrawn)) {
          // Та же геометрия/подпись — не чистим слой (без белой вспышки).
          if (_ribbonDrawn != null &&
              ribbon.signature == _ribbonDrawn!.signature) {
            _ribbonDrawn = ribbon;
          } else {
            await _clearNavRibbon();
            if (ribbon.isEmpty) break;
            await _addRibbonChunks(c, ribbon, applyM, pin: applyPin);
            _ribbonDrawn = ribbon;
            _lastRibbonProgressM = applyM;
            continue;
          }
        }
        // Монотонный trim: мелкий откат GPS не возвращает хвост и не
        // триггерит clear+redraw (белая вспышка). Не держим cut впереди pin.
        var eatM = applyM;
        if (_lastRibbonProgressM >= 0 &&
            eatM < _lastRibbonProgressM &&
            _lastRibbonProgressM - eatM < 25) {
          eatM = ribbon.drawCutM(_lastRibbonProgressM, pin: applyPin);
        }
        eatM = ribbon.drawCutM(eatM, pin: applyPin);
        if (!force && (eatM - _lastRibbonProgressM).abs() < 0.01) continue;
        final ok = await _eatRibbon(
              c,
              ribbon,
              ribbon.casingChunks,
              _ribbonCasing,
              eatM,
              pin: applyPin,
            ) &&
            await _eatRibbon(
              c,
              ribbon,
              ribbon.colorChunks,
              _ribbonColor,
              eatM,
              pin: applyPin,
            );
        if (ok) {
          _lastRibbonProgressM = eatM;
        } else {
          // Куска головы уже нет (откат дальше монотонного окна) — redraw.
          await _clearNavRibbon();
          _pendingRibbonM = eatM;
          _pendingRibbonPin = applyPin;
        }
      }
    } catch (_) {
      _forgetNavRibbon();
    } finally {
      _paintingNavRibbon = false;
      if (_pendingRibbonM != null && mounted) {
        unawaited(_syncNavRibbonLive(force: true));
      }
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
    // Во время навигации поза, лента и камера идут из кадров NavigationMotion
    // (_onNavMotion): второй источник движения дал бы рывки.
    if (widget.navigationMotion?.hasPose == true) return;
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
    _forgetNavRibbon();
    _tracksSig = '';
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
    _navFollowOn = false;
    _navBlendFrom = null;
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
    final navPose = widget.navigationMotion?.hasPose == true;
    // На маршруте камеру ведёт _followNavTick; здесь только «К машине».
    if (navPose && !snap) return;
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
      if (snap && navPose) {
        // На маршруте — плавный подлёт к стрелке; дальше её подхватит
        // покадровое ведение.
        _navFollowOn = false;
        await c.animateCamera(
          update,
          duration: const Duration(milliseconds: 650),
        );
      } else if (snap) {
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

  /// Объёмная стрелка носом вверх: её крутит курс относительно севера карты.
  /// Размер в px — как у прежней стрелки (подобран под iconSize 1.15).
  static Future<Uint8List> _arrowPng() =>
      NavArrowPainter.renderPng(pixelRatio: 2.95);

  @override
  Widget build(BuildContext context) {
    final guide = widget.choice.guidance ?? widget.choice.car;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Касания видны сразу (жесты уходят в карту как раньше): ведение
        // отпускает камеру до первого кадра pan.
        Listener(
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerEnd,
          onPointerCancel: _onPointerEnd,
          child: ml.MapLibreMap(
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
            // Покадровое ведение и подлёт двигают камеру сами: пока на карте
            // нет пальца, это не жест (касание ловит Listener ниже).
            if (_pointers == 0 &&
                (_navFollowOn || _moving) &&
                widget.follow &&
                !_locallyDetached) {
              return;
            }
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
            if (_pointers == 0 &&
                _navFollowOn &&
                widget.follow &&
                !_locallyDetached) {
              // Конец очередного кадра ведения — не событие для жестов.
              _programmaticDepth = 0;
              _programmatic = false;
              return;
            }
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
