part of 'map_screen.dart';

/// Слой ведения: всё, что движется каждый кадр (стрелка/машина, остаток
/// ленты маршрута, хвост записи, камера). Обновляется через [_navLayerTick]
/// и не перестраивает экран — только виджет карты.
extension _MapScreenNavLayer on _MapScreenState {
  MapProviderSettings get _mapSettingsNow =>
      Provider.of<MapProviderSettings>(context, listen: false);

  bool get _yandexReplayMarkerShown =>
      _trackReplayActive && _trackReplayPoint != null;

  /// Лента выбранного маршрута (та же геометрия, по которой едет motion).
  RouteRibbon? _navRibbon() {
    if (!_navRouteActive) return null;
    final sel = _navTask?.selectedRoute;
    if (sel == null || sel.geometry.length < 2) return null;
    final cached = _navRibbonCache;
    // По fingerprint, не по identical: фоновые альтернативы не сбрасывают ленту.
    final nextSig = RouteTrafficColors.fingerprint(sel);
    if (cached != null &&
        identical(sel, _navRibbonPlan) &&
        cached.signature.startsWith(nextSig)) {
      return cached;
    }
    if (cached != null && cached.signature.startsWith('$nextSig|')) {
      _navRibbonPlan = sel;
      return cached;
    }
    // Быстрая лента; softBlends догоняет через _scheduleNavRibbonSoftBlends.
    // Не зовём forPlan на каждом кадре paint, если кэш уже есть по fingerprint.
    final hard = RouteRibbon.forPlan(
      sel,
      softBlends: false,
      smoothIterations: 1,
    );
    final keepSoft = cached != null &&
        !cached.isEmpty &&
        cached.geomKey == hard.geomKey &&
        cached.signature.contains('|true|');
    final ribbon = keepSoft ? cached : hard;
    final prevSig = cached?.signature;
    final geomChanged =
        cached == null || (ribbon.length - (cached.length)).abs() > 2.0;
    final sameGeomKey = prevSig != null &&
        ribbon.signature.startsWith(nextSig) &&
        prevSig.startsWith(nextSig);
    final needSoft = !keepSoft &&
        (cached == null || !cached.signature.contains('|true|'));
    _navRibbonCache = ribbon;
    _navRibbonPlan = sel;
    if (needSoft) _scheduleNavRibbonSoftBlends();
    // Геометрия сменилась мимо sync: motion обязан ехать по этой же линии.
    // Resume — trimProgressMeters (Pac-Man), иначе setRoute откатывает ленту к 0.
    if (geomChanged &&
        (ribbon.length - _navMotion.routeLengthMeters).abs() > 0.5) {
      final keep = sameGeomKey && _navMotion.hasPose
          ? _navMotion.trimProgressMeters
          : null;
      scheduleMicrotask(() {
        if (mounted) {
          _syncNavMotionFromTask(
            resumeProgressM: keep != null && keep > 1 ? keep : null,
          );
        }
      });
    }
    return ribbon;
  }

  // ---------------------------------------------------------------------
  // Стрелка навигатора

  Future<void> _ensureNavArrowIcon() async {
    if (_navArrowIcon != null || _navArrowIconBusy || !mounted) return;
    _navArrowIconBusy = true;
    try {
      final bytes = await NavArrowPainter.renderPng(
        pixelRatio: _mapDevicePixelRatio(),
      );
      if (!mounted || bytes.isEmpty) return;
      _navArrowIcon = ym.BitmapDescriptor.fromBytes(bytes);
      _syncNavArrowMode();
      _pumpNav();
    } catch (e) {
      if (kDebugMode) debugPrint('nav arrow icon: $e');
    } finally {
      _navArrowIconBusy = false;
    }
  }

  /// Стрелка вместо аватара на маршруте (Яндекс, 2D и 3D).
  /// Уже на превью с позой GPS — не ждём «Поехали», иначе остаётся птичка.
  /// Выход с маршрута плавно возвращает иконку машины.
  void _syncNavArrowMode([MapProviderSettings? settings]) {
    if (!mounted) return;
    final s = settings ?? _mapSettingsNow;
    final onYandex = s.mapProvider == AppConstants.mapProviderYandex;
    _markerMorph.setArrow(
      onYandex &&
          _navRouteActive &&
          _navMotion.hasPose &&
          _navArrowIcon != null &&
          !_yandexReplayMarkerShown,
    );
  }

  // ---------------------------------------------------------------------
  // Объекты Яндекса

  /// Подвижные объекты карты для текущего кадра.
  List<ym.MapObject> _buildYandexNavLayer() {
    final out = <ym.MapObject>[];

    final ribbon = _navRibbon();
    // Во время ведения без позы не рисуем полный маршрут от А —
    // иначе «хвост» на весь экран, пока GPS ещё не пришёл.
    final canTrim = _navMotion.hasPose && _navMotion.displayFix != null;
    if (ribbon != null &&
        !ribbon.isEmpty &&
        (!_navRouteConfirmed || canTrim)) {
      final fix = _navMotion.displayFix;
      _yxRibbonLayer.appendTo(
        out,
        ribbon,
        // trimProgressMeters не отстаёт в free/off-route (progressMeters может).
        canTrim ? _navMotion.trimProgressMeters : 0,
        colorWidth: _MapScreenState._kNavRouteSelectedWidth,
        casingWidth: _MapScreenState._kNavRouteSelectedWidth +
            _MapScreenState._kNavRouteCasingExtra,
        // Линия начинается в иконке. Хорда через поле отсекается в RouteRibbon.
        pinLat: fix?.lat,
        pinLon: fix?.lon,
      );
    } else {
      _yxRibbonLayer.reset();
    }

    final rec = PhoneRouteRecorder.instance;
    // Во время ведения запись не рисуем: красный хвост путается с маршрутом.
    if (!_navRouteConfirmed && rec.recording && rec.pointCount >= 1) {
      _yxRecordLayer.appendTo(
        out,
        session: rec.startedAt,
        pointCount: rec.pointCount,
        range: rec.pointsRange,
        live: rec.livePoint,
        color: _MapScreenState._kPhoneRecordTrackColor,
        width: 5,
      );
    } else {
      _yxRecordLayer.reset();
    }

    final markerIds = <String>{};
    _appendYandexVehicleObjects(out, markerIds);
    _yxIconSent.removeWhere((id, _) => !markerIds.contains(id));
    return out;
  }

  void _appendYandexVehicleObjects(List<ym.MapObject> out, Set<String> ids) {
    if (!_mapkitIconsReady) return;
    final carIcon = _mapkitCarIcon;
    final carId = widget.car.id;
    const avatarAnchor = Offset(0.5, 0);

    void add(FastPlacemark m) {
      ids.add(m.mapId.value);
      out.add(m);
    }

    final replay = _trackReplayActive ? _trackReplayPoint : null;
    final guide = _navRouteActive ? _navGuidanceFix : null;
    if (replay != null) {
      if (carIcon != null) {
        add(
          _yxMarker(
            id: 'car_location_$carId',
            lat: replay.latitude,
            lon: replay.longitude,
            image: carIcon,
            scale: _kYandexMeScale,
            anchor: avatarAnchor,
            zIndex: 60,
          ),
        );
      }
    } else if (guide != null) {
      final colocated = _navPhoneCarColocated;
      final guidePt = latlng.LatLng(guide.lat, guide.lon);
      void onGuideTap(ym.PlacemarkMapObject _, ym.Point _) =>
          _onCarMarkerTap(point: guidePt, carId: carId);
      final avatar = colocated ? carIcon : (_mapkitMyLocationIcon ?? carIcon);
      final arrow = _navArrowIcon;
      final morph = arrow == null ? 0.0 : _markerMorph.value;
      if (avatar != null && morph < 0.999) {
        add(
          _yxMarker(
            id: colocated ? 'car_location_$carId' : 'nav_owner_guide_$carId',
            lat: guide.lat,
            lon: guide.lon,
            image: avatar,
            scale: _kYandexMeScale,
            anchor: avatarAnchor,
            opacity: _markerMorph.avatarOpacity,
            zIndex: 60,
            onTap: colocated ? onGuideTap : null,
          ),
        );
      }
      if (arrow != null && morph > 0.001) {
        // При heading-up follow азимут камеры = курс → direction=курс
        // даёт нос вверх экрана. Вне follow — географический курс.
        final az = _yandexNavFollowActive
            ? _navMotion.cameraBearingDeg
            : _navMotion.bearingDeg;
        add(
          _yxMarker(
            id: 'nav_arrow',
            lat: guide.lat,
            lon: guide.lon,
            image: arrow,
            // Картинка уже в физических px экрана.
            scale: 1,
            anchor: const Offset(NavArrowPainter.anchorX, NavArrowPainter.anchorY),
            opacity: _markerMorph.arrowOpacity,
            direction: az,
            // Лежит на карте и вращается с ней: в наклоне видна «в объёме».
            flat: true,
            zIndex: 70,
            onTap: colocated ? onGuideTap : null,
          ),
        );
      }
      // При ведении — только стрелка по GPS телефона. Устаревший трекер
      // («нет связи N ч») на карту не рисуем: он путает с маршрутом.
      final tracker = _trackerFix;
      if (!colocated &&
          !_navRouteConfirmed &&
          carIcon != null &&
          tracker != null &&
          tracker.source == PositionSourceKind.tracker) {
        final carPt = latlng.LatLng(tracker.lat, tracker.lon);
        add(
          _yxMarker(
            id: 'car_location_$carId',
            lat: tracker.lat,
            lon: tracker.lon,
            image: carIcon,
            scale: _kYandexMeScale,
            anchor: avatarAnchor,
            zIndex: 58,
            onTap: (_, _) => _onCarMarkerTap(point: carPt, carId: carId),
          ),
        );
      }
    } else {
      final car = _carLocationPoint;
      if (car != null && carIcon != null) {
        add(
          _yxMarker(
            id: 'car_location_$carId',
            lat: car.latitude,
            lon: car.longitude,
            image: carIcon,
            scale: _kYandexMeScale,
            anchor: avatarAnchor,
            zIndex: 60,
            onTap: (_, _) => _onCarMarkerTap(point: car, carId: carId),
          ),
        );
      }
    }

    final me = _navTask != null ? null : _myLocationPoint;
    final meIcon = _mapkitMyLocationIcon;
    if (me != null && meIcon != null) {
      add(
        _yxMarker(
          id: 'my_location_pin',
          lat: me.latitude,
          lon: me.longitude,
          image: meIcon,
          scale: _kYandexMeScale,
          anchor: avatarAnchor,
          zIndex: 59,
          onTap: (_, _) => unawaited(_onMyLocationMarkerTap()),
        ),
      );
    }
  }

  /// Метка, у которой PNG уходит в натив один раз: дальше — только поза.
  FastPlacemark _yxMarker({
    required String id,
    required double lat,
    required double lon,
    required ym.BitmapDescriptor image,
    required double scale,
    required Offset anchor,
    double opacity = 1,
    double direction = 0,
    double zIndex = 0,
    bool flat = false,
    void Function(ym.PlacemarkMapObject, ym.Point)? onTap,
  }) {
    final key = '${identityHashCode(image)}|$scale|${anchor.dx}|${anchor.dy}|'
        '${flat ? 1 : 0}';
    final sendIcon = !_yxMapLive || _yxIconSent[id] != key;
    if (_yxMapLive) _yxIconSent[id] = key;
    return FastPlacemark(
      mapId: ym.MapObjectId(id),
      point: ym.Point(latitude: lat, longitude: lon),
      opacity: opacity.clamp(0.0, 1.0),
      direction: direction,
      zIndex: zIndex,
      icon: ym.PlacemarkIcon.single(
        ym.PlacemarkIconStyle(
          image: image,
          scale: scale,
          anchor: anchor,
          isFlat: flat,
          rotationType: flat ? ym.RotationType.rotate : ym.RotationType.noRotation,
        ),
      ),
      onTap: onTap,
      sendIcon: sendIcon,
    );
  }

  /// Виджет Яндекс-карты для тика слоя ведения. Если на кадре ничего не
  /// изменилось, возвращает прежний экземпляр — плагин даже не сравнивает.
  Widget _yandexMapForTick() {
    // Ключ стабилен: смена иконок не должна пересоздавать MapView —
    // повторный inflate native MapKit на старте часто роняет процесс.
    final key = 'yandex_map_${widget.car.id}';
    if (key != _yxMapKey) {
      _yxMapKey = key;
      _dropYandexMapHost();
    }
    final cached = _yxMapWidget;
    // До onMapCreated плагин считает diff от стартового набора и задвоил бы
    // объекты: изменения копим и отдаём одним обновлением после создания.
    if (cached != null && !_yxMapLive) return cached;

    final staticLayer = _yandexMapObjectsForWidget();
    final dyn = _buildYandexNavLayer();
    if (cached != null &&
        identical(staticLayer, _yxStaticSent) &&
        listEquals(dyn, _yxDynSent)) {
      return cached;
    }
    _yxStaticSent = staticLayer;
    _yxDynSent = dyn;
    return _yxMapWidget = ym.YandexMap(
      key: ValueKey(key),
      // PlatformView: pan должен идти в MapKit, не в parent Listener.
      gestureRecognizers: _MapScreenState._kYandexMapGestureRecognizers,
      scrollGesturesEnabled: true,
      zoomGesturesEnabled: true,
      rotateGesturesEnabled: true,
      tiltGesturesEnabled: true,
      onMapCreated: (c) async {
        _flutterMapReady = false;
        _yandexController = c;
        _yxMapLive = true;
        _yxIconSent.clear();
        _navCam.release();
        _yxCamSent = null;
        await _applyYandexCameraFromState();
        if (!mounted) return;
        _navLayerTick.value++;
        _requestNavFrame();
      },
      onUserLocationAdded: _onYandexUserLocationAdded,
      onMapTap: (ym.Point point) {
        final i = _nearestAltRouteIndex(point.latitude, point.longitude);
        if (i != null) {
          unawaited(_onAltRoutePolylineTap(i));
        }
      },
      onMapLongTap: (ym.Point point) {
        _onMapLongPressAt(point.latitude, point.longitude);
      },
      onCameraPositionChanged: (
        ym.CameraPosition position,
        ym.CameraUpdateReason reason,
        bool finished,
      ) {
        final byUser = reason == ym.CameraUpdateReason.gestures;
        // MapKit часто помечает наш moveCamera как gestures — иначе
        // follow срывается и кнопка «к стрелке» мигает/пропадает.
        final fakeGesture = byUser &&
            _mapPointers == 0 &&
            (_yxCamBusy ||
                _yxCamPreparing ||
                _navCam.engaged ||
                _navCam.blending);
        if (byUser && !fakeGesture) _markMapCameraDetachedByUser();
        if (!finished) return;
        _lastMapCenter = latlng.LatLng(
          position.target.latitude,
          position.target.longitude,
        );
        // Кадры ведения не сохраняем: это десятки записей в секунду.
        if ((byUser && !fakeGesture) || !_navCam.engaged) {
          _scheduleSaveMapState();
        }
      },
      mapObjects: [staticLayer, ...dyn],
    );
  }

  /// Яндекс-карта снята с экрана (другой провайдер / Libre 3D) или
  /// пересоздаётся: следующий показ начинается с чистого состояния.
  void _dropYandexMapHost() {
    _yxMapWidget = null;
    _yxMapLive = false;
    _yxStaticSent = null;
    _yxDynSent = const [];
    _yxIconSent.clear();
    _yxCamSent = null;
    _yxCamPending = null;
    _yxCamBusy = false;
    _navCam.release();
  }

  // ---------------------------------------------------------------------
  // Касания карты

  void _onMapPointerDown(PointerDownEvent e) {
    _mapPointers++;
    // На каждый жест заново откладываем возврат follow — иначе через
    // долю секунды камера «прилипает» и pan кажется сломанным.
    if (_navRouteActive && _navRouteConfirmed) {
      _scheduleNavFollowResume();
    }
    if (_mapPointers == 1) {
      _mapPointerStart = e.position;
    } else {
      // Второй палец — щипок/поворот: это уже управление картой.
      _mapPointerStart = null;
      _markMapCameraDetachedByUser();
    }
  }

  void _onMapPointerMove(PointerMoveEvent e) {
    final start = _mapPointerStart;
    if (start == null) return;
    if ((e.position - start).distance > 10) {
      _mapPointerStart = null;
      _markMapCameraDetachedByUser();
    }
  }

  void _onMapPointerEnd(PointerEvent e) {
    if (_mapPointers > 0) {
      _mapPointers--;
    } else {
      _mapPointers = 0;
    }
    if (_mapPointers > 0) return;
    _mapPointerStart = null;
    if (_navRouteActive && _navRouteConfirmed) {
      // После pan/zoom снова heading-up — иначе стрелка «едет вниз».
      // Интервал длинный (_kNavFollowResumeAfter): иначе pan «умирает».
      _scheduleNavFollowResume();
    } else if (_yandexNavFollowActive) {
      _navCam.blendFromLast(seconds: 0.3);
    }
    _requestNavFrame();
  }

  // ---------------------------------------------------------------------
  // Кадр ведения

  /// Камера Яндекса сейчас привязана к стрелке (2D и 3D).
  bool get _yandexNavFollowActive {
    if (!mounted || !widget.active || !_yxMapLive) return false;
    if (_yandexController == null) return false;
    if (!_navRouteActive || !_navRouteConfirmed || !_navMotion.hasPose) {
      return false;
    }
    // Палец на карте — пауза; после отпускания таймер вернёт follow.
    if (_mapPointers > 0) return false;
    if (_navCameraDetached || _mapCameraDetached) return false;
    final s = _mapSettingsNow;
    if (s.mapProvider != AppConstants.mapProviderYandex) return false;
    // На маршруте всегда follow, даже если 3D-кнопка была выключена.
    return true;
  }

  void _requestNavFrame() {
    if (!mounted || _navFrameId != null) return;
    _navFrameId = SchedulerBinding.instance.scheduleFrameCallback((_) {
      _navFrameId = null;
      if (!mounted) return;
      _pumpNav();
    });
  }

  /// Запрос кадра ведения из любого источника (motion, переход стрелки,
  /// GPS, жест). Сам кадр считается один раз — после всех анимаций кадра,
  /// чтобы стрелка, лента и камера взяли одну и ту же позу.
  void _pumpNav() {
    if (!mounted) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase != SchedulerPhase.transientCallbacks &&
        phase != SchedulerPhase.midFrameMicrotasks) {
      _requestNavFrame();
      return;
    }
    if (_navPumpQueued) return;
    _navPumpQueued = true;
    scheduleMicrotask(() {
      _navPumpQueued = false;
      if (!mounted) return;
      _runNavFrame();
    });
  }

  void _runNavFrame() {
    final ts = SchedulerBinding.instance.currentFrameTimeStamp;
    final prev = _navPumpTs;
    if (prev == ts) return;
    _navPumpTs = ts;
    var dt = prev == null ? 0.016 : (ts - prev).inMicroseconds / 1e6;
    // После паузы (стоянка, свёрнутое приложение) — обычный шаг, без скачка.
    if (dt <= 0 || dt > 0.25) dt = 0.016;

    final settings = _mapSettingsNow;
    _syncNavArrowMode(settings);
    final onYandex = settings.mapProvider == AppConstants.mapProviderYandex;
    if (onYandex) _driveYandexNavCamera(dt, settings);

    // Libre 3D слушает motion сам. Палец на карте — объекты реже, чтобы
    // не мешать жесту; FlutterMap — 20 Гц (перерисовка линий там дороже).
    var more = false;
    if (!_usesLibre3d(settings)) {
      final minGap = onYandex
          ? (_mapPointers > 0 ? 120000 : 0)
          : 50000;
      final last = _navLayerBumpTs;
      if (minGap > 0 &&
          last != null &&
          ts > last &&
          (ts - last).inMicroseconds < minGap) {
        more = true;
      } else {
        _navLayerBumpTs = ts;
        // Камера и метка — на одном шаге, иначе стрелка дрожит в кадре.
        if (!onYandex) _followFlutterMapNav();
        _navLayerTick.value++;
      }
    }
    if (more ||
        _yxCamPreparing ||
        (onYandex && _navCam.animating && _yandexNavFollowActive)) {
      _requestNavFrame();
    }
  }

  void _driveYandexNavCamera(double dt, MapProviderSettings settings) {
    final c = _yandexController;
    if (c == null || !_yandexNavFollowActive) {
      // Палец на карте — не сбрасываем pose (иначе рывок после жеста).
      if (_mapPointers == 0 && _navCam.engaged) {
        // Отцепили надолго — отпустим; таймер resume снова включит.
        if (_navCameraDetached || _mapCameraDetached) {
          _navCam.release();
          _yxCamSent = null;
          _yxCamPending = null;
        }
      }
      return;
    }
    if (_yxCamPreparing) return;
    if (!_navCam.engaged) {
      _engageYandexFollow(c);
      return;
    }
    final fix = _navMotion.displayFix;
    if (fix == null) return;

    // На маршруте heading-up всегда по курсу движения; orb — только tilt.
    final course = _navMotion.cameraBearingDeg;
    final manual = _manualCameraPose;
    if (manual != _yxCamManualWas) {
      _yxCamManualWas = manual;
      _navCam.blendFromLast();
    }
    final show3d = settings.show3d;
    final pose = _navCam.update(
      dt: dt,
      lat: fix.lat,
      lon: fix.lon,
      // Heading-up: дорога вверх экрана, стрелка носом вперёд.
      bearingDeg: course,
      speedMps: _navMotion.speedMps,
      targetTilt: _yandexTiltForMode(settings),
      anchorBelowCenterPx: _navAnchorPx,
      flat: !show3d,
      tiltTau: manual ? 0.12 : 0.4,
    );
    _yxCamPending = pose;
    _flushYandexNavCamera(c);
    _calibrateYandexFollow(c, fix);
  }

  /// Слив позы в MapKit: если канал занят — запомнили, отправим по готовности.
  void _flushYandexNavCamera(ym.YandexMapController c) {
    final pose = _yxCamPending;
    if (pose == null) return;
    if (_yxCamBusy) return;
    final sent = _yxCamSent;
    if (sent != null && pose.closeTo(sent)) {
      _yxCamPending = null;
      return;
    }
    _yxCamBusy = true;
    _yxCamSent = pose;
    _yxCamPending = null;
    c
        .moveCamera(
          ym.CameraUpdate.newCameraPosition(
            ym.CameraPosition(
              target: ym.Point(latitude: pose.lat, longitude: pose.lon),
              zoom: pose.zoom,
              azimuth: pose.azimuth,
              tilt: pose.tilt,
            ),
          ),
        )
        .then<void>((_) {}, onError: (Object _) {})
        .whenComplete(() {
          _yxCamBusy = false;
          if (!mounted) return;
          if (_yxCamPending != null) _flushYandexNavCamera(c);
        });
  }

  /// Мгновенный heading-up на стрелку (Поехали / фон / forceSnap).
  /// Не ждём getCameraPosition — иначе north-up и «стрелка уезжает вверх».
  void _hardSnapYandexNavCamera() {
    _yxCamPreparing = false;
    _yxCamBusy = false;
    _yxCamSent = null;
    _yxCamPending = null;
    _yxCamManualWas = false;
    _yxCalibAt = null;
    _navCam.release();
    _navCam.engageNow();
    final c = _yandexController;
    final fix = _navMotion.displayFix;
    if (c == null || fix == null || !mounted) {
      _requestNavFrame();
      return;
    }
    final settings = _mapSettingsNow;
    final pose = _navCam.update(
      dt: 0.016,
      lat: fix.lat,
      lon: fix.lon,
      bearingDeg: _navMotion.cameraBearingDeg,
      speedMps: _navMotion.speedMps,
      targetTilt: _yandexTiltForMode(settings),
      anchorBelowCenterPx: _navAnchorPx,
      flat: !settings.show3d,
    );
    _yxCamPending = pose;
    _flushYandexNavCamera(c);
    _requestNavFrame();
  }

  /// Вход в ведение: узнаём, где камера сейчас, и подлетаем к стрелке.
  void _engageYandexFollow(ym.YandexMapController c) {
    _yxCamPreparing = true;
    // Если getCameraPosition завис — не оставляем follow «мёртвым».
    Timer? prepareTimeout;
    prepareTimeout = Timer(const Duration(milliseconds: 600), () {
      if (!_yxCamPreparing || !mounted) return;
      _hardSnapYandexNavCamera();
    });
    c.getCameraPosition().then<void>(
      (cam) {
        prepareTimeout?.cancel();
        if (!mounted) return;
        // Follow мог мигнуть inactive на setState — всё равно цепляем,
        // если маршрут подтверждён и есть поза (иначе навсегда north-up).
        if (!_yandexNavFollowActive &&
            !(_navRouteConfirmed && _navMotion.hasPose && _mapPointers == 0)) {
          _yxCamPreparing = false;
          return;
        }
        final fix = _navMotion.displayFix;
        // Далеко от текущей камеры (превью / фон) — сразу snap на стрелку.
        if (fix != null) {
          final d = RouteRibbon.haversineM(
            cam.target.latitude,
            cam.target.longitude,
            fix.lat,
            fix.lon,
          );
          if (d > 120) {
            _hardSnapYandexNavCamera();
            return;
          }
        }
        final wantAz = _manualCameraPose
            ? _manualBearingDeg
            : _navMotion.cameraBearingDeg;
        final seconds = fix == null ? 0.4 : 0.35;
        _navCam.beginBlend(
          NavCameraPose(
            lat: cam.target.latitude,
            lon: cam.target.longitude,
            zoom: cam.zoom,
            // Сразу крутим к курсу стрелки — иначе «едем вниз» на north-up.
            azimuth: wantAz,
            tilt: cam.tilt,
          ),
          seconds: seconds,
        );
      },
      onError: (Object _) {
        prepareTimeout?.cancel();
        if (mounted) _hardSnapYandexNavCamera();
      },
    ).whenComplete(() {
      prepareTimeout?.cancel();
      _yxCamPreparing = false;
      _yxCamManualWas = _manualCameraPose;
      _yxCalibAt = null;
      if (mounted) _requestNavFrame();
    });
  }

  /// Раз в полсекунды сверяем, где стрелка реально стоит на экране, и
  /// подправляем вынос камеры: в наклоне формула не точна, а панели снизу
  /// меняют высоту — стрелка должна держаться в одной точке.
  void _calibrateYandexFollow(ym.YandexMapController c, GeoFix fix) {
    if (_navCam.blending) return;
    final want = _navCam.anchorPx;
    if (want.abs() < 12) return;
    final view = _mapViewSize;
    if (view.height < 80) return;
    final now = DateTime.now();
    final last = _yxCalibAt;
    if (last != null && now.isBefore(last)) return;
    _yxCalibAt = now.add(const Duration(milliseconds: 500));
    final gen = ++_yxCalibGen;
    final dpr = _mapDevicePixelRatio();
    c.getScreenPoint(ym.Point(latitude: fix.lat, longitude: fix.lon)).then<void>(
      (sp) {
        if (!mounted || gen != _yxCalibGen || sp == null) return;
        if (!_navCam.engaged || _navCam.blending) return;
        final dx = sp.x / dpr - view.width / 2;
        final below = sp.y / dpr - view.height / 2;
        // Стрелка должна быть на оси экрана; иначе замер не про эту позу.
        if (dx.abs() > 48) return;
        _navCam.calibrate(
          measuredBelowCenterPx: below,
          wantedBelowCenterPx: want,
        );
        if ((below - want).abs() < 3) {
          // Сошлось — проверяем реже.
          _yxCalibAt = DateTime.now().add(const Duration(milliseconds: 2500));
        } else {
          _requestNavFrame();
        }
      },
      onError: (Object _) {},
    );
  }

  // ---------------------------------------------------------------------
  // FlutterMap (2ГИС / OSM)

  /// Ведение в 2D: стрелка в центре, зум остаётся за пользователем.
  /// Жест снимает ведение через onPositionChanged, возврат — «К машине».
  void _followFlutterMapNav() {
    if (!_flutterMapReady || !_navRouteActive || !_navRouteConfirmed) return;
    if (_navCameraDetached || _mapCameraDetached) return;
    final fix = _navMotion.displayFix;
    if (fix == null || !_navMotion.hasPose) return;
    try {
      _mapController.move(
        latlng.LatLng(fix.lat, fix.lon),
        _mapController.camera.zoom,
      );
    } catch (_) {}
  }

  /// Трек идущей записи + текущая точка; пересобирается раз в новую точку.
  List<latlng.LatLng> _phoneRecordLine() {
    final r = PhoneRouteRecorder.instance;
    if (!r.recording || r.pointCount < 1) {
      _recLine = const [];
      _recLineCount = -1;
      return const [];
    }
    final live = r.livePoint;
    final was = _recLineLive;
    if (_recLineCount == r.pointCount &&
        _recLineSession == r.startedAt &&
        was?.lat == live?.lat &&
        was?.lon == live?.lon) {
      return _recLine;
    }
    final pts = r.pointsRange(0, r.pointCount);
    final out = <latlng.LatLng>[
      for (final p in pts) latlng.LatLng(p.lat, p.lon),
    ];
    if (live != null &&
        (pts.isEmpty ||
            (pts.last.lat - live.lat).abs() > 1e-7 ||
            (pts.last.lon - live.lon).abs() > 1e-7)) {
      out.add(latlng.LatLng(live.lat, live.lon));
    }
    _recLine = out;
    _recLineCount = r.pointCount;
    _recLineSession = r.startedAt;
    _recLineLive = live;
    return out;
  }

  /// Подвижные линии FlutterMap: запись и остаток маршрута от позы стрелки.
  List<Polyline> _navFlutterPolylines() {
    final out = <Polyline>[];
    // Во время ведения телефонный трек не рисуем — путается с маршрутом.
    if (!_navRouteConfirmed) {
      final rec = _phoneRecordLine();
      if (rec.length >= 2) {
        out.add(
          Polyline(
            points: rec,
            color: _MapScreenState._kPhoneRecordTrackColor,
            strokeWidth: 5,
          ),
        );
      }
    }
    final ribbon = _navRibbon();
    if (ribbon == null || ribbon.isEmpty) return out;
    final canTrim = _navMotion.hasPose && _navMotion.displayFix != null;
    if (_navRouteConfirmed && !canTrim) return out;
    final fix = _navMotion.displayFix;
    final pin = fix == null ? null : (lat: fix.lat, lon: fix.lon);
    // Тот же cut, что у Yandex: не впереди стрелки.
    final pinM = pin == null
        ? null
        : ribbon.projectPin(pin, aroundM: _navMotion.trimProgressMeters);
    final m = canTrim
        ? ribbon.drawCutM(
            _navMotion.trimProgressMeters,
            pin: pin,
            pinM: pinM,
          )
        : 0.0;
    void addLine(List<RibbonPoint> pts, Color color, double width) {
      if (pts.length < 2) return;
      out.add(
        Polyline(
          points: [for (final p in pts) latlng.LatLng(p.lat, p.lon)],
          color: color,
          strokeWidth: width,
        ),
      );
    }

    final casingW = _MapScreenState._kNavRouteSelectedWidth +
        _MapScreenState._kNavRouteCasingExtra;
    RibbonPoint? caseStart;
    RibbonPoint? caseEnd;
    final caseChunks = ribbon.casingChunks;
    if (caseChunks.isEmpty) {
      final casing = ribbon.lockStartToArrow(
        const [],
        pin,
        cutM: m,
        pinM: pinM,
      );
      if (casing.isNotEmpty) caseStart = casing.first;
      addLine(casing, RouteTrafficColors.casing, casingW);
    } else {
      final first = RouteRibbon.firstChunkAt(caseChunks, m);
      var attached = false;
      for (var i = first; i < caseChunks.length; i++) {
        final chunk = caseChunks[i];
        late final List<RibbonPoint> pts;
        if (!attached) {
          pts = ribbon.lockStartToArrow(
            const [],
            pin,
            cutM: m,
            toM: chunk.endM,
            pinM: pinM,
          );
          if (pts.length < 2) continue;
          attached = true;
          caseStart = pts.first;
        } else {
          pts = List<RibbonPoint>.of(chunk.points);
          if (caseEnd != null && pts.isNotEmpty) pts[0] = caseEnd;
        }
        if (pts.length < 2) continue;
        caseEnd = pts.last;
        addLine(pts, RouteTrafficColors.casing, casingW);
      }
    }

    final colorChunks = ribbon.colorChunks;
    var colorDrawn = false;
    if (colorChunks.isNotEmpty) {
      final first = RouteRibbon.firstChunkAt(colorChunks, m);
      var attached = false;
      RibbonPoint? colorEnd;
      for (var i = first; i < colorChunks.length; i++) {
        final chunk = colorChunks[i];
        late final List<RibbonPoint> pts;
        if (!attached) {
          pts = ribbon.lockStartToArrow(
            const [],
            pin,
            cutM: m,
            toM: chunk.endM,
            pinM: pinM,
          );
          if (pts.length < 2) continue;
          if (caseStart != null) pts[0] = caseStart;
          attached = true;
        } else {
          pts = List<RibbonPoint>.of(chunk.points);
          if (colorEnd != null && pts.isNotEmpty) pts[0] = colorEnd;
        }
        if (pts.length < 2) continue;
        colorEnd = pts.last;
        colorDrawn = true;
        addLine(pts, chunk.color, _MapScreenState._kNavRouteSelectedWidth);
      }
    }
    if (!colorDrawn && caseStart != null) {
      final fallback = ribbon.lockStartToArrow(
        const [],
        pin,
        cutM: m,
        pinM: pinM,
      );
      addLine(
        fallback,
        RouteTrafficColors.severe,
        _MapScreenState._kNavRouteSelectedWidth,
      );
    }
    return out;
  }
}
