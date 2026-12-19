import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;
import 'package:latlong2/latlong.dart' as latlng;
import 'package:speech_to_text/speech_to_text.dart';
import '../navigation/carsoul_libre_map.dart';
import '../navigation/drive_camera.dart';
import '../navigation/map_camera_bridge.dart';
import '../navigation/map_nav_dialog.dart';
import '../navigation/destination_history_store.dart';
import '../navigation/nav_arrow_painter.dart';
import '../navigation/nav_follow_camera.dart';
import '../navigation/nav_marker_morph.dart';
import '../navigation/active_route_session.dart';
import '../navigation/navigation_motion.dart';
import '../navigation/navigation_progress.dart';
import '../navigation/navigation_task.dart';
import '../navigation/navigation_voice.dart';
import '../navigation/phone_fix_source.dart';
import '../navigation/route_from_pending_store.dart';
import '../navigation/route_plan.dart';
import '../navigation/route_ribbon.dart';
import '../services/carsoul_command_registry.dart';
import '../services/voice_screen_launcher.dart';
import '../utils/chat_intent.dart';
import '../navigation/route_traffic_colors.dart';
import '../navigation/traffic_overlay_model.dart';
import '../navigation/vehicle_position.dart';
import '../navigation/vehicle_position_settings.dart';
import '../navigation/yandex_fast_objects.dart';
import '../navigation/yandex_map_camera.dart';
import '../navigation/yandex_nav_layer.dart';
import '../widgets/camera_control_orb.dart';
import '../widgets/map_compass_button.dart';
import '../widgets/map_zoom_controls.dart';
import '../services/backend_geocoding_service.dart';
import '../services/backend_routing_service.dart';
import '../services/car_speech_service.dart';
import '../services/car_voice_choice.dart';
import '../services/now_playing_media_service.dart';
import '../services/voice_action_router.dart';
import '../services/voice_dialog_context.dart';
import '../services/voice_intent_resolver.dart';
import '../widgets/map_composer_bar.dart';
import '../services/music_player_ui.dart';
import '../services/music_voice_actions.dart';
import '../services/music_voice_query.dart';
import '../widgets/map_music_mini_player.dart';
import '../widgets/music_source_sheet.dart';
import '../models/car.dart';
import '../models/community_map_point.dart';
import '../models/saved_place.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../providers/map_provider_settings.dart';
import '../services/mileage_sync_service.dart';
import '../services/odometer_refresh_coordinator.dart';
import '../services/telemetry_snapshot_service.dart';
import '../services/user_account_store.dart';
import '../services/virtual_odometer_service.dart';
import '../services/car_telemetry_cache.dart';
import '../services/car_weather_engagement_service.dart';
import '../utils/app_locale.dart';
import '../services/widget_data_service.dart';
import '../services/telemetry_poll_gate.dart';
import '../services/telemetry_track_loader.dart';
import '../utils/constants.dart';
import '../utils/distance_format.dart';
import '../utils/gps_segment_filter.dart';
import '../utils/telemetry_coords_utils.dart';
import '../utils/telemetry_link.dart';
import '../utils/telemetry_time_utils.dart';
import '../utils/prefs_parsing.dart';
import '../utils/feature_flags.dart';
import '../widgets/outline_voice_button.dart';
import '../utils/saved_places_storage.dart';
import '../services/track_road_fill_service.dart';
import '../services/pedestrian_route_service.dart';
import '../services/car_park_case_service.dart';
import '../services/nearby_poi_service.dart';
import '../services/sos_client.dart';
import '../models/sos_alert.dart';
import '../widgets/map_places_actions_panel.dart';
import '../widgets/map_weather_chip.dart';
import '../widgets/tab_circle_action_button.dart';
import 'garage_chat_thread_screen.dart';
import '../widgets/free_tier_ui.dart';
import 'tracker_benefits_screen.dart';
import '../ui/hub_theme.dart';
import '../models/geo_point.dart';
import '../services/gpx_service.dart';
import '../widgets/routes_menu_sheet.dart';
import '../widgets/save_route_sheet.dart';
import '../widgets/sos_help_sheet.dart';
import '../services/phone_route_recorder.dart';
import '../services/saved_route_map_preview.dart';
import '../models/saved_route.dart';

part 'map_community.part.dart';
part 'map_telemetry.part.dart';
part 'map_sos.part.dart';
part 'map_routes.part.dart';
part 'map_nav_layer.part.dart';

/// Единый стиль карты для Яндекс / 2ГИС / OSM
const double _kMapDefaultLat = 55.751244;
const double _kMapDefaultLon = 37.618423;
const double _kMapDefaultZoom = 12.0;
const double _kCarFocusZoom = 15.5;
const double _kMapCarCircleRadius = 20.0;
const double _kMapLabelFontSize = 10.2;
const double _kMapLabelFontSizeCompact = 9.6;
const double _kMapTrackMarkerExtent = 22.0;
const double _kMapTrackInnerExtent = 12.0;
const double _kMapTrackBorderWidth = 2.0;
const int _kMapTrackYandexBitmapPx = 66;

/// Круглые кнопки «Авто» / «Я» у нижней панели карты.
const double _kMapControlFabSize = 48.0;
const int _kMapMyLocationYandexBitmapPx = 72;
// Yandex MapKit визуально рисует BitmapDescriptor меньше, чем Flutter widgets,
// поэтому поднимаем scale, чтобы совпасть с 2ГИС/OSM.
const double _kYandexMeScale = 1.8;
const double _kYandexTrackScale = 1.6;

/// Маркер сохранённого места на Яндексе: bitmap уже в физических пикселях (36×logical×DPR), scale ≈ 1.
const double _kYandexSavedPlacePlacemarkScale = 1.0;

/// Размер квадрата маркера сохранённых мест на 2ГИС/OSM (flutter_map).
const double _kSavedPlaceMarkerExtent = 36;

/// Результат поиска POI (заправки, СТО, парковки) через Overpass API
class _PoiResult {
  final latlng.LatLng point;
  final String name;
  _PoiResult({required this.point, required this.name});
}

/// Точка трека с полями, нужными для раскраски и отображения параметров.
class _TrackPointData {
  final latlng.LatLng latLng;
  final double? speed;
  final DateTime? timestamp;
  final double? course;
  final int? mileage;
  final bool? ignition;
  final double? altitude;
  /// Точка достроена вместо GPS-прострела — не ставим на неё маркер.
  final bool synthetic;
  /// Перед этой точкой — разрыв трека (долго не было данных).
  final bool breakBefore;

  const _TrackPointData({
    required this.latLng,
    this.speed,
    this.timestamp,
    this.course,
    this.mileage,
    this.ignition,
    this.altitude,
    this.synthetic = false,
    this.breakBefore = false,
  });
}

/// Экран карты
class MapScreen extends StatefulWidget {
  final Car car;

  /// При true при открытии экрана автоматически запускается поиск ближайших СТО (например, из раздела «Ближайшие СТО»).
  final bool initialSearchSto;

  /// Внутренний поиск POI при открытии (АЗС, шиномонтаж, автомойка…).
  final String? initialNearbyQuery;

  /// Адрес/маршрут из чата: сразу геокодер + панель навигации.
  final String? initialRouteQuery;

  /// Вызывается после выполнения initialSearchSto / initialNearbyQuery / initialRouteQuery.
  final VoidCallback? onSearchStoDone;
  /// С чата «дело после парковки» — центрировать камеру на точке.
  final bool focusParkCase;

  /// Вкладка карты на экране. В фоне слой «я» Яндекса выключается, запись поездки не трогается.
  final bool active;

  /// Голос «открой экономику» и т.п. — вкладки/экраны с главной.
  final Future<String?> Function(String raw)? onVoiceOpenCommand;

  const MapScreen({
    super.key,
    required this.car,
    this.active = true,
    this.initialSearchSto = false,
    this.initialNearbyQuery,
    this.initialRouteQuery,
    this.onSearchStoDone,
    this.focusParkCase = false,
    this.onVoiceOpenCommand,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  bool _listExpanded = false;
  bool _carsPickerExpanded = false;
  List<Car> _userCars = const [];
  /// Доп. машины на карте (кроме текущей [widget.car]).
  final Set<int> _overlayCarIds = {};
  final Map<int, latlng.LatLng> _overlayCarPoints = {};
  final Map<int, String> _overlayCarLabels = {};
  /// Когда последний раз получили координаты (для зелёного/красного сигнала).
  final Map<int, DateTime> _carTelemetryAt = {};
  /// Иконки оверлей-машин (своя аватарка / кличка на каждую).
  final Map<int, ym.BitmapDescriptor> _mapkitOverlayCarIcons = {};
  int? _mapFocusCarId;
  final MapController _mapController = MapController();
  bool _flutterMapReady = false;

  /// Лимит кадров ожидания [onMapReady] flutter_map (избегаем бесконечного цикла).
  static const int _kFlutterMapReadyMaxFrames = 120;
  List<SavedPlace> _savedPlaces = [];
  CarParkCase? _parkCase;
  bool _communityLayerVisible = false;
  List<CommunityMapPoint> _communityPoints = [];
  Set<String> _communityEnabledCategories = {};
  bool _communityLoading = false;
  Timer? _communityReloadDebounce;
  List<SosAlert> _activeSosAlerts = const [];
  Timer? _sosPollTimer;

  void _replaceActiveSosAlerts(List<SosAlert> items) {
    if (!mounted) return;
    setState(() {
      _activeSosAlerts = items;
      _invalidateYandexMapObjectsCache();
    });
  }

  String get _savedPlacesKey {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    return SavedPlacesStorage.storageKey(
      userEmail: auth.email ?? '',
    );
  }

  latlng.LatLng? _lastMapCenter;

  /// Точки трека, который рисуем на карте (полилиния)
  List<latlng.LatLng> _trackPoints = [];

  /// Богатые точки трека (скорость/зажигание/время) для раскраски и тап-деталей.
  List<_TrackPointData> _trackData = [];
  Timer? _carLocationAutoRefreshTimer;
  Timer? _mapMileageCatchupTimer;
  Timer? _telemetryPanelRefreshTimer;
  bool _isRefreshingCarLocation = false;
  bool _yandexTilesChecked = false;
  ym.YandexMapController? _yandexController;
  final Map<String, ym.BitmapDescriptor> _mapkitIconCache = {};
  bool _mapkitIconsReady = false;
  ym.BitmapDescriptor? _mapkitCarIcon;
  ym.BitmapDescriptor? _mapkitPlaceIcon;
  ym.BitmapDescriptor? _mapkitTrackPointIcon;
  ym.BitmapDescriptor? _mapkitMyLocationIcon;
  String? _carAvatarPhotoPath;
  String? _userAvatarPhotoPath;
  String _userMapLabel = 'Я';

  // Плавающее окно с треком/периодом/датчиками (вместо bottom sheet)
  bool _telemetryPanelVisible = false;
  String? _telemetryPanelTitle;
  List<Widget> _telemetryPanelBodyWidgets = [];
  /// Для какой машины открыта панель телематики (иначе refresh сбрасывает на основную).
  int? _telemetryPanelCarId;

  /// Подпись периода загруженного трека и длина линии по точкам (для бейджа у маркера авто).
  String? _trackSummaryPeriodText;
  double? _trackSummaryPathKm;
  bool _freeTierDemoTrackLoaded = false;

  /// Воспроизведение построенного трека (машинка едет по линии).
  bool _trackReplayActive = false;
  bool _trackReplayPlaying = false;
  /// Шаг скорости: 0=обычная (×1), 1=×2, 2=×4 от реального времени трека.
  int _trackReplaySpeedStep = 0;
  static const List<double> _trackReplaySpeedRates = [1.0, 2.0, 4.0];
  latlng.LatLng? _trackReplayPoint;
  int _trackReplaySeg = 0;
  double _trackReplaySegT = 0;
  /// 0..1 прогресс вдоль трека (для ползунка).
  double _trackReplayProgress = 0;
  DateTime? _trackReplayLastTick;
  Timer? _trackReplayTimer;
  DateTime? _trackReplayLastCameraFollow;
  bool _trackReplayScrubbing = false;
  DateTime? _phoneRecordLastCameraFit;
  Timer? _phoneRecordUiTimer;
  Timer? _saveMapStateDebounce;
  Timer? _navFixUiTimer;
  DateTime? _lastNavFixUiAt;
  bool _navFixUiScheduled = false;
  /// Кумулятивные длительности сегментов (мс) для seek.
  List<double> _trackReplayCumMs = const [0];

  // Ручной выбор периода трека (UTC)
  late DateTime _manualTrackFromUtc;
  late DateTime _manualTrackToUtc;
  List<_PoiResult> _poiResults = [];
  bool _poiSearchLoading = false;
  latlng.LatLng? _myLocationPoint;
  List<latlng.LatLng> _walkToCarPoints = const [];
  bool _walkToCarBusy = false;
  latlng.LatLng? _carLocationPoint;
  /// Яндекс: встроенный user layer (без placemark и без пересоздания карты).
  bool _myLocationLayerVisible = false;
  NavigationTask? _navTask;
  BackendRoutingService? _routingService;
  BackendGeocodingService? _geocodingService;
  final CarSpeechService _navSpeech = CarSpeechService();
  bool _navSpeechReady = false;
  NowPlayingSnapshot _nowPlaying = NowPlayingSnapshot.empty;
  bool _musicPanelPinned = false;
  DateTime? _lastMusicOfferAt;
  /// Чтобы музыка не запрещала руками раскрыть панель маршрута.
  bool _wasMusicShowingPlayer = false;
  /// Автосворачивание панели — один раз на сессию плеера (без хлопков от тиков MediaSession).
  bool _musicAutoCollapsedNav = false;

  bool get _musicPlayerVisible =>
      MusicPlayerUi.instance.visible &&
      (_nowPlaying.showPlayer || _musicPanelPinned);

  void _showMusicUi() {
    _musicPanelPinned = true;
    MusicPlayerUi.instance.open();
  }

  void _hideMusicUi({bool pause = false}) {
    _musicPanelPinned = false;
    unawaited(MusicPlayerUi.instance.close(pause: pause));
  }
  List<GeocodeResult> _geocodeCandidates = const [];
  bool _geocodeBusy = false;
  /// initialRouteQuery уже разобран — chrome не должен гонять геокодер второй раз.
  bool _initialRouteQueryHandled = false;
  /// Задел: сегменты пробок пока не рисуем.
  // ignore: unused_field
  TrafficOverlayModel _trafficOverlay = TrafficOverlayModel.empty;

  /// Яркая линия маршрута; на 3D шире + обводка, цвет по пробкам из манёвров.
  static const Color _kNavRouteSelectedColor = Color(0xFF1E88E5);
  static const Color _kNavRouteAltColor = Color(0xFF90CAF9);
  static const Color _kNavDestinationColor = Color(0xFFB71C1C);
  /// 2D как у Яндекса: тонкая цветная лента + чуть шире белая рубашка.
  static const double _kNavRouteSelectedWidth = 6.5;
  static const double _kNavRouteAltWidth = 4.5;
  static const double _kNavRouteCasingExtra = 2.5;
  /// Libre 3D: альтернативы (выбранную ленту рисует сам CarsoulLibreMap).
  static const double _kNavRouteAltWidth3d = 5.5;

  bool _mapToolsExpanded = false;
  /// Ручной bearing/tilt с Camera Control Orb (только 3D / Yandex).
  bool _manualCameraPose = false;
  double _manualBearingDeg = 0;
  double _manualTiltDeg = YandexMapCamera.driveTiltDeg;
  final MapCameraBridge _cameraBridge = MapCameraBridge();
  /// Измеренная высота панели маршрута (для постоянного зазора до orb/zoom).
  double _navChromeMeasuredH = 0;
  /// Высота панели проигрывателя трека — zoom/orb поднимаются над ней.
  double _trackBarMeasuredH = 0;
  static const double _kOrbAbovePanelGap = 10.0;
  bool _navDialogExpanded = true;
  /// Маршрут подтверждён двойным тапом — навигация активна (альты НЕ стираем).
  bool _navRouteConfirmed = false;
  int? _navRouteArmedIndex;
  DateTime? _navRouteArmedAt;
  /// Авто-перестроение при устойчивом off-route.
  DateTime? _offRouteSince;
  DateTime? _lastAutoRerouteAt;
  bool _autoRerouteBusy = false;
  /// Быстрее, как в навигаторе: ушли с дороги → почти сразу новый путь.
  static const Duration _kOffRouteHold = Duration(milliseconds: 1200);
  static const Duration _kRerouteCooldown = Duration(seconds: 8);
  /// История пунктов назначения над композером.
  bool _composerFocused = false;
  List<DestinationHistoryEntry> _destinationHistory = const [];
  /// 2D/навигация: пользователь увёл карту пальцем — не форсируем recenter.
  bool _navCameraDetached = false;
  /// 2D вне маршрута: ручной pan — не возвращаем камеру телеметрией/follow.
  bool _mapCameraDetached = false;
  /// После жеста на маршруте — снова heading-up (как в Я.Навигаторе).
  Timer? _navFollowResumeTimer;
  /// Свободный обзор после pan: слишком короткий интервал ощущается как
  /// «карта не двигается, только зум» — follow мгновенно возвращает центр.
  static const Duration _kNavFollowResumeAfter = Duration(seconds: 10);
  /// Один resume за раз (lifecycle + вкладка карты не дублируют poll/snap).
  Future<void>? _resumeNavInFlight;
  /// Отмена устаревшего softBlends после смены маршрута.
  int _navSoftBlendGen = 0;
  final TextEditingController _mapComposerController = TextEditingController();
  final FocusNode _mapComposerFocus = FocusNode();
  /// «Маршрут отсюда»: ждём точку/адрес назначения.
  RouteLatLon? _routeFromPending;
  /// Маршрут построен от точки на карте — ведение после входа телефона на линию.
  bool _navAwaitingPhoneJoin = false;
  List<String> _mapRouteSuggestions = const [];
  /// Максимум ближайших адресов в панели выбора (высота = по числу строк).
  static const int _kMaxAddressSuggestions = 5;
  bool _mapVoiceListening = false;
  final SpeechToText _mapSpeech = SpeechToText();
  final GuidanceHold _guidanceHold = GuidanceHold();
  final NavigationMotion _navMotion = NavigationMotion();
  /// Живой остаток (кеш маршрута + progress) — не замороженный plan.eta.
  double? _navRemainingDistanceM;
  int? _navRemainingEtaS;
  int _navEtaUiBucket = -1;
  int _navDistUiBucket = -1;
  /// Доехали до конца — текст/голос «приехали» один раз за сессию маршрута.
  bool _navArrived = false;
  bool _navArrivalAnnounced = false;
  GeoFix? _trackerFix;
  bool _follow3d = true;
  bool _navChromeReady = false;
  int _follow3dEpoch = 0;
  /// car | phone — кто сейчас в фокусе 3D; кнопки не перебивают друг друга.
  String _follow3dTarget = 'car';
  bool _myLocationBusy = false;
  int _myLocationRequestGen = 0;

  /// Снимок погоды (точка последнего GPS машины), с бэкенда / Open-Meteo.
  Map<String, dynamic>? _carWeatherJson;
  DateTime? _weatherFetchedAt;
  latlng.LatLng? _weatherFetchedForPoint;
  static const Duration _weatherMinRefresh = Duration(minutes: 12);
  static const double _weatherRelocateKm = 40.0;
  List<ym.MapObject>? _yandexMapObjectsCache;
  String? _yandexMapObjectsCacheKey;

  /// Тик слоя ведения: перестраивает только карту (стрелка, остаток ленты,
  /// хвост записи), а не весь экран.
  final ValueNotifier<int> _navLayerTick = ValueNotifier<int>(0);
  final YandexRibbonLayer _yxRibbonLayer = YandexRibbonLayer();
  final YandexRecordTrackLayer _yxRecordLayer = YandexRecordTrackLayer();
  final NavFollowCamera _navCam = NavFollowCamera();
  final NavMarkerMorph _markerMorph = NavMarkerMorph();
  ym.BitmapDescriptor? _navArrowIcon;
  bool _navArrowIconBusy = false;

  /// Лента выбранного маршрута: одна геометрия для стрелки, обрезки и линии.
  RouteRibbon? _navRibbonCache;
  RoutePlan? _navRibbonPlan;

  /// Неподвижный слой Яндекса (места, SOS, треки, альтернативы) одним объектом.
  FastCollection? _yxStaticLayer;
  bool _yxStaticCheck = true;
  FastCollection? _yxStaticSent;
  List<ym.MapObject> _yxDynSent = const [];
  ym.YandexMap? _yxMapWidget;
  String? _yxMapKey;

  /// Нативная карта создана: до этого плагин считает diff от стартового набора.
  bool _yxMapLive = false;

  /// Иконки меток, уже лежащие в нативе (id → ключ): дальше шлём только позу.
  final Map<String, Object?> _yxIconSent = {};

  bool _yxCamBusy = false;
  bool _yxCamPreparing = false;
  bool _yxCamManualWas = false;
  NavCameraPose? _yxCamSent;
  /// Последняя поза, пока канал MapKit занят — не теряем кадры.
  NavCameraPose? _yxCamPending;

  /// Не раньше этого момента — следующий замер позиции стрелки на экране.
  DateTime? _yxCalibAt;
  int _yxCalibGen = 0;

  /// Линия идущей записи для FlutterMap (пересборка раз в новую точку).
  List<latlng.LatLng> _recLine = const [];
  int _recLineCount = -1;
  DateTime? _recLineSession;
  GeoPoint? _recLineLive;

  /// Точка экрана для стрелки при ведении, px ниже центра карты.
  double _navAnchorPx = 120;
  Size _mapViewSize = Size.zero;
  int? _navFrameId;
  Duration? _navPumpTs;
  Duration? _navLayerBumpTs;
  bool _navPumpQueued = false;
  DateTime? _navStatsAt;
  Offset? _mapPointerStart;
  int _mapPointers = 0;

  bool _sameMapPoint(latlng.LatLng? a, latlng.LatLng b, {double maxMeters = 4}) {
    if (a == null) return false;
    return _haversineKmLatLng(a, b) * 1000.0 <= maxMeters;
  }

  /// Подпись неподвижного слоя. Поза машины/стрелки, остаток ленты и трек
  /// записи сюда не входят — они в слое ведения и не сбрасывают этот кеш.
  String _yandexMapObjectsCacheSignature() {
    return 'c${widget.car.id}_'
        'r${_yandexReplayMarkerShown ? 1 : 0}_'
        'i${(_mapkitIconsReady && _mapkitCarIcon != null) ? 1 : 0}_'
        't${_trackData.length}_'
        's${_savedPlaces.length}_'
        'pc${_parkCase?.lat.toStringAsFixed(5)}_${_parkCase?.lon.toStringAsFixed(5)}_'
        'w${_walkToCarPoints.length}_'
        'co${_communityLayerVisible ? _filteredCommunityPoints.length : 0}_'
        'sr${SavedRouteMapPreview.instance.points.length}_'
        'pr${PhoneRouteRecorder.instance.recording ? 1 : 0}_'
        'sos${_activeSosAlerts.map((a) => '${a.id}:${a.latitude.toStringAsFixed(4)},${a.longitude.toStringAsFixed(4)}').join('|')}_'
        'nav${_navTask?.phase.name}_${_navTask?.selectedRouteIndex}_'
        '${_navRouteConfirmed ? 1 : 0}_'
        '${_navTask?.routes.length ?? 0}_'
        '${_navTask?.selectedRoute?.geometry.length ?? 0}';
  }

  /// Телефон и машина примерно вместе — можно вести «машинкой» по ленте.
  static const double _kNavColocateMeters = 100;

  bool get _navPhoneCarColocated {
    if (!_navRouteActive) return true;
    final phone = PhoneFixSource.instance.fix ?? _positionChoice.phone;
    final tracker = _trackerFix;
    if (phone == null || tracker == null) return false;
    if (tracker.source != PositionSourceKind.tracker) return false;
    final age = DateTime.now().toUtc().difference(tracker.at.toUtc());
    if (age > const Duration(minutes: 10)) return false;
    return _haversineMeters(phone.lat, phone.lon, tracker.lat, tracker.lon) <=
        _kNavColocateMeters;
  }

  bool get _phoneRouteRecordingActive => PhoneRouteRecorder.instance.recording;

  List<ym.MapObject> _dedupeYandexMapObjects(List<ym.MapObject> raw) {
    final seen = <String>{};
    final out = <ym.MapObject>[];
    for (final o in raw) {
      final id = o.mapId.value;
      if (seen.contains(id)) continue;
      seen.add(id);
      out.add(o);
    }
    return out;
  }

  /// Неподвижный слой карты. Подпись сверяется только после сборки экрана
  /// ([_yxStaticCheck]); на кадрах ведения отдаётся тот же экземпляр.
  FastCollection _yandexMapObjectsForWidget() {
    final hit = _yxStaticLayer;
    if (hit != null && _yandexMapObjectsCache != null) {
      if (!_yxStaticCheck) return hit;
      if (_yandexMapObjectsCacheKey == _yandexMapObjectsCacheSignature()) {
        _yxStaticCheck = false;
        return hit;
      }
    }
    final built = fastMapObjects(
      _dedupeYandexMapObjects(_buildYandexMapObjects()),
    );
    _yandexMapObjectsCacheKey = _yandexMapObjectsCacheSignature();
    _yandexMapObjectsCache = built;
    _yxStaticCheck = false;
    return _yxStaticLayer = FastCollection(
      mapId: const ym.MapObjectId('cs_static_layer'),
      mapObjects: built,
    );
  }

  void _invalidateYandexMapObjectsCache() {
    _yandexMapObjectsCache = null;
    _yandexMapObjectsCacheKey = null;
    // Иначе кадры ведения (_yxStaticCheck=false) держат старый слой с «А»
    // и полной превью-лентой после «Поехали».
    _yxStaticLayer = null;
    _yxStaticSent = null;
  }

  Widget _buildCarMarkerWidget() {
    final p = _carAvatarPhotoPath;
    if (p != null && p.isNotEmpty) {
      return ClipOval(
        child: Image.file(
          File(p),
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              const Icon(Icons.directions_car, color: Colors.red, size: 32),
        ),
      );
    }
    return const Icon(Icons.directions_car, color: Colors.red, size: 32);
  }

  /// Короткая подпись в UI (маркер / чип). Для матчинга — [_placeMatchKey].
  String _normalizePlaceName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return trimmed;
    return trimmed.length <= 10 ? trimmed : trimmed.substring(0, 10);
  }

  /// Полное имя места для поиска («путь дом каскад» не режем до 10 символов).
  static String _placeMatchKey(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  String _carPanelTitle() {
    final name = widget.car.getDisplayName().trim();
    final plate = widget.car.licensePlate.trim();
    if (plate.isEmpty) return name;
    return '$name  $plate';
  }

  /// Небольшие emoji-иконки для сохранённых мест по их типу.
  String _emojiForPlace(String iconId) {
    switch (iconId) {
      case SavedPlaceIcons.home:
        return '🏠';
      case SavedPlaceIcons.work:
        return '💼';
      case SavedPlaceIcons.star:
        return '⭐';
      case SavedPlaceIcons.favorite:
        return '❤️';
      case SavedPlaceIcons.car:
        return '🚗';
      default:
        return '📍';
    }
  }

  Color _colorForPlace(String iconId) {
    switch (iconId) {
      case SavedPlaceIcons.home:
        return const Color(0xFF2E7D32); // зелёный
      case SavedPlaceIcons.work:
        return const Color(0xFF6A1B9A); // фиолетовый
      case SavedPlaceIcons.star:
        return const Color(0xFFF9A825); // жёлтый
      case SavedPlaceIcons.favorite:
        return const Color(0xFFD32F2F); // красный
      case SavedPlaceIcons.car:
        return const Color(0xFF1565C0); // синий
      default:
        return const Color(0xFF1E88E5); // синий
    }
  }

  /// Текст под иконкой авто — как в маркере 2ГИС/OSM (имя и номер в одну строку).
  String _carMapLabelOneLine() {
    final t = _carPanelTitle().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) return 'Авто';
    return t.length <= 22 ? t : '${t.substring(0, 22)}…';
  }

  Widget _buildFlutterMapMyLocationMarkerChild(
    BoxConstraints layoutConstraints,
  ) {
    final narrow = layoutConstraints.maxWidth < 380;
    final labelFs = narrow ? _kMapLabelFontSizeCompact : _kMapLabelFontSize;
    final labelText = _userMapLabel;
    final hasAvatar =
        _userAvatarPhotoPath != null && _userAvatarPhotoPath!.isNotEmpty;
    const accent = Color(0xFF1E88E5);

    final topCircle = SizedBox(
      width: _kMapCarCircleRadius * 2,
      height: _kMapCarCircleRadius * 2,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(
            color: hasAvatar ? Colors.black.withValues(alpha: 0.12) : accent,
            width: hasAvatar ? 1.0 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 3.5,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: hasAvatar
            ? Image.file(
                File(_userAvatarPhotoPath!),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.person_rounded,
                  color: accent,
                  size: _kMapCarCircleRadius * 1.35,
                ),
              )
            : Icon(
                Icons.person_rounded,
                color: accent,
                size: _kMapCarCircleRadius * 1.35,
              ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        topCircle,
        const SizedBox(height: 2),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: narrow ? 7 : 8,
            vertical: narrow ? 2.5 : 3,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: accent, width: 0.9),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.13),
                blurRadius: 3.5,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          child: Text(
            labelText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: labelFs,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFlutterMapCarMarkerChild(BoxConstraints layoutConstraints) {
    final narrow = layoutConstraints.maxWidth < 380;
    final labelFs = narrow ? _kMapLabelFontSizeCompact : _kMapLabelFontSize;
    final labelText = _carMapLabelOneLine();
    final hasAvatar =
        _carAvatarPhotoPath != null && _carAvatarPhotoPath!.isNotEmpty;

    final topCircle = SizedBox(
      width: _kMapCarCircleRadius * 2,
      height: _kMapCarCircleRadius * 2,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(
            color: hasAvatar
                ? Colors.black.withValues(alpha: 0.12)
                : const Color(0xFFB30000),
            width: hasAvatar ? 1.0 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 3.5,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: _carAvatarPhotoPath != null && _carAvatarPhotoPath!.isNotEmpty
            ? Image.file(
                File(_carAvatarPhotoPath!),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.directions_car_rounded,
                  color: const Color(0xFFB30000),
                  size: _kMapCarCircleRadius * 1.35,
                ),
              )
            : Icon(
                Icons.directions_car_rounded,
                color: const Color(0xFFB30000),
                size: _kMapCarCircleRadius * 1.35,
              ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        topCircle,
        const SizedBox(height: 2),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: narrow ? 7 : 8,
            vertical: narrow ? 2.5 : 3,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFB30000), width: 0.9),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.13),
                blurRadius: 3.5,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          child: Text(
            labelText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: labelFs,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOverlayFlutterMapCarMarker(int carId, String label) {
    return FutureBuilder<String?>(
      future: SharedPreferences.getInstance().then((prefs) async {
        final raw = prefs.getString(
          'car_${carId}_${AppConstants.avatarPhotoPathSuffix}',
        );
        if (raw == null || raw.trim().isEmpty) return null;
        return await File(raw).exists() ? raw : null;
      }),
      builder: (context, snap) {
        final path = snap.data;
        final hasAvatar = path != null && path.isNotEmpty;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: _kMapCarCircleRadius * 2,
              height: _kMapCarCircleRadius * 2,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(
                    color: hasAvatar
                        ? Colors.black.withValues(alpha: 0.12)
                        : const Color(0xFFB30000),
                    width: hasAvatar ? 1.0 : 1.2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: hasAvatar
                    ? Image.file(
                        File(path!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.directions_car_rounded,
                          color: Color(0xFFB30000),
                          size: 22,
                        ),
                      )
                    : const Icon(
                        Icons.directions_car_rounded,
                        color: Color(0xFFB30000),
                        size: 22,
                      ),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              constraints: const BoxConstraints(maxWidth: 140),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.black12),
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadParkCase());
    _restoreMapState();
    _loadCarAvatarPath().then((_) async {
      await _loadUserProfileForMap();
      if (mounted) await _prepareMapkitIcons();
    });

    final nowUtc = DateTime.now().toUtc();
    _manualTrackToUtc = nowUtc;
    _manualTrackFromUtc = nowUtc.subtract(const Duration(hours: 1));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadUserCarsForMap());
      _startCarLocationAutoRefresh();
      _maybeVerifyYandexTiles();
      // При старте фокусируем карту на авто, список машин не раскрываем.
      unawaited(_showCarLocation(zoomIn: false, togglePicker: false));
      unawaited(_runMapScreenMileageCatchup(force: true));
      unawaited(_initSosLayer());
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (auth.isFreeTier && !_freeTierDemoTrackLoaded) {
        _freeTierDemoTrackLoaded = true;
        final now = DateTime.now().toUtc();
        unawaited(_applySyntheticDemoTrack(
          rangeFrom: now.subtract(const Duration(hours: 2)),
          rangeTo: now,
        ));
      }
    });

    final nearbyQ = widget.initialNearbyQuery?.trim();
    if (widget.initialSearchSto || (nearbyQ != null && nearbyQ.isNotEmpty)) {
      final q = (nearbyQ != null && nearbyQ.isNotEmpty) ? nearbyQ : 'СТО';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _searchNearby(q, q).then((_) => widget.onSearchStoDone?.call());
      });
    }

    PhoneRouteRecorder.instance.addListener(_onPhoneRouteRecorderUpdate);
    PhoneRouteRecorder.instance.liveFix.addListener(_onRecorderLiveFix);
    PhoneFixSource.instance.addListener(_onNavigationFix);
    VehiclePositionSettings.instance.addListener(_onPositionSettingsChanged);
    _navMotion.addListener(_onNavMotionTick);
    _markerMorph.addListener(_onMarkerMorphTick);
    // Сначала места/история, потом chrome и initialRoute — иначе «домой»
    // уходит в геокодер при пустом _savedPlaces.
    unawaited(_bootstrapNavPlacesAndRoute());
    unawaited(_initNavSpeech());
    unawaited(_initNowPlaying());
    MusicPlayerUi.instance.addListener(_onMusicPlayerUiChanged);
    SavedRouteMapPreview.instance.addListener(_onSavedRouteMapPreviewUpdate);
    if (PhoneRouteRecorder.instance.recording) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onPhoneRouteRecorderUpdate();
      });
    }
  }

  static const Color _kPhoneRecordTrackColor = Color(0xFFD32F2F);
  static const Color _kSavedRoutePreviewColor = Color(0xFF6A1B9A);

  int _phoneRecordFollowPoints = -1;
  bool _phoneRecordWasRecording = false;

  void _onPhoneRouteRecorderUpdate() {
    if (!mounted) return;
    final r = PhoneRouteRecorder.instance;
    final flipped = r.recording != _phoneRecordWasRecording;
    _phoneRecordWasRecording = r.recording;
    if (r.recording) {
      _ensurePhoneRecordUiTimer();
      // Только elapsed-label — без полного rebuild (таймер UI ниже).
      if (!flipped && r.pointCount == _phoneRecordFollowPoints) return;
      _phoneRecordFollowPoints = r.pointCount;
      final live = r.livePoint;
      if (live != null) {
        final fix = latlng.LatLng(live.lat, live.lon);
        _myLocationPoint = fix;
        _carLocationPoint = fix;
        unawaited(_followPhoneRouteRecordingCamera());
      }
      // Новая точка трека меняет только слой карты — экран не перестраиваем
      // (Libre получает трек параметром виджета, ему нужен rebuild).
      if (!flipped && !_usesLibre3d(context.read<MapProviderSettings>())) {
        _navLayerTick.value++;
        return;
      }
    } else if (r.parkedAt != null) {
      _phoneRecordFollowPoints = -1;
      _carLocationPoint = latlng.LatLng(r.parkedAt!.lat, r.parkedAt!.lon);
    }
    if (!r.recording) {
      _phoneRecordLastCameraFit = null;
      _phoneRecordUiTimer?.cancel();
      _phoneRecordUiTimer = null;
    }
    setState(() {});
    _invalidateYandexMapObjectsCache();
  }

  void _ensurePhoneRecordUiTimer() {
    if (!_phoneRouteRecordingActive) {
      _phoneRecordUiTimer?.cancel();
      _phoneRecordUiTimer = null;
      return;
    }
    if (_phoneRecordUiTimer != null) return;
    // 2 с достаточно для таймера записи; 1 Гц дублировал GPS setState.
    _phoneRecordUiTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || !PhoneRouteRecorder.instance.recording) {
        _phoneRecordUiTimer?.cancel();
        _phoneRecordUiTimer = null;
        return;
      }
      if (!widget.active) return;
      setState(() {});
    });
  }

  String _phoneRecordElapsedLabel() {
    final d = PhoneRouteRecorder.instance.elapsed;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = d.inHours;
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Future<void> _followPhoneRouteRecordingCamera() async {
    if (!mounted || !_phoneRouteRecordingActive) return;
    if (_trackReplayActive || _trackReplayPlaying) return;
    // Пользователь увёл карту — не тащим камеру за записью.
    if (_mapCameraDetached) return;
    // Идёт ведение: камера у навигатора, запись пишется фоном.
    if (_navRouteActive && _navRouteConfirmed) return;
    final pts = _phoneRecordMapPoints();
    if (pts.isEmpty) return;
    final now = DateTime.now();
    final head = pts.last;
    if (pts.length == 1) {
      await _moveCameraTo(head.latitude, head.longitude, zoom: 16, animate: true);
      _phoneRecordLastCameraFit = now;
      return;
    }
    if (_phoneRecordLastCameraFit != null &&
        now.difference(_phoneRecordLastCameraFit!) <
            const Duration(milliseconds: 1400)) {
      final z = await _currentMapZoom();
      await _moveCameraTo(
        head.latitude,
        head.longitude,
        zoom: z ?? 15,
        animate: true,
      );
      return;
    }
    _phoneRecordLastCameraFit = now;
    await _fitCameraToLatLngPoints(pts);
  }

  Widget _buildPhoneRouteRecordingBanner() {
    final r = PhoneRouteRecorder.instance;
    if (!r.recording) return const SizedBox.shrink();
    final km = r.distanceKm.toStringAsFixed(2);
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(20),
      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.96),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFD32F2F),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Запись маршрута · $km км · ${_phoneRecordElapsedLabel()}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _onSavedRouteMapPreviewUpdate() {
    if (!mounted) return;
    final preview = SavedRouteMapPreview.instance;
    final show3d = context.read<MapProviderSettings>().show3d;
    setState(() {
      // В 3D follow уводил бы камеру на машину вместо маршрута.
      if (preview.active && show3d) _follow3d = false;
    });
    _invalidateYandexMapObjectsCache();
    if (preview.active) {
      final pts = preview.points
          .map((p) => latlng.LatLng(p.lat, p.lon))
          .toList();
      unawaited(_fitCameraToLatLngPoints(pts));
    }
  }

  /// Полная геометрия выбранного маршрута для chase-cam (курс вдоль ленты).
  List<({double lat, double lon})> _chaseRouteFor3d() {
    final sel = _navTask?.selectedRoute;
    if (sel == null || sel.geometry.length < 2) return const [];
    return [for (final p in sel.geometry) (lat: p.lat, lon: p.lon)];
  }

  List<CarsoulMapTrack> _tracksFor3d() {
    final out = <CarsoulMapTrack>[];
    final saved = _savedRoutePreviewMapPoints();
    if (saved.length >= 2) {
      out.add(
        CarsoulMapTrack(
          points: [
            for (final p in saved) (lat: p.latitude, lon: p.longitude),
          ],
          color: _kSavedRoutePreviewColor,
          width: 5.5,
        ),
      );
    }
    final phone = _phoneRecordMapPoints();
    if (phone.length >= 2) {
      out.add(
        CarsoulMapTrack(
          points: [
            for (final p in phone) (lat: p.latitude, lon: p.longitude),
          ],
          color: _kPhoneRecordTrackColor,
          width: 5,
        ),
      );
    }
    // Во время навигации не рисуем телематический трек — иначе «хвост»
    // позади стрелки путается с пройденным активным маршрутом.
    if (!_phoneRouteRecordingActive &&
        !_navRouteActive &&
        _trackData.length >= 2) {
      out.add(
        CarsoulMapTrack(
          points: [
            for (final p in _trackData)
              (lat: p.latLng.latitude, lon: p.latLng.longitude),
          ],
          color: const Color(0xFF1565C0),
          width: 4.5,
        ),
      );
    }
    final task = _navTask;
    if (task != null &&
        task.phase == NavigationTaskPhase.ready &&
        task.routes.isNotEmpty &&
        !_navRouteConfirmed) {
      for (var i = 0; i < task.routes.length; i++) {
        if (i == task.selectedRouteIndex) continue;
        final geom = task.routes[i].geometry;
        if (geom.length < 2) continue;
        out.add(
          CarsoulMapTrack(
            points: [for (final p in geom) (lat: p.lat, lon: p.lon)],
            color: _kNavRouteAltColor,
            width: _kNavRouteAltWidth3d,
          ),
        );
      }
      // Выбранный маршрут рисует CarsoulLibreMap (Pac-Man). Альт. — только
      // до подтверждения, иначе синий «хвост» под стрелкой.
    }
    return out;
  }

  List<latlng.LatLng> _savedRoutePreviewMapPoints() {
    final p = SavedRouteMapPreview.instance;
    if (!p.active) return const [];
    return p.points.map((e) => latlng.LatLng(e.lat, e.lon)).toList();
  }

  List<latlng.LatLng> _phoneRecordMapPoints() {
    final r = PhoneRouteRecorder.instance;
    if (!r.recording || r.pointCount < 1) return const [];
    return r.points.map((p) => latlng.LatLng(p.lat, p.lon)).toList();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Сначала ведение — не ждём аватар/иконки (иначе карта «висит»).
      if (mounted && _navRouteActive && _navRouteConfirmed) {
        unawaited(_resumeNavAfterBackground());
      }
      unawaited(() async {
        if (!TelemetryPollGate.mapTabActive) return;
        await _loadUserProfileForMap();
        await _loadCarAvatarPath();
        if (mounted) await _prepareMapkitIcons();
      }());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Держим GPS-профиль навигации, пока маршрут активен (фон).
      if (_navRouteActive && _navRouteConfirmed) {
        PhoneFixSource.instance.setWanted(true);
        PhoneFixSource.instance.setNavigationActive(true);
        // Сохраняем прогресс: после recreate не откатываемся к старту.
        ActiveRouteSession.instance
            .updateProgress(_navMotion.trimProgressMeters);
        unawaited(() async {
          final prefs = await SharedPreferences.getInstance();
          await ActiveRouteSession.instance.persist(prefs);
        }());
      }
    }
  }

  /// Свёрнули приложение и вернулись: сразу к актуальному GPS на маршруте,
  /// trim всего пройденного, продолжение ведения (как в Навигаторе).
  ///
  /// Не блокируем UI опросом GPS: мгновенный snap по кэшу + один poll в фоне.
  Future<void> _resumeNavAfterBackground() async {
    if (!mounted || !_navRouteActive || !_navRouteConfirmed) return;
    final inFlight = _resumeNavInFlight;
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final done = Completer<void>();
    _resumeNavInFlight = done.future;
    try {
      await _resumeNavAfterBackgroundBody();
    } finally {
      done.complete();
      if (identical(_resumeNavInFlight, done.future)) {
        _resumeNavInFlight = null;
      }
    }
  }

  Future<void> _resumeNavAfterBackgroundBody() async {
    if (!mounted || !_navRouteActive || !_navRouteConfirmed) return;
    PhoneFixSource.instance.setWanted(true);
    PhoneFixSource.instance.setNavigationActive(true);
    if (!_navMotion.isRunning) _navMotion.start();

    // Мгновенно: поток GPS в фоне уже мог обновить кэш.
    final cached = PhoneFixSource.instance.fix;
    if (cached != null) {
      _navMotion.snapAfterGap(cached);
      ActiveRouteSession.instance
          .updateProgress(_navMotion.trimProgressMeters);
    }
    _reengageNavFollow(forceSnap: true);

    // Один свежий замер в фоне — без 3×6 с блокировки UI/жестов.
    final phone = await PhoneFixSource.instance.pollOnce(forResume: true);
    if (!mounted || !_navRouteActive || !_navRouteConfirmed) return;
    if (phone != null) {
      _navMotion.snapAfterGap(phone);
      ActiveRouteSession.instance
          .updateProgress(_navMotion.trimProgressMeters);
      unawaited(() async {
        final prefs = await SharedPreferences.getInstance();
        await ActiveRouteSession.instance.persist(prefs);
      }());
      _reengageNavFollow(forceSnap: true);
    }
  }

  /// Снова включить heading-up follow (после жеста / фона / подтверждения).
  void _reengageNavFollow({bool forceSnap = false}) {
    _navFollowResumeTimer?.cancel();
    _navFollowResumeTimer = null;
    if (!mounted || !_navRouteActive || !_navRouteConfirmed) return;
    if (_mapPointers > 0) {
      // Палец ещё на карте — отложим, иначе сразу снова сорвёмся.
      _scheduleNavFollowResume();
      return;
    }
    final fix = _navMotion.displayFix;
    final last = _navCam.lastPose;
    var far = forceSnap;
    if (!far && fix != null && last != null) {
      far = RouteRibbon.haversineM(last.lat, last.lon, fix.lat, fix.lon) > 120;
    }
    setState(() {
      _navCameraDetached = false;
      _mapCameraDetached = false;
      _manualCameraPose = false;
      _follow3d = true;
      if (far) _follow3dEpoch++;
    });
    // forceSnap / далеко: мгновенный heading-up на стрелку (не async blend).
    if (far || forceSnap || !_navCam.engaged) {
      if (_mapSettingsNow.mapProvider == AppConstants.mapProviderYandex) {
        _hardSnapYandexNavCamera();
        return;
      }
      _navCam.release();
      _yxCamSent = null;
      _yxCamPending = null;
      _yxCamPreparing = false;
      _yxCamBusy = false;
      _navCam.engageNow();
    }
    _pumpNav();
  }

  void _scheduleNavFollowResume() {
    if (!_navRouteActive || !_navRouteConfirmed) return;
    _navFollowResumeTimer?.cancel();
    _navFollowResumeTimer = Timer(_kNavFollowResumeAfter, () {
      _navFollowResumeTimer = null;
      if (!mounted || _mapPointers > 0) return;
      _reengageNavFollow();
    });
  }

  Future<void> _loadUserProfileForMap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString(AppConstants.userEmailKey);
      final profile = await UserAccountStore.load(prefs, email);
      var path = profile.avatarPhotoPath;
      if (path != null && path.isNotEmpty && !await File(path).exists()) {
        path = null;
      }
      if (!mounted) return;
      setState(() {
        _userAvatarPhotoPath = path;
        _userMapLabel = profile.mapLabel();
      });
    } catch (_) {}
  }

  double _mapDevicePixelRatio() {
    if (!mounted) return 2.0;
    return MediaQuery.devicePixelRatioOf(context);
  }

  Future<void> _prepareMapkitIcons() async {
    // Иконки генерируем на лету (без ассетов), чтобы MapKit был самодостаточным.
    try {
      final dpr = _mapDevicePixelRatio();
      // Стрелка 3D-ведения: готовим заранее, чтобы переход был без паузы.
      unawaited(_ensureNavArrowIcon());
      // Маркер авто: те же размеры/шрифт/обводка, что и во FlutterMap (2ГИС/OSM).
      final avatarBytes =
          (_carAvatarPhotoPath != null && _carAvatarPhotoPath!.isNotEmpty)
          ? await File(_carAvatarPhotoPath!).readAsBytes()
          : null;
      final carLabel = _carMapLabelOneLine();
      _mapkitCarIcon = await _yandexCarMarkerCompositeBitmap(
        cacheKey:
            'car_y_v6_${widget.car.id}_${carLabel.hashCode}_${avatarBytes?.length ?? 0}',
        label: carLabel,
        avatarBytes: avatarBytes,
      );

      final userBytes =
          (_userAvatarPhotoPath != null && _userAvatarPhotoPath!.isNotEmpty)
          ? await File(_userAvatarPhotoPath!).readAsBytes()
          : null;
      final meLabel = _userMapLabel;
      _mapkitMyLocationIcon = await _yandexUserMarkerCompositeBitmap(
        cacheKey: 'me_y_v1_${meLabel.hashCode}_${userBytes?.length ?? 0}',
        label: meLabel,
        avatarBytes: userBytes,
      );

      _mapkitPlaceIcon = await _circleIcon(
        cacheKey: 'place_blue_16',
        color: const Color(0xFF1E88E5),
        sizePx: 16,
      );
      final tpPx = _kMapTrackYandexBitmapPx;
      _mapkitTrackPointIcon = await _trackTapPointIcon(
        cacheKey: 'tp_base_$tpPx',
        borderColor: const Color(0xFF1E88E5),
        sizePx: tpPx,
      );
      for (final c in const <Color>[
        Color(0xFF78909C),
        Color(0xFF1E88E5),
        Color(0xFF43A047),
        Color(0xFFD32F2F),
      ]) {
        _mapkitIconCache['tp_${c.value}_$tpPx'] = await _trackTapPointIcon(
          cacheKey: 'tp_${c.value}_$tpPx',
          borderColor: c,
          sizePx: tpPx,
        );
      }

      // Сохранённые места: квадрат 36×36 как на 2ГИС/OSM, рендер в DPR для чёткого текста.
      for (final sp in _savedPlaces) {
        final icon = await _savedPlaceSquareYandexIcon(
          place: sp,
          pixelRatio: dpr,
        );
        _mapkitIconCache[_savedPlaceYandexCacheKey(sp.id, dpr)] = icon;
      }
      if (mounted) {
        setState(() => _mapkitIconsReady = true);
        _invalidateYandexMapObjectsCache();
      }
    } catch (_) {
      // Если не получилось — MapKit всё равно покажет объекты без кастомных иконок.
      if (mounted) {
        setState(() => _mapkitIconsReady = true);
        _invalidateYandexMapObjectsCache();
      }
    }
  }

  Future<void> _loadCarAvatarPath() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'car_${widget.car.id}_${AppConstants.avatarPhotoPathSuffix}';
      final raw = prefs.getString(key);
      if (!mounted) return;
      if (raw == null || raw.trim().isEmpty) {
        setState(() => _carAvatarPhotoPath = null);
        return;
      }
      final ok = await File(raw).exists();
      if (!mounted) return;
      setState(() => _carAvatarPhotoPath = ok ? raw : null);
      _invalidateYandexMapObjectsCache();
    } catch (_) {
      if (mounted) setState(() => _carAvatarPhotoPath = null);
    }
  }

  Future<Uint8List?> _avatarBytesForCarId(int carId) async {
    if (carId == widget.car.id) {
      final p = _carAvatarPhotoPath;
      if (p == null || p.isEmpty) return null;
      try {
        return await File(p).readAsBytes();
      } catch (_) {
        return null;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(
        'car_${carId}_${AppConstants.avatarPhotoPathSuffix}',
      );
      if (raw == null || raw.trim().isEmpty) return null;
      if (!await File(raw).exists()) return null;
      return await File(raw).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  String _labelForCarId(int carId) {
    if (carId == widget.car.id) return _carMapLabelOneLine();
    return (_overlayCarLabels[carId] ?? 'Авто $carId').trim();
  }

  Future<void> _ensureOverlayCarIcon(int carId) async {
    if (carId == widget.car.id) return;
    try {
      final label = _labelForCarId(carId);
      final avatarBytes = await _avatarBytesForCarId(carId);
      final icon = await _yandexCarMarkerCompositeBitmap(
        cacheKey:
            'car_ov_v1_${carId}_${label.hashCode}_${avatarBytes?.length ?? 0}',
        label: label,
        avatarBytes: avatarBytes,
      );
      if (!mounted) return;
      _mapkitOverlayCarIcons[carId] = icon;
      _invalidateYandexMapObjectsCache();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  static void _paintMaterialCarGlyph(
    ui.Canvas canvas,
    ui.Offset center,
    double avatarR,
  ) {
    final icon = Icons.directions_car_rounded;
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: avatarR * 1.35,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: const Color(0xFFB30000),
        ),
      ),
    );
    tp.layout();
    tp.paint(
      canvas,
      ui.Offset(center.dx - tp.width / 2.0, center.dy - tp.height / 2.0),
    );
  }

  /// Маркер авто для Яндекс.Карт: как 2ГИС/OSM — красная обводка круга только без фото; с фото — без неё; подпись с красной обводкой.
  Future<ym.BitmapDescriptor> _yandexCarMarkerCompositeBitmap({
    required String cacheKey,
    required String label,
    required Uint8List? avatarBytes,
  }) async {
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    // Круг аватара — того же логического размера, что и маркер «Я» (_kMapMyLocationYandexBitmapPx),
    // подпись и отступы масштабируем как на 2ГИС/OSM относительно этого круга.
    final avatarR = (_kMapMyLocationYandexBitmapPx / 2.0) * 0.92;
    final labelScale =
        _kMapMyLocationYandexBitmapPx / (_kMapCarCircleRadius * 2.0);
    final labelFs = _kMapLabelFontSize * labelScale;
    final labelPadH = 8.0 * labelScale;
    final labelPadV = 3.0 * labelScale;
    final gapLabel = 2.0 * labelScale;
    final strokeBubble = 0.9 * labelScale;
    final strokeOuter = 1.2 * labelScale;
    final bubbleRadius = 10.0 * labelScale;
    final hasPhoto = avatarBytes != null && avatarBytes.isNotEmpty;

    final labelTp = TextPainter(
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
      textAlign: TextAlign.center,
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: const Color(0xFF111111),
          fontSize: labelFs,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
      ),
    );
    labelTp.layout(maxWidth: 280);
    final bubbleW = (labelTp.width + labelPadH * 2).clamp(avatarR * 2, 260.0);
    final bubbleH = labelFs + labelPadV * 2 + 3;

    final w = math.max(
      bubbleW + 8.0 * labelScale,
      avatarR * 2 + 8.0 * labelScale,
    );
    // Без фото — красная обводка круга (stroke) не должна обрезаться сверху.
    final topPad = hasPhoto ? 3.0 : (strokeOuter + 3.0);
    final h = (topPad + avatarR * 2 + gapLabel + bubbleH + 6 * labelScale)
        .ceilToDouble();

    final centerX = w / 2.0;
    final ac = ui.Offset(centerX, topPad + avatarR);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    canvas.drawCircle(ac, avatarR, ui.Paint()..color = const Color(0xFFFFFFFF));
    if (avatarBytes != null && avatarBytes.isNotEmpty) {
      try {
        final codec = await ui.instantiateImageCodec(avatarBytes);
        final frame = await codec.getNextFrame();
        final img = frame.image;
        final rect = ui.Rect.fromCircle(center: ac, radius: avatarR);
        final clipPath = ui.Path()..addOval(rect);
        canvas.save();
        canvas.clipPath(clipPath);
        canvas.drawImageRect(
          img,
          ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          rect,
          ui.Paint(),
        );
        canvas.restore();
      } catch (_) {
        _paintMaterialCarGlyph(canvas, ac, avatarR);
      }
    } else {
      _paintMaterialCarGlyph(canvas, ac, avatarR);
    }

    if (!hasPhoto) {
      final redStroke = ui.Paint()
        ..color = const Color(0xFFB30000)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = strokeOuter;
      canvas.drawCircle(ac, avatarR, redStroke);
    }

    final labelTop = topPad + avatarR * 2 + gapLabel;
    final bubbleLeft = centerX - bubbleW / 2;
    final rrect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(bubbleLeft, labelTop, bubbleW, bubbleH),
      ui.Radius.circular(bubbleRadius),
    );
    canvas.drawRRect(rrect, ui.Paint()..color = const Color(0xFFFFFFFF));
    final bubbleBorder = ui.Paint()
      ..color = const Color(0xFFB30000)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = strokeBubble;
    canvas.drawRRect(rrect, bubbleBorder);

    labelTp.paint(
      canvas,
      ui.Offset(centerX - labelTp.width / 2, labelTop + labelPadV + 1),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(w.ceil(), h.ceil());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final icon = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = icon;
    return icon;
  }

  void _paintMaterialPersonGlyph(
    ui.Canvas canvas,
    ui.Offset center,
    double avatarR,
  ) {
    const accent = Color(0xFF1E88E5);
    final icon = Icons.person_rounded;
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: avatarR * 1.35,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: accent,
        ),
      ),
    );
    tp.layout();
    tp.paint(
      canvas,
      ui.Offset(center.dx - tp.width / 2.0, center.dy - tp.height / 2.0),
    );
  }

  /// Маркер «Я» для Яндекс.Карт — как авто, но синяя тема.
  Future<ym.BitmapDescriptor> _yandexUserMarkerCompositeBitmap({
    required String cacheKey,
    required String label,
    required Uint8List? avatarBytes,
  }) async {
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    const accent = Color(0xFF1E88E5);
    final avatarR = (_kMapMyLocationYandexBitmapPx / 2.0) * 0.92;
    final labelScale =
        _kMapMyLocationYandexBitmapPx / (_kMapCarCircleRadius * 2.0);
    final labelFs = _kMapLabelFontSize * labelScale;
    final labelPadH = 8.0 * labelScale;
    final labelPadV = 3.0 * labelScale;
    final gapLabel = 2.0 * labelScale;
    final strokeBubble = 0.9 * labelScale;
    final strokeOuter = 1.2 * labelScale;
    final bubbleRadius = 10.0 * labelScale;
    final hasPhoto = avatarBytes != null && avatarBytes.isNotEmpty;

    final labelTp = TextPainter(
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
      textAlign: TextAlign.center,
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: const Color(0xFF111111),
          fontSize: labelFs,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
      ),
    );
    labelTp.layout(maxWidth: 280);
    final bubbleW = (labelTp.width + labelPadH * 2).clamp(avatarR * 2, 260.0);
    final bubbleH = labelFs + labelPadV * 2 + 3;

    final w = math.max(
      bubbleW + 8.0 * labelScale,
      avatarR * 2 + 8.0 * labelScale,
    );
    final topPad = hasPhoto ? 3.0 : (strokeOuter + 3.0);
    final h = (topPad + avatarR * 2 + gapLabel + bubbleH + 6 * labelScale)
        .ceilToDouble();

    final centerX = w / 2.0;
    final ac = ui.Offset(centerX, topPad + avatarR);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    canvas.drawCircle(ac, avatarR, ui.Paint()..color = const Color(0xFFFFFFFF));
    if (avatarBytes != null && avatarBytes.isNotEmpty) {
      try {
        final codec = await ui.instantiateImageCodec(avatarBytes);
        final frame = await codec.getNextFrame();
        final img = frame.image;
        final rect = ui.Rect.fromCircle(center: ac, radius: avatarR);
        final clipPath = ui.Path()..addOval(rect);
        canvas.save();
        canvas.clipPath(clipPath);
        canvas.drawImageRect(
          img,
          ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          rect,
          ui.Paint(),
        );
        canvas.restore();
      } catch (_) {
        _paintMaterialPersonGlyph(canvas, ac, avatarR);
      }
    } else {
      _paintMaterialPersonGlyph(canvas, ac, avatarR);
    }

    if (!hasPhoto) {
      final stroke = ui.Paint()
        ..color = accent
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = strokeOuter;
      canvas.drawCircle(ac, avatarR, stroke);
    }

    final labelTop = topPad + avatarR * 2 + gapLabel;
    final bubbleLeft = centerX - bubbleW / 2;
    final rrect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(bubbleLeft, labelTop, bubbleW, bubbleH),
      ui.Radius.circular(bubbleRadius),
    );
    canvas.drawRRect(rrect, ui.Paint()..color = const Color(0xFFFFFFFF));
    final bubbleBorder = ui.Paint()
      ..color = accent
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = strokeBubble;
    canvas.drawRRect(rrect, bubbleBorder);

    labelTp.paint(
      canvas,
      ui.Offset(centerX - labelTp.width / 2, labelTop + labelPadV + 1),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(w.ceil(), h.ceil());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final icon = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = icon;
    return icon;
  }

  String _savedPlaceYandexCacheKey(String placeId, double dpr) =>
      'pl_circ_${placeId}_${(dpr * 100).round()}';

  String _navDestinationCacheKey(String label, double dpr) =>
      'nav_dest_v2_${label.hashCode}_${(dpr * 100).round()}';

  Future<void> _ensureNavDestinationIcon(String label) async {
    final dpr = _mapDevicePixelRatio();
    final key = _navDestinationCacheKey(label, dpr);
    if (_mapkitIconCache.containsKey(key)) return;
    final icon = await _yandexNavDestinationBitmap(
      label: label,
      pixelRatio: dpr,
      cacheKey: key,
    );
    if (!mounted) return;
    _mapkitIconCache[key] = icon;
    // Обновить placemark с готовой плашкой.
    if (_navTask?.hasDestination == true) {
      setState(() {});
    }
  }

  /// Цель маршрута: точка + округлая плашка с адресом (под общим дизайном хаба).
  Future<ym.BitmapDescriptor> _yandexNavDestinationBitmap({
    required String label,
    required double pixelRatio,
    required String cacheKey,
  }) async {
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    final pr = pixelRatio.clamp(1.0, 4.0);
    final text = label.trim().isEmpty ? 'Цель' : label.trim();

    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
      textAlign: TextAlign.center,
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Color(0xFF232326),
          fontSize: 10.5,
          height: 1.15,
          fontWeight: FontWeight.w600,
        ),
      ),
    )..layout(maxWidth: 168);

    const pinR = 7.0;
    const gap = 5.0;
    const padH = 10.0;
    const padV = 5.0;
    const bubbleRadius = 12.0;
    final bubbleW = (tp.width + padH * 2).clamp(44.0, 188.0);
    final bubbleH = tp.height + padV * 2;
    final w = math.max(bubbleW + 4, pinR * 2 + 12);
    final h = pinR * 2 + gap + bubbleH + 3;
    final cx = w / 2;
    final pinCy = pinR + 1;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(pr);

    // Тень плашки.
    final bubbleTop = pinR * 2 + gap;
    final bubbleLeft = cx - bubbleW / 2;
    final bubbleRect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(bubbleLeft, bubbleTop, bubbleW, bubbleH),
      const ui.Radius.circular(bubbleRadius),
    );
    canvas.drawRRect(
      bubbleRect.shift(const ui.Offset(0, 1)),
      ui.Paint()..color = const Color(0x22000000),
    );
    canvas.drawRRect(
      bubbleRect,
      ui.Paint()..color = const Color(0xFFF6F6F8),
    );
    canvas.drawRRect(
      bubbleRect,
      ui.Paint()
        ..color = const Color(0x1A000000)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Красная точка цели над плашкой.
    canvas.drawCircle(
      ui.Offset(cx, pinCy),
      pinR,
      ui.Paint()..color = _kNavDestinationColor,
    );
    canvas.drawCircle(
      ui.Offset(cx, pinCy),
      pinR,
      ui.Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    tp.paint(
      canvas,
      ui.Offset(
        bubbleLeft + (bubbleW - tp.width) / 2,
        bubbleTop + padV,
      ),
    );

    final picture = recorder.endRecording();
    final outW = (w * pr).ceil();
    final outH = (h * pr).ceil();
    final img = await picture.toImage(outW, outH);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    return ym.BitmapDescriptor.fromBytes(bytes);
  }

  /// Маркер «моего места» на Яндексе — как на 2ГИС/OSM: круг + одна строка подписи (до 10 символов).
  Future<ym.BitmapDescriptor> _savedPlaceSquareYandexIcon({
    required SavedPlace place,
    required double pixelRatio,
  }) async {
    final pr = pixelRatio.clamp(1.0, 4.0);
    final cacheKey = _savedPlaceYandexCacheKey(place.id, pr);
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    final L = _kSavedPlaceMarkerExtent;
    final placeCircleR = _kMapCarCircleRadius / 2.0;
    final emoji = _emojiForPlace(place.iconId);
    final nameOneLine = _normalizePlaceName(place.name);

    final emojiTp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      text: TextSpan(
        text: emoji,
        style: const TextStyle(fontSize: 13, height: 1.0),
      ),
    )..layout();

    final nameTp = TextPainter(
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
      textAlign: TextAlign.center,
      text: TextSpan(
        text: nameOneLine,
        style: const TextStyle(
          color: Color(0xFF111111),
          fontSize: 10,
          height: 1.05,
          fontWeight: FontWeight.w600,
        ),
      ),
    )..layout(maxWidth: L);

    const gap = 2.0;
    final topPad = 1.0;
    final cx = L / 2.0;
    final cy = topPad + placeCircleR;
    final h = topPad + placeCircleR * 2 + gap + nameTp.height + 2;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(pr);

    canvas.drawCircle(
      ui.Offset(cx, cy),
      placeCircleR,
      ui.Paint()..color = const Color(0xFFFFFFFF),
    );

    final accent = _colorForPlace(place.iconId);
    canvas.drawCircle(
      ui.Offset(cx, cy),
      placeCircleR,
      ui.Paint()
        ..color = accent.withValues(alpha: 0.7)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    emojiTp.paint(
      canvas,
      ui.Offset(cx - emojiTp.width / 2, cy - emojiTp.height / 2),
    );

    final labelTop = topPad + placeCircleR * 2 + gap;
    nameTp.paint(canvas, ui.Offset(cx - nameTp.width / 2, labelTop));

    final picture = recorder.endRecording();
    final outW = (L * pr).ceil();
    final outH = (h * pr).ceil();
    final img = await picture.toImage(outW, outH);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final icon = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = icon;
    return icon;
  }

  Future<ym.BitmapDescriptor> _circleIcon({
    required String cacheKey,
    required Color color,
    required int sizePx,
  }) async {
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paint = ui.Paint()..color = color;
    final r = sizePx / 2.0;
    canvas.drawCircle(ui.Offset(r, r), r, paint);
    final picture = recorder.endRecording();
    final img = await picture.toImage(sizePx, sizePx);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final icon = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = icon;
    return icon;
  }

  Future<ym.BitmapDescriptor> _trackTapPointIcon({
    required String cacheKey,
    required Color borderColor,
    required int sizePx,
  }) async {
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    final r = sizePx / 2.0;
    final center = ui.Offset(r, r);

    // subtle shadow
    final shadowPaint = ui.Paint()..color = const Color(0x22000000);
    canvas.drawCircle(center.translate(0, 1.2), r * 0.62, shadowPaint);

    // white fill
    final fillPaint = ui.Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawCircle(center, r * 0.58, fillPaint);

    // colored border
    final borderPaint = ui.Paint()
      ..color = borderColor
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = (sizePx * 0.12).clamp(2.0, 6.0);
    canvas.drawCircle(center, r * 0.58, borderPaint);

    final picture = recorder.endRecording();
    final img = await picture.toImage(sizePx, sizePx);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final icon = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = icon;
    return icon;
  }

  Future<ym.BitmapDescriptor> _materialIconBitmapDescriptor({
    required String cacheKey,
    required IconData icon,
    required Color color,
    required int sizePx,
  }) async {
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final r = sizePx / 2.0;
    final center = ui.Offset(r, r);

    // Лёгкая подложка/контур (чтобы было читаемо на карте)
    final shadowPaint = ui.Paint()..color = const Color(0x22000000);
    canvas.drawCircle(center.translate(0, 1.5), r * 0.92, shadowPaint);

    final bgPaint = ui.Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawCircle(center, r * 0.92, bgPaint);

    // Material icon glyph
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: sizePx * 0.78,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: color,
        ),
      ),
    );
    tp.layout();
    tp.paint(
      canvas,
      ui.Offset(center.dx - tp.width / 2.0, center.dy - tp.height / 2.0),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(sizePx, sizePx);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final out = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = out;
    return out;
  }

  Future<ym.BitmapDescriptor> _ringDotIcon({
    required String cacheKey,
    required Color dotColor,
    required int sizePx,
  }) async {
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final r = sizePx / 2.0;
    final center = ui.Offset(r, r);

    final ringPaint = ui.Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawCircle(center, r, ringPaint);

    final dotPaint = ui.Paint()..color = dotColor;
    canvas.drawCircle(center, r * 0.62, dotPaint);

    final borderPaint = ui.Paint()
      ..color = const Color(0x22000000)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, r - 1, borderPaint);

    final picture = recorder.endRecording();
    final img = await picture.toImage(sizePx, sizePx);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final icon = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = icon;
    return icon;
  }

  List<ym.MapObject> _buildYandexMapObjects() {
    final objects = <ym.MapObject>[];

    // Машина, стрелка, «я», replay-маркер, остаток маршрута и трек записи —
    // в слое ведения (map_nav_layer.part.dart): их движение этот слой не трогает.
    if (!_yandexReplayMarkerShown && _mapkitIconsReady) {
      for (final entry in _overlayCarPoints.entries) {
        if (entry.key == widget.car.id) continue;
        if (!_overlayCarIds.contains(entry.key)) continue;
        final icon = _mapkitOverlayCarIcons[entry.key] ?? _mapkitCarIcon;
        if (icon == null) continue;
        final op = entry.value;
        objects.add(
          ym.PlacemarkMapObject(
            mapId: ym.MapObjectId('car_location_overlay_${entry.key}'),
            point: ym.Point(latitude: op.latitude, longitude: op.longitude),
            opacity: 1,
            icon: ym.PlacemarkIcon.single(
              ym.PlacemarkIconStyle(
                image: icon,
                scale: _kYandexMeScale * 0.92,
                anchor: const Offset(0.5, 0),
              ),
            ),
            onTap: (_, __) => _onCarMarkerTap(point: op, carId: entry.key),
          ),
        );
      }
    }

    final park = _parkCase;
    if (park != null) {
      objects.add(
        ym.CircleMapObject(
          mapId: const ym.MapObjectId('park_case_circle'),
          circle: ym.Circle(
            center: ym.Point(latitude: park.lat, longitude: park.lon),
            radius: 45,
          ),
          fillColor: const Color(0x331565C0),
          strokeColor: const Color(0xFF1565C0),
          strokeWidth: 2,
          consumeTapEvents: true,
          onTap: (_, __) => unawaited(_onParkCaseTap()),
        ),
      );
    }

    if (_walkToCarPoints.length >= 2) {
      objects.add(
        ym.PolylineMapObject(
          mapId: const ym.MapObjectId('walk_to_car'),
          polyline: ym.Polyline(
            points: _walkToCarPoints
                .map((e) => ym.Point(latitude: e.latitude, longitude: e.longitude))
                .toList(),
          ),
          strokeWidth: 4,
          strokeColor: const Color(0xFF1565C0),
          dashLength: 14,
          gapLength: 10,
        ),
      );
    }

    _appendCommunityYandexObjects(objects);
    _appendSosYandexObjects(objects);

    // Сохранённые места (круг + подпись, anchor по центру — как Marker на 2ГИС/OSM)
    final dpr = _mapDevicePixelRatio();
    for (final sp in _savedPlaces) {
      final placeIcon =
          _mapkitIconCache[_savedPlaceYandexCacheKey(sp.id, dpr)] ??
          _mapkitPlaceIcon;
      final label = '${_emojiForPlace(sp.iconId)} ${_normalizePlaceName(sp.name)}';
      objects.add(
        ym.PlacemarkMapObject(
          mapId: ym.MapObjectId('place_${sp.id}'),
          point: ym.Point(latitude: sp.latitude, longitude: sp.longitude),
          opacity: 0.95,
          icon: placeIcon != null
              ? ym.PlacemarkIcon.single(
                  ym.PlacemarkIconStyle(
                    image: placeIcon,
                    scale: _kYandexSavedPlacePlacemarkScale,
                    anchor: const Offset(0.5, 0.5),
                  ),
                )
              : null,
          text: placeIcon == null
              ? ym.PlacemarkText(
                  text: label,
                  style: ym.PlacemarkTextStyle(
                    size: 10,
                    color: const Color(0xFFB30000),
                  ),
                )
              : null,
          onTap: (_, __) => _showSavedPlaceNavSheet(sp),
        ),
      );
    }

    // Трек телематики — не перекрываем live-запись с телефона
    // и не показываем во время навигации (хвост ≠ остаток маршрута).
    if (!_phoneRouteRecordingActive &&
        !_navRouteActive &&
        _trackData.length >= 2) {
      final segs = _buildSpeedColoredTrackPolylines();
      for (var i = 0; i < segs.length; i++) {
        final seg = segs[i];
        final pts = seg.points
            .map((e) => ym.Point(latitude: e.latitude, longitude: e.longitude))
            .toList();
        if (pts.length < 2) continue;
        objects.add(
          ym.PolylineMapObject(
            mapId: ym.MapObjectId('track_polyline_$i'),
            polyline: ym.Polyline(points: pts),
            strokeWidth: (seg.strokeWidth ?? 4).toDouble(),
            strokeColor: seg.color,
            dashLength: seg.pattern.segments != null ? 12.0 : 0.0,
            gapLength: seg.pattern.segments != null ? 8.0 : 0.0,
          ),
        );
      }

      // Точки трека для тапа (делаем крупнее, чтобы было удобно нажимать)
      if (_mapkitTrackPointIcon != null) {
        final sampled = _sampleTrackPointsForTapMarkers(_trackData);
        for (final tp in sampled) {
          final ts = tp.timestamp ?? DateTime.now().toUtc();
          final c = _trackSegmentColor(tp.speed);
          final icon =
              _mapkitIconCache['tp_${c.value}_${_kMapTrackYandexBitmapPx}'] ??
              _mapkitTrackPointIcon!;
          objects.add(
            ym.PlacemarkMapObject(
              mapId: ym.MapObjectId(
                'tp_${ts.millisecondsSinceEpoch}_${tp.latLng.latitude}_${tp.latLng.longitude}',
              ),
              point: ym.Point(
                latitude: tp.latLng.latitude,
                longitude: tp.latLng.longitude,
              ),
              opacity: 0.9,
              icon: ym.PlacemarkIcon.single(
                ym.PlacemarkIconStyle(
                  image: icon,
                  scale: _kYandexTrackScale,
                  anchor: const Offset(0.5, 0.5),
                ),
              ),
              onTap: (_, __) {
                _showTrackPointDetails(tp);
              },
            ),
          );
        }
      }
    }

    final savedRoutePts = _savedRoutePreviewMapPoints();
    if (savedRoutePts.length >= 2) {
      objects.add(
        ym.PolylineMapObject(
          mapId: const ym.MapObjectId('saved_route_preview'),
          polyline: ym.Polyline(
            points: savedRoutePts
                .map((e) => ym.Point(latitude: e.latitude, longitude: e.longitude))
                .toList(),
          ),
          strokeWidth: 5,
          strokeColor: _kSavedRoutePreviewColor,
        ),
      );
    }

    _appendBackendNavYandexObjects(objects);
    _appendRouteOriginYandexObject(objects);

    return objects;
  }

  void _appendRouteOriginYandexObject(List<ym.MapObject> objects) {
    // После «Поехали» точку А не показываем — как в Яндекс.Навигаторе.
    if (_navRouteConfirmed) return;
    final pending = _routeFromPending;
    final task = _navTask;
    double? lat;
    double? lon;
    if (pending != null) {
      lat = pending.lat;
      lon = pending.lon;
    } else if (_navAwaitingPhoneJoin &&
        task?.originLat != null &&
        task?.originLon != null) {
      lat = task!.originLat;
      lon = task.originLon;
    }
    if (lat == null || lon == null) return;
    if (_mapkitPlaceIcon == null) return;
    objects.add(
      ym.PlacemarkMapObject(
        mapId: const ym.MapObjectId('nav_route_origin'),
        point: ym.Point(latitude: lat, longitude: lon),
        opacity: 1,
        icon: ym.PlacemarkIcon.single(
          ym.PlacemarkIconStyle(
            image: _mapkitPlaceIcon!,
            scale: 1.15,
            anchor: const Offset(0.5, 0.5),
          ),
        ),
        text: const ym.PlacemarkText(
          text: 'А',
          style: ym.PlacemarkTextStyle(
            size: 11,
            color: Color(0xFF1565C0),
            placement: ym.TextStylePlacement.top,
            offset: 4,
          ),
        ),
      ),
    );
  }

  void _appendBackendNavYandexObjects(List<ym.MapObject> objects) {
    final task = _navTask;
    if (task == null) return;

    if (task.hasDestination) {
      final destLabel = (task.destinationLabel ?? task.title).trim().isEmpty
          ? 'Цель'
          : (task.destinationLabel ?? task.title).trim();
      final dpr = _mapDevicePixelRatio();
      final destKey = _navDestinationCacheKey(destLabel, dpr);
      final destIcon = _mapkitIconCache[destKey];
      if (destIcon == null) {
        unawaited(_ensureNavDestinationIcon(destLabel));
      }
      // Anchor у центра точки: плашка рисуется ниже в битмапе.
      final anchorY = destIcon != null ? 0.18 : 0.5;
      objects.add(
        ym.PlacemarkMapObject(
          mapId: const ym.MapObjectId('nav_destination'),
          point: ym.Point(
            latitude: task.destinationLat!,
            longitude: task.destinationLon!,
          ),
          opacity: 1,
          icon: (destIcon ?? _mapkitPlaceIcon) != null
              ? ym.PlacemarkIcon.single(
                  ym.PlacemarkIconStyle(
                    image: destIcon ?? _mapkitPlaceIcon!,
                    scale: _kYandexSavedPlacePlacemarkScale,
                    anchor: Offset(0.5, anchorY),
                  ),
                )
              : null,
          // Крупный красный PlacemarkText убран — адрес в округлой плашке битмапа.
        ),
      );
    }

    if (task.phase != NavigationTaskPhase.ready || task.routes.isEmpty) {
      return;
    }

    // Во время ведения альтернативы не рисуем: полная синяя линия под
    // стрелкой выглядит как «хвост» и гоняет MapKit на каждом setState.
    // Выбор Альт.1/2 — из карточки маршрута.
    if (_navRouteConfirmed) return;

    // До «Поехали» — альтернативы целиком; тап по линии переключает маршрут.
    for (var i = 0; i < task.routes.length; i++) {
      if (i == task.selectedRouteIndex) continue;
      final geom = task.routes[i].geometry;
      if (geom.length < 2) continue;
      final altIndex = i;
      objects.add(
        ym.PolylineMapObject(
          mapId: ym.MapObjectId('nav_route_alt_$i'),
          polyline: ym.Polyline(
            points: [
              for (final p in geom)
                ym.Point(latitude: p.lat, longitude: p.lon),
            ],
          ),
          strokeWidth: _kNavRouteAltWidth,
          strokeColor: _kNavRouteAltColor.withValues(alpha: 0.85),
          zIndex: 35,
          turnRadius: 0,
          consumeTapEvents: true,
          onTap: (_, __) => unawaited(_onAltRoutePolylineTap(altIndex)),
        ),
      );
    }
  }

  Future<void> _maybeVerifyYandexTiles() async {
    if (_yandexTilesChecked) return;
    _yandexTilesChecked = true;

    final providerSettings = Provider.of<MapProviderSettings>(
      context,
      listen: false,
    );
    if (providerSettings.mapProvider != AppConstants.mapProviderYandex) return;
    if (AppConstants.yandexTilesApiKey.isEmpty) return;

    try {
      final uri = Uri.parse(
        'https://tiles.api-maps.yandex.ru/v1/tiles/'
        '?x=0&y=0&z=0&lang=ru_RU&l=map&apikey=${AppConstants.yandexTilesApiKey}',
      );
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 8);
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'CarSoul/1.0');
      final resp = await req.close();
      final status = resp.statusCode;
      client.close(force: true);
      if (!mounted) return;

      if (status != 200) {
        await providerSettings.setMapProvider(AppConstants.mapProviderOsm);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Яндекс-тайлы недоступны (HTTP $status). Переключил карту на OSM. '
              'Скорее всего ключ не имеет доступа к Yandex Tiles API.',
            ),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } catch (_) {
      // не мешаем пользователю, если временно нет сети
    }
  }

  Future<void> _loadSavedPlaces() async {
    final prefs = await SharedPreferences.getInstance();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final places = await SavedPlacesStorage.load(
      prefs: prefs,
      userEmail: auth.email ?? '',
    );
    if (!mounted) return;
    setState(() => _savedPlaces = places);
  }

  /// Места → история → chrome → «поехали домой» из чата (без гонки с пустым списком).
  Future<void> _bootstrapNavPlacesAndRoute() async {
    await Future.wait([
      _loadSavedPlaces(),
      _loadDestinationHistory(),
    ]);
    if (!mounted) return;
    await _loadNavigationChrome();
    if (!mounted) return;
    final routeQ = widget.initialRouteQuery?.trim();
    if (routeQ == null || routeQ.isEmpty) return;
    if (_initialRouteQueryHandled) return;
    _initialRouteQueryHandled = true;
    final dest = _extractRouteDestination(routeQ);
    await _handleMapRouteQuery(dest.isNotEmpty ? dest : routeQ);
    widget.onSearchStoDone?.call();
  }

  Future<void> _loadParkCase() async {
    final prefs = await SharedPreferences.getInstance();
    final c = await CarParkCaseService.loadPending(prefs, widget.car.id);
    if (!mounted) return;
    setState(() => _parkCase = c);
    _invalidateYandexMapObjectsCache();
    if (c != null && widget.focusParkCase) {
      await _moveCameraTo(c.lat, c.lon, zoom: _kCarFocusZoom, animate: true);
    }
  }

  Future<void> _onParkCaseTap() async {
    final c = _parkCase;
    if (c == null || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.title, style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  '${c.distanceLabel} от машины${c.hint.isEmpty ? '' : '. ${c.hint}'}',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    FilledButton(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await NearbyPoiService.openInNavigator(
                          lat: c.lat,
                          lon: c.lon,
                          name: c.title,
                        );
                      },
                      child: const Text('Маршрут'),
                    ),
                    const SizedBox(width: 12),
                    TextButton(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final prefs = await SharedPreferences.getInstance();
                        await CarParkCaseService.clearPending(prefs, widget.car.id);
                        if (!mounted) return;
                        setState(() => _parkCase = null);
                        _invalidateYandexMapObjectsCache();
                      },
                      child: const Text('Скрыть'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _saveSavedPlaces() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _savedPlacesKey,
      _savedPlaces.map((p) => jsonEncode(p.toJson())).toList(),
    );
  }

  Future<void> _restoreMapState() async {
    final prefs = await SharedPreferences.getInstance();
    final carKeyPrefix = 'map_${widget.car.id}_';
    final carLat = prefs.getDouble('${carKeyPrefix}car_lat');
    final carLon = prefs.getDouble('${carKeyPrefix}car_lon');
    final meLat = prefs.getDouble('map_me_lat');
    final meLon = prefs.getDouble('map_me_lon');
    final centerLat = prefs.getDouble('${carKeyPrefix}center_lat');
    final centerLon = prefs.getDouble('${carKeyPrefix}center_lon');

    final storedTs = TelemetryTimeUtils.parseUtc(
      prefs.getString('car_${widget.car.id}_last_telemetry_ts'),
    );
    if (!mounted) return;
    setState(() {
      if (storedTs != null) {
        _carTelemetryAt[widget.car.id] = storedTs;
      }
      if (carLat != null && carLon != null) {
        _carLocationPoint = latlng.LatLng(carLat, carLon);
      }
      final isYandex =
          context.read<MapProviderSettings>().mapProvider ==
          AppConstants.mapProviderYandex;
      if (meLat != null && meLon != null && !isYandex) {
        _myLocationPoint = latlng.LatLng(meLat, meLon);
      }
      if (centerLat != null && centerLon != null) {
        _lastMapCenter = latlng.LatLng(centerLat, centerLon);
      }
    });
    _invalidateYandexMapObjectsCache();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_carLocationPoint != null) {
        _moveCameraTo(
          _carLocationPoint!.latitude,
          _carLocationPoint!.longitude,
          zoom: 14,
        );
        _lastMapCenter = _carLocationPoint;
        final p = _carLocationPoint!;
        unawaited(_maybeRefreshCarWeather(p.latitude, p.longitude));
      } else if (_lastMapCenter != null) {
        _moveCameraTo(
          _lastMapCenter!.latitude,
          _lastMapCenter!.longitude,
          zoom: 14,
        );
      } else {
        // Первый запуск: как во FlutterMap — Москва, зум 12.
        _moveCameraTo(_kMapDefaultLat, _kMapDefaultLon, zoom: _kMapDefaultZoom);
      }
    });
  }

  /// С жестов камеры — только через debounce (не thrash SharedPreferences).
  void _scheduleSaveMapState() {
    _saveMapStateDebounce?.cancel();
    _saveMapStateDebounce = Timer(const Duration(milliseconds: 450), () {
      unawaited(_saveMapState());
    });
  }

  Future<void> _saveMapState() async {
    final prefs = await SharedPreferences.getInstance();
    final carKeyPrefix = 'map_${widget.car.id}_';
    if (_carLocationPoint != null) {
      await prefs.setDouble(
        '${carKeyPrefix}car_lat',
        _carLocationPoint!.latitude,
      );
      await prefs.setDouble(
        '${carKeyPrefix}car_lon',
        _carLocationPoint!.longitude,
      );
    }
    if (_myLocationPoint != null) {
      await prefs.setDouble('map_me_lat', _myLocationPoint!.latitude);
      await prefs.setDouble('map_me_lon', _myLocationPoint!.longitude);
    } else {
      await prefs.remove('map_me_lat');
      await prefs.remove('map_me_lon');
    }
    if (_lastMapCenter != null) {
      await prefs.setDouble(
        '${carKeyPrefix}center_lat',
        _lastMapCenter!.latitude,
      );
      await prefs.setDouble(
        '${carKeyPrefix}center_lon',
        _lastMapCenter!.longitude,
      );
    }
  }

  bool _usesLibre3d(MapProviderSettings s) => YandexMapCamera.usesLibre3d(
        show3d: s.show3d,
        mapProvider: s.mapProvider,
      );

  bool _usesYandex3d(MapProviderSettings s) => YandexMapCamera.usesYandex3d(
        show3d: s.show3d,
        mapProvider: s.mapProvider,
      );

  double _yandexTiltForMode(MapProviderSettings s) => YandexMapCamera.targetTilt(
        show3d: s.show3d,
        manualPose: _manualCameraPose,
        manualTiltDeg: _manualTiltDeg,
      );

  /// Первая установка камеры MapKit (до этого `_yandexController` был null — move игнорировался).
  Future<void> _applyYandexCameraFromState() async {
    final c = _yandexController;
    if (c == null) return;
    final settings = context.read<MapProviderSettings>();
    double lat;
    double lon;
    double zoom;
    if (_carLocationPoint != null) {
      lat = _carLocationPoint!.latitude;
      lon = _carLocationPoint!.longitude;
      zoom = 14;
    } else if (_lastMapCenter != null) {
      lat = _lastMapCenter!.latitude;
      lon = _lastMapCenter!.longitude;
      zoom = 14;
    } else {
      lat = _kMapDefaultLat;
      lon = _kMapDefaultLon;
      zoom = _kMapDefaultZoom;
    }
    await c.moveCamera(
      ym.CameraUpdate.newCameraPosition(
        ym.CameraPosition(
          target: ym.Point(latitude: lat, longitude: lon),
          zoom: zoom,
          azimuth: _manualCameraPose ? _manualBearingDeg : 0,
          tilt: _yandexTiltForMode(settings),
        ),
      ),
    );
  }

  /// Плавный 2D↔3D на том же YandexMap: сохраняем target/zoom/azimuth.
  Future<void> _animateYandexTiltMode({required bool enter3d}) async {
    final c = _yandexController;
    if (c == null) return;
    try {
      final cam = await c.getCameraPosition();
      final tilt = enter3d
          ? (_manualCameraPose
              ? YandexMapCamera.clampTilt(_manualTiltDeg)
              : YandexMapCamera.driveTiltDeg)
          : YandexMapCamera.flatTiltDeg;
      await c.moveCamera(
        ym.CameraUpdate.newCameraPosition(
          ym.CameraPosition(
            target: cam.target,
            zoom: cam.zoom,
            azimuth: cam.azimuth,
            tilt: tilt,
          ),
        ),
        animation: const ym.MapAnimation(
          type: ym.MapAnimationType.smooth,
          duration: YandexMapCamera.tiltAnimSeconds,
        ),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Yandex tilt mode: $e');
    }
  }

  /// Follow-камера Yandex 3D (навигация / авто) без смены движка.
  Future<void> _updateYandexDriveCamera({bool animate = false}) async {
    if (!mounted) return;
    // Подтверждённое ведение: камеру каждый кадр двигает слой ведения,
    // он же плавно подлетает к стрелке — разовый move здесь только мешал бы.
    if (_yandexNavFollowActive) {
      _requestNavFrame();
      return;
    }
    final settings = context.read<MapProviderSettings>();
    if (!_usesYandex3d(settings)) return;
    if (!_follow3d || _navCameraDetached || _mapCameraDetached) return;
    final c = _yandexController;
    if (c == null) return;
    final fix = _navGuidanceFix;
    if (fix == null) return;

    var bearing = _manualCameraPose ? _manualBearingDeg : (fix.courseDeg ?? 0.0);
    if (!_manualCameraPose && _navRouteActive) {
      final sel = _navTask?.selectedRoute;
      if (sel != null && sel.geometry.length >= 2) {
        final rb = DriveCamera.routeForwardBearing(
          route: [
            for (final p in sel.geometry) (lat: p.lat, lon: p.lon),
          ],
          lat: fix.lat,
          lon: fix.lon,
        );
        if (rb != null) bearing = rb;
      }
    }
    final tilt = _yandexTiltForMode(settings);
    final kmh = (fix.speedMps ?? 0) * 3.6;
    final zoom = DriveCamera.zoomForKmh(kmh);
    final aheadM = DriveCamera.aheadMeters(
      zoom: zoom,
      lat: fix.lat,
      viewHeight: MediaQuery.sizeOf(context).height,
    );
    final look = DriveCamera.lookAhead(
      lat: fix.lat,
      lon: fix.lon,
      bearingDeg: bearing,
      meters: aheadM,
    );
    try {
      await c.moveCamera(
        ym.CameraUpdate.newCameraPosition(
          ym.CameraPosition(
            target: ym.Point(latitude: look.lat, longitude: look.lon),
            zoom: zoom,
            azimuth: bearing,
            tilt: tilt,
          ),
        ),
        animation: animate
            ? const ym.MapAnimation(
                type: ym.MapAnimationType.smooth,
                duration: 0.35,
              )
            : null,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Yandex drive camera: $e');
    }
  }

  /// Операции [MapController] допустимы только после первого кадра [FlutterMap] (`onMapReady`).
  void _runWhenFlutterMapReady(VoidCallback op, {int attempt = 0}) {
    if (!mounted) return;
    if (attempt >= _kFlutterMapReadyMaxFrames) return;
    final isOsm =
        context.read<MapProviderSettings>().mapProvider !=
        AppConstants.mapProviderYandex;
    if (!isOsm) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (context.read<MapProviderSettings>().mapProvider ==
          AppConstants.mapProviderYandex) {
        return;
      }
      if (!_flutterMapReady) {
        _runWhenFlutterMapReady(op, attempt: attempt + 1);
        return;
      }
      try {
        op();
      } catch (_) {
        _runWhenFlutterMapReady(op, attempt: attempt + 1);
      }
    });
  }

  Future<void> _moveCameraTo(
    double lat,
    double lon, {
    double zoom = 14,
    bool animate = false,
    bool force = false,
  }) async {
    final settings = context.read<MapProviderSettings>();
    // Reserve Libre: follow живёт внутри CarsoulLibreMap.
    if (_usesLibre3d(settings)) {
      if (SavedRouteMapPreview.instance.active) {
        if (mounted && _follow3d) setState(() => _follow3d = false);
        _syncPhoneFixWant();
        return;
      }
      // Не форсируем follow/zoom здесь — иначе каждый GPS-тик срывает pinch.
      _syncPhoneFixWant();
      return;
    }
    // 2D / Yandex 3D: после ручного pan не перетягиваем камеру.
    if (!force && (_mapCameraDetached || _navCameraDetached)) {
      _syncPhoneFixWant();
      return;
    }
    if (_yandexNavFollowActive) {
      // Ведение держит камеру на стрелке: фоновые переезды (телеметрия,
      // запись) её не уводят.
      if (!force) {
        _syncPhoneFixWant();
        return;
      }
      // Явное действие («я», место, чужая машина): отпускаем камеру, иначе
      // следующий кадр ведения вернул бы её; назад — кнопкой «К машине».
      _navCam.release();
      if (mounted) setState(() => _navCameraDetached = true);
    }
    final currentMapProvider = settings.mapProvider;
    if (currentMapProvider == AppConstants.mapProviderYandex) {
      final c = _yandexController;
      if (c != null) {
        try {
          final az = _manualCameraPose
              ? _manualBearingDeg
              : (_usesYandex3d(settings) ? (await _currentYandexAzimuth()) : 0.0);
          final tilt = _yandexTiltForMode(settings);
          await c.moveCamera(
            ym.CameraUpdate.newCameraPosition(
              ym.CameraPosition(
                target: ym.Point(latitude: lat, longitude: lon),
                zoom: zoom,
                azimuth: az,
                tilt: tilt,
              ),
            ),
            animation: animate
                ? const ym.MapAnimation(
                    type: ym.MapAnimationType.smooth,
                    duration: 1.15,
                  )
                : null,
          );
        } catch (e) {
          if (kDebugMode) debugPrint('moveCamera skipped: $e');
        }
      }
      return;
    }

    _runWhenFlutterMapReady(() {
      _mapController.move(latlng.LatLng(lat, lon), zoom);
    });
  }

  Future<double> _currentYandexAzimuth() async {
    try {
      final c = _yandexController;
      if (c == null) return 0;
      return (await c.getCameraPosition()).azimuth;
    } catch (_) {
      return 0;
    }
  }

  Future<double?> _currentMapZoom() async {
    try {
      final settings = context.read<MapProviderSettings>();
      if (_usesLibre3d(settings)) {
        return _cameraBridge.currentZoom?.call();
      }
      final currentMapProvider = settings.mapProvider;
      if (currentMapProvider == AppConstants.mapProviderYandex) {
        final c = _yandexController;
        if (c == null) return null;
        return (await c.getCameraPosition()).zoom;
      }
      if (_flutterMapReady) return _mapController.camera.zoom;
    } catch (_) {}
    return null;
  }

  /// Единый zoom для всех провайдеров. Не трогает GPS / маршрут / follow-флаг.
  Future<void> _zoomMapBy(double delta) async {
    if (!mounted) return;
    final settings = context.read<MapProviderSettings>();
    if (_usesLibre3d(settings)) {
      await _cameraBridge.zoomBy?.call(delta);
      return;
    }
    if (settings.mapProvider == AppConstants.mapProviderYandex) {
      if (_yandexNavFollowActive && _navCam.engaged) {
        // Ведение само держит зум: кнопки сдвигают его поправку, камера доедет.
        _navCam.zoomBias = (_navCam.zoomBias + delta).clamp(-4.0, 3.0);
        _requestNavFrame();
        return;
      }
      final c = _yandexController;
      if (c == null) return;
      try {
        final cam = await c.getCameraPosition();
        final next = (cam.zoom + delta).clamp(3.0, 20.0);
        await c.moveCamera(
          ym.CameraUpdate.zoomTo(next),
          animation: const ym.MapAnimation(
            type: ym.MapAnimationType.smooth,
            duration: 0.22,
          ),
        );
      } catch (_) {}
      return;
    }
    _runWhenFlutterMapReady(() {
      final cam = _mapController.camera;
      final next = (cam.zoom + delta).clamp(3.0, 19.0);
      _mapController.move(cam.center, next);
    });
  }

  Future<void> _nudgeCameraFromOrb(double dx, double dy) async {
    if (!mounted) return;
    // ~0.35° / px по bearing, ~0.22° / px по tilt.
    final dBearing = dx * 0.35;
    final dTilt = dy * 0.22;
    final settings = context.read<MapProviderSettings>();
    final tiltCeil = _usesYandex3d(settings) ||
            settings.mapProvider == AppConstants.mapProviderYandex
        ? YandexMapCamera.maxTiltDeg
        : 85.0;
    setState(() {
      _manualCameraPose = true;
      _manualBearingDeg = (_manualBearingDeg + dBearing) % 360;
      if (_manualBearingDeg < 0) _manualBearingDeg += 360;
      _manualTiltDeg = (_manualTiltDeg + dTilt).clamp(0.0, tiltCeil);
      if (settings.show3d) {
        _follow3d = true; // follow центра, bearing/tilt ручные
      }
    });
    if (_usesLibre3d(settings)) {
      await _cameraBridge.nudgePose?.call(
        bearingDelta: dBearing,
        tiltDelta: dTilt,
      );
      return;
    }
    if (settings.mapProvider == AppConstants.mapProviderYandex) {
      if (_yandexNavFollowActive) {
        // Ведение применит ручной курс/наклон в своём кадре (стрелка на месте).
        _requestNavFrame();
        return;
      }
      final c = _yandexController;
      if (c == null) return;
      try {
        final cam = await c.getCameraPosition();
        await c.moveCamera(
          ym.CameraUpdate.newCameraPosition(
            ym.CameraPosition(
              target: cam.target,
              zoom: cam.zoom,
              azimuth: _manualBearingDeg,
              tilt: YandexMapCamera.clampTilt(_manualTiltDeg),
            ),
          ),
        );
      } catch (_) {}
    }
  }

  Future<void> _resetCameraPose() async {
    if (!mounted) return;
    final settings = context.read<MapProviderSettings>();
    setState(() {
      _manualCameraPose = false;
      _manualBearingDeg = 0;
      _manualTiltDeg = _usesYandex3d(settings) ||
              settings.mapProvider == AppConstants.mapProviderYandex
          ? YandexMapCamera.driveTiltDeg
          : DriveCamera.tiltDeg;
      _follow3d = true;
      _navCameraDetached = false;
      _mapCameraDetached = false;
      _follow3dEpoch++;
    });
    _navCam.zoomBias = 0;
    if (_usesLibre3d(settings)) {
      await _cameraBridge.resetDrivePose?.call();
      return;
    }
    if (_usesYandex3d(settings)) {
      if (_navRouteActive) {
        await _focusCameraOnNavGuidance(snapFollow: true);
      } else {
        await _updateYandexDriveCamera(animate: true);
      }
      return;
    }
    if (_navRouteActive) {
      await _focusCameraOnNavGuidance(snapFollow: true);
    } else {
      final p = _carLocationPoint;
      if (p != null) {
        await _moveCameraTo(
          p.latitude,
          p.longitude,
          zoom: _kCarFocusZoom,
          force: true,
        );
      }
    }
  }

  Future<void> _resetYandexNorth() async {
    if (!mounted) return;
    if (_yandexNavFollowActive) {
      // При ведении «север» — это ручной курс 0: камера плавно доворачивает
      // и дальше держит стрелку; сброс позы вернёт курс по маршруту.
      setState(() {
        _manualCameraPose = true;
        _manualBearingDeg = 0;
      });
      _requestNavFrame();
      return;
    }
    setState(() => _manualBearingDeg = 0);
    final c = _yandexController;
    if (c == null) return;
    try {
      final cam = await c.getCameraPosition();
      await c.moveCamera(
        ym.CameraUpdate.newCameraPosition(
          ym.CameraPosition(
            target: cam.target,
            zoom: cam.zoom,
            azimuth: 0,
            tilt: cam.tilt,
          ),
        ),
        animation: const ym.MapAnimation(
          type: ym.MapAnimationType.smooth,
          duration: 0.35,
        ),
      );
    } catch (_) {}
  }

  Future<void> _focusCameraOnCar(double lat, double lon) async {
    // На маршруте машина рядом с телефоном и есть стрелка ведения:
    // «к машине» = вернуть камеру на ведение.
    if (mounted &&
        _navRouteActive &&
        _navRouteConfirmed &&
        _navPhoneCarColocated) {
      await _focusCameraOnNavGuidance(snapFollow: true);
      return;
    }
    if (mounted) {
      setState(() {
        _mapCameraDetached = false;
        _navCameraDetached = false;
      });
    }
    var zoom = _kCarFocusZoom;
    final current = await _currentMapZoom();
    if (current != null && current > zoom) zoom = current;
    await _moveCameraTo(lat, lon, zoom: zoom, animate: true, force: true);
  }

  /// После обновления списка объектов MapKit нередко слегка сдвигает камеру — возвращаем прежнюю позицию.
  Future<void> _withPreservedYandexCamera(VoidCallback updateMapObjects) async {
    final currentMapProvider = context.read<MapProviderSettings>().mapProvider;
    final c = _yandexController;
    ym.CameraPosition? saved;
    if (currentMapProvider == AppConstants.mapProviderYandex && c != null) {
      try {
        saved = await c.getCameraPosition();
      } catch (_) {}
    }
    updateMapObjects();
    final toRestore = saved;
    if (toRestore != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final ctrl = _yandexController;
        if (ctrl == null) return;
        try {
          await ctrl.moveCamera(ym.CameraUpdate.newCameraPosition(toRestore));
        } catch (_) {}
      });
    }
  }

  /// Перевод LatLng в экранные координаты внутри `FlutterMap`.
  /// Используется для якорения плавающего окна над маркером.
  Offset? _latLngToScreenOffset(latlng.LatLng point) {
    try {
      final camera = _mapController.camera;
      // camera.getOffsetFromOrigin возвращает смещение относительно
      // top-left области карты внутри FlutterMap.
      return camera.getOffsetFromOrigin(point);
    } catch (_) {
      return null;
    }
  }

  Future<void> _maybeRefreshCarWeather(double lat, double lon) async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token' || api.token == 'test2_token') return;

    final now = DateTime.now();
    final prevPoint = _weatherFetchedForPoint;
    if (_weatherFetchedAt != null &&
        now.difference(_weatherFetchedAt!) < _weatherMinRefresh) {
      if (prevPoint != null) {
        final moved = _haversineKmLatLng(
          prevPoint,
          latlng.LatLng(lat, lon),
        );
        if (moved < _weatherRelocateKm) return;
      } else {
        return;
      }
    }

    try {
      final data = await api.getTelemetryWeather(widget.car.id);
      if (!mounted) return;
      final prefs = await SharedPreferences.getInstance();
      await CarWeatherEngagementService.persistSnapshot(
        prefs,
        widget.car.id,
        Map<String, dynamic>.from(data),
      );
      setState(() {
        _carWeatherJson = Map<String, dynamic>.from(data);
        _weatherFetchedAt = DateTime.now();
        _weatherFetchedForPoint = latlng.LatLng(lat, lon);
      });
    } catch (e) {
      if (kDebugMode) debugPrint('Weather refresh: $e');
    }
  }

  /// Получить координаты авто по внутренней телематике (через /telemetry/{car_id}/location).
  /// Если [moveCamera] = false — обновляем только маркер на карте.
  Future<bool> _tryShowCarLocationViaTelemetry({
    bool moveCamera = true,
    bool showSnackBarOnError = false,
    bool zoomToCar = false,
    bool forceCamera = false,
  }) async {
    if (forceCamera) {
      _clearCameraDetachedForUserFocus();
    }
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token' || api.token == 'test2_token') {
      if (api.token == 'demo_token') {
        final point = _trackPoints.isNotEmpty
            ? _trackPoints.last
            : const latlng.LatLng(55.7558, 37.6173);
        if (!mounted) return false;
        setState(() {
          _carLocationPoint = point;
          _markCarTelemetry(widget.car.id);
        });
        _invalidateYandexMapObjectsCache();
        if (moveCamera) {
          if (zoomToCar) {
            await _focusCameraOnCar(point.latitude, point.longitude);
          } else {
            await _moveCameraTo(
              point.latitude,
              point.longitude,
              force: forceCamera,
            );
          }
          await _saveMapState();
        }
        return true;
      }
      return false;
    }
    try {
      final data = await TelemetrySnapshotService.fetchLocation(
        api: api,
        carId: widget.car.id,
        ttl: const Duration(seconds: 18),
      );
      final lat = (data['latitude'] as num?)?.toDouble();
      final lon = (data['longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) {
        // Свежих координат нет — не сбрасываем маркер сразу: короткие пакеты без GPS
        // (или пока сервер догоняет сжатые 0x08) иначе карта «мигает».
        final cached = _carLocationPoint;
        if (cached != null && mounted) {
          setState(() {
            _rememberPointTime(widget.car.id, data['timestamp']);
          });
          return true;
        }
        if (mounted) {
          setState(() {
            _carLocationPoint = null;
            _carWeatherJson = null;
            _weatherFetchedAt = null;
            _weatherFetchedForPoint = null;
          });
          _invalidateYandexMapObjectsCache();
          await _saveMapState();
        }
        if (showSnackBarOnError && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Нет координат телеметрии для этого автомобиля'),
              duration: Duration(seconds: 6),
            ),
          );
        }
        return false;
      }

      final point = latlng.LatLng(lat, lon);
      if (!mounted) return false;
      final samePoint = _sameMapPoint(_carLocationPoint, point);
      if (!samePoint) {
        setState(() {
          _carLocationPoint = point;
          _rememberPointTime(widget.car.id, data['timestamp']);
        });
        // Метка машины — в слое ведения: неподвижный слой не пересобираем.
      } else {
        setState(() {
          _rememberPointTime(widget.car.id, data['timestamp']);
        });
      }
      // Даже при тех же координатах — вернуть камеру к машине (пользователь мог увести карту).
      if (moveCamera) {
        final settings = context.read<MapProviderSettings>();
        if (_usesLibre3d(settings)) {
          // Только если сейчас фокус на авто — иначе не перебиваем телефон.
          if (_follow3dTarget == 'car' || forceCamera) {
            await _followSelectedCarIn3d();
          }
        } else if (_usesYandex3d(settings) &&
            (_follow3d || forceCamera) &&
            (_follow3dTarget == 'car' || forceCamera)) {
          if (forceCamera) {
            setState(() {
              _follow3d = true;
              _follow3dTarget = 'car';
              _follow3dEpoch++;
            });
          }
          await _updateYandexDriveCamera(animate: true);
        } else if (zoomToCar || forceCamera) {
          await _focusCameraOnCar(lat, lon);
        } else {
          await _moveCameraTo(lat, lon, force: forceCamera);
        }
        await _saveMapState();
      }
      if (!samePoint) {
        unawaited(_maybeRefreshCarWeather(lat, lon));
      }
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('Telemetry location error: $e');
      if (showSnackBarOnError && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка телеметрии: $e'),
            duration: const Duration(seconds: 6),
          ),
        );
      }
      return false;
    }
  }

  void _startCarLocationAutoRefresh() {
    _carLocationAutoRefreshTimer?.cancel();
    _mapMileageCatchupTimer?.cancel();
    _carLocationAutoRefreshTimer = Timer.periodic(const Duration(seconds: 35), (
      _,
    ) async {
      if (!mounted) return;
      if (!TelemetryPollGate.allowMapLocationPoll) return;
      if (_isRefreshingCarLocation) return;
      _isRefreshingCarLocation = true;
      try {
        await _tryShowCarLocationViaTelemetry(moveCamera: false);
        await _loadNavigationChrome();
        if (_telemetryPanelVisible) {
          await _refreshTelemetryPanelBody();
        }
      } finally {
        _isRefreshingCarLocation = false;
      }
    });
    _mapMileageCatchupTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (!mounted) return;
      if (!TelemetryPollGate.allowMapBackgroundWork) return;
      if (!TelemetryPollGate.allowOdometerSync) return;
      unawaited(_runMapScreenMileageCatchup());
    });
  }

  @override
  void didUpdateWidget(MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.car.id != widget.car.id) {
      _carLocationPoint = null;
      _trackerFix = null;
      _navChromeReady = false;
      _follow3d = true;
      _lastMapCenter = null;
      unawaited(_loadNavigationChrome());
      unawaited(_restoreMapState());
      unawaited(_loadCarAvatarPath());
    }
    if (oldWidget.active && !widget.active) {
      unawaited(_releaseForegroundGps());
      // Не держим wakeups карты, пока вкладка скрыта (IndexedStack keep-alive).
      _sosPollTimer?.cancel();
      _sosPollTimer = null;
      _carLocationAutoRefreshTimer?.cancel();
      _carLocationAutoRefreshTimer = null;
      _mapMileageCatchupTimer?.cancel();
      _mapMileageCatchupTimer = null;
      if (_navRouteActive) {
        _navMotion.stop();
      }
      unawaited(NowPlayingMediaService.instance.setPollIntervalMs(2000));
    }
    if (widget.active && !oldWidget.active) {
      unawaited(_loadNavigationChrome());
      unawaited(_initSosLayer());
      _startCarLocationAutoRefresh();
      unawaited(_syncMediaPollInterval());
      if (_navRouteActive) {
        if (!_navMotion.isRunning) _navMotion.start();
        // Вернулись на вкладку карты в движении — сразу к текущей точке.
        if (_navRouteConfirmed) {
          unawaited(_resumeNavAfterBackground());
        }
      }
    }
    _syncPhoneFixWant();
  }

  void _onNavigationFix() {
    if (!mounted) return;
    _syncPhoneFixWant();
    // Скрытая вкладка IndexedStack: не кормим motion/UI (в т.ч. при записи поездки).
    if (!widget.active) return;
    // GPS телефона → motion (map-match + интерполяция); setState не на каждый пакет.
    final phone = PhoneFixSource.instance.fix;
    if (_navRouteActive && phone != null) {
      _navMotion.onPhoneGps(phone);
      _maybeJoinFixedOriginRoute();
      // Reroute только из _onNavMotionTick (~4 Гц) — не на каждый GPS-пакет.
      // Дальше — кадры motion: слой ведения и камера (экран не перестраиваем).
      return;
    }
    _maybeJoinFixedOriginRoute();
    final settings = context.read<MapProviderSettings>();
    if (_usesYandex3d(settings) &&
        _follow3d &&
        !_mapCameraDetached &&
        !_navCameraDetached) {
      unawaited(_updateYandexDriveCamera());
    }
    // Фикс телефона нужен экрану только в Libre 3D (поза идёт параметром
    // виджета); Яндекс и 2D от него не зависят — rebuild на каждый фикс лишний.
    if (!_usesLibre3d(settings)) {
      if (_navTask != null) _navLayerTick.value++;
      return;
    }
    // Запись: UI уже обновляет recorder-listener — не дублируем setState.
    if (PhoneRouteRecorder.instance.recording) return;
    // Вкладка скрыта — не греем IndexedStack rebuild.
    if (!widget.active) return;
    final now = DateTime.now();
    final last = _lastNavFixUiAt;
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 220)) {
      if (_navFixUiScheduled) return;
      _navFixUiScheduled = true;
      _navFixUiTimer?.cancel();
      _navFixUiTimer = Timer(const Duration(milliseconds: 220), () {
        _navFixUiScheduled = false;
        if (!mounted || !widget.active) return;
        if (PhoneRouteRecorder.instance.recording) return;
        _lastNavFixUiAt = DateTime.now();
        setState(() {});
      });
      return;
    }
    _lastNavFixUiAt = now;
    setState(() {});
  }

  /// Смена режима позиции/озвучки — редкое событие, экран обновляем целиком.
  void _onPositionSettingsChanged() {
    if (!mounted) return;
    _syncPhoneFixWant();
    if (!widget.active) return;
    setState(() {});
  }

  /// Сглаженный фикс идущей записи (~1 Гц): двигаем метки и хвост трека
  /// через слой карты, без rebuild экрана.
  void _onRecorderLiveFix() {
    if (!mounted || !widget.active) return;
    final r = PhoneRouteRecorder.instance;
    final live = r.livePoint;
    if (live == null) return;
    final fix = latlng.LatLng(live.lat, live.lon);
    _myLocationPoint = fix;
    _carLocationPoint = fix;
    _navLayerTick.value++;
  }

  Future<void> _loadNavigationChrome() async {
    final prefs = await SharedPreferences.getInstance();
    await VehiclePositionSettings.instance.load(prefs);
    final session = ActiveRouteSession.instance;
    final restoredSession = await session.restore(prefs);
    final storedTask = await NavigationTaskStore.load(prefs);
    // Свежий waiting/building из чата важнее старого ready в сессии —
    // иначе «ищет адрес» в чате, а карта молчит.
    final NavigationTask? task;
    if (storedTask != null &&
        (storedTask.phase == NavigationTaskPhase.waiting ||
            storedTask.phase == NavigationTaskPhase.building) &&
        storedTask.title.trim().isNotEmpty) {
      task = storedTask;
      if (session.task != null &&
          session.task!.phase == NavigationTaskPhase.ready) {
        session.clear();
      }
    } else {
      task = session.task ?? storedTask;
    }
    final tracker = _trackerFromPrefs(prefs) ?? _savedMapCarFix(prefs);
    final pendingFrom = await RouteFromPendingStore.load(prefs);
    RouteLatLon? restoredFrom = pendingFrom;
    if (restoredFrom == null &&
        task?.originLat != null &&
        task?.originLon != null) {
      final o = RouteLatLon(lat: task!.originLat!, lon: task.originLon!);
      if (o.isValid) restoredFrom = o;
    }
    if (!mounted) return;
    setState(() {
      _navTask = task;
      if (restoredSession && session.confirmed) {
        _navRouteConfirmed = true;
      }
      _trackerFix = tracker;
      _navChromeReady = true;
      // Pending origin только до «Поехали» — иначе А залипает на карте.
      if (restoredFrom != null &&
          !(restoredSession && session.confirmed)) {
        _routeFromPending = restoredFrom;
        _invalidateYandexMapObjectsCache();
      }
    });
    _syncPhoneFixWant();
    if (task != null &&
        task.phase == NavigationTaskPhase.ready &&
        task.selectedRoute != null) {
      // Живой прогресс motion важнее устаревшего диска (фон без persist).
      final live = (_navRouteConfirmed && _navMotion.hasPose)
          ? _navMotion.trimProgressMeters
          : 0.0;
      final disk = restoredSession ? session.progressMeters : 0.0;
      final resume =
          live > disk + 1 ? live : (disk > 1 ? disk : null);
      _syncNavMotionFromTask(resumeProgressM: resume);
    }
    // Чат положил waiting(text) без координат — резолвим ярлык/геокодер.
    // Если есть initialRouteQuery, его разберёт _bootstrapNavPlacesAndRoute.
    final hasInitialRoute =
        (widget.initialRouteQuery?.trim().isNotEmpty ?? false);
    if (!_initialRouteQueryHandled &&
        !hasInitialRoute &&
        task != null &&
        task.phase == NavigationTaskPhase.waiting &&
        !task.hasDestination &&
        task.title.trim().isNotEmpty) {
      final dest = _extractRouteDestination(task.title);
      if (dest.isNotEmpty) {
        unawaited(
          _handleMapRouteQuery(
            dest,
            originOverride: restoredFrom,
          ),
        );
      }
    }
  }

  BackendGeocodingService _geocoding() {
    final existing = _geocodingService;
    if (existing != null) return existing;
    final created = BackendGeocodingService(context.read<AuthProvider>().apiService);
    _geocodingService = created;
    return created;
  }

  Future<void> _speakNav(String text) async {
    if (!VehiclePositionSettings.instance.voiceOn) return;
    final t = text.trim();
    if (t.isEmpty) return;
    if (!_navSpeechReady) {
      await _initNavSpeech();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final genderRaw =
          prefs.getString('car_${widget.car.id}_car_gender') ?? '';
      final female = CarVoiceChoice.explicitPersona(genderRaw) != 'male';
      final api = mounted
          ? context.read<AuthProvider>().apiService
          : null;
      await _navSpeech.speak(
        t,
        api: api,
        female: female,
        carId: widget.car.id,
        navigation: true,
      );
    } catch (_) {}
  }

  /// Последняя сохранённая точка этой машины, если свежей телеметрии ещё нет.
  GeoFix? _savedMapCarFix(SharedPreferences prefs) {
    final lat = prefs.getDouble('map_${widget.car.id}_car_lat');
    final lon = prefs.getDouble('map_${widget.car.id}_car_lon');
    if (lat == null || lon == null) return null;
    return GeoFix(
      lat: lat,
      lon: lon,
      at: DateTime.now().toUtc(),
      source: PositionSourceKind.tracker,
    );
  }

  GeoFix? _trackerFromPrefs(SharedPreferences prefs) {
    final lat = prefs.getDouble('car_${widget.car.id}_move_lat');
    final lon = prefs.getDouble('car_${widget.car.id}_move_lon');
    if (lat == null || lon == null) return null;
    final raw = prefs.getString('car_${widget.car.id}_last_telemetry_ts') ??
        prefs.getString('car_${widget.car.id}_move_ts');
    final at = DateTime.tryParse(raw ?? '')?.toUtc() ?? DateTime.now().toUtc();
    final speed = double.tryParse(
      prefs.getString('car_${widget.car.id}_last_speed_kmh') ?? '',
    );
    final course = prefs.getDouble('car_${widget.car.id}_last_course');
    return GeoFix(
      lat: lat,
      lon: lon,
      at: at,
      source: PositionSourceKind.tracker,
      speedMps: speed == null ? null : speed / 3.6,
      courseDeg: course,
    );
  }

  /// Точка авто для 3D-follow даже если телеметрия «протухла» для AUTO.
  GeoFix? _carFixFor3dFocus() {
    final tracker = _trackerFix;
    if (tracker != null) return tracker;
    final p = _carLocationPoint;
    if (p != null) {
      return GeoFix(
        lat: p.latitude,
        lon: p.longitude,
        at: DateTime.now().toUtc(),
        source: PositionSourceKind.tracker,
      );
    }
    return null;
  }

  /// Точка ведения: при маршруте — map-matched display (телефон), иначе общая логика.
  GeoFix? get _navGuidanceFix {
    if (_navRouteActive) {
      final display = _navMotion.displayFix;
      if (display != null) return display;
      // Во время подтверждённого ведения не падаем на сырой GPS —
      // иначе стрелка уезжает, а лента остаётся от А (хвост).
      if (_navRouteConfirmed) return null;
      // Только телефон — трекер/car не подменяют стрелку.
      return _positionChoice.guidance ?? _positionChoice.phone;
    }
    return _positionChoice.guidance ??
        _positionChoice.phone ??
        _positionChoice.car;
  }

  /// Активная навигация по маршруту — стрелка и лента из одного источника.
  bool get _navRouteActive {
    final t = _navTask;
    return t != null &&
        t.phase == NavigationTaskPhase.ready &&
        t.selectedRoute != null;
  }

  void _syncNavMotionFromTask({double? resumeProgressM}) {
    final sel = _navTask?.selectedRoute;
    if (!_navRouteActive || sel == null || sel.geometry.length < 2) {
      _navMotion.clear();
      _navRibbonCache = null;
      _navRibbonPlan = null;
      _syncPhoneFixWant();
      _syncNavArrowMode();
      _pumpNav();
      return;
    }
    RouteTrafficColors.resetProgress();
    // Быстрый первый кадр (без softBlends) — длинный маршрут иначе подвешивает UI.
    // Полная лента с blend догоняет через _scheduleNavRibbonSoftBlends;
    // geomKey/points те же → YandexRibbonLayer сохраняет casing (без белых вспышек).
    final hard = RouteRibbon.forPlan(
      sel,
      softBlends: false,
      smoothIterations: 1,
    );
    final prev = _navRibbonCache;
    // Не затираем уже готовую soft-ленту той же геометрии (иначе стыки снова жёсткие).
    final keepSoft = prev != null &&
        !prev.isEmpty &&
        prev.geomKey == hard.geomKey &&
        prev.signature.contains('|true|');
    final ribbon = keepSoft ? prev : hard;
    _navRibbonCache = ribbon;
    _navRibbonPlan = sel;
    final session = ActiveRouteSession.instance;
    // Прогресс только если явно передали (restore/reroute). Не «угадывать»
    // по той же цели — после закрытия и нового построения едем с нуля.
    final resume = resumeProgressM;
    _navMotion.setRoute(
      ribbon.isEmpty
          ? [for (final p in sel.geometry) (lat: p.lat, lon: p.lon)]
          : ribbon.points,
      resumeProgressM: resume != null && resume > 1 ? resume : null,
    );
    session.adoptTask(
      _navTask!,
      confirmed: _navRouteConfirmed,
      resetProgress: resume == null || resume <= 1,
    );
    if (resume != null && resume > 1) {
      session.updateProgress(resume);
    }
    _navMotion.start();
    _syncPhoneFixWant();
    final phone = PhoneFixSource.instance.fix;
    if (phone != null) _navMotion.onPhoneGps(phone);
    _navStatsAt = null;
    _refreshNavRemainingStats();
    // Системный слой «я» не конкурирует со стрелкой навигации.
    unawaited(_releaseForegroundGps());
    unawaited(_ensureNavArrowIcon());
    _syncNavArrowMode();
    _pumpNav();
    if (!keepSoft) _scheduleNavRibbonSoftBlends();
  }

  /// После быстрого кадра — softBlends (градиент пробок на стыках цветов).
  /// Casing в YandexRibbonLayer при той же geomKey не сбрасывается.
  /// Считаем после yield и с меньшим числом ступеней на длинных маршрутах,
  /// чтобы UI/жесты не залипали после reopen и перестроения.
  void _scheduleNavRibbonSoftBlends() {
    final geomKey = _navRibbonCache?.geomKey;
    final plan = _navRibbonPlan ?? _navTask?.selectedRoute;
    final cached = _navRibbonCache;
    if (geomKey == null || geomKey.isEmpty || plan == null) return;
    if (cached != null && cached.signature.contains('|true|')) return;
    final fp = RouteTrafficColors.fingerprint(plan);
    final routeLen = cached?.length ?? 0;
    final delayMs = routeLen > 40000 ? 520 : (routeLen > 15000 ? 360 : 220);
    // Меньше ступеней — меньше коротких polyline и белых швов casing.
    final blendSteps = routeLen > 50000 ? 3 : (routeLen > 20000 ? 4 : 5);
    final gen = ++_navSoftBlendGen;
    unawaited(() async {
      await Future<void>.delayed(Duration(milliseconds: delayMs));
      if (!mounted || gen != _navSoftBlendGen || !_navRouteActive) return;
      // Отдаём кадр UI/жестам перед тяжёлым lerp пробок.
      await Future<void>.delayed(Duration.zero);
      if (!mounted || gen != _navSoftBlendGen || !_navRouteActive) return;
      final sel = _navTask?.selectedRoute;
      if (sel == null || sel.geometry.length < 2) return;
      if (RouteTrafficColors.fingerprint(sel) != fp) return;
      final current = _navRibbonCache;
      if (current == null || current.geomKey != geomKey) return;
      if (current.signature.contains('|true|')) return;
      final full = RouteRibbon.forPlan(
        sel,
        softBlends: true,
        smoothIterations: 1,
        blendSteps: blendSteps,
      );
      if (!mounted ||
          gen != _navSoftBlendGen ||
          full.isEmpty ||
          full.geomKey != geomKey) {
        return;
      }
      _navRibbonCache = full;
      _navRibbonPlan = sel;
      _pumpNav();
    }());
  }

  void _refreshNavRemainingStats() {
    final plan = _navTask?.selectedRoute;
    if (plan == null) {
      _navRemainingDistanceM = null;
      _navRemainingEtaS = null;
      return;
    }
    // Пока нет стабильного матча — полный ETA плана (без скачка «4ч → 1ч»).
    if (!_navMotion.hasPose || _navMotion.offRoute) {
      _navRemainingDistanceM = plan.distanceM;
      _navRemainingEtaS = plan.etaSeconds.round();
      return;
    }
    final rem = NavigationProgress.remainingDistanceM(
      routeLengthM: _navMotion.routeLengthMeters,
      progressM: _navMotion.progressMeters,
      planDistanceM: plan.distanceM,
    );
    final eta = NavigationProgress.remainingEtaSeconds(
      plan: plan,
      routeLengthM: _navMotion.routeLengthMeters,
      progressM: _navMotion.progressMeters,
      speedMps: _navMotion.displayFix?.speedMps,
    );
    _navRemainingDistanceM = rem;
    _navRemainingEtaS = eta;
  }

  /// Конец маршрута: остаток ≈ 0 или рядом с точкой назначения.
  bool _isNavArrivedNow() {
    if (!_navRouteActive || !_navRouteConfirmed || !_navMotion.hasPose) {
      return false;
    }
    if (_navMotion.offRoute) return false;
    double? destDist;
    final task = _navTask;
    final fix = _navMotion.displayFix;
    if (task != null &&
        task.hasDestination &&
        fix != null &&
        task.destinationLat != null &&
        task.destinationLon != null) {
      destDist = RouteRibbon.haversineM(
        fix.lat,
        fix.lon,
        task.destinationLat!,
        task.destinationLon!,
      );
    }
    return NavigationProgress.isArrived(
      remainingM: _navRemainingDistanceM ?? double.infinity,
      progressM: _navMotion.progressMeters,
      routeLengthM: _navMotion.routeLengthMeters,
      distanceToDestinationM: destDist,
    );
  }

  /// Один раз за сессию: текст панели + голос «мы приехали».
  void _maybeHandleNavArrival() {
    if (!_navRouteActive || !_navRouteConfirmed) {
      if (_navArrived || _navArrivalAnnounced) {
        _navArrived = false;
        _navArrivalAnnounced = false;
      }
      return;
    }
    final hit = _isNavArrivedNow();
    if (!hit) {
      // Уехали дальше порога после ложного срабатывания — снова можно объявить.
      if (_navArrived &&
          (_navRemainingDistanceM ?? 0) >
              NavigationProgress.arrivalRemainMeters * 2.5) {
        _navArrived = false;
        _navArrivalAnnounced = false;
      }
      return;
    }
    if (_navArrived && _navArrivalAnnounced) return;
    _navArrived = true;
    if (_navArrivalAnnounced) return;
    _navArrivalAnnounced = true;
    final speech = NavigationVoice.arrivedSpeech(
      carName: widget.car.nickname,
      destinationLabel: _navTask?.destinationLabel ?? _navTask?.title,
    );
    if (!_navDialogExpanded) {
      setState(() => _navDialogExpanded = true);
    } else {
      setState(() {});
    }
    unawaited(_speakNav(speech));
  }

  /// Кадр перехода «аватар ↔ стрелка» — тоже кадр слоя ведения.
  void _onMarkerMorphTick() => _pumpNav();

  /// Кадр motion. Экран (setState) трогаем только когда меняется корзина
  /// ETA/остатка; стрелку, ленту и камеру двигает слой ведения — [_pumpNav].
  void _onNavMotionTick() {
    if (!mounted || !widget.active || !_navRouteActive) return;
    // Сход с маршрута и ETA достаточно проверять 4 раза в секунду.
    final now = DateTime.now();
    final last = _navStatsAt;
    if (last == null ||
        now.difference(last) >= const Duration(milliseconds: 250)) {
      _navStatsAt = now;
      _maybeJoinFixedOriginRoute();
      _maybeAutoReroute();
      _refreshNavRemainingStats();
      _maybeHandleNavArrival();
      if (_navMotion.hasPose) {
        ActiveRouteSession.instance
            .updateProgress(_navMotion.trimProgressMeters);
      }
      final dist = _navRemainingDistanceM ?? 0;
      final etaBucket = ((_navRemainingEtaS ?? 0) / 15).floor(); // ~15 с
      // ~50 м; на последнем километре — 10 м, как в навигаторе.
      final distBucket =
          dist >= 1000 ? (dist / 50).floor() : -1 - (dist / 10).floor();
      if (etaBucket != _navEtaUiBucket || distBucket != _navDistUiBucket) {
        _navEtaUiBucket = etaBucket;
        _navDistUiBucket = distBucket;
        setState(() {});
      }
    }
    _syncNavArrowMode();
    _pumpNav();
  }

  /// «К машине» в композере — при активном маршруте, если камера не на стрелке.
  bool _shouldShowReturnToCarFab(bool show3d) {
    if (!_navRouteActive) return false;
    if (_telemetryPanelVisible || _listExpanded || _carsPickerExpanded) {
      return false;
    }
    if (show3d && !_follow3d) return true;
    if (_navCameraDetached || _mapCameraDetached) return true;
    // Follow ещё не зацепился (или сорвался без detach-флага) — кнопка видна.
    if (_navRouteConfirmed && _navMotion.hasPose && !_navCam.engaged) {
      return true;
    }
    return false;
  }

  /// Явный тап «авто» / «я» — снова двигаем камеру даже после ручного pan.
  void _clearCameraDetachedForUserFocus() {
    _mapCameraDetached = false;
    _navCameraDetached = false;
  }

  void _markMapCameraDetachedByUser() {
    final nav = _navRouteActive && _navRouteConfirmed;
    if (_mapCameraDetached && (!nav || _navCameraDetached)) {
      if (nav) _scheduleNavFollowResume();
      return;
    }
    setState(() {
      _mapCameraDetached = true;
      if (nav) _navCameraDetached = true;
    });
    // Как в Я.Навигаторе: после жеста снова едем «носом вперёд».
    if (nav) _scheduleNavFollowResume();
  }

  /// Для 3D: follow целится в выбранную кнопку (авто или телефон).
  /// На маршруте стрелка = телефон; машинка на ленте только если рядом.
  VehiclePositionChoice get _positionChoiceFor3d {
    final base = _positionChoice;
    if (_navTask != null) {
      final guide = _navGuidanceFix ?? base.phone;
      if (_navPhoneCarColocated) {
        return VehiclePositionChoice(
          car: guide,
          phone: null,
          guidance: guide,
          recordSource: base.recordSource,
        );
      }
      // Машина далеко — не тащим её по маршруту; стрелка = владелец.
      return VehiclePositionChoice(
        car: _trackerFix ?? base.car,
        phone: null,
        guidance: guide,
        recordSource: base.recordSource,
      );
    }
    if (_follow3dTarget == 'phone' ||
        VehiclePositionSettings.instance.mode == PositionMode.phone) {
      final phone = base.phone ?? base.guidance;
      if (phone == null) return base;
      return VehiclePositionChoice(
        car: phone,
        phone: base.phone,
        guidance: phone,
        recordSource: base.recordSource,
      );
    }
    if (VehiclePositionSettings.instance.mode == PositionMode.auto &&
        PhoneRouteRecorder.instance.recording) {
      return base;
    }
    final car = _carFixFor3dFocus();
    if (car == null) return base;
    return VehiclePositionChoice(
      car: car,
      phone: base.phone,
      guidance: car,
      recordSource: base.recordSource,
    );
  }

  VehiclePositionChoice get _positionChoice => VehiclePositionSelector.select(
        mode: VehiclePositionSettings.instance.mode,
        now: DateTime.now(),
        phone: PhoneFixSource.instance.fix,
        tracker: _trackerFix,
        phoneRecording: PhoneRouteRecorder.instance.recording,
        hold: _guidanceHold,
        navigationActive: _navRouteActive,
      );

  void _syncPhoneFixWant() {
    if (!mounted) return;
    final mode = VehiclePositionSettings.instance.mode;
    final show3d = context.read<MapProviderSettings>().show3d;
    final recording = PhoneRouteRecorder.instance.recording;
    final navLive = _navRouteActive && _navRouteConfirmed;
    // Запись и активное ведение — всегда (в т.ч. свёрнутое приложение).
    // Иначе — только на вкладке карты.
    final want = recording ||
        navLive ||
        (widget.active &&
            (mode == PositionMode.phone ||
                _navTask != null ||
                (mode != PositionMode.tracker && show3d && _follow3d)));
    PhoneFixSource.instance.setWanted(want);
    // Активное ведение — отдельный GPS-профиль (чаще / точнее), и в фоне.
    PhoneFixSource.instance.setNavigationActive(navLive);
  }

  /// Закрыть панель найденных объектов без выбора и без стопа навигации.
  void _dismissSearchSuggestions() {
    if (!mounted || _mapRouteSuggestions.isEmpty) return;
    setState(() {
      _mapRouteSuggestions = const [];
    });
  }

  BackendRoutingService _routing() {
    final existing = _routingService;
    if (existing != null) return existing;
    final api = context.read<AuthProvider>().apiService;
    final created = BackendRoutingService(api);
    _routingService = created;
    return created;
  }

  RouteLatLon? _resolveRouteOrigin() {
    // Навигация всегда от телефона — трекер/авто не подменяют старт.
    final phone = PhoneFixSource.instance.fix;
    if (phone == null) return null;
    final point = RouteLatLon(lat: phone.lat, lon: phone.lon);
    return point.isValid ? point : null;
  }

  /// Ждём GPS телефона перед построением маршрута (не строим от трекера).
  Future<GeoFix?> _ensurePhoneOriginForRouting() async {
    PhoneFixSource.instance.setWanted(true);
    _syncPhoneFixWant();
    final existing = PhoneFixSource.instance.fix;
    if (existing != null) return existing;
    try {
      final ok = await _ensureLocationPermission();
      if (!ok) return PhoneFixSource.instance.fix;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 0,
        ),
      );
      final spd = pos.speed >= 0 ? pos.speed : 0.0;
      final fix = GeoFix(
        lat: pos.latitude,
        lon: pos.longitude,
        at: DateTime.now().toUtc(),
        source: PositionSourceKind.phone,
        accuracyM: pos.accuracy,
        speedMps: spd,
        courseDeg: (pos.heading >= 0 && spd >= 1.2) ? pos.heading : null,
      );
      PhoneFixSource.instance.seed(fix);
      return fix;
    } catch (_) {
      return PhoneFixSource.instance.fix;
    }
  }

  Future<void> _persistNavTask(NavigationTask task) async {
    final prefs = await SharedPreferences.getInstance();
    await NavigationTaskStore.save(prefs, task);
    final session = ActiveRouteSession.instance;
    if (task.phase == NavigationTaskPhase.ready &&
        (task.selectedRoute?.geometry.length ?? 0) >= 2) {
      session.adoptTask(task, confirmed: _navRouteConfirmed);
      if (_navMotion.hasPose) {
        session.updateProgress(_navMotion.trimProgressMeters);
      }
      await session.persist(prefs);
    }
  }

  void _beginRouteFromHere(double lat, double lon) {
    final origin = RouteLatLon(lat: lat, lon: lon);
    if (!origin.isValid) return;
    setState(() {
      _routeFromPending = origin;
      _mapToolsExpanded = false;
      _listExpanded = false;
      _carsPickerExpanded = false;
      _invalidateYandexMapObjectsCache();
    });
    unawaited(() async {
      final prefs = await SharedPreferences.getInstance();
      await RouteFromPendingStore.save(prefs, origin);
    }());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Откуда выбрано. Укажите куда: долгий тап по карте или поиск',
        ),
        action: SnackBarAction(
          label: 'Отмена',
          onPressed: _cancelRouteFromPending,
        ),
        duration: const Duration(seconds: 10),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapComposerFocus.requestFocus();
    });
  }

  void _cancelRouteFromPending() {
    if (_routeFromPending == null) return;
    setState(() {
      _routeFromPending = null;
      _invalidateYandexMapObjectsCache();
    });
    unawaited(() async {
      final prefs = await SharedPreferences.getInstance();
      await RouteFromPendingStore.clear(prefs);
    }());
  }

  bool _originFarFromPhone(RouteLatLon origin, {double meters = 80}) {
    final phone = PhoneFixSource.instance.fix;
    if (phone == null) return true;
    return _haversineMeters(phone.lat, phone.lon, origin.lat, origin.lon) >
        meters;
  }

  /// Телефон вошёл на линию маршрута «от точки» → обычное ведение.
  void _maybeJoinFixedOriginRoute() {
    if (!_navAwaitingPhoneJoin) return;
    final task = _navTask;
    final geom = task?.selectedRoute?.geometry;
    if (task == null ||
        task.phase != NavigationTaskPhase.ready ||
        geom == null ||
        geom.length < 2) {
      return;
    }
    final phone = PhoneFixSource.instance.fix;
    if (phone == null) return;
    final dist = _minDistanceToGeometryM(phone.lat, phone.lon, geom);
    if (dist > 45) return;
    setState(() => _navAwaitingPhoneJoin = false);
    final idx = task.selectedRouteIndex;
    if (!_navRouteConfirmed) {
      unawaited(_confirmNavRoute(idx));
    }
    unawaited(
      _speakNav(
        '${widget.car.nickname}: вы на маршруте, начинаю ведение.',
      ),
    );
  }

  Future<void> _startBackendRouteTo({
    required double lat,
    required double lon,
    String? label,
    RouteLatLon? originOverride,
  }) async {
    final dest = RouteLatLon(lat: lat, lon: lon);
    if (!dest.isValid) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Некорректная точка назначения')),
      );
      return;
    }

    final from = originOverride ?? _routeFromPending;
    _routeFromPending = null;
    unawaited(() async {
      final prefs = await SharedPreferences.getInstance();
      await RouteFromPendingStore.clear(prefs);
    }());
    final awaitJoin = from != null && _originFarFromPhone(from);

    _routing().cancelPending();
    final title = (label != null && label.trim().isNotEmpty)
        ? label.trim()
        : 'Маршрут';
    var task = NavigationTask.forDestination(
      title: title,
      lat: lat,
      lon: lon,
      label: label,
    ).copyWith(
      phase: NavigationTaskPhase.building,
      clearError: true,
      originLat: from?.lat,
      originLon: from?.lon,
    );
    if (!mounted) return;
    setState(() {
      _navTask = task;
      _navDialogExpanded = true;
      _navRouteConfirmed = false;
      _navRouteArmedIndex = null;
      _navRouteArmedAt = null;
      _navCameraDetached = false;
      _navAwaitingPhoneJoin = awaitJoin;
      _mapRouteSuggestions = const [];
      _trafficOverlay = TrafficOverlayModel.empty;
      _invalidateYandexMapObjectsCache();
    });
    PhoneFixSource.instance.setWanted(true);
    _syncPhoneFixWant();
    unawaited(_releaseForegroundGps());
    await _persistNavTask(task);
    // Текст/геокод тоже в «Последние места», не только подтверждённый тап.
    unawaited(_rememberDestinationFromTask(task));
    await _runBackendRouting(task);
  }

  /// Мягкое обновление: не очищаем геометрию на время запроса.
  Future<void> _rebuildCurrentNavRoute() async {
    final task = _navTask;
    if (task == null || !task.hasDestination) return;
    final keepRoutes = task.routes;
    final keepIndex = task.selectedRouteIndex;
    final keepProgress = _navMotion.trimProgressMeters;
    RouteLatLon? from;
    if (_navAwaitingPhoneJoin &&
        task.originLat != null &&
        task.originLon != null) {
      from = RouteLatLon(lat: task.originLat!, lon: task.originLon!);
    } else {
      from = _resolveRouteOrigin();
    }
    if (from == null) {
      ActiveRouteSession.instance.note('ROUTE_UPDATE_FAILED');
      return;
    }
    ActiveRouteSession.instance.note('ROUTE_UPDATE_STARTED');
    final building = task.copyWith(
      phase: keepRoutes.isNotEmpty
          ? NavigationTaskPhase.ready
          : NavigationTaskPhase.building,
      clearError: true,
      originLat: from.lat,
      originLon: from.lon,
    );
    if (!mounted) return;
    // Пока ждём ответ — старый маршрут на карте; не гоняем MapKit wipe.
    setState(() {
      _navTask = building;
      if (keepRoutes.isEmpty) _invalidateYandexMapObjectsCache();
    });
    try {
      final response = await _routing().fetchRoute(
        origin: from,
        destination: RouteLatLon(
          lat: task.destinationLat!,
          lon: task.destinationLon!,
        ),
        alternatives: true,
      );
      if (!mounted) return;
      final current = _navTask;
      if (current == null ||
          current.destinationLat != task.destinationLat ||
          current.destinationLon != task.destinationLon) {
        return;
      }
      if (response.routes.isEmpty ||
          response.routes.first.geometry.length < 2) {
        ActiveRouteSession.instance.note('ROUTE_GEOMETRY_EMPTY');
        // Оставляем прежний маршрут.
        final restored = current.copyWith(
          phase: NavigationTaskPhase.ready,
          routerReady: keepRoutes.isNotEmpty,
          routes: keepRoutes.isNotEmpty ? keepRoutes : current.routes,
          selectedRouteIndex: keepIndex,
        );
        setState(() {
          _navTask = restored;
          _invalidateYandexMapObjectsCache();
        });
        return;
      }
      final ready = current.copyWith(
        phase: NavigationTaskPhase.ready,
        routerReady: true,
        clearError: true,
        originLat: from.lat,
        originLon: from.lon,
        routes: response.routes,
        selectedRouteIndex: 0,
        points: [
          for (final p in response.routes.first.geometry)
            (lat: p.lat, lon: p.lon),
        ],
      );
      // Тот же коридор только по fingerprint геометрии, не по Δdistance
      // (иначе другой путь той же длины тащит старый progress).
      final prevSel = keepRoutes.isNotEmpty
          ? keepRoutes[keepIndex.clamp(0, keepRoutes.length - 1)]
          : null;
      final sameGeom = prevSel != null &&
          RouteTrafficColors.fingerprint(response.routes.first) ==
              RouteTrafficColors.fingerprint(prevSel);
      setState(() {
        _navTask = ready;
        _invalidateYandexMapObjectsCache();
      });
      // Тот же коридор — не сбрасываем прогресс (иначе хвост/белые дыры).
      if (sameGeom) {
        _syncNavMotionFromTask(
          resumeProgressM: keepProgress > 1 ? keepProgress : null,
        );
      } else {
        RouteTrafficColors.resetProgress();
        _syncNavMotionFromTask(resumeProgressM: null);
      }
      await _persistNavTask(ready);
      ActiveRouteSession.instance.note('ROUTE_REPLACED');
    } on RoutingException catch (e) {
      if (e.code == 'CANCELLED') return;
      if (!mounted) return;
      ActiveRouteSession.instance.note('ROUTE_UPDATE_FAILED');
      final current = _navTask;
      if (current == null) return;
      // Не затираем геометрию при сетевой ошибке.
      final restored = current.copyWith(
        phase: keepRoutes.isNotEmpty
            ? NavigationTaskPhase.ready
            : NavigationTaskPhase.error,
        routerReady: keepRoutes.isNotEmpty,
        routes: keepRoutes.isNotEmpty ? keepRoutes : current.routes,
        selectedRouteIndex: keepIndex,
        errorMessage: keepRoutes.isEmpty ? e.message : null,
        clearError: keepRoutes.isNotEmpty,
      );
      setState(() {
        _navTask = restored;
        _invalidateYandexMapObjectsCache();
      });
      if (keepRoutes.isNotEmpty && keepProgress > 1) {
        _syncNavMotionFromTask(resumeProgressM: keepProgress);
      }
      await _persistNavTask(restored);
    } catch (_) {
      if (!mounted) return;
      ActiveRouteSession.instance.note('ROUTE_UPDATE_FAILED');
      final current = _navTask;
      if (current == null || keepRoutes.isEmpty) return;
      final restored = current.copyWith(
        phase: NavigationTaskPhase.ready,
        routerReady: true,
        routes: keepRoutes,
        selectedRouteIndex: keepIndex,
        clearError: true,
      );
      setState(() {
        _navTask = restored;
        _invalidateYandexMapObjectsCache();
      });
      if (keepProgress > 1) {
        _syncNavMotionFromTask(resumeProgressM: keepProgress);
      }
    }
  }

  /// Устойчивый off-route → новый запрос до того же назначения без сброса сессии.
  void _maybeAutoReroute() {
    // Пока ждём вход на маршрут «от точки» — не перестраиваем от телефона.
    if (_navAwaitingPhoneJoin) {
      _offRouteSince = null;
      return;
    }
    if (!_navRouteConfirmed || _autoRerouteBusy) {
      if (!_navMotion.offRoute) _offRouteSince = null;
      return;
    }
    if (!_navMotion.offRoute) {
      _offRouteSince = null;
      return;
    }
    if (_navMotion.gpsStale) return;
    // Только сырой GPS — не визуальный displayFix.
    final phone = _navMotion.rawGpsFix ?? PhoneFixSource.instance.fix;
    final acc = phone?.accuracyM;
    if (acc != null && acc > 45) return;
    final now = DateTime.now();
    _offRouteSince ??= now;
    if (now.difference(_offRouteSince!) < _kOffRouteHold) return;
    final last = _lastAutoRerouteAt;
    if (last != null && now.difference(last) < _kRerouteCooldown) return;
    unawaited(_autoRerouteFromOffRoute());
  }

  Future<void> _autoRerouteFromOffRoute() async {
    if (_autoRerouteBusy || !_navRouteConfirmed) return;
    final task = _navTask;
    if (task == null || !task.hasDestination) return;
    _autoRerouteBusy = true;
    _lastAutoRerouteAt = DateTime.now();
    // TTS не блокирует fetchRoute — иначе карта «висит» на съезде.
    unawaited(_speakNav(
      '${widget.car.nickname}: выехали с маршрута, перестраиваю путь.',
    ));
    try {
      await _ensurePhoneOriginForRouting();
      // Уже вернулись на линию — новый маршрут не нужен.
      if (!_navMotion.offRoute) return;
      final origin = _resolveRouteOrigin();
      if (origin == null) {
        unawaited(_speakNav(
          '${widget.car.nickname}: нет GPS — оставляю прежний маршрут.',
        ));
        return;
      }
      final response = await _routing().fetchRoute(
        origin: origin,
        destination: RouteLatLon(
          lat: task.destinationLat!,
          lon: task.destinationLon!,
        ),
        alternatives: false,
      );
      if (!mounted) return;
      // За время запроса снова на маршруте или сменили цель.
      if (!_navMotion.offRoute) return;
      final current = _navTask;
      if (current == null ||
          current.destinationLat != task.destinationLat ||
          current.destinationLon != task.destinationLon) {
        return;
      }
      if (response.routes.isEmpty) {
        unawaited(_speakNav(
          '${widget.car.nickname}: сервер не вернул маршрут — едем по прежнему.',
        ));
        return;
      }
      final ready = current.copyWith(
        phase: NavigationTaskPhase.ready,
        routerReady: true,
        clearError: true,
        originLat: origin.lat,
        originLon: origin.lon,
        routes: response.routes,
        selectedRouteIndex: 0,
        points: [
          for (final p in response.routes.first.geometry)
            (lat: p.lat, lon: p.lon),
        ],
      );
      setState(() {
        _navTask = ready;
        _navRouteConfirmed = true;
        _navRouteArmedIndex = null;
        _navRouteArmedAt = null;
        _offRouteSince = null;
        _navDialogExpanded = true;
        _navCameraDetached = false;
        _mapCameraDetached = false;
        _invalidateYandexMapObjectsCache();
      });
      // Новый коридор после off-route — не тащить метры со старой линии.
      RouteTrafficColors.resetProgress();
      _syncNavMotionFromTask(resumeProgressM: null);
      _reengageNavFollow(forceSnap: true);
      unawaited(_persistNavTask(ready));
      final selected = ready.selectedRoute;
      if (selected != null) {
        unawaited(_speakNav(
          NavigationVoice.routeBuiltSpeech(
            carName: widget.car.nickname,
            selected: selected,
            alternatives: ready.routes,
            destinationLabel: ready.destinationLabel ?? ready.title,
          ),
        ));
      }
    } on RoutingException catch (e) {
      if (e.code == 'CANCELLED') return;
      unawaited(_speakNav(
        '${widget.car.nickname}: не удалось перестроить — едем по прежнему маршруту.',
      ));
    } catch (_) {
      unawaited(_speakNav(
        '${widget.car.nickname}: не удалось перестроить — едем по прежнему маршруту.',
      ));
    } finally {
      _autoRerouteBusy = false;
    }
  }

  Future<void> _onAltRoutePolylineTap(int index) async {
    final task = _navTask;
    if (task == null || index < 0 || index >= task.routes.length) return;
    if (index == task.selectedRouteIndex) {
      if (!_navDialogExpanded) setState(() => _navDialogExpanded = true);
      return;
    }
    setState(() {
      _navDialogExpanded = true;
      _navRouteArmedIndex = null;
      _navRouteArmedAt = null;
    });
    if (_navRouteConfirmed) {
      await _selectNavRoute(index, keepConfirmed: true);
      unawaited(_speakNav(
        '${widget.car.nickname}: переключаюсь на '
        '${index == 0 ? 'основной' : 'альтернативный'} маршрут.',
      ));
    } else {
      await _onNavRouteChipTap(index);
    }
  }

  /// Ближайшая альтернатива к точке касания (FlutterMap / fallback).
  int? _nearestAltRouteIndex(double lat, double lon, {double maxMeters = 90}) {
    final task = _navTask;
    if (task == null || task.routes.length < 2) return null;
    var bestI = -1;
    var bestD = maxMeters;
    for (var i = 0; i < task.routes.length; i++) {
      if (i == task.selectedRouteIndex) continue;
      final d = _minDistanceToGeometryM(lat, lon, task.routes[i].geometry);
      if (d < bestD) {
        bestD = d;
        bestI = i;
      }
    }
    return bestI >= 0 ? bestI : null;
  }

  static double _minDistanceToGeometryM(
    double lat,
    double lon,
    List<RouteLatLon> geom,
  ) {
    if (geom.isEmpty) return double.infinity;
    if (geom.length == 1) {
      return _haversineMeters(lat, lon, geom.first.lat, geom.first.lon);
    }
    var minD = double.infinity;
    for (var i = 0; i < geom.length - 1; i++) {
      final a = geom[i];
      final b = geom[i + 1];
      final d = _distancePointToSegmentM(
        lat,
        lon,
        a.lat,
        a.lon,
        b.lat,
        b.lon,
      );
      if (d < minD) minD = d;
    }
    return minD;
  }

  static double _distancePointToSegmentM(
    double pLat,
    double pLon,
    double aLat,
    double aLon,
    double bLat,
    double bLon,
  ) {
    // Локальная аппроксимация в метрах около сегмента.
    final midLat = (aLat + bLat) / 2.0;
    final mPerDegLat = 111320.0;
    final mPerDegLon = 111320.0 * math.cos(midLat * math.pi / 180.0);
    final ax = (aLon - pLon) * mPerDegLon;
    final ay = (aLat - pLat) * mPerDegLat;
    final bx = (bLon - pLon) * mPerDegLon;
    final by = (bLat - pLat) * mPerDegLat;
    final abx = bx - ax;
    final aby = by - ay;
    final apx = -ax;
    final apy = -ay;
    final ab2 = abx * abx + aby * aby;
    if (ab2 < 1e-6) {
      return math.sqrt(ax * ax + ay * ay);
    }
    var t = (apx * abx + apy * aby) / ab2;
    t = t.clamp(0.0, 1.0);
    final cx = ax + abx * t;
    final cy = ay + aby * t;
    return math.sqrt(cx * cx + cy * cy);
  }

  Future<void> _loadDestinationHistory() async {
    if (!mounted) return;
    final email =
        Provider.of<AuthProvider>(context, listen: false).email ?? '';
    final prefs = await SharedPreferences.getInstance();
    final list = await DestinationHistoryStore.load(
      prefs: prefs,
      userEmail: email,
    );
    if (!mounted) return;
    setState(() => _destinationHistory = list);
  }

  Future<void> _rememberDestinationFromTask(NavigationTask task) async {
    if (!task.hasDestination || !mounted) return;
    final email =
        Provider.of<AuthProvider>(context, listen: false).email ?? '';
    final prefs = await SharedPreferences.getInstance();
    final label = (task.destinationLabel ?? task.title).trim();
    await DestinationHistoryStore.remember(
      prefs: prefs,
      userEmail: email,
      label: label.isEmpty ? 'Место' : label,
      lat: task.destinationLat!,
      lon: task.destinationLon!,
    );
    await _loadDestinationHistory();
  }

  Future<void> _clearDestinationHistory() async {
    if (!mounted) return;
    final email =
        Provider.of<AuthProvider>(context, listen: false).email ?? '';
    final prefs = await SharedPreferences.getInstance();
    await DestinationHistoryStore.clear(prefs: prefs, userEmail: email);
    if (!mounted) return;
    setState(() => _destinationHistory = const []);
  }

  Future<void> _routeToHistoryEntry(DestinationHistoryEntry e) async {
    setState(() {
      _composerFocused = false;
      FocusScope.of(context).unfocus();
    });
    await _startBackendRouteTo(lat: e.lat, lon: e.lon, label: e.label);
  }

  Future<void> _runBackendRouting(NavigationTask base) async {
    RouteLatLon? origin;
    if (base.originLat != null && base.originLon != null) {
      final fixed = RouteLatLon(lat: base.originLat!, lon: base.originLon!);
      if (fixed.isValid) origin = fixed;
    }
    if (origin == null) {
      await _ensurePhoneOriginForRouting();
      origin = _resolveRouteOrigin();
    }
    if (origin == null) {
      final keep = base.routes;
      final failed = base.copyWith(
        phase: keep.isNotEmpty
            ? NavigationTaskPhase.ready
            : NavigationTaskPhase.error,
        routerReady: keep.isNotEmpty,
        routes: keep,
        errorMessage: keep.isEmpty
            ? 'Нет GPS телефона. Включите геолокацию — маршрут строится от телефона, не от трекера.'
            : null,
        clearError: keep.isNotEmpty,
      );
      if (!mounted) return;
      setState(() {
        _navTask = failed;
        _navAwaitingPhoneJoin = false;
        _invalidateYandexMapObjectsCache();
      });
      await _persistNavTask(failed);
      return;
    }

    try {
      // Сначала один маршрут — быстрее первый ETA/линия; альтернативы фоном.
      final response = await _routing().fetchRoute(
        origin: origin,
        destination: RouteLatLon(
          lat: base.destinationLat!,
          lon: base.destinationLon!,
        ),
        alternatives: false,
      );
      if (!mounted) return;
      // Пользователь мог закрыть задание или выбрать другую точку.
      final current = _navTask;
      if (current == null ||
          current.destinationLat != base.destinationLat ||
          current.destinationLon != base.destinationLon) {
        return;
      }
      if (response.routes.isEmpty ||
          response.routes.first.geometry.length < 2) {
        ActiveRouteSession.instance.note('ROUTE_GEOMETRY_EMPTY');
        final keep = current.routes.isNotEmpty ? current.routes : base.routes;
        if (keep.isNotEmpty) {
          final kept = current.copyWith(
            phase: NavigationTaskPhase.ready,
            routerReady: true,
            routes: keep,
            clearError: true,
          );
          setState(() {
            _navTask = kept;
            _invalidateYandexMapObjectsCache();
          });
          await _persistNavTask(kept);
        }
        return;
      }
      final ready = current.copyWith(
        phase: NavigationTaskPhase.ready,
        routerReady: true,
        clearError: true,
        originLat: origin.lat,
        originLon: origin.lon,
        routes: response.routes,
        selectedRouteIndex: 0,
        points: [
          for (final p in response.routes.first.geometry)
            (lat: p.lat, lon: p.lon),
        ],
      );
      setState(() {
        _navTask = ready;
        _navRouteConfirmed = false;
        _navRouteArmedIndex = null;
        _navRouteArmedAt = null;
        _navCameraDetached = false;
        _invalidateYandexMapObjectsCache();
      });
      RouteTrafficColors.resetProgress();
      _syncNavMotionFromTask();
      unawaited(_persistNavTask(ready));
      final geom = ready.selectedRoute?.geometry ?? const <RouteLatLon>[];
      if (geom.length >= 2) {
        // Не ждём fit перед первым кадром ленты — иначе «тормоза» на старте.
        // Только редкие точки для bounds — не гоняем тысячи LatLng.
        unawaited(_fitCameraToLatLngPoints(_sampleRouteBounds(geom)));
      }
      final selected = ready.selectedRoute;
      if (selected != null) {
        unawaited(
          _speakNav(
            NavigationVoice.routeBuiltSpeech(
              carName: widget.car.nickname,
              selected: selected,
              alternatives: ready.routes,
              destinationLabel: ready.destinationLabel ?? ready.title,
            ),
          ),
        );
        unawaited(_maybeOfferMusicAfterRoute());
      }
      unawaited(
        _loadRouteAlternativesInBackground(
          origin: origin,
          destination: RouteLatLon(
            lat: base.destinationLat!,
            lon: base.destinationLon!,
          ),
        ),
      );
    } on RoutingException catch (e) {
      if (e.code == 'CANCELLED') return;
      if (!mounted) return;
      final current = _navTask;
      if (current == null ||
          current.destinationLat != base.destinationLat ||
          current.destinationLon != base.destinationLon) {
        return;
      }
      // Если уже был валидный маршрут — не стираем его сетевой ошибкой.
      final keep = current.routes.isNotEmpty ? current.routes : base.routes;
      final failed = current.copyWith(
        phase: keep.isNotEmpty
            ? NavigationTaskPhase.ready
            : NavigationTaskPhase.error,
        routerReady: keep.isNotEmpty,
        routes: keep,
        errorMessage: keep.isEmpty ? e.message : null,
        clearError: keep.isNotEmpty,
      );
      ActiveRouteSession.instance.note(
        keep.isNotEmpty ? 'ROUTE_UPDATE_FAILED' : 'ROUTE_GEOMETRY_EMPTY',
      );
      setState(() {
        _navTask = failed;
        _invalidateYandexMapObjectsCache();
      });
      await _persistNavTask(failed);
    } catch (e) {
      if (!mounted) return;
      final current = _navTask;
      if (current == null) return;
      final keep = current.routes.isNotEmpty ? current.routes : base.routes;
      final failed = current.copyWith(
        phase: keep.isNotEmpty
            ? NavigationTaskPhase.ready
            : NavigationTaskPhase.error,
        routerReady: keep.isNotEmpty,
        routes: keep,
        errorMessage: keep.isEmpty ? 'Не удалось построить маршрут.' : null,
        clearError: keep.isNotEmpty,
      );
      ActiveRouteSession.instance.note('ROUTE_UPDATE_FAILED');
      setState(() {
        _navTask = failed;
        _invalidateYandexMapObjectsCache();
      });
      await _persistNavTask(failed);
    }
  }

  /// Подтягивает Альт.1/2 после быстрого основного маршрута.
  Future<void> _loadRouteAlternativesInBackground({
    required RouteLatLon origin,
    required RouteLatLon destination,
  }) async {
    try {
      final response = await _routing().fetchRoute(
        origin: origin,
        destination: destination,
        alternatives: true,
      );
      if (!mounted) return;
      final current = _navTask;
      if (current == null ||
          current.destinationLat != destination.lat ||
          current.destinationLon != destination.lon ||
          response.routes.length < 2) {
        return;
      }
      final selected = current.selectedRoute;
      if (selected == null) return;
      // Тот же объект основного маршрута — лента/пробки не пересобираются.
      final uniq = <RoutePlan>[selected];
      for (final r in response.routes) {
        final likeSelected =
            (r.distanceM - selected.distanceM).abs() < 80 &&
            (r.etaSeconds - selected.etaSeconds).abs() < 45;
        if (likeSelected) continue;
        final dup = uniq.any(
          (u) =>
              (u.distanceM - r.distanceM).abs() < 50 &&
              (u.etaSeconds - r.etaSeconds).abs() < 20,
        );
        if (dup) continue;
        uniq.add(r);
        if (uniq.length >= 3) break;
      }
      if (uniq.length < 2) return;
      final next = current.copyWith(
        routes: uniq,
        selectedRouteIndex: 0,
        points: [
          for (final p in selected.geometry) (lat: p.lat, lon: p.lon),
        ],
      );
      // Только чипы альтернатив — без invalidate ленты ведения.
      setState(() => _navTask = next);
      await _persistNavTask(next);
    } catch (_) {
      // Основной маршрут уже на экране — альтернативы необязательны.
    }
  }

  Future<void> _selectNavRoute(
    int index, {
    bool keepConfirmed = false,
  }) async {
    final task = _navTask;
    if (task == null || index < 0 || index >= task.routes.length) return;
    final next = task.copyWith(
      selectedRouteIndex: index,
      points: [
        for (final p in task.routes[index].geometry) (lat: p.lat, lon: p.lon),
      ],
    );
    setState(() {
      _navTask = next;
      if (!keepConfirmed) _navRouteConfirmed = false;
      _invalidateYandexMapObjectsCache();
    });
    RouteTrafficColors.resetProgress();
    _syncNavMotionFromTask();
    await _persistNavTask(next);
  }

  /// Первое нажатие — превью; второе — подтверждение.
  /// Если уже едем (`_navRouteConfirmed`) — одно нажатие переключает маршрут,
  /// список альтернатив в задаче не очищается.
  Future<void> _onNavRouteChipTap(int index) async {
    final task = _navTask;
    if (task == null || index < 0 || index >= task.routes.length) return;
    if (_navRouteConfirmed) {
      if (task.selectedRouteIndex == index) {
        setState(() => _navDialogExpanded = true);
        return;
      }
      setState(() {
        _navRouteArmedIndex = null;
        _navRouteArmedAt = null;
        _navDialogExpanded = true;
      });
      await _selectNavRoute(index, keepConfirmed: true);
      final selected = _navTask?.selectedRoute;
      if (selected != null) {
        unawaited(_speakNav(
          '${widget.car.nickname}: переключаюсь на '
          '${index == 0 ? 'основной' : 'альтернативный'} маршрут.',
        ));
      }
      return;
    }
    final armedSame = _navRouteArmedIndex == index &&
        task.selectedRouteIndex == index;
    if (!armedSame) {
      setState(() {
        _navRouteArmedIndex = index;
        _navRouteArmedAt = DateTime.now();
        _navRouteConfirmed = false;
        _navDialogExpanded = true;
      });
      await _selectNavRoute(index);
      return;
    }
    setState(() {
      _navRouteArmedIndex = null;
      _navRouteArmedAt = null;
    });
    await _confirmNavRoute(index);
  }

  Future<void> _confirmNavRoute(int index) async {
    final task = _navTask;
    if (task == null || index < 0 || index >= task.routes.length) return;
    if (task.selectedRouteIndex != index) {
      await _selectNavRoute(index);
    }
    if (!mounted) return;
    final wasAwaitingJoin = _navAwaitingPhoneJoin;
      setState(() {
      _navRouteConfirmed = true;
      _navAwaitingPhoneJoin = false;
      _navRouteArmedIndex = null;
      _navRouteArmedAt = null;
      _routeFromPending = null;
      _navCameraDetached = false;
      _mapCameraDetached = false;
      _manualCameraPose = false;
      // Сворачиваем карточку — карта и фокус на стрелке, как в навигаторе.
      _navDialogExpanded = false;
      _navArrived = false;
      _navArrivalAnnounced = false;
      // Heading-up сразу: иначе north-up и стрелка «едет вниз».
      _follow3d = true;
      _follow3dEpoch++;
    });
    unawaited(() async {
      final prefs = await SharedPreferences.getInstance();
      await RouteFromPendingStore.clear(prefs);
    }());
    _navFollowResumeTimer?.cancel();
    final confirmed = _navTask;
    if (confirmed != null) {
      ActiveRouteSession.instance.adoptTask(confirmed, confirmed: true);
      unawaited(_persistNavTask(confirmed));
      unawaited(_rememberDestinationFromTask(confirmed));
    }
    // Старт был «от точки» далеко от телефона — пересчитать от GPS владельца.
    if (wasAwaitingJoin) {
      unawaited(_rebuildCurrentNavRoute());
    }
    // Альт. линии убираем; softBlends — после старта. Не зовём setRoute
    // заново: сброс позы + залипший _yxCamPreparing оставлял камеру
    // north-up в стороне от стрелки.
    _invalidateYandexMapObjectsCache();
    _scheduleNavRibbonSoftBlends();
    if (!_navMotion.isRunning) _navMotion.start();
    // Свежий GPS: сброс фильтра + poll — иначе старт с устаревших координат.
    PhoneFixSource.instance.setWanted(true);
    PhoneFixSource.instance.setNavigationActive(true);
    PhoneFixSource.instance.resetFilter();
    unawaited(() async {
      final fresh = await PhoneFixSource.instance.pollOnce(forResume: true);
      if (!mounted || !_navRouteConfirmed) return;
      final phone = fresh ?? PhoneFixSource.instance.fix;
      if (phone == null) return;
      _navMotion.snapAfterGap(phone);
      ActiveRouteSession.instance
          .updateProgress(_navMotion.trimProgressMeters);
      _reengageNavFollow(forceSnap: true);
      _pumpNav();
    }());
    // Сразу snap по кэшу, если он есть — poll догонит точнее.
    final cached = PhoneFixSource.instance.fix;
    if (cached != null) {
      _navMotion.snapAfterGap(cached);
      ActiveRouteSession.instance
          .updateProgress(_navMotion.trimProgressMeters);
    }
    // Heading-up на стрелку сразу после кадра (панель уже свёрнута).
    _reengageNavFollow(forceSnap: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_navRouteConfirmed) return;
      _hardSnapYandexNavCamera();
    });
    final selected = _navTask?.selectedRoute;
    if (selected != null) {
      unawaited(_speakNav(
        NavigationVoice.routeChosenSpeech(
          carName: widget.car.nickname,
          selected: selected,
          destinationLabel: _navTask?.destinationLabel ?? _navTask?.title,
        ),
      ));
      // Баннер/голос «машина далеко от телефона» убраны: навигация всегда
      // по GPS телефона; трекер — только для истории, без сообщений.
    }
    await _focusCameraOnNavGuidance(snapFollow: false);
  }

  /// Расстояние телефон↔трекер (диагностика; в UI навигации не показываем).
  double? _phoneTrackerDivergenceMeters() {
    final phone = PhoneFixSource.instance.fix ?? _positionChoice.phone;
    final tracker = _trackerFix;
    if (phone == null || tracker == null) return null;
    if (tracker.source != PositionSourceKind.tracker) return null;
    return _haversineMeters(phone.lat, phone.lon, tracker.lat, tracker.lon);
  }

  static double _haversineMeters(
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

  /// Фокус на точке ведения (телефон) на всех картах; зум после жеста снова свободен.
  Future<void> _focusCameraOnNavGuidance({bool snapFollow = false}) async {
    final fix = _navGuidanceFix;
    if (fix == null) return;
    final settings = context.read<MapProviderSettings>();
    if (_usesLibre3d(settings)) {
      if (!mounted) return;
      setState(() {
        _follow3d = true;
        if (snapFollow) _follow3dEpoch++;
        _navCameraDetached = false;
        _mapCameraDetached = false;
      });
      _syncPhoneFixWant();
      return;
    }
    if (mounted) {
      setState(() {
        _follow3d = true;
        if (snapFollow) _follow3dEpoch++;
        _navCameraDetached = false;
        _mapCameraDetached = false;
      });
    }
    _syncPhoneFixWant();
    // Яндекс на маршруте: всегда heading-up follow к стрелке.
    // Не через _updateYandexDriveCamera — он при уже «active» follow
    // только просит кадр и молчит, если _yxCamPreparing завис.
    if (settings.mapProvider == AppConstants.mapProviderYandex &&
        _navRouteConfirmed) {
      _reengageNavFollow(forceSnap: snapFollow || !_navCam.engaged);
      return;
    }
    if (_usesYandex3d(settings) || _yandexNavFollowActive) {
      await _updateYandexDriveCamera(animate: true);
      return;
    }
    final z = await _currentMapZoom();
    await _moveCameraTo(
      fix.lat,
      fix.lon,
      zoom: z ?? 16.5,
      animate: true,
      force: true,
    );
  }

  void _showSavedPlaceNavSheet(SavedPlace place) {
    // Не перекрывать выбор варианта маршрута новым «построить».
    final nav = _navTask;
    if (nav != null &&
        (nav.phase == NavigationTaskPhase.building ||
            nav.phase == NavigationTaskPhase.ready ||
            nav.routes.isNotEmpty)) {
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(SavedPlaceIcons.iconData(place.iconId)),
              title: Text(_normalizePlaceName(place.name)),
              subtitle: const Text('Сохранённое место'),
            ),
            ListTile(
              leading: const Icon(Icons.directions_car_outlined),
              title: const Text('Построить маршрут'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(
                  _startBackendRouteTo(
                    lat: place.latitude,
                    lon: place.longitude,
                    label: _normalizePlaceName(place.name),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Редактировать'),
              onTap: () {
                Navigator.pop(ctx);
                _showEditPlaceDialog(place);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Удалить'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(_deletePlace(place));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _closeNavigationTask() async {
    _routingService?.cancelPending();
    final prefs = await SharedPreferences.getInstance();
    await NavigationTaskStore.clear(prefs);
    ActiveRouteSession.instance.clear();
    await ActiveRouteSession.instance.persist(prefs);
    // Иначе следующий «туда же» тянет старую точку А / «не на маршруте».
    await RouteFromPendingStore.clear(prefs);
    if (!mounted) return;
    RouteTrafficColors.resetProgress();
    _navMotion.clear();
    _navRibbonCache = null;
    _navRibbonPlan = null;
    _navRemainingDistanceM = null;
    _navRemainingEtaS = null;
    _navEtaUiBucket = -1;
    _navDistUiBucket = -1;
    _navArrived = false;
    _navArrivalAnnounced = false;
    _offRouteSince = null;
    _autoRerouteBusy = false;
    setState(() {
      _navTask = null;
      _navRouteConfirmed = false;
      _navRouteArmedIndex = null;
      _navRouteArmedAt = null;
      _navCameraDetached = false;
      _navAwaitingPhoneJoin = false;
      _routeFromPending = null;
      _mapRouteSuggestions = const [];
      _trafficOverlay = TrafficOverlayModel.empty;
      _invalidateYandexMapObjectsCache();
    });
    _syncPhoneFixWant();
    // Стрелка плавно возвращается в иконку машины; камеру ведения отпускаем.
    _navCam.release();
    _syncNavArrowMode();
    _pumpNav();
  }

  Future<void> _cyclePositionMode() async {
    final prefs = await SharedPreferences.getInstance();
    await VehiclePositionSettings.instance.cycle(prefs);
    if (mounted) setState(() {});
    _syncPhoneFixWant();
  }

  /// Follow выбранного авто по трекеру/последней точке, не по телефону.
  Future<void> _followSelectedCarIn3d() async {
    final prefs = await SharedPreferences.getInstance();
    await VehiclePositionSettings.instance.setMode(
      prefs,
      PositionMode.tracker,
    );
    final fresh = _trackerFromPrefs(prefs) ?? _savedMapCarFix(prefs);
    if (!mounted) return;
    setState(() {
      _follow3dTarget = 'car';
      if (fresh != null) _trackerFix = fresh;
      if (_trackerFix != null) {
        _carLocationPoint = latlng.LatLng(_trackerFix!.lat, _trackerFix!.lon);
      }
      _follow3d = true;
      _follow3dEpoch++;
      _navChromeReady = true;
    });
    _syncPhoneFixWant();
    unawaited(
      _tryShowCarLocationViaTelemetry(
        moveCamera: false,
        showSnackBarOnError: false,
      ).then((ok) async {
        // Пользователь уже ушёл на телефон — не перетягиваем камеру назад.
        if (!mounted || !ok || _follow3dTarget != 'car') return;
        final prefs2 = await SharedPreferences.getInstance();
        var next = _trackerFromPrefs(prefs2) ?? _savedMapCarFix(prefs2);
        final point = _carLocationPoint;
        if (point != null) {
          next = GeoFix(
            lat: point.latitude,
            lon: point.longitude,
            at: DateTime.now().toUtc(),
            source: PositionSourceKind.tracker,
            courseDeg: next?.courseDeg,
            speedMps: next?.speedMps,
          );
        }
        if (!mounted || next == null || _follow3dTarget != 'car') return;
        setState(() {
          _trackerFix = next;
          _carLocationPoint = latlng.LatLng(next!.lat, next.lon);
          _follow3d = true;
          _follow3dEpoch++;
        });
      }),
    );
  }

  Future<void> _toggleNavigationVoice() async {
    final prefs = await SharedPreferences.getInstance();
    final next = !VehiclePositionSettings.instance.voiceOn;
    await VehiclePositionSettings.instance.setVoice(prefs, next);
  }

  /// Пока карта не на экране, не держим отдельный GPS Яндекса.
  Future<void> _releaseForegroundGps() async {
    if (!_myLocationLayerVisible) return;
    try {
      await _yandexController?.toggleUserLayer(visible: false);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _myLocationLayerVisible = false);
  }

  /// Идущая запись уже слушает GPS. Второй запрос не открываем.
  latlng.LatLng? _tripFix() {
    final p = PhoneRouteRecorder.instance.livePoint;
    if (p == null) return null;
    return latlng.LatLng(p.lat, p.lon);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _carLocationAutoRefreshTimer?.cancel();
    _mapMileageCatchupTimer?.cancel();
    _telemetryPanelRefreshTimer?.cancel();
    _communityReloadDebounce?.cancel();
    _sosPollTimer?.cancel();
    _trackReplayTimer?.cancel();
    _phoneRecordUiTimer?.cancel();
    _saveMapStateDebounce?.cancel();
    _navFixUiTimer?.cancel();
    _navFollowResumeTimer?.cancel();
    final navFrame = _navFrameId;
    if (navFrame != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(navFrame);
      _navFrameId = null;
    }
    _navMotion.removeListener(_onNavMotionTick);
    _navMotion.dispose();
    _markerMorph.removeListener(_onMarkerMorphTick);
    _markerMorph.dispose();
    _navLayerTick.dispose();
    _cameraBridge.clear();
    PhoneRouteRecorder.instance.removeListener(_onPhoneRouteRecorderUpdate);
    PhoneRouteRecorder.instance.liveFix.removeListener(_onRecorderLiveFix);
    PhoneFixSource.instance.removeListener(_onNavigationFix);
    VehiclePositionSettings.instance
        .removeListener(_onPositionSettingsChanged);
    PhoneFixSource.instance.setWanted(false);
    SavedRouteMapPreview.instance.removeListener(_onSavedRouteMapPreviewUpdate);
    NowPlayingMediaService.instance.removeListener(_onNowPlayingChanged);
    MusicPlayerUi.instance.removeListener(_onMusicPlayerUiChanged);
    unawaited(_navSpeech.dispose());
    // Не stop() MediaSession — плеер общий с главной.
    _mapComposerController.dispose();
    super.dispose();
  }

  Future<void> _initNavSpeech() async {
    try {
      await _navSpeech.init(
        onStart: () {},
        onComplete: () {},
        onCancel: () {},
        onError: (_) {},
      );
      _navSpeechReady = true;
    } catch (_) {
      _navSpeechReady = false;
    }
  }

  Future<void> _initNowPlaying() async {
    final media = NowPlayingMediaService.instance;
    media.addListener(_onNowPlayingChanged);
    await media.start();
    await _syncMediaPollInterval();
    if (!mounted) return;
    setState(() => _nowPlaying = media.snapshot);
  }

  Future<void> _syncMediaPollInterval() async {
    final media = NowPlayingMediaService.instance;
    if (!widget.active) {
      await media.setPollIntervalMs(2000);
      return;
    }
    // Видимый мини-плеер — 500 ms; иначе 1 s на активной карте.
    final fast = _musicPlayerVisible && media.snapshot.showPlayer;
    await media.setPollIntervalMs(fast ? 500 : 1000);
  }

  void _onMusicPlayerUiChanged() {
    if (!mounted) return;
    setState(() {
      if (!MusicPlayerUi.instance.visible) {
        _musicPanelPinned = false;
      }
    });
    unawaited(_syncMediaPollInterval());
  }

  void _onNowPlayingChanged() {
    if (!mounted) return;
    final snap = NowPlayingMediaService.instance.snapshot;
    if (!snap.showPlayer) {
      _wasMusicShowingPlayer = false;
      _musicAutoCollapsedNav = false;
    }
    final started = snap.showPlayer && !_wasMusicShowingPlayer;
    if (snap.showPlayer) _wasMusicShowingPlayer = true;
    setState(() {
      _nowPlaying = snap;
      // Не авто-открываем раздел: выбор источника — только по ноте / голосу.
      if (started &&
          MusicPlayerUi.instance.visible &&
          !_musicAutoCollapsedNav) {
        _navDialogExpanded = false;
        _musicAutoCollapsedNav = true;
      }
    });
    unawaited(_syncMediaPollInterval());
  }

  Future<void> _submitMapComposer() async {
    final raw = _mapComposerController.text.trim();
    if (raw.isEmpty) return;
    final carName = widget.car.nickname.trim().isNotEmpty
        ? widget.car.nickname.trim()
        : 'хозяин';
    final intent = VoiceIntentResolver.resolve(raw, carName: carName);
    if (intent.kind == VoiceIntentKind.needsClarification) {
      _mapComposerController.clear();
      await _speakNav(
        intent.clarificationPrompt?.trim().isNotEmpty == true
            ? intent.clarificationPrompt!.trim()
            : 'Уточни, пожалуйста, $carName.',
      );
      return;
    }
    if (intent.kind == VoiceIntentKind.cancelledClarification) {
      _mapComposerController.clear();
      await _speakNav('Хорошо, $carName.');
      return;
    }
    // Музыка и навигация с резолвера — сразу, иначе «включи…» теряется на карте.
    if (intent.kind == VoiceIntentKind.action && intent.action != null) {
      final a = intent.action!;
      final musicOrNav = a.isMusic ||
          a.kind == VoiceActionKind.navigationAsk ||
          a.kind == VoiceActionKind.navigationCancel ||
          a.kind == VoiceActionKind.navigationAlt ||
          a.kind == VoiceActionKind.navigationRemaining ||
          a.kind == VoiceActionKind.searchResultsDismiss ||
          intent.reason == 'pending_places_vague_filled';
      if (musicOrNav) {
        _mapComposerController.clear();
        await _handleVoiceAction(a);
        return;
      }
    }
    var action = VoiceActionRouter.resolve(raw);
    // Адрес / маршрут / АЗС / разговор — никогда не follow-up музыки.
    // Но «включи …» — всегда плеер, даже если STT добавил мусор в small-talk.
    final routeFirst = NavigationVoice.looksLikeRouteRequest(raw) ||
        NavigationVoice.cancels(raw) ||
        (MusicVoiceParse.looksLikeGeneralConversation(raw) &&
            !MusicVoiceParse.hasPlayImperativePublic(raw));
    if (!routeFirst &&
        action.kind == VoiceActionKind.none &&
        CarsoulCommandRegistry.matchOpenOrAction(raw) == null) {
      final media = NowPlayingMediaService.instance;
      final inMusic = media.lastVoiceQuery != null ||
          MusicPlayerUi.instance.visible ||
          media.snapshot.playing ||
          media.snapshot.hasTrack;
      if (inMusic) {
        final follow = VoiceActionRouter.resolveMusicFollowUp(raw);
        if (follow != null && follow.isMusic) {
          action = follow;
        } else if (MusicVoiceParse.hasPlayImperativePublic(raw)) {
          final forced = MusicVoiceParse.parsePlayQuery(raw) ??
              MusicVoiceParse.parseFollowUp(raw);
          if (forced != null) {
            action = VoiceAction(
              VoiceActionKind.musicPlayQuery,
              raw: raw,
              musicQuery: forced,
            );
          }
        }
      } else if (MusicVoiceParse.hasPlayImperativePublic(raw) ||
          MusicVoiceParse.isMusicSwitchWithoutQuery(raw)) {
        final forced = MusicVoiceParse.parsePlayQuery(raw) ??
            MusicVoiceParse.parseFollowUp(raw);
        if (forced != null) {
          action = VoiceAction(
            VoiceActionKind.musicPlayQuery,
            raw: raw,
            musicQuery: forced,
          );
        } else if (MusicVoiceParse.isMusicSwitchWithoutQuery(raw)) {
          action = VoiceAction(VoiceActionKind.musicOpen, raw: raw);
        }
      }
    }
    if (action.kind != VoiceActionKind.none) {
      _mapComposerController.clear();
      await _handleVoiceAction(action);
      return;
    }
    final lower = raw.toLowerCase();
    if (_looksLikeEndRoute(lower)) {
      _mapComposerController.clear();
      await _closeNavigationTask();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Маршрут выключен')),
        );
      }
      return;
    }
    // Не геокодить болтовню / погоду / расходы / команды машине.
    if (_mapComposerIsNonRouteUtterance(raw)) {
      _mapComposerController.clear();
      final handoff = widget.onVoiceOpenCommand;
      if (CarsoulCommandRegistry.matchOpenOrAction(raw) != null &&
          handoff != null) {
        final reply = await handoff(raw);
        if (reply != null && reply.trim().isNotEmpty && mounted) {
          unawaited(_speakNav(reply));
        }
        return;
      }
      if (mounted) {
        unawaited(_speakNav(
          '${widget.car.nickname}: это лучше сказать на главной — '
          'здесь я строю маршруты и включаю музыку.',
        ));
      }
      return;
    }
    final dest = _extractRouteDestination(raw);
    _mapComposerController.clear();
    await _handleMapRouteQuery(dest);
  }

  /// Фраза для карты, но не адрес/маршрут (не слать в геокодер).
  bool _mapComposerIsNonRouteUtterance(String raw) {
    if (NavigationVoice.looksLikeRouteRequest(raw) ||
        NavigationVoice.cancels(raw) ||
        NavigationVoice.asksRemaining(raw)) {
      return false;
    }
    if (ChatIntent.isWeatherQuery(raw) ||
        ChatIntent.isRemoteCommand(raw) ||
        ChatIntent.isEconomyEntryRequest(raw) ||
        ChatIntent.needsFullAiCommand(raw) ||
        ChatIntent.isExpenseReportQuery(raw) ||
        MusicVoiceParse.looksLikeGeneralConversation(raw) ||
        CarsoulCommandRegistry.matchOpenOrAction(raw) != null) {
      return true;
    }
    // Короткое приветствие / болтовня без адреса.
    final t = ChatIntent.norm(raw);
    if (t.length < 40 &&
        !NavigationVoice.looksLikeBarePlaceQuery(t) &&
        RegExp(r'^(привет|здравств|как дела|спасибо|пока|ладно)').hasMatch(t)) {
      return true;
    }
    return false;
  }

  Future<void> _handleVoiceAction(VoiceAction action) async {
    switch (action.kind) {
      case VoiceActionKind.searchResultsDismiss:
        if (_mapRouteSuggestions.isNotEmpty) {
          _dismissSearchSuggestions();
          unawaited(_speakNav(
            '${widget.car.nickname}: список закрыла.',
          ));
        }
        return;
      case VoiceActionKind.navigationCancel:
        // Мягкая отмена при открытом списке объектов — только закрыть список.
        if (_mapRouteSuggestions.isNotEmpty &&
            !_navRouteConfirmed) {
          _dismissSearchSuggestions();
          unawaited(_speakNav(
            '${widget.car.nickname}: список закрыла.',
          ));
          return;
        }
        await _closeNavigationTask();
        unawaited(_speakNav(
          NavigationVoice.reply(
            text: action.raw,
            carName: widget.car.nickname,
          ),
        ));
        return;
      case VoiceActionKind.navigationRemaining:
        unawaited(_speakNav(
          NavigationVoice.reply(
            text: action.raw,
            carName: widget.car.nickname,
          ),
        ));
        return;
      case VoiceActionKind.navigationAlt:
        final task = _navTask;
        if (task != null && task.routes.length > 1) {
          final next = (task.selectedRouteIndex + 1) % task.routes.length;
          setState(() {
            _navRouteArmedIndex = next;
            _navRouteConfirmed = false;
            _navDialogExpanded = true;
          });
          await _selectNavRoute(next);
          unawaited(_speakNav(
            '${widget.car.nickname}: смотрим вариант ${next + 1}. '
            'Нажми ещё раз, если едем им.',
          ));
        }
        return;
      case VoiceActionKind.navigationAsk:
        await _handleMapRouteQuery(_extractRouteDestination(action.raw));
        return;
      case VoiceActionKind.musicPlay:
      case VoiceActionKind.musicPause:
      case VoiceActionKind.musicPlayPause:
      case VoiceActionKind.musicNext:
      case VoiceActionKind.musicPrevious:
      case VoiceActionKind.musicLouder:
      case VoiceActionKind.musicQuieter:
      case VoiceActionKind.musicOpen:
      case VoiceActionKind.musicPlayQuery:
      case VoiceActionKind.musicPreferSource:
        await _handleMusicVoice(action);
        return;
      case VoiceActionKind.tripStart:
        if (PhoneRouteRecorder.instance.recording) {
          await _speakNav('Хозяин, мы уже записываем нашу поездку.');
          return;
        }
        final started =
            await PhoneRouteRecorder.instance.start(forCarId: widget.car.id);
        await _speakNav(
          started
              ? 'Хорошо, хозяин. Записываю наш маршрут.'
              : '${widget.car.nickname}: нужен доступ к геолокации.',
        );
        return;
      case VoiceActionKind.tripStop:
        if (!PhoneRouteRecorder.instance.recording) {
          await _speakNav(
            '${widget.car.nickname}: сейчас поездка не записывается.',
          );
          return;
        }
        final stopped = await PhoneRouteRecorder.instance.stop();
        final km = stopped?.km;
        await _speakNav(
          km == null
              ? 'Поездка завершена. Мало точек для маршрута.'
              : 'Поездка завершена. Мы проехали ${km.toStringAsFixed(1)} километров.',
        );
        return;
      case VoiceActionKind.sos:
        await _onSosFabTap();
        return;
      case VoiceActionKind.openScreen:
        final handoff = widget.onVoiceOpenCommand;
        if (handoff != null) {
          final reply = await handoff(action.raw);
          if (reply != null && reply.trim().isNotEmpty) {
            unawaited(_speakNav(reply));
          }
          return;
        }
        final entry = CarsoulCommandRegistry.matchOpenOrAction(action.raw);
        final appAction = entry?.app;
        if (appAction != null) {
          final opened = await VoiceScreenLauncher.run(
            context,
            appAction,
            car: widget.car,
          );
          if (opened != null) {
            unawaited(_speakNav('${widget.car.nickname}: $opened'));
            return;
          }
        }
        unawaited(_speakNav(
          '${widget.car.nickname}: скажи это на главной — так надёжнее.',
        ));
        return;
      case VoiceActionKind.none:
        return;
    }
  }

  Future<void> _handleMusicVoice(VoiceAction action) async {
    final kind = action.kind;
    final media = NowPlayingMediaService.instance;
    final name = widget.car.nickname;
    final access = await media.isNotificationAccessGranted();
    if (!access &&
        kind != VoiceActionKind.musicPlayQuery &&
        kind != VoiceActionKind.musicPreferSource &&
        kind != VoiceActionKind.musicOpen) {
      await _speakNav(NavigationVoice.musicNeedAccessSpeech(name));
      setState(_showMusicUi);
      return;
    }
    await media.refresh();
    switch (kind) {
      case VoiceActionKind.musicPreferSource:
        if (!mounted) return;
        final reply = await MusicVoiceActions.applyPreferredHint(
          carName: name,
          hint: action.preferredHint ?? MusicPreferredHint.ask,
          context: context,
        );
        await _speakNav(reply);
        break;
      case VoiceActionKind.musicPlayQuery:
        if (!mounted || action.musicQuery == null) return;
        final reply = await MusicVoiceActions.playQuery(
          carName: name,
          query: action.musicQuery!,
          context: context,
        );
        await _speakNav(reply);
        setState(() {
          _nowPlaying = media.snapshot;
          _showMusicUi();
        });
        unawaited(_syncMediaPollInterval());
        return;
      case VoiceActionKind.musicNext:
        await media.skipNext();
        await _speakNav('$name: включаю следующую.');
        break;
      case VoiceActionKind.musicPrevious:
        await media.skipPrevious();
        await _speakNav('$name: возвращаю предыдущую.');
        break;
      case VoiceActionKind.musicPause:
        await media.pause();
        await _speakNav('$name: пауза.');
        break;
      case VoiceActionKind.musicPlay:
        await media.play();
        await _speakNav('$name: продолжаю.');
        break;
      case VoiceActionKind.musicPlayPause:
        await media.playPause();
        break;
      case VoiceActionKind.musicLouder:
        await media.volumeUp();
        break;
      case VoiceActionKind.musicQuieter:
        await media.volumeDown();
        break;
      case VoiceActionKind.musicOpen:
        if (!mounted) return;
        // Уже есть сессия плеера — жми play, не только «открой приложение».
        final openSnap = media.snapshot;
        if (openSnap.playing || openSnap.hasTrack) {
          if (!openSnap.playing) await media.play();
          setState(() {
            _nowPlaying = media.snapshot;
            _showMusicUi();
          });
          await _speakNav('$name: включаю музыку.');
          unawaited(_syncMediaPollInterval());
          return;
        }
        final openReply = await MusicVoiceActions.openMusic(
          carName: name,
          context: context,
        );
        await _speakNav(openReply);
        setState(() {
          _nowPlaying = media.snapshot;
          _showMusicUi();
        });
        unawaited(_syncMediaPollInterval());
        break;
      default:
        break;
    }
    if (kind != VoiceActionKind.musicOpen &&
        kind != VoiceActionKind.musicPreferSource) {
      setState(() {
        _nowPlaying = media.snapshot;
        _showMusicUi();
      });
      unawaited(_syncMediaPollInterval());
    }
  }

  Future<void> _onMusicFabTap() async {
    // Нота: вкл — выбор источника; выкл — пауза и скрыть UI везде (и на главной).
    final media = NowPlayingMediaService.instance;
    if (MusicPlayerUi.instance.visible) {
      await media.refresh();
      if (!mounted) return;
      setState(() {
        _nowPlaying = media.snapshot;
        _hideMusicUi(pause: true);
      });
      unawaited(_syncMediaPollInterval());
      return;
    }
    await _openMusicPicker();
  }

  Future<void> _openMusicPicker({bool speak = false}) async {
    if (speak) {
      await _speakNav(
        '${widget.car.nickname}: выбери источник музыки.',
      );
    }
    if (!mounted) return;
    final ok = await showMusicSourceSheet(context);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _musicPanelPinned = true;
        _mapToolsExpanded = false;
        _nowPlaying = NowPlayingMediaService.instance.snapshot;
      });
      unawaited(_syncMediaPollInterval());
    } else if (!await NowPlayingMediaService.instance
        .isNotificationAccessGranted()) {
      if (speak) {
        await _speakNav(
          NavigationVoice.musicNeedAccessSpeech(widget.car.nickname),
        );
      }
    }
  }

  bool _looksLikeEndRoute(String lower) {
    return lower.contains('выключи маршрут') ||
        lower.contains('выключить маршрут') ||
        lower.contains('отмени маршрут') ||
        lower.contains('закончи маршрут') ||
        lower.contains('стоп навигац') ||
        lower == 'стоп' ||
        lower == 'хватит';
  }

  String _extractRouteDestination(String raw) {
    var t = raw.trim();
    // Сначала точное место из общего разбора («найди адрес …»).
    final precise = NavigationVoice.destination(raw);
    if (precise != null && precise.destination.trim().isNotEmpty) {
      final d = precise.destination.trim();
      final dl = d.toLowerCase();
      if (_wantsHomeShortcut(dl)) return 'домой';
      if (_wantsWorkShortcut(dl)) return 'на работу';
      return d;
    }
    final patterns = <RegExp>[
      RegExp(
        r'^(найди|найти|поищи|покажи)\s+(?:мне\s+)?(?:на\s+карте\s+)?(?:этот\s+)?адрес\s+',
        caseSensitive: false,
      ),
      RegExp(
        r'^(найди|найти|поищи|покажи)\s+(?:мне\s+)?',
        caseSensitive: false,
      ),
      RegExp(
        r'^(построй|построить|проложи|проложить|сделай)\s+маршрут\s+(до|к|на)\s+',
        caseSensitive: false,
      ),
      // «едем домой» / «поехали домой» — без отдельного «до ».
      // `\b` в Dart ломает кириллицу — конец токена через пробел/пунктуацию.
      RegExp(
        r'^(поехали|едем|веди|давай|погнали)\s+(домой|на\s+работу|до\s+мой|к\s+дому)(?:\s|$|[.,!?…])',
        caseSensitive: false,
      ),
      RegExp(r'^(поехали|едем|веди)\s+(до|к|на)\s+', caseSensitive: false),
      RegExp(r'^(маршрут|навигация)\s+(до|к|на)\s+', caseSensitive: false),
      RegExp(r'^(до|к)\s+', caseSensitive: false),
    ];
    // Специальный захват группы для «едем домой».
    final homeLike = RegExp(
      r'^(поехали|едем|веди|давай|погнали)\s+(домой|на\s+работу)(?:\s|$|[.,!?…])',
      caseSensitive: false,
    ).firstMatch(t);
    if (homeLike != null) {
      return homeLike.group(2)!.trim();
    }
    for (final p in patterns) {
      t = t.replaceFirst(p, '');
    }
    return t.trim().isEmpty ? raw.trim() : t.trim();
  }

  static bool _wantsHomeShortcut(String ql) {
    final n = ql.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return n == 'домой' ||
        n == 'дом' ||
        n == 'дома' ||
        n == 'дому' ||
        n == 'к дому' ||
        n == 'до мой' ||
        n == 'до дома' ||
        n == 'к дома' ||
        n.startsWith('домой ') ||
        n.endsWith(' домой');
  }

  static bool _wantsWorkShortcut(String ql) =>
      ql == 'работа' ||
      ql == 'на работу' ||
      ql == 'работу' ||
      ql == 'к работе' ||
      ql.startsWith('на работу') ||
      ql == 'офис';

  /// Ярлык «домой/работа» — в геокодер 2ГИС не отправляем (там ищут организации).
  static bool _isPersonalPlaceShortcut(String query) {
    final ql = query.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return _wantsHomeShortcut(ql) || _wantsWorkShortcut(ql);
  }

  /// «Домой» / «на работу» → сохранённое место по иконке или имени, без геокодера.
  SavedPlace? _savedPlaceForShortcut(String query) {
    final ql = query.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (ql.isEmpty) return null;

    final wantHome = _wantsHomeShortcut(ql);
    final wantWork = _wantsWorkShortcut(ql);

    if (wantHome) {
      for (final p in _savedPlaces) {
        if (p.iconId == SavedPlaceIcons.home) return p;
      }
      for (final p in _savedPlaces) {
        final n = _placeMatchKey(p.name);
        if (n == 'дом' ||
            n == 'домой' ||
            n.startsWith('домой ') ||
            n.startsWith('дом ') ||
            n.endsWith(' дом') ||
            n.contains(' дом ') ||
            n.contains('домой')) {
          return p;
        }
      }
    }
    if (wantWork) {
      for (final p in _savedPlaces) {
        if (p.iconId == SavedPlaceIcons.work) return p;
      }
      for (final p in _savedPlaces) {
        final n = _placeMatchKey(p.name);
        if (n.contains('работ') || n.contains('офис')) return p;
      }
    }
    return null;
  }

  /// Недавние пункты («домой Каскады») — раньше геокодера.
  DestinationHistoryEntry? _historyForShortcut(String query) {
    final ql = query.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (ql.isEmpty || _destinationHistory.isEmpty) return null;

    if (_wantsHomeShortcut(ql)) {
      for (final e in _destinationHistory) {
        final n = e.label.toLowerCase();
        if (n.contains('домой') ||
            n == 'дом' ||
            n.startsWith('дом ') ||
            e.kind == 'home') {
          return e;
        }
      }
    }
    if (_wantsWorkShortcut(ql)) {
      for (final e in _destinationHistory) {
        final n = e.label.toLowerCase();
        if (n.contains('работ') || n.contains('офис') || e.kind == 'work') {
          return e;
        }
      }
    }
    // Exact / prefix — без широкого contains на коротких фрагментах.
    for (final e in _destinationHistory) {
      final n = e.label.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (n == ql || n.startsWith('$ql ') || ql.startsWith('$n ')) {
        return e;
      }
      if (ql.length >= 6 && n.contains(ql)) return e;
      if (n.length >= 6 && ql.contains(n)) return e;
    }
    return null;
  }

  Future<void> _handleMapRouteQuery(
    String query, {
    RouteLatLon? originOverride,
  }) async {
    final rawQ = query.trim();
    if (rawQ.isEmpty) return;
    final nearestIntent = BackendGeocodingService.looksLikeNearestIntent(rawQ);
    final q = BackendGeocodingService.stripSearchQuery(rawQ);
    if (q.isEmpty) return;
    // Только явный «откуда» этой сессии. Не поднимаем старый prefs-origin —
    // иначе после закрытия маршрута снова «не на маршруте» и ETA от чужой точки А.
    final pendingOrigin = originOverride ?? _routeFromPending;

    final shortcut = _savedPlaceForShortcut(q);
    if (shortcut != null) {
      setState(() {
        _mapRouteSuggestions = const [];
        _geocodeCandidates = const [];
        _navDialogExpanded = true;
      });
      await _startBackendRouteTo(
        lat: shortcut.latitude,
        lon: shortcut.longitude,
        label: _normalizePlaceName(shortcut.name),
        originOverride: pendingOrigin,
      );
      return;
    }

    final historyHit = _historyForShortcut(q);
    if (historyHit != null) {
      setState(() {
        _mapRouteSuggestions = const [];
        _geocodeCandidates = const [];
        _navDialogExpanded = true;
      });
      await _startBackendRouteTo(
        lat: historyHit.lat,
        lon: historyHit.lon,
        label: historyHit.label,
        originOverride: pendingOrigin,
      );
      return;
    }

    final matches = _savedPlaces.where((p) {
      final name = _placeMatchKey(p.name);
      final ql = _placeMatchKey(q);
      return name == ql ||
          name.contains(ql) ||
          ql.contains(name) ||
          (ql.contains('дом') && p.iconId == SavedPlaceIcons.home) ||
          (ql.contains('работ') && p.iconId == SavedPlaceIcons.work);
    }).toList();

    if (matches.length == 1) {
      setState(() {
        _mapRouteSuggestions = const [];
        _geocodeCandidates = const [];
        _navDialogExpanded = true;
      });
      await _startBackendRouteTo(
        lat: matches.first.latitude,
        lon: matches.first.longitude,
        label: _normalizePlaceName(matches.first.name),
        originOverride: pendingOrigin,
      );
      return;
    }
    if (matches.length > 1) {
      setState(() {
        _mapRouteSuggestions = matches
            .take(_kMaxAddressSuggestions)
            .map((p) => _normalizePlaceName(p.name))
            .toList();
        _geocodeCandidates = const [];
        // Список адресов — компактная панель по числу строк (≤5).
        _navDialogExpanded = false;
        _navTask = (_navTask ?? NavigationTask.waiting(q)).copyWith(
          title: q,
          originLat: pendingOrigin?.lat,
          originLon: pendingOrigin?.lon,
        );
      });
      return;
    }

    // «Домой» без сохранённого места — не ищем «домой» как завод в 2ГИС.
    if (_isPersonalPlaceShortcut(q)) {
      final hint = _wantsHomeShortcut(q.toLowerCase())
          ? 'Сохрани дом на карте (иконка «дом») или выбери «домой Каскады» из недавних.'
          : 'Сохрани работу на карте или выбери её из недавних пунктов.';
      setState(() {
        _navTask = NavigationTask.waiting(q).copyWith(
          phase: NavigationTaskPhase.error,
          errorMessage: hint,
          originLat: pendingOrigin?.lat,
          originLon: pendingOrigin?.lon,
        );
        _mapRouteSuggestions = [
          ..._destinationHistory
              .take(_kMaxAddressSuggestions)
              .map((e) => e.label),
          ..._savedPlaces
              .take(_kMaxAddressSuggestions)
              .map((p) => _normalizePlaceName(p.name)),
        ].take(_kMaxAddressSuggestions).toList();
        _geocodeCandidates = const [];
        _navDialogExpanded = _mapRouteSuggestions.isEmpty;
      });
      unawaited(_speakNav(
        '${widget.car.nickname}: ${_wantsHomeShortcut(q.toLowerCase()) ? "дом не сохранён" : "работа не сохранена"}. '
        'Выбери из списка или долго нажми точку на карте.',
      ));
      return;
    }

    // 2ГИС Geocoder через Backend (org/items + distance sort на сервере).
    if (_geocodeBusy) return;
    _geocodeBusy = true;
    setState(() {
      _navDialogExpanded = true;
      _navTask = NavigationTask.waiting(q).copyWith(
        phase: NavigationTaskPhase.building,
        clearError: true,
        originLat: pendingOrigin?.lat,
        originLon: pendingOrigin?.lon,
      );
      _mapRouteSuggestions = const [];
      _geocodeCandidates = const [];
    });
    try {
      final origin = pendingOrigin ?? _resolveRouteOrigin();
      final results = await _geocoding().search(
        query: q,
        location: origin,
        // Сервер уже сортирует по distance; в UI показываем топ-5.
        limit: 8,
      );
      if (!mounted) return;
      if (results.isEmpty) {
        final msg = NavigationVoice.addressNotFound(
          q,
          carName: widget.car.nickname,
        );
        setState(() {
          _navTask = NavigationTask.waiting(q).copyWith(
            phase: NavigationTaskPhase.error,
            errorMessage:
                'Адрес «$q» не найден. Уточни запрос или долго нажми точку на карте.',
            originLat: pendingOrigin?.lat,
            originLon: pendingOrigin?.lon,
          );
          _mapRouteSuggestions = _savedPlaces
              .take(_kMaxAddressSuggestions)
              .map((p) => _normalizePlaceName(p.name))
              .toList();
        });
        unawaited(_speakNav(msg));
        return;
      }
      // «Ближайший» при нескольких кандидатах — всегда список с км, без auto HQ.
      final autoPick = results.length == 1 && !nearestIntent;
      if (autoPick) {
        setState(() {
          _geocodeCandidates = const [];
          _mapRouteSuggestions = const [];
        });
        await _startBackendRouteTo(
          lat: results.first.lat,
          lon: results.first.lon,
          label: results.first.label,
          originOverride: pendingOrigin,
        );
        return;
      }
      // Один результат + nearestIntent → всё равно можно ехать сразу (уже nearest).
      if (results.length == 1) {
        setState(() {
          _geocodeCandidates = const [];
          _mapRouteSuggestions = const [];
        });
        await _startBackendRouteTo(
          lat: results.first.lat,
          lon: results.first.lon,
          label: results.first.labelWithDistance,
          originOverride: pendingOrigin,
        );
        return;
      }
      final top = results.take(_kMaxAddressSuggestions).toList();
      setState(() {
        _geocodeCandidates = top;
        _mapRouteSuggestions = [
          for (final r in top) r.labelWithDistance,
        ];
        _navDialogExpanded = false;
        _navTask = NavigationTask.waiting(q).copyWith(
          phase: NavigationTaskPhase.waiting,
          clearError: true,
          originLat: pendingOrigin?.lat,
          originLon: pendingOrigin?.lon,
        );
      });
      unawaited(_speakNav(
        NavigationVoice.pickAddress(widget.car.nickname),
      ));
    } on GeocodeException catch (e) {
      if (!mounted) return;
      setState(() {
        _navTask = NavigationTask.waiting(q).copyWith(
          phase: NavigationTaskPhase.error,
          errorMessage: e.message,
        );
        _mapRouteSuggestions = _savedPlaces
            .take(_kMaxAddressSuggestions)
            .map((p) => _normalizePlaceName(p.name))
            .toList();
      });
      unawaited(_speakNav(e.message));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _navTask = NavigationTask.waiting(q).copyWith(
          phase: NavigationTaskPhase.error,
          errorMessage:
              'Не удалось найти адрес. Проверь связь или уточни запрос.',
        );
      });
    } finally {
      _geocodeBusy = false;
    }
  }

  Future<void> _routeToSavedPlaceByName(String name) async {
    final pendingOrigin = _routeFromPending ??
        (_navTask?.originLat != null && _navTask?.originLon != null
            ? RouteLatLon(
                lat: _navTask!.originLat!,
                lon: _navTask!.originLon!,
              )
            : null);
    for (final g in _geocodeCandidates) {
      if (g.label == name || g.labelWithDistance == name) {
        setState(() {
          _mapRouteSuggestions = const [];
          _geocodeCandidates = const [];
        });
        await _startBackendRouteTo(
          lat: g.lat,
          lon: g.lon,
          label: g.label,
          originOverride: pendingOrigin,
        );
        return;
      }
    }
    for (final e in _destinationHistory) {
      if (e.label == name) {
        setState(() {
          _mapRouteSuggestions = const [];
          _geocodeCandidates = const [];
        });
        await _startBackendRouteTo(
          lat: e.lat,
          lon: e.lon,
          label: e.label,
          originOverride: pendingOrigin,
        );
        return;
      }
    }
    SavedPlace? place;
    final want = _placeMatchKey(name);
    for (final p in _savedPlaces) {
      final key = _placeMatchKey(p.name);
      if (key == want ||
          _normalizePlaceName(p.name) == name ||
          key.contains(want) ||
          want.contains(key)) {
        place = p;
        break;
      }
    }
    if (place == null) {
      // Повторный разбор ярлыка («домой») после списка подсказок.
      await _handleMapRouteQuery(name, originOverride: pendingOrigin);
      return;
    }
    setState(() {
      _mapRouteSuggestions = const [];
      _geocodeCandidates = const [];
    });
    await _startBackendRouteTo(
      lat: place.latitude,
      lon: place.longitude,
      label: name,
      originOverride: pendingOrigin,
    );
  }

  Future<void> _onMapComposerVoice() async {
    if (_mapVoiceListening) {
      await _mapSpeech.stop();
      if (mounted) setState(() => _mapVoiceListening = false);
      return;
    }
    // Не чистить pending (musicOrInfo / placesVague) при открытии мика.
    var submitted = false;
    Future<void> submitOnce() async {
      if (submitted) return;
      submitted = true;
      await _submitMapComposer();
    }

    final ok = await _mapSpeech.initialize(
      onError: (_) {
        if (mounted) setState(() => _mapVoiceListening = false);
      },
      onStatus: (s) {
        if (s == 'notListening' || s == 'done') {
          if (!mounted) return;
          final pending = _mapComposerController.text.trim();
          setState(() => _mapVoiceListening = false);
          // Иногда STT гасит сессию без finalResult — всё равно отправим фразу.
          if (pending.isNotEmpty) {
            unawaited(submitOnce());
          }
        }
      },
    );
    if (!ok) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Микрофон недоступен. Напиши текстом в строке внизу.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _mapVoiceListening = true);
    await _mapSpeech.listen(
      localeId: 'ru_RU',
      listenFor: const Duration(seconds: 35),
      // 5 с — мик гас до фразы; как на хабе даём паузу на речь.
      pauseFor: const Duration(seconds: 20),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: false,
        listenMode: ListenMode.dictation,
      ),
      onResult: (r) {
        final t = r.recognizedWords.trim();
        if (t.isEmpty) return;
        _mapComposerController.text = t;
        if (r.finalResult) {
          unawaited(_mapSpeech.stop());
          if (mounted) setState(() => _mapVoiceListening = false);
          unawaited(submitOnce());
        }
      },
    );
  }

  bool get _canReplayTrack => _trackData.length >= 2;

  /// ×1 / ×2 / ×4 от длительности сегментов трека.
  double get _trackReplayEffectiveRate =>
      _trackReplaySpeedRates[_trackReplaySpeedStep.clamp(0, _trackReplaySpeedRates.length - 1)];

  String get _trackReplaySpeedLabel {
    final r = _trackReplayEffectiveRate.round();
    return r <= 1 ? '×1' : '×$r';
  }

  void _stopTrackReplay({bool resetUi = true}) {
    _trackReplayTimer?.cancel();
    _trackReplayTimer = null;
    _trackReplayLastTick = null;
    _trackReplayLastCameraFollow = null;
    _trackReplayScrubbing = false;
    if (!resetUi) {
      _trackReplayPlaying = false;
      return;
    }
    _trackReplayActive = false;
    _trackReplayPlaying = false;
    _trackReplayPoint = null;
    _trackReplaySeg = 0;
    _trackReplaySegT = 0;
    _trackReplayProgress = 0;
  }

  void _rebuildTrackReplayTimeline() {
    if (_trackData.length < 2) {
      _trackReplayCumMs = const [0];
      return;
    }
    final cum = <double>[0];
    var t = 0.0;
    for (var i = 0; i < _trackData.length - 1; i++) {
      t += _trackReplaySegmentDurationMs(_trackData[i], _trackData[i + 1]);
      cum.add(t);
    }
    _trackReplayCumMs = cum;
  }

  String _formatTrackKmShort(double? km) {
    if (km == null) return '—';
    final df = DistanceFormat.of(context, listen: false);
    final v = df.fromKm(km);
    var s = v.toStringAsFixed(1);
    if (s.length > 6) s = v.round().toString();
    if (s.length > 6) s = s.substring(0, 6);
    return s;
  }

  /// Длительность сегмента в «реальном» времени поездки (мс), с сжатием долгих стоянок.
  double _trackReplaySegmentDurationMs(_TrackPointData a, _TrackPointData b) {
    // Разрыв трека — мгновенный прыжок маркера, без «полёта» по карте.
    if (b.breakBefore) return 1.0;
    final ta = a.timestamp;
    final tb = b.timestamp;
    if (ta != null && tb != null) {
      final raw = tb.difference(ta).inMilliseconds;
      if (raw > 0) {
        // Долгая стоянка/разрыв не тянем в реальном времени.
        if (raw > 45000) return 2500.0;
        if (raw > 15000) return 4000.0;
        return raw.toDouble().clamp(40.0, 15000.0);
      }
    }
    final distKm = _haversineKmLatLng(a.latLng, b.latLng);
    final speedKmh = (a.speed ?? b.speed ?? 35.0).clamp(5.0, 160.0);
    final hours = distKm / speedKmh;
    return (hours * 3600.0 * 1000.0).clamp(40.0, 12000.0);
  }

  latlng.LatLng _trackReplayLerp(int seg, double t) {
    final i = seg.clamp(0, _trackData.length - 2);
    final a = _trackData[i];
    final b = _trackData[i + 1];
    if (b.breakBefore) return b.latLng;
    final u = t.clamp(0.0, 1.0);
    return latlng.LatLng(
      a.latLng.latitude + (b.latLng.latitude - a.latLng.latitude) * u,
      a.latLng.longitude + (b.latLng.longitude - a.latLng.longitude) * u,
    );
  }

  void _syncTrackReplayProgressFromSeg() {
    final cum = _trackReplayCumMs;
    if (cum.length < 2) {
      _trackReplayProgress = 0;
      return;
    }
    final total = cum.last;
    if (total <= 0) {
      _trackReplayProgress = 0;
      return;
    }
    final i = _trackReplaySeg.clamp(0, cum.length - 2);
    final at = cum[i] + (cum[i + 1] - cum[i]) * _trackReplaySegT.clamp(0.0, 1.0);
    _trackReplayProgress = (at / total).clamp(0.0, 1.0);
  }

  void _seekTrackReplayToProgress(double progress, {bool moveCamera = true}) {
    if (!_canReplayTrack) return;
    if (_trackReplayCumMs.length < 2) _rebuildTrackReplayTimeline();
    final cum = _trackReplayCumMs;
    final total = cum.last;
    final p = progress.clamp(0.0, 1.0);
    if (total <= 0) {
      _trackReplaySeg = 0;
      _trackReplaySegT = 0;
      _trackReplayPoint = _trackData.first.latLng;
      _trackReplayProgress = 0;
      return;
    }
    final target = p * total;
    var seg = 0;
    for (var i = 0; i < cum.length - 1; i++) {
      if (target <= cum[i + 1] || i == cum.length - 2) {
        seg = i;
        break;
      }
    }
    final a = cum[seg];
    final b = cum[seg + 1];
    final span = (b - a).clamp(1.0, double.infinity);
    _trackReplaySeg = seg;
    _trackReplaySegT = ((target - a) / span).clamp(0.0, 1.0);
    _trackReplayPoint = _trackReplayLerp(_trackReplaySeg, _trackReplaySegT);
    _trackReplayProgress = p;
    _trackReplayActive = true;
    if (moveCamera && _trackReplayPoint != null) {
      unawaited(
        _moveCameraTo(
          _trackReplayPoint!.latitude,
          _trackReplayPoint!.longitude,
          zoom: 15,
        ),
      );
    }
  }

  Future<void> _toggleTrackReplay() async {
    if (!_canReplayTrack) return;
    if (_trackReplayPlaying) {
      setState(() {
        _trackReplayPlaying = false;
        _trackReplayLastTick = null;
      });
      return;
    }

    final atEnd = _trackReplayProgress >= 0.999;
    final resume =
        _trackReplayActive && _trackReplayPoint != null && !atEnd;

    if (resume) {
      setState(() {
        _trackReplayPlaying = true;
        _trackReplayLastTick = DateTime.now();
      });
      _invalidateYandexMapObjectsCache();
      _ensureTrackReplayTimer();
      return;
    }

    // Новый старт или повтор с начала.
    _rebuildTrackReplayTimeline();
    setState(() {
      _trackReplayActive = true;
      _trackReplayPlaying = true;
      _trackReplaySeg = 0;
      _trackReplaySegT = 0;
      _trackReplayProgress = 0;
      _trackReplayPoint = _trackData.first.latLng;
      _trackReplayLastTick = DateTime.now();
      _trackReplayLastCameraFollow = null;
    });
    _invalidateYandexMapObjectsCache();

    final focus = _trackData.first.latLng;
    await _moveCameraTo(focus.latitude, focus.longitude, zoom: 15);
    if (!mounted) return;
    // Повторный кадр — MapKit иногда не рисует placemark на первом invalidate.
    _invalidateYandexMapObjectsCache();
    setState(() {
      _trackReplayActive = true;
      _trackReplayPoint = focus;
    });
    _ensureTrackReplayTimer();
  }

  void _ensureTrackReplayTimer() {
    _trackReplayTimer?.cancel();
    // ~10 FPS UI достаточно; 33 ms (30 FPS) грел весь MapScreen.
    _trackReplayTimer = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => _onTrackReplayTick(),
    );
  }

  void _onTrackReplayTick() {
    if (!mounted || !_trackReplayActive || !_trackReplayPlaying) return;
    if (_trackReplayScrubbing) return;
    if (_trackData.length < 2) {
      setState(_stopTrackReplay);
      return;
    }
    if (_trackReplayCumMs.length < 2) _rebuildTrackReplayTimeline();

    final now = DateTime.now();
    final last = _trackReplayLastTick ?? now;
    _trackReplayLastTick = now;
    var remainMs =
        now.difference(last).inMilliseconds.toDouble() * _trackReplayEffectiveRate;
    if (remainMs <= 0) return;

    while (remainMs > 0 && _trackReplaySeg < _trackData.length - 1) {
      final a = _trackData[_trackReplaySeg];
      final b = _trackData[_trackReplaySeg + 1];
      final segMs = _trackReplaySegmentDurationMs(a, b);
      final leftInSeg = (1.0 - _trackReplaySegT) * segMs;
      if (remainMs >= leftInSeg) {
        remainMs -= leftInSeg;
        _trackReplaySeg++;
        _trackReplaySegT = 0;
        if (_trackReplaySeg >= _trackData.length - 1) {
          setState(() {
            _trackReplayPoint = _trackData.last.latLng;
            _trackReplayProgress = 1;
            _trackReplayPlaying = false;
            _trackReplayActive = true;
            _trackReplayLastTick = null;
            _trackReplaySeg = _trackData.length - 2;
            _trackReplaySegT = 1;
          });
          _invalidateYandexMapObjectsCache();
          return;
        }
      } else {
        _trackReplaySegT += remainMs / segMs;
        remainMs = 0;
      }
    }

    final point = _trackReplayLerp(_trackReplaySeg, _trackReplaySegT);
    _syncTrackReplayProgressFromSeg();

    // Маркер replay — в слое ведения; неподвижные объекты не пересобираем.
    setState(() {
      _trackReplayPoint = point;
    });

    final lastCam = _trackReplayLastCameraFollow;
    if (lastCam == null || now.difference(lastCam).inMilliseconds >= 900) {
      _trackReplayLastCameraFollow = now;
      unawaited(_followTrackReplayCamera(point));
    }
  }

  Future<void> _followTrackReplayCamera(latlng.LatLng point) async {
    if (!mounted || !_trackReplayActive) return;
    final currentMapProvider = context.read<MapProviderSettings>().mapProvider;
    if (currentMapProvider == AppConstants.mapProviderYandex) {
      final c = _yandexController;
      if (c == null) return;
      try {
        final cam = await c.getCameraPosition();
        await c.moveCamera(
          ym.CameraUpdate.newCameraPosition(
            ym.CameraPosition(
              target: ym.Point(
                latitude: point.latitude,
                longitude: point.longitude,
              ),
              zoom: cam.zoom,
              azimuth: cam.azimuth,
              tilt: cam.tilt,
            ),
          ),
        );
      } catch (_) {}
      return;
    }
    if (!_flutterMapReady) return;
    try {
      final z = _mapController.camera.zoom;
      _mapController.move(point, z);
    } catch (_) {}
  }

  void _cycleTrackReplaySpeed() {
    setState(() {
      _trackReplaySpeedStep =
          (_trackReplaySpeedStep + 1) % _trackReplaySpeedRates.length;
    });
  }

  Widget _buildBottomTrackBar() {
    final period = (_trackSummaryPeriodText ?? '').trim();
    if (period.isEmpty) return const SizedBox.shrink();

    final primary = Theme.of(context).colorScheme.primary;
    final error = Theme.of(context).colorScheme.error;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final km = _formatTrackKmShort(_trackSummaryPathKm);
    final unit = DistanceFormat.of(context).unit;
    final canPlay = _canReplayTrack;
    final canSaveRoute = _trackData.length >= 2;

    return Material(
      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.96),
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Строка 1: период | корзина
            Row(
              children: [
                Expanded(
                  child: Text(
                    period,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.left,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.15,
                      color: HubTheme.mutedTextOf(context),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Удалить трек',
                  onPressed: _clearTrack,
                  icon: Icon(Icons.delete_outline, size: 20, color: error),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
                ),
              ],
            ),
            if (canSaveRoute)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => unawaited(_sendLoadedTrackToRoutes()),
                  icon: Icon(Icons.add_road_rounded, size: 18, color: primary),
                  label: Text(
                    'Создать маршрут по треку',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: primary,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.fromLTRB(0, 0, 8, 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
            // Строка 2: км | play | подпись | ×1→×2→×4
            Row(
              children: [
                Text(
                  'По треку: $km $unit',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: onSurface,
                  ),
                ),
                const SizedBox(width: 6),
                if (canPlay) ...[
                  IconButton(
                    tooltip: _trackReplayPlaying ? 'Пауза' : 'Воспроизвести',
                    onPressed: () => unawaited(_toggleTrackReplay()),
                    icon: Icon(
                      _trackReplayPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 26,
                      color: primary,
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  ),
                  Flexible(
                    child: GestureDetector(
                      onTap: () => unawaited(_toggleTrackReplay()),
                      child: Text(
                        _trackReplayPlaying
                            ? 'Пауза'
                            : (_trackReplayActive
                                ? 'Продолжить'
                                : 'Воспроизвести'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                    ),
                  ),
                  if (_trackReplayPlaying || _trackReplayActive) ...[
                    IconButton(
                      tooltip: 'Стоп',
                      onPressed: () {
                        setState(_stopTrackReplay);
                        _invalidateYandexMapObjectsCache();
                      },
                      icon: Icon(Icons.stop_rounded, size: 22, color: onSurface.withValues(alpha: 0.75)),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    ),
                  ],
                  const SizedBox(width: 2),
                  Material(
                    color: _trackReplaySpeedStep > 0
                        ? error.withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: canPlay ? _cycleTrackReplaySpeed : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Text(
                          _trackReplaySpeedLabel,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _trackReplaySpeedStep > 0
                                ? error
                                : onSurface.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (canPlay)
              Padding(
                padding: const EdgeInsets.only(top: 0),
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 7),
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 14),
                    activeTrackColor: primary,
                    inactiveTrackColor: primary.withValues(alpha: 0.18),
                    thumbColor: primary,
                    overlayColor: primary.withValues(alpha: 0.12),
                  ),
                  child: SizedBox(
                    height: 28,
                    child: Slider(
                      value: _trackReplayProgress.clamp(0.0, 1.0),
                      onChangeStart: (_) {
                        _trackReplayScrubbing = true;
                      },
                      onChanged: (v) {
                        setState(() {
                          _seekTrackReplayToProgress(v, moveCamera: false);
                        });
                        _invalidateYandexMapObjectsCache();
                      },
                      onChangeEnd: (v) {
                        setState(() {
                          _trackReplayScrubbing = false;
                          _seekTrackReplayToProgress(v, moveCamera: true);
                          _trackReplayLastTick = DateTime.now();
                        });
                        _invalidateYandexMapObjectsCache();
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Поддержка виртуального одометра на экране карты (пока пользователь здесь).
  Future<void> _runMapScreenMileageCatchup({bool force = false}) async {
    if (!mounted || widget.car.id <= 0) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    try {
      await OdometerRefreshCoordinator.syncWithServerIfDue(
        auth: auth,
        carId: widget.car.id,
        fallbackMileage: widget.car.currentMileage,
        force: force,
      );
    } catch (_) {}
  }

  double _haversineKmLatLng(latlng.LatLng a, latlng.LatLng b) {
    const r = 6371.0;
    final lat1 = a.latitude * math.pi / 180.0;
    final lat2 = b.latitude * math.pi / 180.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
    final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
    final h =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * (2 * math.atan2(math.sqrt(h), math.sqrt(1 - h)));
  }

  /// Длина трека по точкам после санитизации (synthetic не дают лишних км —
  /// между якорями считается один короткий сегмент-заполнитель).
  double _trackPathLengthKmFromData(List<_TrackPointData> data) {
    if (data.length < 2) return 0;
    // Живые точки; разрывы (breakBefore) не склеиваем в «пробег».
    var sum = 0.0;
    _TrackPointData? prev;
    for (final p in data) {
      if (p.synthetic) continue;
      if (prev == null) {
        prev = p;
        continue;
      }
      if (p.breakBefore) {
        prev = p;
        continue;
      }
      sum += GpsSegmentFilter.pathLengthKm([
        GpsTrackPoint(
          latitude: prev.latLng.latitude,
          longitude: prev.latLng.longitude,
          timestamp: prev.timestamp,
        ),
        GpsTrackPoint(
          latitude: p.latLng.latitude,
          longitude: p.latLng.longitude,
          timestamp: p.timestamp,
        ),
      ]);
      prev = p;
    }
    return sum;
  }

  String _formatTrackPeriodRange(DateTime fromUtc, DateTime toUtc) {
    String fmt(DateTime x) {
      final l = x.toLocal();
      return '${l.day.toString().padLeft(2, '0')}.${l.month.toString().padLeft(2, '0')} '
          '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
    }

    final a = fromUtc.toLocal();
    final b = toUtc.toLocal();
    if (a.year == b.year && a.month == b.month && a.day == b.day) {
      return '${fmt(a)} — ${b.hour.toString().padLeft(2, '0')}:${b.minute.toString().padLeft(2, '0')}';
    }
    return '${fmt(a)} — ${fmt(b)}';
  }

  /// Тайлы (tile layer) для выбранного провайдера.
  /// Ожидается, что все провайдеры используют WebMercator (как и OSM).
  Widget _buildTileLayer(String mapProvider) {
    if (mapProvider == AppConstants.mapProviderTwoGis) {
      return TileLayer(
        urlTemplate:
            'https://tile{s}.maps.2gis.com/v2/tiles/online_hd/{z}/{x}/{y}.png?key=${AppConstants.twoGisApiKey}',
        subdomains: const ['0', '1', '2', '3', '4'],
      );
    }

    if (mapProvider == AppConstants.mapProviderYandex) {
      if (AppConstants.yandexTilesApiKey.isEmpty) {
        // Без ключа Yandex тайлы не будут отдаваться. Фолбэчим на OSM.
        return TileLayer(
          urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
          subdomains: const ['a', 'b', 'c'],
        );
      }

      return TileLayer(
        urlTemplate:
            'https://tiles.api-maps.yandex.ru/v1/tiles/?x={x}&y={y}&z={z}&lang=ru_RU&l=map&apikey=${AppConstants.yandexTilesApiKey}',
      );
    }

    // По умолчанию: OSM
    return TileLayer(
      urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
      subdomains: const ['a', 'b', 'c'],
    );
  }

  static bool _looksLikeImei(String raw) {
    final s = raw.trim();
    return RegExp(r'^\d{14,22}$').hasMatch(s);
  }

  /// Только наша телематика по IMEI: в Cargonomica не ходим (избегаем 404 «не найден»).
  bool get _useInternalTelemetryOnly =>
      widget.car.cargonomicaId == null && _looksLikeImei(widget.car.deviceId);

  /// Боковая кнопка «авто»: фокус с force (после pan) + 3D follow на трекер.
  Future<void> _onCarFabTap() async {
    final settings = context.read<MapProviderSettings>();
    _clearCameraDetachedForUserFocus();
    if (_usesLibre3d(settings) || _usesYandex3d(settings)) {
      await _followSelectedCarIn3d();
      final p = _carLocationPoint;
      if (p != null) {
        await _moveCameraTo(
          p.latitude,
          p.longitude,
          zoom: _kCarFocusZoom,
          animate: true,
          force: true,
        );
      }
      // Несколько машин — панель выбора без сброса follow.
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (!auth.isFreeTier && FeatureFlags.carHasTracker(widget.car)) {
        await _loadUserCarsForMap();
        if (_userCars.length > 1 && mounted) {
          setState(() {
            _carsPickerExpanded = !_carsPickerExpanded;
            if (_carsPickerExpanded) _listExpanded = false;
          });
        }
      }
      return;
    }
    await _showCarLocation(zoomIn: true, togglePicker: true, forceCamera: true);
  }

  /// Координаты авто только с нашего сервера (telemetry).
  Future<void> _showCarLocation({
    bool zoomIn = true,
    bool togglePicker = true,
    bool forceCamera = false,
  }) async {
    if (forceCamera) {
      _clearCameraDetachedForUserFocus();
      if (mounted) setState(() {});
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isDemoAccount) {
      final now = DateTime.now().toUtc();
      await _applySyntheticDemoTrack(
        rangeFrom: now.subtract(const Duration(hours: 2)),
        rangeTo: now,
      );
      return;
    }
    if (auth.isFreeTier || !FeatureFlags.carHasTracker(widget.car)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Местоположение автомобиля доступно после подключения трекера. '
            'Карта и телематика автомобиля откроются с трекером.',
          ),
          action: SnackBarAction(
            label: 'Подробнее',
            onPressed: () => TrackerBenefitsScreen.open(context),
          ),
          duration: const Duration(seconds: 6),
        ),
      );
      return;
    }
    await _loadUserCarsForMap();
    if (_userCars.length <= 1 || !togglePicker) {
      final ok = await _tryShowCarLocationViaTelemetry(
        moveCamera: true,
        showSnackBarOnError: togglePicker,
        zoomToCar: zoomIn,
        forceCamera: forceCamera,
      );
      if (!ok && mounted && togglePicker) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Пока нет точек телеметрии на сервере для этой машины'),
            duration: Duration(seconds: 6),
          ),
        );
      }
      return;
    }
    setState(() {
      _carsPickerExpanded = !_carsPickerExpanded;
      if (_carsPickerExpanded) _listExpanded = false;
    });
    if (_carsPickerExpanded) {
      unawaited(_hydrateCarTelemetrySignals());
      unawaited(_refreshOverlayCarLocations());
      unawaited(_tryShowCarLocationViaTelemetry(
        moveCamera: zoomIn,
        showSnackBarOnError: false,
        zoomToCar: zoomIn,
        forceCamera: forceCamera,
      ));
    }
  }

  Future<void> _loadUserCarsForMap() async {
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final raw = await api.getCars();
      final cars = raw
          .whereType<Map>()
          .map((e) => Car.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (!mounted) return;
      setState(() {
        _userCars = cars;
        _overlayCarLabels
          ..clear()
          ..addEntries(
            cars.map(
              (c) => MapEntry(
                c.id,
                (c.nickname.trim().isNotEmpty
                        ? c.nickname
                        : (c.model.trim().isNotEmpty ? c.model : 'Авто ${c.id}'))
                    .trim(),
              ),
            ),
          );
      });
    } catch (_) {}
  }

  Future<void> _refreshOverlayCarLocations() async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final ids = _overlayCarIds.where((id) => id != widget.car.id).toList();
    for (final id in ids) {
      try {
        final data = await TelemetrySnapshotService.fetchLocation(
          api: api,
          carId: id,
          ttl: const Duration(seconds: 18),
        );
        final lat = (data['latitude'] as num?)?.toDouble();
        final lon = (data['longitude'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;
        if (!mounted) return;
        setState(() {
          _overlayCarPoints[id] = latlng.LatLng(lat, lon);
          _rememberPointTime(id, data['timestamp']);
        });
        if (!_mapkitOverlayCarIcons.containsKey(id)) {
          unawaited(_ensureOverlayCarIcon(id));
        }
        _invalidateYandexMapObjectsCache();
      } catch (_) {}
    }
  }

  Future<void> _focusMapOnCarId(int carId, {bool zoomIn = true}) async {
    _mapFocusCarId = carId;
    if (carId == widget.car.id) {
      await _tryShowCarLocationViaTelemetry(
        moveCamera: true,
        showSnackBarOnError: true,
        zoomToCar: zoomIn,
      );
      return;
    }
    var point = _overlayCarPoints[carId];
    if (point == null) {
      await _refreshOverlayCarLocations();
      point = _overlayCarPoints[carId];
    }
    if (point == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет координат для этой машины')),
        );
      }
      return;
    }
    if (zoomIn) {
      await _focusCameraOnCar(point.latitude, point.longitude);
    } else {
      await _moveCameraTo(point.latitude, point.longitude);
    }
  }

  latlng.LatLng? _pointForCarId(int carId) {
    if (carId == widget.car.id) return _carLocationPoint;
    return _overlayCarPoints[carId];
  }

  /// Местоположение смартфона
  void _showAddPlaceDialog({required double lat, required double lon}) {
    String name = '';
    String selectedIconId = SavedPlaceIcons.other;
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Новое место'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      autofocus: true,
                      inputFormatters: [LengthLimitingTextInputFormatter(12)],
                      decoration: const InputDecoration(
                        labelText: 'Название',
                        hintText: 'Дом, работа...',
                      ),
                      onChanged: (v) => name = v,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Иконка',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: SavedPlaceIcons.list.map<Widget>((e) {
                        final id = e['id']!;
                        final isSelected = selectedIconId == id;
                        return ChoiceChip(
                          label: Icon(SavedPlaceIcons.iconData(id), size: 22),
                          selected: isSelected,
                          onSelected: (_) =>
                              setDialogState(() => selectedIconId = id),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () async {
                    final n = _normalizePlaceName(name);
                    if (n.isEmpty) return;
                    final place = SavedPlace(
                      id: 'place_${DateTime.now().millisecondsSinceEpoch}',
                      name: n,
                      latitude: lat,
                      longitude: lon,
                      iconId: selectedIconId,
                    );
                    ym.BitmapDescriptor? yandexIcon;
                    final addDpr = MediaQuery.devicePixelRatioOf(ctx);
                    try {
                      yandexIcon = await _savedPlaceSquareYandexIcon(
                        place: place,
                        pixelRatio: addDpr,
                      );
                    } catch (_) {}
                    if (!mounted) return;
                    setState(() {
                      _savedPlaces = [..._savedPlaces, place];
                      if (yandexIcon != null) {
                        _mapkitIconCache[_savedPlaceYandexCacheKey(
                              place.id,
                              addDpr,
                            )] =
                            yandexIcon!;
                      }
                    });
                    await _saveSavedPlaces();
                    Navigator.of(ctx).pop();
                    // Центрируем карту на новом объекте (раньше preserve возвращал старую камеру — казалось «уезжание вниз»).
                    if (mounted) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        unawaited(_moveCameraTo(lat, lon, zoom: 15));
                      });
                    }
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Снимок телематики для панели карты и виджета (обновляется периодически, пока панель открыта).


  /// Показать окно телематики по тапу на иконку авто



  /// Безопасный разбор номера входа (JSON может отдать double).




  DateTime? _parseTelemetryTimestampAsUtc(String raw) =>
      TelemetryTimeUtils.parseUtc(raw);


  /// Фолбэк, если `ignition` в ответе API пустой, а в `inputs` уже есть in0.. / mask (Galileosky).

  /// Человекочитаемое значение датчика (в т.ч. маска DTM `pin` как число для зажигания).

  /// Данные внутренней телематики (Galileosky/DTM) -> содержимое панели.

  /// Данные Cargonomica -> содержимое панели (с датчиками/координатами).
  List<Widget> _buildTelematicsPanelWidgets(Map<String, dynamic> data) {
    final last =
        (data['last_message'] ?? data['lastMessage'])
            as Map<String, dynamic>? ??
        {};
    final dailyStats =
        (data['daily_stats'] ?? data['dailyStats']) as Map<String, dynamic>? ??
        {};
    final coords =
        (last['Coordinates'] ?? last['coordinates']) as Map<String, dynamic>? ??
        {};
    final sensors =
        (data['sensors'] ?? data['Sensors']) as List<dynamic>? ?? const [];

    final widgets = <Widget>[];
    widgets.add(
      const Text(
        'Данные телематики',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    );
    widgets.add(const SizedBox(height: 6));
    widgets.addAll(_buildSensorRows(last, coords));

    if (sensors.isNotEmpty) {
      widgets.add(const SizedBox(height: 8));
      widgets.add(
        const Text(
          'Датчики',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      );
      widgets.add(const SizedBox(height: 6));
      widgets.addAll(_buildSensorsList(sensors));
    }

    if (dailyStats.isNotEmpty) {
      widgets.add(const SizedBox(height: 8));
      widgets.add(
        const Text(
          'Статистика за период',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      );
      widgets.add(const SizedBox(height: 6));
      widgets.addAll(_buildSensorRowsFromMap(dailyStats));
    }

    return widgets;
  }

  /// Окно телематики по данным нашей внутренней системы мониторинга (Galileosky/DTM).
  /// Возвращает true, если есть что показать, и false, если данных нет.
  bool _showInternalTelemetryBottomSheet(Map<String, dynamic> data) {
    final timestamp = _telemetryTimestampToString(data['timestamp']);
    final inputs = (data['inputs'] as Map?) != null
        ? Map<String, dynamic>.from(data['inputs'] as Map)
        : <String, dynamic>{};
    final ignitionBool =
        _telemetryIgnitionToBool(data['ignition']) ??
        _telemetryIgnitionFromInputsMap(inputs);
    final outputs = (data['outputs'] as Map?) != null
        ? Map<String, dynamic>.from(data['outputs'] as Map)
        : <String, dynamic>{};
    final sensors = _parseTelemetrySensorConfigs(data['sensors']);

    final rows = <Widget>[];

    if (timestamp != null && timestamp.isNotEmpty) {
      rows.add(_infoRow('Время', _formatTelemetryTimeToLocal(timestamp)));
    }
    if (ignitionBool != null) {
      rows.add(_infoRow('Зажигание', ignitionBool ? 'Включено' : 'Выключено'));
    }

    if (sensors.isNotEmpty) {
      rows.add(const SizedBox(height: 8));
      rows.add(
        const Text(
          'Датчики',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      );
    }
    for (final sensor in sensors) {
      final type = (sensor['sensor_type'] ?? sensor['type'] ?? '').toString();
      final title = (sensor['title'] ?? '').toString();
      final inputNum = _parseTelemetryInputNumber(sensor['input_number']);
      final resolvedValue = sensor['value'];
      final resolvedUnit = (sensor['unit'] ?? '').toString().trim();

      if (resolvedValue != null) {
        final label = title.isNotEmpty
            ? title
            : (inputNum != null
                  ? 'IN$inputNum'
                  : (type.isNotEmpty ? _formatKey(type) : 'Датчик'));
        rows.add(
          _infoRow(
            label,
            _sensorScalarDisplay(
              type,
              resolvedValue,
              resolvedUnit,
              title: title,
            ),
          ),
        );
        continue;
      }

      if (type.toLowerCase() == 'ignition') {
        final label = title.isNotEmpty ? title : 'Зажигание';
        final valueStr = ignitionBool == null
            ? 'нет данных'
            : (ignitionBool ? 'Включено' : 'Выключено');
        rows.add(_infoRow(label, valueStr));
      } else if (inputNum != null) {
        final key = 'in$inputNum';
        final rawVal = inputs[key];
        final label = title.isNotEmpty ? title : 'IN$inputNum';
        final valueStr = rawVal == null ? 'нет данных' : rawVal.toString();
        rows.add(_infoRow(label, valueStr));
      } else {
        final label = title.isNotEmpty ? title : 'Датчик';
        rows.add(
          _infoRow(label, type.isNotEmpty ? 'тип: $type' : 'нет номера входа'),
        );
      }
    }

    final hasAnyInternalTelemetry =
        (timestamp != null && timestamp.isNotEmpty) ||
        ignitionBool != null ||
        inputs.isNotEmpty ||
        outputs.isNotEmpty ||
        sensors.isNotEmpty;

    // Если вообще нет данных внутренней телематики — даём шанс Cargonomica-fallback
    if (!hasAnyInternalTelemetry) return false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.3,
          minChildSize: 0.2,
          maxChildSize: 0.8,
          expand: false,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: ListView(
                controller: scrollController,
                shrinkWrap: true,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.sensors_outlined, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${widget.car.getDisplayName()} — датчики',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...rows,
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Трек',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _loadTrackForPeriod('1h'),
                          child: const Text('За 1 час'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _loadTrackForPeriod('24h'),
                          child: const Text('За сутки'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _loadTrackForPeriod('7d'),
                          child: const Text('7 дней'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );

    return true;
  }

  /// Открыть внешний картографический сервис (Яндекс / Google) для точки
  Future<void> _openExternalMap(double lat, double lon, String name) async {
    final encodedName = Uri.encodeComponent(name);
    final candidates = <Uri>[
      // Яндекс.Карты (браузер)
      Uri.parse('https://yandex.ru/maps/?ll=$lon,$lat&z=15&text=$encodedName'),
      // Google Maps (браузер)
      Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lon'),
    ];
    for (final uri in candidates) {
      try {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok) return;
      } catch (_) {
        // Пробуем следующий вариант
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Не удалось открыть внешние карты')),
    );
  }

  void _showTelematicsBottomSheet(Map<String, dynamic> data) {
    final last =
        (data['last_message'] ?? data['lastMessage'])
            as Map<String, dynamic>? ??
        {};
    final dailyStats =
        (data['daily_stats'] ?? data['dailyStats']) as Map<String, dynamic>? ??
        {};
    final coords =
        (last['Coordinates'] ?? last['coordinates']) as Map<String, dynamic>? ??
        {};
    final sensors =
        (data['sensors'] ?? data['Sensors']) as List<dynamic>? ?? const [];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.3,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: ListView(
                controller: scrollController,
                shrinkWrap: true,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.directions_car, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.car.getDisplayName(),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Данные телематики',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  ..._buildSensorRows(last, coords),
                  if (sensors.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Датчики',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ..._buildSensorsList(sensors),
                  ],
                  if (dailyStats.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Статистика за период',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ..._buildSensorRowsFromMap(dailyStats),
                  ],
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Трек',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _loadTrackForPeriod('1h'),
                          child: const Text('За 1 час'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _loadTrackForPeriod('24h'),
                          child: const Text('За сутки'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _loadTrackForPeriod('7d'),
                          child: const Text('7 дней'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _buildSensorRows(
    Map<String, dynamic> last,
    Map<String, dynamic> coords,
  ) {
    final rows = <Widget>[];
    final skipKeys = {'Coordinates', 'coordinates'};
    for (final e in last.entries) {
      if (skipKeys.contains(e.key)) continue;
      final v = e.value;
      if (v == null) continue;
      final label = _formatKey(e.key);
      final valueStr = v.toString();
      if (label == 'Время') {
        rows.add(_infoRow(label, _formatTelemetryTimeToLocal(valueStr)));
      } else {
        rows.add(_infoRow(label, valueStr));
      }
    }
    if (coords.isNotEmpty) {
      final lat = coords['Latitude'] ?? coords['latitude'];
      final lon = coords['Longitude'] ?? coords['longitude'];
      if (lat != null && lon != null) {
        rows.add(
          _infoRow('Координаты', '${lat.toString()}, ${lon.toString()}'),
        );
      }
    }
    return rows.isEmpty ? [const SizedBox.shrink()] : rows;
  }

  List<Widget> _buildSensorRowsFromMap(Map<String, dynamic> map) {
    return map.entries
        .where((e) => e.value != null)
        .map((e) => _infoRow(_formatKey(e.key), e.value.toString()))
        .toList();
  }

  /// Отображение списка датчиков, пришедших из Cargonomica.
  /// Ожидается, что каждый элемент — это Map с полями вроде Title / Name и Value / LastValue / Unit.
  List<Widget> _buildSensorsList(List<dynamic> sensors) {
    final rows = <Widget>[];
    for (final s in sensors) {
      if (s is! Map) continue;
      final map = Map<String, dynamic>.from(s as Map);
      final name =
          (map['Title'] ??
                  map['Name'] ??
                  map['SensorName'] ??
                  map['title'] ??
                  map['name'] ??
                  'Датчик')
              .toString();
      final rawValue =
          map['LastValue'] ??
          map['Value'] ??
          map['LastMeasurement'] ??
          map['value'] ??
          map['last_value'];
      if (rawValue == null) continue;
      final unit = (map['Unit'] ?? map['MeasureUnit'] ?? map['unit'] ?? '')
          .toString();
      final valueStr = unit.isNotEmpty
          ? '$rawValue $unit'
          : rawValue.toString();
      rows.add(_infoRow(name, valueStr));
    }
    return rows.isEmpty ? [const SizedBox.shrink()] : rows;
  }

  String _formatKey(String key) {
    final names = {
      'Address': 'Адрес',
      'address': 'Адрес',
      'DateTime': 'Время',
      'datetime': 'Время',
      'Speed': 'Скорость',
      'speed': 'Скорость',
      'Mileage': 'Пробег',
      'mileage': 'Пробег',
      'Temperature': 'Температура',
      'temperature': 'Температура',
      'EngineTemp': 'Температура двигателя',
      'engine_temp': 'Температура двигателя',
      'Ignition': 'Зажигание',
      'ignition': 'Зажигание',
      'Voltage': 'Напряжение',
      'voltage': 'Напряжение',
      'latitude': 'Широта',
      'longitude': 'Долгота',
    };
    return names[key] ?? key;
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  void _showEditPlaceDialog(SavedPlace place) {
    String name = place.name;
    String selectedIconId = place.iconId;
    final nameController = TextEditingController(text: place.name);
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Редактировать место'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      autofocus: true,
                      controller: nameController,
                      inputFormatters: [LengthLimitingTextInputFormatter(12)],
                      decoration: const InputDecoration(labelText: 'Название'),
                      onChanged: (v) => name = v,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Иконка',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: SavedPlaceIcons.list.map<Widget>((e) {
                        final id = e['id']!;
                        final isSelected = selectedIconId == id;
                        return ChoiceChip(
                          label: Icon(SavedPlaceIcons.iconData(id), size: 22),
                          selected: isSelected,
                          onSelected: (_) =>
                              setDialogState(() => selectedIconId = id),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () async {
                    final n = _normalizePlaceName(nameController.text);
                    if (n.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Введите название места')),
                      );
                      return;
                    }
                    final updated = SavedPlace(
                      id: place.id,
                      name: n,
                      latitude: place.latitude,
                      longitude: place.longitude,
                      iconId: selectedIconId,
                    );
                    ym.BitmapDescriptor? yandexIcon;
                    final editDpr = MediaQuery.devicePixelRatioOf(context);
                    try {
                      yandexIcon = await _savedPlaceSquareYandexIcon(
                        place: updated,
                        pixelRatio: editDpr,
                      );
                    } catch (_) {}
                    if (!mounted) return;
                    await _withPreservedYandexCamera(() {
                      setState(() {
                        _savedPlaces = _savedPlaces
                            .map((p) => p.id == place.id ? updated : p)
                            .toList();
                        if (yandexIcon != null) {
                          _mapkitIconCache[_savedPlaceYandexCacheKey(
                                updated.id,
                                editDpr,
                              )] =
                              yandexIcon!;
                        }
                      });
                    });
                    await _saveSavedPlaces();
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Поиск ближайших объектов через Overpass API (OpenStreetMap): заправки, СТО, парковки.
  /// Без API-ключа, бесплатно.
  Future<void> _searchNearby(String query, String label) async {
    if (_poiSearchLoading) return;
    setState(() => _poiSearchLoading = true);
    try {
      // Стараемся искать именно рядом с пользователем; если не получилось — вокруг центра карты.
      latlng.LatLng? center = _tripFix();
      if (center == null) {
        try {
          final position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
            ),
          );
          center = latlng.LatLng(position.latitude, position.longitude);
        } catch (_) {
          center = _lastMapCenter;
        }
      }
      center ??= const latlng.LatLng(55.751244, 37.618423);

      // Overpass QL: ищем узлы в радиусе 5 км
      final lat = center.latitude;
      final lon = center.longitude;
      final radiusM = 5000;
      String overpassFilter;
      if (query.contains('заправ') || query.toLowerCase().contains('fuel')) {
        overpassFilter = 'node["amenity"~"fuel"](around:$radiusM,$lat,$lon);';
      } else if (query.contains('СТО') ||
          query.contains('автосервис') ||
          query.contains('сервис')) {
        overpassFilter =
            'node["shop"="car_repair"](around:$radiusM,$lat,$lon); node["amenity"="car_repair"](around:$radiusM,$lat,$lon);';
      } else if (query.contains('парков')) {
        overpassFilter =
            'node["amenity"="parking"](around:$radiusM,$lat,$lon);';
      } else {
        overpassFilter = 'node["amenity"](around:$radiusM,$lat,$lon);';
      }
      final overpassQuery =
          '[out:json][timeout:15];($overpassFilter);out center 25;';
      // Несколько зеркал Overpass API на случай перегрузки одного из них
      final hosts = ['overpass-api.de', 'overpass.kumi.systems'];
      http.Response? r;
      for (final host in hosts) {
        try {
          final uri = Uri.https(host, '/api/interpreter', {
            'data': overpassQuery,
          });
          final resp = await http.get(uri);
          if (resp.statusCode == 200) {
            r = resp;
            break;
          }
        } catch (_) {
          // Переходим к следующему хосту
        }
      }
      if (r == null || r.statusCode != 200) {
        throw Exception(
          'Сервисы поиска временно недоступны (${r?.statusCode ?? 0})',
        );
      }
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      final elements = (data['elements'] as List?) ?? [];
      if (!mounted) return;
      final list = <_PoiResult>[];
      for (final e in elements) {
        if (e is! Map<String, dynamic>) continue;
        final latVal = e['lat'];
        final lonVal = e['lon'];
        if (latVal == null || lonVal == null) continue;
        final tags = e['tags'] as Map<String, dynamic>?;
        final name = (tags?['name'] ?? tags?['brand'] ?? label).toString();
        list.add(
          _PoiResult(
            point: latlng.LatLng(
              (latVal as num).toDouble(),
              (lonVal as num).toDouble(),
            ),
            name: name.isNotEmpty ? name : label,
          ),
        );
      }
      setState(() {
        _poiResults = list;
        _poiSearchLoading = false;
      });
      if (list.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Рядом не найдено: $label')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Найдено: ${list.length} $label')),
        );
        _fitCameraToPoiIfNeeded(list);
        _showPoiList(label, list);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _poiSearchLoading = false;
          _poiResults = [];
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Ошибка поиска: $e')));
      }
    }
  }

  /// Открыть внешнее навигационное приложение с готовым поисковым запросом
  /// (например, «СТО рядом», «АЗС рядом»).
  Future<void> _openExternalSearch(String query, String label) async {
    final encoded = Uri.encodeComponent(query);

    // Попробуем Яндекс.Карты (браузер/приложение), затем Google Maps.
    final candidates = <Uri>[
      Uri.parse('yandexnavi://search?text=$encoded'),
      Uri.parse('yandexmaps://maps.yandex.ru/?text=$encoded'),
      Uri.parse('https://yandex.ru/maps/?text=$encoded'),
      Uri.parse('https://www.google.com/maps/search/?api=1&query=$encoded'),
    ];

    for (final uri in candidates) {
      try {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok) return;
      } catch (_) {
        // продолжаем к следующему варианту
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Не удалось открыть внешние карты для поиска «$label»'),
      ),
    );
  }

  void _showPoiList(String label, List<_PoiResult> list) {
    if (list.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$label рядом',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final r = list[index];
                      return ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(r.name),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _openExternalMap(
                            r.point.latitude,
                            r.point.longitude,
                            r.name,
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Редкие точки геометрии для fit-камеры (без тысяч LatLng на UI-потоке).
  List<latlng.LatLng> _sampleRouteBounds(List<RouteLatLon> geom) {
    if (geom.isEmpty) return const [];
    if (geom.length <= 24) {
      return [for (final p in geom) latlng.LatLng(p.lat, p.lon)];
    }
    final out = <latlng.LatLng>[
      latlng.LatLng(geom.first.lat, geom.first.lon),
    ];
    final step = ((geom.length - 1) / 20).ceil().clamp(1, geom.length);
    for (var i = step; i < geom.length - 1; i += step) {
      out.add(latlng.LatLng(geom[i].lat, geom[i].lon));
    }
    out.add(latlng.LatLng(geom.last.lat, geom.last.lon));
    return out;
  }

  Future<void> _fitCameraToLatLngPoints(List<latlng.LatLng> points) async {
    if (points.isEmpty) return;
    if (points.length == 1) {
      await _moveCameraTo(
        points.first.latitude,
        points.first.longitude,
        zoom: 15,
        animate: true,
      );
      return;
    }
    final bounds = LatLngBounds.fromPoints(points);
    final latSpan = (bounds.north - bounds.south).abs();
    final lonSpan = (bounds.east - bounds.west).abs();
    if (latSpan < 0.00001 && lonSpan < 0.00001) {
      await _moveCameraTo(
        points.first.latitude,
        points.first.longitude,
        zoom: 16,
        animate: true,
      );
      return;
    }
    final centerLat = (bounds.north + bounds.south) / 2;
    final centerLon = (bounds.east + bounds.west) / 2;
    final span = latSpan > lonSpan ? latSpan : lonSpan;
    var zoom = 14.0;
    if (span > 2) {
      zoom = 7;
    } else if (span > 0.5) {
      zoom = 10;
    } else if (span > 0.08) {
      zoom = 12;
    } else if (span > 0.02) {
      zoom = 13;
    }
    final currentMapProvider = context.read<MapProviderSettings>().mapProvider;
    if (currentMapProvider == AppConstants.mapProviderYandex) {
      await _moveCameraTo(centerLat, centerLon, zoom: zoom, animate: true);
      return;
    }
    _runWhenFlutterMapReady(() {
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(32)),
      );
    });
  }

  Future<void> _fitCameraToPoiIfNeeded(List<_PoiResult> list) async {
    if (list.isEmpty) return;
    double minLat = list.first.point.latitude;
    double maxLat = minLat;
    double minLon = list.first.point.longitude;
    double maxLon = minLon;
    for (final r in list) {
      if (r.point.latitude < minLat) minLat = r.point.latitude;
      if (r.point.latitude > maxLat) maxLat = r.point.latitude;
      if (r.point.longitude < minLon) minLon = r.point.longitude;
      if (r.point.longitude > maxLon) maxLon = r.point.longitude;
    }
    final padding = 0.01;
    _runWhenFlutterMapReady(() {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds(
            latlng.LatLng(minLat - padding, minLon - padding),
            latlng.LatLng(maxLat + padding, maxLon + padding),
          ),
          padding: const EdgeInsets.all(24),
        ),
      );
    });
  }

  Future<void> _deletePlace(SavedPlace place) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить место?'),
        content: Text('«${place.name}» будет удалено с карты.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _withPreservedYandexCamera(
        () => setState(
          () => _savedPlaces = _savedPlaces
              .where((p) => p.id != place.id)
              .toList(),
        ),
      );
      await _saveSavedPlaces();
    }
  }

  bool get _isYandexMapProvider =>
      context.read<MapProviderSettings>().mapProvider ==
      AppConstants.mapProviderYandex;

  bool get _isMyLocationVisible =>
      _isYandexMapProvider ? _myLocationLayerVisible : _myLocationPoint != null;

  Future<bool> _ensureLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Включите геолокацию в настройках устройства'),
          ),
        );
      }
      return false;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Доступ к геолокации запрещён')),
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _hideMyLocationOnYandex() async {
    _myLocationRequestGen++;
    try {
      await _yandexController?.toggleUserLayer(visible: false);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _myLocationLayerVisible = false;
      _myLocationPoint = null;
      _walkToCarPoints = const [];
    });
    _invalidateYandexMapObjectsCache();
  }

  Future<ym.UserLocationView> _onYandexUserLocationAdded(
    ym.UserLocationView view,
  ) async {
    final icon = _mapkitMyLocationIcon;
    if (icon == null) return view;
    return view.copyWith(
      pin: view.pin.copyWith(
        opacity: 0,
        icon: ym.PlacemarkIcon.single(
          ym.PlacemarkIconStyle(
            image: icon,
            scale: _kYandexMeScale,
            anchor: const Offset(0.5, 0),
          ),
        ),
      ),
      arrow: view.arrow.copyWith(opacity: 0, isVisible: false),
      accuracyCircle: view.accuracyCircle.copyWith(
        isVisible: false,
        fillColor: const Color(0x00000000),
        strokeColor: const Color(0x00000000),
        strokeWidth: 0,
      ),
    );
  }

  Future<void> _showMyLocationOnYandex() async {
    if (_myLocationBusy) return;
    final requestGen = ++_myLocationRequestGen;
    _myLocationBusy = true;
    try {
      if (!await _ensureLocationPermission()) return;
      final trip = _tripFix();
      if (trip != null) {
        if (!mounted || requestGen != _myLocationRequestGen) return;
        setState(() => _myLocationPoint = trip);
        await _moveCameraTo(
          trip.latitude,
          trip.longitude,
          zoom: 15,
          force: true,
        );
        return;
      }
      final controller = _yandexController;
      if (controller == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Подождите, карта ещё загружается')),
          );
        }
        return;
      }
      if (_mapkitMyLocationIcon == null) {
        await _prepareMapkitIcons();
      }
      await controller.toggleUserLayer(visible: true, autoZoomEnabled: false);
      if (!mounted || requestGen != _myLocationRequestGen) {
        await controller.toggleUserLayer(visible: false);
        return;
      }
      ym.CameraPosition? userCam;
      for (var attempt = 0; attempt < 6; attempt++) {
        if (requestGen != _myLocationRequestGen) {
          await controller.toggleUserLayer(visible: false);
          return;
        }
        userCam = await controller.getUserCameraPosition();
        if (userCam != null) break;
        await Future<void>.delayed(Duration(milliseconds: 350 * (attempt + 1)));
      }
      if (requestGen != _myLocationRequestGen) {
        await controller.toggleUserLayer(visible: false);
        return;
      }
      if (userCam != null) {
        await _moveCameraTo(
          userCam.target.latitude,
          userCam.target.longitude,
          zoom: 15,
          force: true,
        );
      }
      if (!mounted || requestGen != _myLocationRequestGen) {
        await controller.toggleUserLayer(visible: false);
        return;
      }
      setState(() {
        _myLocationLayerVisible = true;
        if (userCam != null) {
          _myLocationPoint = latlng.LatLng(
            userCam.target.latitude,
            userCam.target.longitude,
          );
        }
      });
    } catch (_) {
      await _yandexController?.toggleUserLayer(visible: false);
      if (mounted && requestGen == _myLocationRequestGen) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось определить местоположение'),
          ),
        );
      }
    } finally {
      _myLocationBusy = false;
    }
  }

  Future<void> _hideMyLocationOnFlutterMap() async {
    setState(() {
      _myLocationPoint = null;
      _walkToCarPoints = const [];
    });
    await _saveMapState();
  }

  Future<void> _showMyLocationOnFlutterMap() async {
    if (_myLocationBusy) return;
    final requestGen = ++_myLocationRequestGen;
    _myLocationBusy = true;
    try {
      if (!await _ensureLocationPermission()) return;
      final trip = _tripFix();
      if (trip != null) {
        if (!mounted || requestGen != _myLocationRequestGen) return;
        setState(() => _myLocationPoint = trip);
        await _saveMapState();
        await _moveCameraTo(
          trip.latitude,
          trip.longitude,
          force: true,
        );
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      );
      if (!mounted || requestGen != _myLocationRequestGen) return;
      setState(() {
        _myLocationPoint =
            latlng.LatLng(position.latitude, position.longitude);
      });
      await _saveMapState();
      await _moveCameraTo(
        position.latitude,
        position.longitude,
        force: true,
      );
    } catch (_) {
      if (mounted && requestGen == _myLocationRequestGen) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось определить местоположение'),
          ),
        );
      }
    } finally {
      _myLocationBusy = false;
    }
  }

  Future<void> _showMyLocation() async {
    final settings = context.read<MapProviderSettings>();
    if (_usesLibre3d(settings) || _usesYandex3d(settings)) {
      await _showMyLocationIn3d();
      return;
    }
    // 2D: повторный тап — снова к человеку (не скрывать слой), иначе «не фокусируется».
    if (_isYandexMapProvider) {
      if (_myLocationLayerVisible && _myLocationPoint != null) {
        _clearCameraDetachedForUserFocus();
        if (mounted) setState(() {});
        await _moveCameraTo(
          _myLocationPoint!.latitude,
          _myLocationPoint!.longitude,
          zoom: 15,
          animate: true,
          force: true,
        );
        return;
      }
      _clearCameraDetachedForUserFocus();
      if (mounted) setState(() {});
      await _showMyLocationOnYandex();
      return;
    }
    if (_myLocationPoint != null) {
      _clearCameraDetachedForUserFocus();
      if (mounted) setState(() {});
      await _moveCameraTo(
        _myLocationPoint!.latitude,
        _myLocationPoint!.longitude,
        zoom: 15,
        animate: true,
        force: true,
      );
      return;
    }
    _clearCameraDetachedForUserFocus();
    if (mounted) setState(() {});
    await _showMyLocationOnFlutterMap();
  }

  /// В 3D кнопка «я» фокусирует камеру на телефоне и держит его,
  /// пока пользователь сам не нажмёт «авто» / «К машине».
  Future<void> _showMyLocationIn3d() async {
    if (_myLocationBusy) return;
    _myLocationBusy = true;
    try {
      if (!await _ensureLocationPermission()) return;
      final prefs = await SharedPreferences.getInstance();
      await VehiclePositionSettings.instance.setMode(
        prefs,
        PositionMode.phone,
      );
      GeoFix? seeded = PhoneFixSource.instance.fix;
      if (seeded == null) {
        try {
          final trip = _tripFix();
          if (trip != null) {
            seeded = GeoFix(
              lat: trip.latitude,
              lon: trip.longitude,
              at: DateTime.now().toUtc(),
              source: PositionSourceKind.phone,
            );
          } else {
            final pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
              ),
            );
            seeded = GeoFix(
              lat: pos.latitude,
              lon: pos.longitude,
              at: pos.timestamp.toUtc(),
              source: PositionSourceKind.phone,
              accuracyM: pos.accuracy,
              speedMps: pos.speed < 0 ? 0 : pos.speed,
              courseDeg: pos.heading >= 0 ? pos.heading : null,
            );
          }
        } catch (_) {}
      }
      if (seeded != null) {
        PhoneFixSource.instance.seed(seeded);
      }
      if (!mounted) return;
      setState(() {
        _follow3dTarget = 'phone';
        if (seeded != null) {
          _myLocationPoint = latlng.LatLng(seeded!.lat, seeded.lon);
        }
        _follow3d = true;
        _follow3dEpoch++;
        _navChromeReady = true;
        _navCameraDetached = false;
        _mapCameraDetached = false;
      });
      _syncPhoneFixWant();
      final settings = context.read<MapProviderSettings>();
      if (_usesYandex3d(settings)) {
        await _updateYandexDriveCamera(animate: true);
      }
    } finally {
      _myLocationBusy = false;
    }
  }

  Future<void> _onMyLocationMarkerTap() async {
    var me = _myLocationPoint ?? _tripFix();
    if (me == null) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
          ),
        );
        me = latlng.LatLng(pos.latitude, pos.longitude);
        if (mounted) setState(() => _myLocationPoint = me);
      } catch (_) {}
    }
    if (!mounted) return;
    if (me == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось определить ваши координаты')),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final name = (_userMapLabel.trim().isNotEmpty && _userMapLabel.trim() != 'Я')
        ? _userMapLabel.trim()
        : ((auth.userFullName ?? '').trim().isNotEmpty
            ? auth.userFullName!.trim()
            : 'Я');
    final car = _carLocationPoint;
    final distKm = car == null ? null : _haversineKmLatLng(me, car);

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Координаты: ${me!.latitude.toStringAsFixed(6)}, '
                  '${me.longitude.toStringAsFixed(6)}',
                  style: TextStyle(color: HubTheme.mutedTextOf(context), fontSize: 13),
                ),
                if (distKm != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'До машины ≈ ${DistanceFormat.of(context).mileage(distKm, decimals: 2)}',
                    style: TextStyle(color: HubTheme.mutedTextOf(context), fontSize: 13),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _pickWalkRouteDestination(from: me!);
                  },
                  icon: const Icon(Icons.directions_walk),
                  label: const Text('Построить маршрут до машины'),
                ),
                if (_carLocationPoint == null && _overlayCarPoints.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Координаты автомобиля пока неизвестны',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickWalkRouteDestination({required latlng.LatLng from}) async {
    final options = <({int id, String label, latlng.LatLng point})>[];
    if (_carLocationPoint != null) {
      options.add((
        id: widget.car.id,
        label: widget.car.nickname.trim().isNotEmpty
            ? widget.car.nickname
            : 'Текущая',
        point: _carLocationPoint!,
      ));
    }
    for (final e in _overlayCarPoints.entries) {
      if (e.key == widget.car.id) continue;
      options.add((
        id: e.key,
        label: _overlayCarLabels[e.key] ?? 'Авто ${e.key}',
        point: e.value,
      ));
    }
    if (options.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет координат автомобиля')),
        );
      }
      return;
    }
    if (options.length == 1) {
      await _buildWalkRouteToCar(from: from, to: options.first.point);
      return;
    }
    final chosen = await showModalBottomSheet<latlng.LatLng>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Маршрут до какой машины?',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final o in options)
              ListTile(
                leading: const Icon(Icons.directions_car_rounded),
                title: Text(o.label),
                onTap: () => Navigator.pop(ctx, o.point),
              ),
          ],
        ),
      ),
    );
    if (chosen == null) return;
    await _buildWalkRouteToCar(from: from, to: chosen);
  }

  Future<void> _buildWalkRouteToCar({
    required latlng.LatLng from,
    latlng.LatLng? to,
  }) async {
    final car = to ?? _carLocationPoint;
    if (car == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет координат автомобиля')),
        );
      }
      return;
    }
    if (_walkToCarBusy) return;
    _walkToCarBusy = true;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Строю пешеходный маршрут…')),
      );
    }
    try {
      final trip = _tripFix();
      var origin = trip ?? from;
      if (trip == null) {
        try {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
            ),
          );
          origin = latlng.LatLng(pos.latitude, pos.longitude);
        } catch (_) {}
      }

      final pts = await PedestrianRouteService.fetchOsrmFoot(
        from: origin,
        to: car,
      );
      if (!mounted) return;
      if (pts != null && pts.length >= 2) {
        setState(() {
          _myLocationPoint = origin;
          _walkToCarPoints = pts;
        });
        _invalidateYandexMapObjectsCache();
        await _moveCameraTo(
          (origin.latitude + car.latitude) / 2,
          (origin.longitude + car.longitude) / 2,
          zoom: 15,
        );
        return;
      }

      final opened = await PedestrianRouteService.openExternalWalking(
        from: origin,
        to: car,
      );
      if (!mounted) return;
      if (!opened) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Не удалось построить маршрут. Откройте Яндекс Навигатор вручную.',
            ),
          ),
        );
      }
    } finally {
      _walkToCarBusy = false;
    }
  }

  /// Круглая кнопка как голосовой вызов: белый фон, тонкий красный контур.
  Widget _mapControlCircleFab({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
    bool locked = false,
    Widget? child,
  }) {
    Widget fab = OutlineCircleButton(
      size: _kMapControlFabSize,
      active: active,
      tooltip: locked ? 'Доступно с трекером' : tooltip,
      onTap: locked ? () => FreeTierLock.showLockedHint(context) : onTap,
      child: child ?? Icon(icon, color: HubTheme.primary, size: 24),
    );
    if (locked) {
      fab = Opacity(opacity: FreeTierLock.lockedOpacity, child: fab);
    }
    return fab;
  }

  void _toggleMyObjectsPanel() {
    setState(() {
      _listExpanded = !_listExpanded;
      if (_listExpanded) _carsPickerExpanded = false;
    });
  }

  Widget _buildCarsPickerPanel() {
    final cars = _userCars.isNotEmpty ? _userCars : [widget.car];
    return Material(
      elevation: 3,
      shadowColor: Colors.black26,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 168),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 0, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Авто на карте',
                      style: tabActionPanelTitleStyle(context).copyWith(fontSize: 14),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => setState(() => _carsPickerExpanded = false),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 4),
                itemCount: cars.length,
                itemBuilder: (context, index) {
                  final car = cars[index];
                  final selected = car.id == widget.car.id ||
                      _overlayCarIds.contains(car.id);
                  final name = (car.nickname.trim().isNotEmpty
                          ? car.nickname
                          : car.model)
                      .trim();
                  final online = _carTelemetryFresh(car.id);
                  return InkWell(
                    onTap: () => unawaited(_focusMapOnCarId(car.id)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      child: Row(
                        children: [
                          Icon(
                            Icons.sensors,
                            size: 18,
                            color: online ? Colors.green.shade600 : Colors.red.shade600,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              name,
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                height: 1.15,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(
                            width: 28,
                            height: 28,
                            child: Checkbox(
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              value: selected,
                              onChanged: car.id == widget.car.id
                                  ? null
                                  : (v) {
                                      setState(() {
                                        if (v == true) {
                                          _overlayCarIds.add(car.id);
                                        } else {
                                          _overlayCarIds.remove(car.id);
                                          _overlayCarPoints.remove(car.id);
                                          _mapkitOverlayCarIcons.remove(car.id);
                                        }
                                      });
                                      _invalidateYandexMapObjectsCache();
                                      if (v == true) {
                                        unawaited(_ensureOverlayCarIcon(car.id));
                                        unawaited(_refreshOverlayCarLocations());
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Зелёный сигнал: точка трекера не старше [TelemetryLink.freshFor].
  bool _carTelemetryFresh(int carId) {
    return TelemetryLink.classify(
          _carTelemetryAt[carId],
          now: DateTime.now(),
        ) ==
        TelemetryLinkKind.fresh;
  }

  void _markCarTelemetry(int carId) {
    _carTelemetryAt[carId] = DateTime.now();
  }

  void _rememberPointTime(int carId, dynamic raw) {
    final at = TelemetryTimeUtils.parseUtc(raw);
    if (at == null) return;
    _carTelemetryAt[carId] = at;
    unawaited(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.setString(
          'car_${carId}_last_telemetry_ts',
          at.toUtc().toIso8601String(),
        ),
      ),
    );
  }

  Widget _telemetryLinkChip() {
    final at = _carTelemetryAt[widget.car.id];
    final now = DateTime.now();
    final kind = TelemetryLink.classify(at, now: now);
    final label = TelemetryLink.mapLabel(kind: kind, pointAt: at, now: now);
    final color = switch (kind) {
      TelemetryLinkKind.fresh => const Color(0xFF2E7D32),
      TelemetryLinkKind.quiet => const Color(0xFFE65100),
      TelemetryLinkKind.unknown => const Color(0xFF616161),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Future<void> _hydrateCarTelemetrySignals() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cars = _userCars.isNotEmpty ? _userCars : [widget.car];
      var changed = false;
      for (final car in cars) {
        final raw = prefs.getString('car_${car.id}_last_telemetry_ts');
        final ts = raw != null ? DateTime.tryParse(raw) : null;
        if (ts == null) continue;
        final prev = _carTelemetryAt[car.id];
        if (prev == null || ts.isAfter(prev)) {
          _carTelemetryAt[car.id] = ts;
          changed = true;
        }
      }
      if (changed && mounted) setState(() {});
    } catch (_) {}
  }

  /// Ряд кнопок у края карты. Сверху вниз: 3D, авто, я, маршруты, трек, мои, общие, SOS.
  Widget _buildMapControlFabRow({required bool edgeOnRight}) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final mapSettings = context.watch<MapProviderSettings>();
    final trackerLocked = auth.isFreeTier;
    final myId = auth.userId;
    final hasMySos = myId != null &&
        _activeSosAlerts.any((a) => a.requesterUserId == myId && a.isActive);
    final sosFab = _mapControlCircleFab(
      icon: Icons.sos,
      tooltip: hasMySos ? 'Ваш SOS активен' : 'SOS — запрос помощи',
      onTap: () => unawaited(_onSosFabTap()),
      active: hasMySos,
      locked: trackerLocked,
    );
    final sharedFab = _mapControlCircleFab(
      icon: Icons.groups_outlined,
      tooltip: _communityLayerVisible
          ? 'Скрыть общие объекты'
          : 'Общие объекты',
      onTap: () => unawaited(_toggleCommunityLayer()),
      active: _communityLayerVisible,
      locked: trackerLocked,
    );
    final myObjectsFab = _mapControlCircleFab(
      icon: Icons.bookmark_border,
      tooltip: _listExpanded ? 'Скрыть мои объекты' : 'Мои объекты',
      onTap: _toggleMyObjectsPanel,
      active: _listExpanded,
      locked: trackerLocked,
    );
    final trackFab = _mapControlCircleFab(
      icon: Icons.timeline_outlined,
      tooltip: 'Построить трек',
      onTap: () => unawaited(_openTrackBuildPanelFromFab()),
      active: _telemetryPanelVisible,
      locked: trackerLocked,
    );
    final routesFab = _mapControlCircleFab(
      icon: Icons.signpost_outlined,
      tooltip: 'Маршруты',
      onTap: () => unawaited(_openRoutesMenu()),
      locked: false,
    );
    final show3d = mapSettings.show3d;
    final phoneFocus = show3d && _follow3dTarget == 'phone';
    final meFab = _mapControlCircleFab(
      icon: Icons.person_pin_circle_outlined,
      tooltip: show3d
          ? 'Моё местоположение'
          : (_isMyLocationVisible
              ? 'Скрыть моё местоположение'
              : 'Моё местоположение'),
      onTap: () => unawaited(_showMyLocation()),
      active: show3d ? phoneFocus : _isMyLocationVisible,
      locked: false,
    );
    final carFab = _mapControlCircleFab(
      icon: Icons.directions_car_outlined,
      tooltip: 'Авто на карте',
      onTap: () => unawaited(_onCarFabTap()),
      active: _carsPickerExpanded,
      locked: trackerLocked,
    );
    final view3dFab = _mapControlCircleFab(
      icon: Icons.threed_rotation,
      tooltip: mapSettings.show3d ? 'Обычная карта' : '3D-вид',
      active: mapSettings.show3d,
      locked: false,
      onTap: () {
        final next = !mapSettings.show3d;
        final onYandex =
            mapSettings.mapProvider == AppConstants.mapProviderYandex;
        mapSettings.setShow3d(next);
        setState(() {
          if (next) {
            _follow3d = true;
            _manualCameraPose = false;
            _manualTiltDeg = onYandex
                ? YandexMapCamera.driveTiltDeg
                : DriveCamera.tiltDeg;
            _navCameraDetached = false;
            _mapCameraDetached = false;
            _follow3dEpoch++;
          } else {
            _manualTiltDeg = YandexMapCamera.flatTiltDeg;
          }
        });
        _syncPhoneFixWant();
        // Яндекс: тот же PlatformView — только плавный tilt, без сброса GPS/маршрута.
        if (onYandex) {
          if (_yandexNavFollowActive) {
            // Ведение само плавно меняет наклон, курс и зум вокруг стрелки.
            _requestNavFrame();
          } else {
            unawaited(_animateYandexTiltMode(enter3d: next));
          }
        }
        _syncNavArrowMode();
      },
      child: Text(
        '3D',
        style: TextStyle(
          color: HubTheme.primary,
          fontWeight: FontWeight.w800,
          fontSize: 15,
        ),
      ),
    );

    final musicFab = _mapControlCircleFab(
      icon: Icons.music_note_rounded,
      tooltip: MusicPlayerUi.instance.visible
          ? 'Скрыть и остановить'
          : 'Плеер',
      onTap: () => unawaited(_onMusicFabTap()),
      active: MusicPlayerUi.instance.visible,
      locked: false,
    );

    // Меню «+»: только инструменты. Сброс 3D — удержание шарика перспективы.
    final verticalFabs = <Widget>[
      view3dFab,
      carFab,
      meFab,
      musicFab,
      routesFab,
      trackFab,
      myObjectsFab,
      sharedFab,
      sosFab,
    ];
    const gap = SizedBox(height: 6);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height * 0.55;
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: edgeOnRight ? Alignment.bottomRight : Alignment.bottomLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: edgeOnRight
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < verticalFabs.length; i++) ...[
                  if (i > 0 && verticalFabs[i] is! SizedBox) gap,
                  verticalFabs[i],
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Круглые FAB в меню «+» (без кнопки сброса камеры).
  static const int _kMapFabCount = 9;
  static const double _kMapFabGap = 6;
  /// Зазор над композером, чтобы SOS не уходил под строку ввода.
  static const double _kMapFabAboveComposer = 14;

  Future<void> _maybeOfferMusicAfterRoute() async {
    final now = DateTime.now();
    final last = _lastMusicOfferAt;
    if (last != null && now.difference(last) < const Duration(minutes: 8)) {
      return;
    }
    await NowPlayingMediaService.instance.refresh();
    final snap = NowPlayingMediaService.instance.snapshot;
    if (snap.playing || snap.hasTrack) return;
    _lastMusicOfferAt = now;
    await _speakNav(NavigationVoice.musicOfferSpeech(widget.car.nickname));
  }

  int get _mapFabCountVisible => _kMapFabCount;

  double get _mapFabColumnHeight {
    final n = _mapFabCountVisible;
    return _kMapControlFabSize * n + _kMapFabGap * (n - 1);
  }

  /// Высота мини-плеера внутри панели (примерно) — для zoom/orb.
  static const double _kMusicMiniPlayerReserve = 96.0;

  bool get _musicPlayingInPanel =>
      _musicPlayerVisible && _nowPlaying.showPlayer;

  void _reportNavChromeHeight(Size size) {
    final h = size.height;
    if (!mounted || (h - _navChromeMeasuredH).abs() <= 1.5) return;
    setState(() => _navChromeMeasuredH = h);
  }

  void _reportTrackBarHeight(Size size) {
    final h = size.height;
    if (!mounted || (h - _trackBarMeasuredH).abs() <= 1.5) return;
    setState(() => _trackBarMeasuredH = h);
  }

  /// Зазор под zoom/orb, когда открыта панель трека (не для самой панели).
  double _trackBarReserveForControls() {
    if (_telemetryPanelVisible || _listExpanded || _mapToolsExpanded) return 0;
    final text = (_trackSummaryPeriodText ?? '').trim();
    if (text.isEmpty) return 0;
    // Fallback до первого measure: период + «создать маршрут» + play + слайдер.
    final h = _trackBarMeasuredH > 0 ? _trackBarMeasuredH : 148.0;
    return h + _kOrbAbovePanelGap;
  }

  /// Высота панели над композером + фиксированный зазор до orb/zoom.
  /// Зазор от верхнего края панели до шара одинаков при свёрнутой и раскрытой панели.
  double _navInfoReserveHeight(double maxHeight) {
    if (_mapToolsExpanded || _telemetryPanelVisible) return 0;
    final music = _musicPlayingInPanel ? _kMusicMiniPlayerReserve : 0.0;
    if (_navTask == null && _mapRouteSuggestions.isEmpty) {
      // Только плеер — всё равно поднимаем шар и масштаб.
      return music > 0 ? music + 24 : 0;
    }
    if (_navChromeMeasuredH > 0) {
      return _navChromeMeasuredH + _kOrbAbovePanelGap;
    }
    if (_mapRouteSuggestions.isNotEmpty) {
      // Fallback: шапка + до 5 строк (~52px), не на весь экран.
      final n = _mapRouteSuggestions.length.clamp(1, _kMaxAddressSuggestions);
      return (118.0 + n * 52.0) + _kOrbAbovePanelGap;
    }
    // Fallback до первого measure (тот же зазор _kOrbAbovePanelGap).
    final panel = _navDialogExpanded
        ? ((maxHeight * 0.38).clamp(140.0, 300.0) + music).clamp(140.0, 420.0)
        : 92.0 + music;
    return panel + _kOrbAbovePanelGap;
  }

  /// Без GlobalKey: безопасно внутри AnimatedSwitcher (старый+новый кадр).
  Widget _measureNavChrome(Widget child) {
    return _NavChromeSizeProbe(
      onSize: _reportNavChromeHeight,
      child: child,
    );
  }

  /// maxHeight ConstrainedBox панели маршрута (с запасом под плеер).
  double _navDialogMaxHeight(double maxHeight) {
    final music = _musicPlayingInPanel ? _kMusicMiniPlayerReserve : 0.0;
    if (_navDialogExpanded) {
      return ((maxHeight * 0.42).clamp(160.0, 320.0) + music)
          .clamp(160.0, 440.0);
    }
    return (100.0 + music).clamp(100.0, 220.0);
  }

  /// Верх компаса: стабильно слева под шапкой, ниже баннеров записи/превью.
  double _mapCompassTop(BuildContext context) {
    final pad = MediaQuery.paddingOf(context).top;
    var top = pad + 56;
    if (!context.read<AuthProvider>().isFreeTier) {
      top = math.max(top, pad + 78);
    }
    if (SavedRouteMapPreview.instance.active) {
      top = math.max(top, pad + 132);
    }
    if (_phoneRouteRecordingActive) {
      top = math.max(
        top,
        pad + (SavedRouteMapPreview.instance.active ? 172 : 132),
      );
    }
    return top;
  }

  Widget _buildThumbCameraControls({
    required bool edgeOnRight,
    required bool show3d,
    required bool visible,
  }) {
    final settings = context.read<MapProviderSettings>();
    final defaultTilt = _usesYandex3d(settings)
        ? YandexMapCamera.driveTiltDeg
        : DriveCamera.tiltDeg;
    final orb = CameraControlOrb(
      bearingDeg: _manualCameraPose
          ? _manualBearingDeg
          : (_usesLibre3d(settings)
              ? (_cameraBridge.currentBearing?.call() ?? 0)
              : _manualBearingDeg),
      tiltDeg: _manualCameraPose
          ? _manualTiltDeg
          : (_usesLibre3d(settings)
              ? (_cameraBridge.currentTilt?.call() ?? defaultTilt)
              : defaultTilt),
      onNudge: (dx, dy) => unawaited(_nudgeCameraFromOrb(dx, dy)),
      onReset: () => unawaited(_resetCameraPose()),
    );
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        opacity: visible ? 1 : 0,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          offset: visible
              ? Offset.zero
              : Offset(edgeOnRight ? 0.35 : -0.35, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: edgeOnRight
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              MapZoomControls(
                visible: true,
                onZoomIn: () => unawaited(_zoomMapBy(1)),
                onZoomOut: () => unawaited(_zoomMapBy(-1)),
              ),
              if (show3d) ...[
                const SizedBox(height: 10),
                orb,
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Базовый зазор над краем; к нему всегда добавляется viewPadding.bottom
  /// (кнопки Android / жест-бар), иначе FABs уезжают под системную навигацию.
  /// Стабильный набор recognizer'ов — не пересоздаём Set на каждый build.
  static final Set<Factory<OneSequenceGestureRecognizer>>
      _kYandexMapGestureRecognizers = {
    Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
  };

  static const double _kMapFabBottomInset = 16;
  static const double _kMapPlacesPanelGap = 10;

  double _mapFabBottom(BuildContext context) =>
      _kMapFabBottomInset + MediaQuery.viewPaddingOf(context).bottom;

  Widget _buildMapPlacesPanelOverlay({
    required bool fabOnRight,
    required double maxWidth,
    required double maxHeight,
  }) {
    final panelWidth = maxWidth; // как список «Авто на карте»: full width − insets
    return Align(
      alignment: fabOnRight ? Alignment.bottomRight : Alignment.bottomLeft,
      child: SizedBox(
        width: panelWidth,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            child: _buildMapPlacesListPanel(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _mapRouteSuggestions.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_mapRouteSuggestions.isNotEmpty) {
          _dismissSearchSuggestions();
        }
      },
      child: LayoutBuilder(
      builder: (context, constraints) {
        final mapSettings = context.watch<MapProviderSettings>();
        // 2ГИС / OSM снова в общем доступе (растровый basemap); нативный SDK — отдельно.
        final currentMapProvider = mapSettings.mapProvider;
        final fabOnRight = mapSettings.mapCarMeFabOnRight;
        final auth = context.watch<AuthProvider>();
        final freeMapLocked = auth.isFreeTier;
        final fabBottom = _mapFabBottom(context);
        // Высота пилюли композера (sys inset уже в fabBottom).
        const composerReserve = 64.0;
        // Экран пересобрался — неподвижный слой карты сверяем один раз;
        // кадры ведения между сборками его не трогают.
        _yxStaticCheck = true;
        _mapViewSize = constraints.biggest;
        // Стрелка ведения стоит над нижними панелями: в 3D — в нижней трети,
        // в 2D — чуть ниже середины свободной части карты.
        _navAnchorPx = NavFollowCamera.anchorBelowCenter(
          viewHeight: constraints.maxHeight,
          bottomChrome: fabBottom +
              composerReserve +
              _navInfoReserveHeight(constraints.maxHeight),
          fromBottomFraction: mapSettings.show3d ? 0.27 : 0.45,
        );
        _syncNavArrowMode(mapSettings);
        if (currentMapProvider != AppConstants.mapProviderYandex ||
            _usesLibre3d(mapSettings)) {
          // Яндекс-карта не на экране: её следующий показ — с чистого листа.
          _yxMapKey = null;
        }
        final mapFabReserve = fabBottom +
            composerReserve +
            (_mapToolsExpanded ? _mapFabColumnHeight + _kMapPlacesPanelGap : 8);
        final hideMapFabs = _telemetryPanelVisible ||
            _listExpanded ||
            _carsPickerExpanded ||
            !_mapToolsExpanded;
        final overlayPanelBottom = (_listExpanded || _carsPickerExpanded)
            ? fabBottom + composerReserve + _kMapPlacesPanelGap
            : mapFabReserve;
        final hasTrackBar =
            _trackSummaryPeriodText != null &&
            _trackSummaryPeriodText!.trim().isNotEmpty;
        final topChrome = MediaQuery.paddingOf(context).top + 72;
        final placesPanelMaxHeight = (constraints.maxHeight -
                topChrome -
                overlayPanelBottom -
                (hasTrackBar && !_listExpanded && !_carsPickerExpanded
                    ? 108.0
                    : 0))
            .clamp(160.0, 420.0);
        final telemetryPanelMaxHeight =
            (constraints.maxHeight - topChrome - 24).clamp(280.0, 520.0);
        final carOffset = currentMapProvider == AppConstants.mapProviderYandex
            ? null
            : (_carLocationPoint != null
                  ? _latLngToScreenOffset(_carLocationPoint!)
                  : null);

        const defaultPanelTop = 96.0;
        const yandexTelemetryPanelTop = defaultPanelTop;

        // Та же ширина, что у панели «Авто на карте»: экран − 32.
        final panelWidth = (constraints.maxWidth - 32).clamp(280.0, constraints.maxWidth);
        final maxLeft = constraints.maxWidth - panelWidth - 16.0;
        final panelLeft = carOffset != null
            ? (carOffset.dx - panelWidth / 2).clamp(
                16.0,
                maxLeft > 16.0 ? maxLeft : 16.0,
              )
            : 16.0;

        final maxPanelTop = constraints.maxHeight - 560.0;
        final panelTop = carOffset != null
            ? (carOffset.dy - 300).clamp(
                defaultPanelTop,
                maxPanelTop > defaultPanelTop ? maxPanelTop : defaultPanelTop,
              )
            : defaultPanelTop;

        return Stack(
          children: [
            Positioned.fill(
              // Яндекс — основной 2D/3D (tilt на том же MapKit). Libre — резерв (OSM/2ГИС).
              child: _usesLibre3d(mapSettings)
                  ? CarsoulLibreMap(
                      key: ValueKey('libre3d_${widget.car.id}'),
                      mapActive: widget.active,
                      choice: _positionChoiceFor3d,
                      follow: _follow3d && _navChromeReady,
                      followEpoch: _follow3dEpoch,
                      tracks: _tracksFor3d(),
                      chaseRoute: _chaseRouteFor3d(),
                      navigationMotion: _navRouteActive ? _navMotion : null,
                      navigationPlan: _navRouteActive
                          ? _navTask?.selectedRoute
                          : null,
                      cameraBridge: _cameraBridge,
                      manualBearingDeg:
                          _manualCameraPose ? _manualBearingDeg : null,
                      manualTiltDeg:
                          _manualCameraPose ? _manualTiltDeg : null,
                      onLongPressAt: (lat, lon) => _onMapLongPressAt(lat, lon),
                      onUserMoved: () {
                        if (_follow3d || !_navCameraDetached || !_mapCameraDetached) {
                          setState(() {
                            _follow3d = false;
                            _mapCameraDetached = true;
                            if (_navRouteActive) _navCameraDetached = true;
                          });
                          // Как Yandex: после pan снова follow через таймер.
                          if (_navRouteActive && _navRouteConfirmed) {
                            _scheduleNavFollowResume();
                          }
                        }
                      },
                      onLeave: () => mapSettings.setShow3d(false),
                    )
                  : currentMapProvider == AppConstants.mapProviderYandex
                  ? Listener(
                      // Касание видно сразу (жесты уходят в MapKit как раньше):
                      // ведение отпускает камеру до первого кадра pan.
                      onPointerDown: _onMapPointerDown,
                      onPointerMove: _onMapPointerMove,
                      onPointerUp: _onMapPointerEnd,
                      onPointerCancel: _onMapPointerEnd,
                      // Карта перестраивается по тику слоя ведения, а не
                      // вместе с экраном: стрелка и лента идут без setState.
                      child: ValueListenableBuilder<int>(
                        valueListenable: _navLayerTick,
                        builder: (_, _, _) => _yandexMapForTick(),
                      ),
                    )
                  : FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: latlng.LatLng(
                          _kMapDefaultLat,
                          _kMapDefaultLon,
                        ),
                        initialZoom: _kMapDefaultZoom,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all,
                        ),
                        onMapReady: () {
                          _flutterMapReady = true;
                        },
                        onTap: (tapPos, point) {
                          final i = _nearestAltRouteIndex(
                            point.latitude,
                            point.longitude,
                          );
                          if (i != null) {
                            unawaited(_onAltRoutePolylineTap(i));
                          }
                        },
                        onLongPress: (tapPos, point) => _onMapLongPressAt(
                          point.latitude,
                          point.longitude,
                        ),
                        onPositionChanged: (position, hasGesture) {
                          _lastMapCenter = position.center;
                          if (hasGesture) {
                            _markMapCameraDetachedByUser();
                            // Только после жеста — debounce, не на каждый кадр pan.
                            _scheduleSaveMapState();
                          }
                        },
                      ),
                      children: [
                        _buildTileLayer(currentMapProvider),
                        // Линия трека, если есть данные (цвет по скорости)
                        PolylineLayer(
                          polylines: [
                            ..._buildSpeedColoredTrackPolylines(),
                            if (_walkToCarPoints.length >= 2)
                              Polyline(
                                points: _walkToCarPoints,
                                color: const Color(0xFF1565C0),
                                strokeWidth: 4,
                                pattern: StrokePattern.dashed(
                                  segments: const [14.0, 10.0],
                                ),
                              ),
                            if (_savedRoutePreviewMapPoints().length >= 2)
                              Polyline(
                                points: _savedRoutePreviewMapPoints(),
                                color: _kSavedRoutePreviewColor,
                                strokeWidth: 5,
                              ),
                            ..._backendNavFlutterPolylines(),
                          ],
                        ),
                        // Подвижное (запись, остаток маршрута) — отдельным
                        // слоем по тику: остальные линии не перерисовываются.
                        ValueListenableBuilder<int>(
                          valueListenable: _navLayerTick,
                          builder: (_, _, _) =>
                              PolylineLayer(polylines: _navFlutterPolylines()),
                        ),
                        MarkerLayer(
                          markers: _buildFlutterMapMarkers(constraints.maxWidth),
                        ),
                        ValueListenableBuilder<int>(
                          valueListenable: _navLayerTick,
                          builder: (_, _, _) => MarkerLayer(
                            markers: _buildFlutterMapVehicleMarkers(
                              constraints.maxWidth,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),

            // Имя / телеметрия — скрываем при открытом «+» (остаётся строка ввода).
            if (!_mapToolsExpanded) ...[
              Positioned(
                top: 16,
                left: 16,
                right: 16,
                child: Center(
                  child: GestureDetector(
                    onTap: () {
                      // Во время маршрута никнейм не открывает телематику.
                      if (_navTask != null) return;
                      if (_carLocationPoint != null) {
                        _onCarMarkerTap(point: _carLocationPoint!);
                      }
                    },
                    child: Text(
                      widget.car.nickname,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
              if (!context.read<AuthProvider>().isFreeTier)
                Positioned(
                  top: 46,
                  left: 24,
                  right: 24,
                  child: Center(child: _telemetryLinkChip()),
                ),
            ],

            // Только музыка (без маршрута) — тот же слой, что панель навигации.
            if (_navTask == null &&
                _mapRouteSuggestions.isEmpty &&
                _musicPlayerVisible &&
                !_telemetryPanelVisible)
              Positioned(
                left: 12,
                right: 12,
                bottom: fabBottom + composerReserve + 14,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: _mapToolsExpanded
                      ? const SizedBox.shrink(key: ValueKey('music_only_hidden'))
                      : Material(
                          key: const ValueKey('music_only_visible'),
                          color: HubTheme.panelOf(context),
                          borderRadius: HubTheme.panelRadius,
                          elevation: 0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: HubTheme.panelOf(context),
                              borderRadius: HubTheme.panelRadius,
                              boxShadow: HubTheme.softShadowOf(context),
                            ),
                            padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
                            child: MapMusicMiniPlayer(
                              snapshot: _nowPlaying,
                              onPlayPause: () => unawaited(
                                NowPlayingMediaService.instance.playPause(),
                              ),
                              onNext: () => unawaited(
                                NowPlayingMediaService.instance.skipNext(),
                              ),
                              onPrev: () => unawaited(
                                NowPlayingMediaService.instance
                                    .skipPrevious(),
                              ),
                              onSeek: (ms) => unawaited(
                                NowPlayingMediaService.instance.seekTo(ms),
                              ),
                            ),
                          ),
                        ),
                ),
              ),

            // Панель маршрута / адресов; скрывается, когда открыт «+».
            if ((_navTask != null || _mapRouteSuggestions.isNotEmpty) &&
                !_telemetryPanelVisible)
              Positioned(
                left: 12,
                right: 12,
                // Адреса и маршрут — снизу над композером; высота по контенту (≤5 строк).
                bottom: fabBottom +
                    composerReserve +
                    (_musicPlayingInPanel ? 14 : 10),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) {
                    return FadeTransition(
                      opacity: anim,
                      child: SizeTransition(
                        sizeFactor: anim,
                        axisAlignment: 1,
                        child: child,
                      ),
                    );
                  },
                  child: _mapToolsExpanded
                      ? const SizedBox.shrink(key: ValueKey('nav_hidden'))
                      : _mapRouteSuggestions.isNotEmpty
                          ? Align(
                              key: const ValueKey('nav_addresses'),
                              alignment: Alignment.bottomCenter,
                              child: _measureNavChrome(
                                MapNavDialog(
                                  task: _navTask ??
                                      NavigationTask.waiting('Навигация'),
                                  carName: widget.car.nickname,
                                  carId: widget.car.id,
                                  expanded: false,
                                  fillAvailableHeight: false,
                                  routeConfirmed: _navRouteConfirmed,
                                  armedRouteIndex: _navRouteArmedIndex,
                                  awaitingPhoneJoin: _navAwaitingPhoneJoin,
                                  arrived: _navArrived,
                                  divergenceWarning: null,
                                  liveRemainingDistanceM:
                                      _navRemainingDistanceM,
                                  liveRemainingEtaSeconds: _navRemainingEtaS,
                                  music: _musicPlayerVisible
                                      ? _nowPlaying
                                      : null,
                                  onMusicPlayPause: () => unawaited(
                                    NowPlayingMediaService.instance
                                        .playPause(),
                                  ),
                                  onMusicNext: () => unawaited(
                                    NowPlayingMediaService.instance
                                        .skipNext(),
                                  ),
                                  onMusicPrev: () => unawaited(
                                    NowPlayingMediaService.instance
                                        .skipPrevious(),
                                  ),
                                  onMusicSeek: (ms) => unawaited(
                                    NowPlayingMediaService.instance.seekTo(ms),
                                  ),
                                  onToggleExpanded: () {},
                                  onEndRoute: () =>
                                      unawaited(_closeNavigationTask()),
                                  onDismissSearch: _dismissSearchSuggestions,
                                  onSelectRoute: (i) =>
                                      unawaited(_onNavRouteChipTap(i)),
                                  suggestions: _mapRouteSuggestions,
                                  onPickSuggestion: (name) => unawaited(
                                    _routeToSavedPlaceByName(name),
                                  ),
                                ),
                              ),
                            )
                          : Align(
                              key: const ValueKey('nav_route'),
                              alignment: Alignment.bottomCenter,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: _navDialogMaxHeight(
                                    constraints.maxHeight,
                                  ),
                                ),
                                child: SingleChildScrollView(
                                  reverse: false,
                                  physics: const ClampingScrollPhysics(),
                                  child: _measureNavChrome(
                                    MapNavDialog(
                                      task: _navTask ??
                                          NavigationTask.waiting('Навигация'),
                                      carName: widget.car.nickname,
                                      carId: widget.car.id,
                                      expanded: _navDialogExpanded,
                                      routeConfirmed: _navRouteConfirmed,
                                      armedRouteIndex: _navRouteArmedIndex,
                                      awaitingPhoneJoin: _navAwaitingPhoneJoin,
                                      arrived: _navArrived,
                                      divergenceWarning: null,
                                      liveRemainingDistanceM:
                                          _navRemainingDistanceM,
                                      liveRemainingEtaSeconds:
                                          _navRemainingEtaS,
                                      music: _musicPlayerVisible
                                          ? _nowPlaying
                                          : null,
                                      onMusicPlayPause: () => unawaited(
                                        NowPlayingMediaService.instance
                                            .playPause(),
                                      ),
                                      onMusicNext: () => unawaited(
                                        NowPlayingMediaService.instance
                                            .skipNext(),
                                      ),
                                      onMusicPrev: () => unawaited(
                                        NowPlayingMediaService.instance
                                            .skipPrevious(),
                                      ),
                                      onMusicSeek: (ms) => unawaited(
                                        NowPlayingMediaService.instance
                                            .seekTo(ms),
                                      ),
                                      onToggleExpanded: () => setState(() {
                                        _navDialogExpanded =
                                            !_navDialogExpanded;
                                        if (_navDialogExpanded) {
                                          _musicAutoCollapsedNav = true;
                                        }
                                      }),
                                      onEndRoute: () =>
                                          unawaited(_closeNavigationTask()),
                                      onDismissSearch: _dismissSearchSuggestions,
                                      onSelectRoute: (i) =>
                                          unawaited(_onNavRouteChipTap(i)),
                                      suggestions: _mapRouteSuggestions,
                                      onPickSuggestion: (name) => unawaited(
                                        _routeToSavedPlaceByName(name),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                ),
              ),

            if (!_mapToolsExpanded)
              Positioned(
                // Справа — не конфликтует с компасом слева.
                top: MediaQuery.paddingOf(context).top +
                    (_telemetryPanelVisible ? 22 : 56),
                right: 12,
                child: MapWeatherChip(carId: widget.car.id),
              ),

            if (_phoneRouteRecordingActive)
              Positioned(
                top: MediaQuery.paddingOf(context).top +
                    (SavedRouteMapPreview.instance.active ? 118 : 78),
                left: 12,
                right: 12,
                child: Center(child: _buildPhoneRouteRecordingBanner()),
              ),

            if (SavedRouteMapPreview.instance.active)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 78,
                left: 12,
                right: 12,
                child: Center(
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(20),
                    color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.96),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.signpost_outlined,
                            size: 18,
                            color: _kSavedRoutePreviewColor,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              SavedRouteMapPreview.instance.title ?? 'Маршрут',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            tooltip: 'Скрыть маршрут',
                            onPressed: () => SavedRouteMapPreview.instance.clear(),
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Панель телематики + трек/период.
            // Для MapKit нет screen-offset от LatLng, поэтому в Yandex-режиме фиксируем панель сверху.
            if (_telemetryPanelVisible)
              Positioned(
                top: currentMapProvider == AppConstants.mapProviderYandex
                    ? yandexTelemetryPanelTop
                    : panelTop,
                left: currentMapProvider == AppConstants.mapProviderYandex
                    ? 16
                    : panelLeft,
                width: panelWidth,
                child: Material(
                  elevation: 10,
                  color: Theme.of(
                    context,
                  ).colorScheme.surface.withOpacity(0.95),
                  borderRadius: BorderRadius.circular(16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: telemetryPanelMaxHeight),
                    child: SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.sensors_outlined, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _telemetryPanelTitle ?? 'Телематика',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: _closeTelemetryPanel,
                                  icon: const Icon(Icons.close),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ..._telemetryPanelBodyWidgets,
                            const SizedBox(height: 12),
                            _buildTrackControlsPanel(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            if (_communityLayerVisible)
              Positioned(
                left: 0,
                top: 120,
                bottom: (hasTrackBar ? 96.0 : 56.0) +
                    MediaQuery.viewPaddingOf(context).bottom,
                child: _buildCommunityCategoryFilterRail(),
              ),

            // Панель «Мои объекты» — отдельный слой над кнопками, с ограничением по экрану.
            if (_listExpanded && !_telemetryPanelVisible)
              Positioned(
                left: 16,
                right: 16,
                bottom: overlayPanelBottom,
                child: _buildMapPlacesPanelOverlay(
                  fabOnRight: fabOnRight,
                  maxWidth: constraints.maxWidth - 32,
                  maxHeight: placesPanelMaxHeight,
                ),
              ),

            if (_carsPickerExpanded && !_telemetryPanelVisible)
              Positioned(
                left: 16,
                right: 16,
                bottom: overlayPanelBottom,
                child: _buildCarsPickerPanel(),
              ),

            // Компактная панель трека — над круглыми кнопками (удобно большим пальцем).
            if (hasTrackBar &&
                !_telemetryPanelVisible &&
                !_listExpanded &&
                !_mapToolsExpanded)
              Positioned(
                left: 12,
                right: 12,
                bottom: fabBottom +
                    composerReserve +
                    _navInfoReserveHeight(constraints.maxHeight) +
                    10,
                child: _NavChromeSizeProbe(
                  onSize: _reportTrackBarHeight,
                  child: _buildBottomTrackBar(),
                ),
              ),

            // Zoom под большим пальцем; на 3D — шарик камеры под ним.
            // На маршруте оба стоят над окном информации; над панелью трека — тоже.
            // При «+» скрываются.
            Positioned(
              right: fabOnRight ? 12 : null,
              left: fabOnRight ? null : 12,
              bottom: fabBottom +
                  composerReserve +
                  _navInfoReserveHeight(constraints.maxHeight) +
                  _trackBarReserveForControls() +
                  10,
              child: _buildThumbCameraControls(
                edgeOnRight: fabOnRight,
                show3d: mapSettings.show3d,
                visible: !_mapToolsExpanded &&
                    !_telemetryPanelVisible &&
                    !_listExpanded &&
                    !_carsPickerExpanded,
              ),
            ),

            // Инструменты меню «+» у края. Orb/zoom здесь не живут.
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              bottom: hideMapFabs
                  ? -( _mapFabColumnHeight + 80)
                  : fabBottom + composerReserve + _kMapFabAboveComposer,
              right: fabOnRight ? 12 : null,
              left: fabOnRight ? null : 12,
              child: IgnorePointer(
                ignoring: hideMapFabs,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  offset: hideMapFabs ? const Offset(0, 0.35) : Offset.zero,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: hideMapFabs ? 0.0 : 1.0,
                    child: _buildMapControlFabRow(edgeOnRight: fabOnRight),
                  ),
                ),
              ),
            ),

            // Компас — 3D (Yandex tilt или Libre reserve), слева под шапкой.
            if (!_telemetryPanelVisible && mapSettings.show3d)
              Positioned(
                left: 12,
                top: _mapCompassTop(context),
                child: IgnorePointer(
                  ignoring: _mapToolsExpanded,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: _mapToolsExpanded ? 0 : 1,
                    child: MapCompassButton(
                      visible: widget.active,
                      bearingOf: () {
                        if (_manualCameraPose) return _manualBearingDeg;
                        if (_usesLibre3d(mapSettings)) {
                          return _cameraBridge.currentBearing?.call() ?? 0;
                        }
                        return _manualBearingDeg;
                      },
                      onResetNorth: () {
                        if (_manualCameraPose) {
                          setState(() => _manualBearingDeg = 0);
                        }
                        if (_usesLibre3d(mapSettings)) {
                          unawaited(
                            _cameraBridge.resetNorth?.call() ??
                                Future.value(),
                          );
                        } else {
                          unawaited(_resetYandexNorth());
                        }
                      },
                    ),
                  ),
                ),
              ),

            // Строка ввода как на главной + история последних мест.
            if (!_telemetryPanelVisible)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_composerFocused &&
                        _destinationHistory.isNotEmpty &&
                        !_mapToolsExpanded)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                        child: Material(
                          color: HubTheme.panelOf(context),
                          borderRadius: BorderRadius.circular(16),
                          elevation: 0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: HubTheme.panelOf(context),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: HubTheme.softShadowOf(context),
                            ),
                            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Последние места',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: HubTheme.textOf(context),
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          unawaited(_clearDestinationHistory()),
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        foregroundColor:
                                            HubTheme.mutedTextOf(context),
                                      ),
                                      child: const Text(
                                        'Очистить',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                for (final e in _destinationHistory.take(8))
                                  ListTile(
                                    dense: true,
                                    visualDensity: VisualDensity.compact,
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      Icons.history_rounded,
                                      size: 20,
                                      color: HubTheme.primary,
                                    ),
                                    title: Text(
                                      e.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: HubTheme.textOf(context),
                                      ),
                                    ),
                                    onTap: () =>
                                        unawaited(_routeToHistoryEntry(e)),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    MapComposerBar(
                      controller: _mapComposerController,
                      focusNode: _mapComposerFocus,
                      toolsExpanded: _mapToolsExpanded,
                      voiceActive: _mapVoiceListening,
                      carName: widget.car.nickname,
                      hintOverride: _routeFromPending != null
                          ? 'Куда ехать от точки?'
                          : null,
                      showFocusCar: _shouldShowReturnToCarFab(
                        mapSettings.show3d,
                      ),
                      onFocusCar: () => unawaited(
                        _focusCameraOnNavGuidance(snapFollow: true),
                      ),
                      onFocusChanged: (focused) {
                        setState(() => _composerFocused = focused);
                        if (focused) unawaited(_loadDestinationHistory());
                      },
                      onToggleTools: () => setState(() {
                        _mapToolsExpanded = !_mapToolsExpanded;
                        if (_mapToolsExpanded) {
                          _listExpanded = false;
                          _carsPickerExpanded = false;
                        }
                      }),
                      onSubmit: () => unawaited(_submitMapComposer()),
                      onVoice: () => unawaited(_onMapComposerVoice()),
                    ),
                  ],
                ),
              ),

            if (freeMapLocked)
              Positioned.fill(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AbsorbPointer(
                        child: ColoredBox(
                          color: Theme.of(context)
                              .colorScheme
                              .surface
                              .withOpacity(0.52),
                        ),
                      ),
                    ),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Material(
                          elevation: 6,
                          borderRadius: BorderRadius.circular(16),
                          color: Theme.of(context).colorScheme.surface,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.sensors_outlined,
                                  size: 40,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Карта доступна с трекером',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Ниже — демо-трек и машина для примера. '
                                  'Реальное местоположение и маршруты строятся по GPS-телематике.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                TextButton(
                                  onPressed: () =>
                                      TrackerBenefitsScreen.open(context),
                                  child: const Text('Подробнее о трекере'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
    );
  }

  Future<void> _loadTrackForPeriod(String period) async {
    if (!mounted) return;
    if (_trackReplayActive) {
      setState(_stopTrackReplay);
      _invalidateYandexMapObjectsCache();
    }

    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token' || api.token == 'test2_token') {
      if (api.token == 'demo_token') {
        final now = DateTime.now().toUtc();
        final from = switch (period) {
          '1h' => now.subtract(const Duration(hours: 1)),
          '24h' => now.subtract(const Duration(hours: 24)),
          '7d' => now.subtract(const Duration(days: 7)),
          _ => now.subtract(const Duration(hours: 1)),
        };
        if (mounted) {
          setState(() {
            _manualTrackFromUtc = from;
            _manualTrackToUtc = now;
          });
        }
        await _applySyntheticDemoTrack(
          rangeFrom: from,
          rangeTo: now,
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Трек доступен только при подключении к серверу'),
        ),
      );
      return;
    }

    // Определяем период: всегда от «сейчас» назад.
    final rangeTo = DateTime.now().toUtc();
    final rangeFrom = switch (period) {
      '1h' => rangeTo.subtract(const Duration(hours: 1)),
      '24h' => rangeTo.subtract(const Duration(hours: 24)),
      '7d' => rangeTo.subtract(const Duration(days: 7)),
      _ => rangeTo.subtract(const Duration(hours: 1)),
    };

    if (mounted) {
      setState(() {
        _manualTrackFromUtc = rangeFrom;
        _manualTrackToUtc = rangeTo;
      });
    }

    // Окна запросов: неделя = 7 суток. Больше не нужно — бэкенд сам
    // сэмплирует, а лишний recursive fetch раньше раздувал трек до OOM.
    final maxPages = switch (period) {
      '1h' => 2,
      '24h' => 4,
      '7d' => 7,
      _ => 4,
    };
    final maxTotal = switch (period) {
      '1h' => 3000,
      '24h' => 3500,
      '7d' => TelemetryTrackLoader.maxTotalPoints,
      _ => 3500,
    };

    try {
      final items = await TelemetryTrackLoader.fetchPoints(
        api: api,
        carId: widget.car.id,
        fromUtc: rangeFrom,
        toUtc: rangeTo,
        pageLimit: 2500,
        maxPages: maxPages,
        maxTotal: maxTotal,
      );
      final trackData = _trackDataFromRawItems(
        items,
        rangeFrom: rangeFrom,
        rangeTo: rangeTo,
      );
      await _appendTrackFromCurrentLocation(
        trackData,
        fallbackTime: rangeTo,
      );

      if (!mounted) return;

      if (kDebugMode) {
        debugPrint(
          'track loaded: carId=${widget.car.id} period=$period rawItems=${items.length} withLatLon=${trackData.length}',
        );
      }

      if (trackData.isEmpty) {
        setState(() {
          _trackPoints = [];
          _trackData = [];
          _telemetryPanelVisible = false;
          _trackSummaryPeriodText = null;
          _trackSummaryPathKm = null;
        });
        unawaited(_prepareMapkitIcons());
        final noPackets = items.isEmpty;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              noPackets
                  ? 'За выбранный период нет точек телеметрии для этого авто. '
                      'Проверьте в админке: трекер привязан к этой машине (car_id) и прибор шлёт данные на сервер.'
                  : 'Пришло ${items.length} записей, но без координат (latitude/longitude пустые). '
                      'В конфигураторе Galileosky включите тег координат в пакет на сервер.',
            ),
          ),
        );
        return;
      }

      final normalized = await _normalizeTrackData(trackData);
      if (normalized.length <= 1) {
        final target = normalized.isNotEmpty
            ? normalized.first
            : trackData.first;
        setState(() {
          _telemetryPanelVisible = false;
          _trackData = normalized;
          _trackPoints = [target.latLng];
          _trackSummaryPeriodText = _formatTrackPeriodRange(rangeFrom, rangeTo);
          _trackSummaryPathKm = 0;
        });
        unawaited(_prepareMapkitIcons());
        await _moveCameraTo(
          target.latLng.latitude,
          target.latLng.longitude,
          zoom: 15,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              items.isEmpty
                  ? 'За выбранный период новых точек не было — показана текущая позиция машины.'
                  : 'За период только одна точка с координатами — линию трека не построить. '
                      'Попробуйте «7 дней» или ослабьте GNSS-фильтр на трекере, чтобы чаще уходили новые координаты.',
            ),
          ),
        );
        return;
      }

      final pathKm = _trackPathLengthKmFromData(normalized);
      setState(() {
        _telemetryPanelVisible = false;
        _trackData = normalized;
        _trackPoints = normalized.map((e) => e.latLng).toList();
        _trackSummaryPeriodText = _formatTrackPeriodRange(rangeFrom, rangeTo);
        _trackSummaryPathKm = pathKm;
      });
      _rebuildTrackReplayTimeline();
      unawaited(_prepareMapkitIcons());

      final bounds = LatLngBounds.fromPoints(_trackPoints);
      final latSpan = (bounds.north - bounds.south).abs();
      final lonSpan = (bounds.east - bounds.west).abs();
      if (latSpan < 0.00001 && lonSpan < 0.00001) {
        await _moveCameraTo(
          _trackPoints.first.latitude,
          _trackPoints.first.longitude,
          zoom: 16,
        );
      } else {
        _runWhenFlutterMapReady(() {
          _mapController.fitCamera(
            CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(32)),
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (_isAuthExpiredError(e)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Сессия истекла. Пожалуйста, войдите заново.'),
          ),
        );
        return;
      }
      if (kDebugMode) {
        debugPrint(
          'loadTrack error: carId=${widget.car.id} period=$period e=$e',
        );
      }
      final msg = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ошибка загрузки трека (carId=${widget.car.id}): $msg'),
        ),
      );
    }
  }

  void _clearTrack() {
    setState(() {
      _stopTrackReplay();
      _trackPoints = [];
      _trackData = [];
      _trackSummaryPeriodText = null;
      _trackSummaryPathKm = null;
      _trackBarMeasuredH = 0;
    });
    unawaited(_prepareMapkitIcons());
  }

  String _formatUtcForUi(DateTime utc) {
    final local = utc.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$dd.$mm ${hh}:$min';
  }

  /// Демо-трек «Ласточки» вокруг центра Москвы (без сервера).
  Future<void> _applySyntheticDemoTrack({
    required DateTime rangeFrom,
    required DateTime rangeTo,
  }) async {
    const baseLat = 55.7558;
    const baseLon = 37.6173;
    final span = rangeTo.difference(rangeFrom);
    final pointsN = span.inHours <= 2
        ? 40
        : (span.inHours <= 30 ? 120 : 280);
    final trackData = <_TrackPointData>[];
    for (var i = 0; i < pointsN; i++) {
      final t = i / (pointsN - 1).clamp(1, pointsN);
      final ang = t * math.pi * 2 * (span.inDays >= 2 ? 3.2 : 1.2);
      final radius = 0.012 + 0.006 * math.sin(t * math.pi * 4);
      final lat = baseLat + math.sin(ang) * radius;
      final lon = baseLon + math.cos(ang) * radius * 1.6;
      final ts = rangeFrom.add(
        Duration(
          milliseconds: (span.inMilliseconds * t).round(),
        ),
      );
      final speed = 15 + 35 * (0.5 + 0.5 * math.sin(ang * 2));
      trackData.add(
        _TrackPointData(
          latLng: latlng.LatLng(lat, lon),
          speed: speed,
          course: (ang * 180 / math.pi) % 360,
          mileage: widget.car.currentMileage - ((1 - t) * 180).round(),
          ignition: true,
          altitude: 145,
          timestamp: ts,
        ),
      );
    }
    if (!mounted) return;
    final pathKm = _trackPathLengthKmFromData(trackData);
    setState(() {
      _stopTrackReplay();
      _telemetryPanelVisible = false;
      _trackData = trackData;
      _trackPoints = trackData.map((e) => e.latLng).toList();
      _trackSummaryPeriodText = _formatTrackPeriodRange(rangeFrom, rangeTo);
      _trackSummaryPathKm = pathKm;
      _carLocationPoint = trackData.last.latLng;
      _markCarTelemetry(widget.car.id);
    });
    _invalidateYandexMapObjectsCache();
    _rebuildTrackReplayTimeline();
    unawaited(_prepareMapkitIcons());
    final bounds = LatLngBounds.fromPoints(_trackPoints);
    final latSpan = (bounds.north - bounds.south).abs();
    final lonSpan = (bounds.east - bounds.west).abs();
    if (latSpan < 0.00001 && lonSpan < 0.00001) {
      await _moveCameraTo(
        _trackPoints.first.latitude,
        _trackPoints.first.longitude,
        zoom: 16,
      );
    } else if (context.read<MapProviderSettings>().mapProvider ==
        AppConstants.mapProviderYandex) {
      final mid = _trackPoints[_trackPoints.length ~/ 2];
      await _moveCameraTo(mid.latitude, mid.longitude, zoom: 12);
    } else {
      _runWhenFlutterMapReady(() {
        _mapController.fitCamera(
          CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(32)),
        );
      });
    }
  }

  bool _isAuthExpiredError(Object e) {
    final msg = e.toString().toLowerCase();
    return msg.contains('401') ||
        (msg.contains('token') &&
            (msg.contains('expired') || msg.contains('invalid'))) ||
        msg.contains('could not validate credentials') ||
        msg.contains('not authenticated') ||
        (msg.contains('токен') && msg.contains('истек')) ||
        (msg.contains('сесс') && msg.contains('истек'));
  }

  bool _isValidTrackCoord(double lat, double lon) {
    return GpsSegmentFilter.isTrustworthyCoord(lat, lon);
  }

  List<_TrackPointData> _trackDataFromRawItems(
    List<Map<String, dynamic>> items, {
    required DateTime rangeFrom,
    required DateTime rangeTo,
  }) {
    final trackData = <_TrackPointData>[];
    double? lastLat;
    double? lastLon;
    for (final raw in items) {
      final m = Map<String, dynamic>.from(raw);
      var coords = TelemetryCoordsUtils.parseLatLon(m);
      var lat = coords.lat;
      var lon = coords.lon;
      if (lat == null || lon == null) {
        if (lastLat != null && lastLon != null) {
          lat = lastLat;
          lon = lastLon;
        } else {
          continue;
        }
      } else if (!_isValidTrackCoord(lat, lon)) {
        continue;
      } else {
        lastLat = lat;
        lastLon = lon;
      }

      final speedRaw = m['speed'];
      final speed = speedRaw is num ? speedRaw.toDouble() : null;

      final courseRaw = m['course'];
      final course = courseRaw is num ? courseRaw.toDouble() : null;

      final mileageRaw = m['mileage'];
      final mileage = mileageRaw is num ? mileageRaw.round() : null;

      final ignitionRaw = m['ignition'];
      bool? ignition;
      if (ignitionRaw is bool) {
        ignition = ignitionRaw;
      } else if (ignitionRaw is num) {
        ignition = ignitionRaw != 0;
      }

      final altitudeRaw = m['altitude'];
      final altitude = altitudeRaw is num ? altitudeRaw.toDouble() : null;

      DateTime? timestamp;
      final tsRaw = m['timestamp'];
      if (tsRaw is String) {
        timestamp = _parseTelemetryTimestampAsUtc(tsRaw);
      }
      if (timestamp != null &&
          (timestamp.isBefore(rangeFrom) || timestamp.isAfter(rangeTo))) {
        continue;
      }

      trackData.add(
        _TrackPointData(
          latLng: latlng.LatLng(lat, lon),
          speed: speed,
          course: course,
          mileage: mileage,
          ignition: ignition,
          altitude: altitude,
          timestamp: timestamp,
        ),
      );
    }
    return trackData;
  }

  Future<void> _appendTrackFromCurrentLocation(
    List<_TrackPointData> trackData, {
    required DateTime fallbackTime,
  }) async {
    DateTime? lastTs;
    for (final p in trackData) {
      final t = p.timestamp;
      if (t == null) continue;
      if (lastTs == null || t.isAfter(lastTs)) lastTs = t;
    }
    // Свежий хвост уже есть — ничего не дописываем.
    if (trackData.isNotEmpty &&
        lastTs != null &&
        fallbackTime.difference(lastTs) <= const Duration(hours: 2)) {
      return;
    }
    // Машина дни/недели без пакетов: не клеим текущую точку к старому треку —
    // иначе роутер «дорисует» фантастическую поездку до сервиса.
    if (lastTs != null &&
        fallbackTime.difference(lastTs) > const Duration(hours: 6)) {
      return;
    }
    // lastTs == null или хвост слегка устарел (2–6 ч) — можно дописать позицию.
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final loc = await TelemetrySnapshotService.fetchLocation(
        api: api,
        carId: widget.car.id,
        force: true,
      );
      final coords = TelemetryCoordsUtils.parseLatLon(
        Map<String, dynamic>.from(loc),
      );
      final lat = coords.lat;
      final lon = coords.lon;
      if (lat == null || lon == null || !_isValidTrackCoord(lat, lon)) return;
      if (trackData.isNotEmpty) {
        final last = trackData.last.latLng;
        if ((last.latitude - lat).abs() < 1e-5 &&
            (last.longitude - lon).abs() < 1e-5) {
          return;
        }
      }
      trackData.add(
        _TrackPointData(
          latLng: latlng.LatLng(lat, lon),
          speed: (loc['speed'] as num?)?.toDouble(),
          course: (loc['course'] as num?)?.toDouble(),
          mileage: (loc['mileage'] as num?)?.round(),
          timestamp: fallbackTime,
        ),
      );
    } catch (_) {}
  }

  List<latlng.LatLng> _normalizeTrackPoints(List<latlng.LatLng> source) {
    if (source.isEmpty) return const [];
    final out = <latlng.LatLng>[];
    double? prevLat;
    double? prevLon;
    for (final p in source) {
      if (!_isValidTrackCoord(p.latitude, p.longitude)) continue;
      if (prevLat != null &&
          prevLon != null &&
          (p.latitude - prevLat).abs() < 1e-9 &&
          (p.longitude - prevLon).abs() < 1e-9) {
        continue;
      }
      out.add(p);
      prevLat = p.latitude;
      prevLon = p.longitude;
    }
    return out;
  }

  Future<List<_TrackPointData>> _normalizeTrackData(
    List<_TrackPointData> source,
  ) async {
    if (source.isEmpty) return const [];

    // Сначала базовая чистка координат / дублей.
    final basic = <_TrackPointData>[];
    double? prevLat;
    double? prevLon;
    for (final p in source) {
      final lat = p.latLng.latitude;
      final lon = p.latLng.longitude;
      if (!_isValidTrackCoord(lat, lon)) continue;
      if (prevLat != null &&
          prevLon != null &&
          (lat - prevLat).abs() < 1e-9 &&
          (lon - prevLon).abs() < 1e-9) {
        continue;
      }
      basic.add(p);
      prevLat = lat;
      prevLon = lon;
    }
    if (basic.isEmpty) return const [];

    // Удаляем прострелы; крупные разрывы достраиваем по дорогам (Yandex Driving).
    // Перед sanitize жёстко режем объём — иначе неделя плотного DTM вешает UI.
    final gpsPts = GpsSegmentFilter.downsampleForDisplay([
      for (final p in basic)
        GpsTrackPoint(
          latitude: p.latLng.latitude,
          longitude: p.latLng.longitude,
          timestamp: p.timestamp,
        ),
    ]);
    var sanitized = GpsSegmentFilter.sanitizeTrackForDisplay(gpsPts);
    if (sanitized.isEmpty) return basic;
    // Роутер только для коротких outage; длинные паузы он же пометит breakBefore.
    if (sanitized.any((p) => p.needsRoadFill || p.breakBefore)) {
      sanitized = await TrackRoadFillService.fillGapsAlongRoads(sanitized);
    }

    // Скорость/курс берём с ближайшей реальной точки по времени/индексу.
    final out = <_TrackPointData>[];
    var realIdx = 0;
    for (final s in sanitized) {
      while (realIdx + 1 < basic.length) {
        final cur = basic[realIdx];
        final next = basic[realIdx + 1];
        final dCur = (cur.latLng.latitude - s.latitude).abs() +
            (cur.latLng.longitude - s.longitude).abs();
        final dNext = (next.latLng.latitude - s.latitude).abs() +
            (next.latLng.longitude - s.longitude).abs();
        if (dNext < dCur) {
          realIdx++;
        } else {
          break;
        }
      }
      final anchor = basic[realIdx.clamp(0, basic.length - 1)];
      out.add(
        _TrackPointData(
          latLng: latlng.LatLng(s.latitude, s.longitude),
          // Synthetic (дорога/линия) — серый, без ложной «скорости 100+».
          speed: s.synthetic ? null : anchor.speed,
          timestamp: s.timestamp ?? anchor.timestamp,
          course: s.synthetic ? null : anchor.course,
          mileage: s.synthetic ? null : anchor.mileage,
          ignition: s.synthetic ? null : anchor.ignition,
          altitude: s.synthetic ? null : anchor.altitude,
          synthetic: s.synthetic,
          breakBefore: s.breakBefore,
        ),
      );
    }
    return out;
  }

  static const double _kSpeedSlowKmh = 60.0;
  static const double _kSpeedOverspeedDefaultKmh = 110.0;

  Color _trackSegmentColor(double? speedKmh) {
    if (_isGrayTrackSpeed(speedKmh)) {
      return const Color(0xFF78909C); // серый для неизвестной скорости / synthetic
    }
    if (speedKmh! <= _kSpeedSlowKmh) {
      return const Color(0xFF1E88E5); // синий
    }
    if (speedKmh <= _kSpeedOverspeedDefaultKmh) {
      return const Color(0xFF43A047); // зелёный
    }
    return const Color(0xFFD32F2F); // красный
  }

  /// Серые участки (synthetic / нет скорости / DTM-мусор): полупрозрачный пунктир.
  static bool _isGrayTrackSpeed(double? speedKmh) {
    if (speedKmh == null || speedKmh.isNaN) return true;
    // DTM: потолок 250 в приёмнике при мусорном байте — не красим как «превышение»
    return speedKmh >= 248 && speedKmh <= 252;
  }

  static const Color _kGrayTrackColor = Color(0x9978909C); // ~40% прозрачности
  static final StrokePattern _kGrayTrackPattern = StrokePattern.dashed(
    segments: const [10.0, 8.0],
  );

  bool _isTrackAbsenceBetween(_TrackPointData a, _TrackPointData b) {
    int? gapSec;
    final ta = a.timestamp;
    final tb = b.timestamp;
    if (ta != null && tb != null) {
      gapSec = tb.difference(ta).inSeconds.abs();
    }
    final lat1 = a.latLng.latitude * math.pi / 180.0;
    final lat2 = b.latLng.latitude * math.pi / 180.0;
    final dLat = (b.latLng.latitude - a.latLng.latitude) * math.pi / 180.0;
    final dLon = (b.latLng.longitude - a.latLng.longitude) * math.pi / 180.0;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final gapKm = 6371.0 * (2 * math.atan2(math.sqrt(h), math.sqrt(1 - h)));
    return GpsSegmentFilter.isAbsenceGap(
      distanceKm: gapKm,
      dtSeconds: gapSec,
    );
  }

  List<Polyline> _backendNavFlutterPolylines() {
    final task = _navTask;
    if (task == null ||
        task.phase != NavigationTaskPhase.ready ||
        task.routes.isEmpty ||
        _navRouteConfirmed) {
      // Во время ведения альты не рисуем — полная линия даёт синий «хвост».
      return const [];
    }
    final out = <Polyline>[];
    for (var i = 0; i < task.routes.length; i++) {
      if (i == task.selectedRouteIndex) continue;
      final geom = task.routes[i].geometry;
      if (geom.length < 2) continue;
      out.add(
        Polyline(
          points: [for (final p in geom) latlng.LatLng(p.lat, p.lon)],
          color: _kNavRouteAltColor.withValues(alpha: 0.85),
          strokeWidth: _kNavRouteAltWidth,
        ),
      );
    }
    // Выбранный маршрут — в подвижном слое (_navFlutterPolylines).
    return out;
  }

  List<Polyline> _buildSpeedColoredTrackPolylines() {
    if (_navRouteActive ||
        _phoneRouteRecordingActive ||
        _trackData.length < 2) {
      return const [];
    }
    final out = <Polyline>[];

    void flush(List<latlng.LatLng> pts, Color color, {required bool dashed}) {
      if (pts.length < 2) return;
      out.add(
        Polyline(
          points: List<latlng.LatLng>.from(pts),
          color: dashed ? _kGrayTrackColor : color,
          strokeWidth: 4,
          pattern: dashed ? _kGrayTrackPattern : const StrokePattern.solid(),
        ),
      );
    }

    var segSpeed = _trackData.first.speed;
    var segDashed = _isGrayTrackSpeed(segSpeed);
    var segColor = _trackSegmentColor(segSpeed);
    var segPoints = <latlng.LatLng>[_trackData.first.latLng];

    for (var i = 1; i < _trackData.length; i++) {
      final p = _trackData[i];
      final prev = _trackData[i - 1];
      // Долгое отсутствие телеметрии — не соединяем хордой/маршрутом.
      if (p.breakBefore || _isTrackAbsenceBetween(prev, p)) {
        flush(segPoints, segColor, dashed: segDashed);
        segSpeed = p.speed;
        segDashed = _isGrayTrackSpeed(segSpeed);
        segColor = _trackSegmentColor(segSpeed);
        segPoints = [p.latLng];
        continue;
      }
      final dashed = _isGrayTrackSpeed(p.speed);
      final c = _trackSegmentColor(p.speed);
      if (dashed == segDashed && c == segColor) {
        segPoints.add(p.latLng);
      } else {
        flush(segPoints, segColor, dashed: segDashed);
        // Пересечение границы цветов: добавляем предыдущую точку.
        segPoints = [_trackData[i - 1].latLng, p.latLng];
        segColor = c;
        segDashed = dashed;
      }
    }

    flush(segPoints, segColor, dashed: segDashed);
    return out;
  }

  List<_TrackPointData> _sampleTrackPointsForTapMarkers(
    List<_TrackPointData> all,
  ) {
    final real = all.where((p) => !p.synthetic).toList();
    if (real.isEmpty) return const [];
    const maxMarkers = 22; // чтобы не перегружать дизайн
    if (real.length <= maxMarkers) return List<_TrackPointData>.from(real);
    final step = (real.length / maxMarkers).ceil().clamp(2, 2000);
    final out = <_TrackPointData>[];
    for (var i = 0; i < real.length; i += step) {
      out.add(real[i]);
    }
    if (out.isNotEmpty && out.last != real.last) {
      out.add(real.last);
    }
    return out;
  }

  /// Подвижные метки (машина/стрелка/«я») — отдельный слой по тику ведения.
  List<Marker> _buildFlutterMapVehicleMarkers(double maxWidth) {
    final layout = BoxConstraints(maxWidth: maxWidth);
    final markers = <Marker>[];

    final replay = _trackReplayActive ? _trackReplayPoint : null;
    final guide = _navRouteActive ? _navGuidanceFix : null;
    final colocated = !_navRouteActive || _navPhoneCarColocated;
    if (replay != null) {
      markers.add(
        Marker(
          key: ValueKey('car_location_${widget.car.id}'),
          point: replay,
          alignment: Alignment.topCenter,
          width: 180,
          height: 72,
          child: _buildFlutterMapCarMarkerChild(layout),
        ),
      );
    } else if (guide != null) {
      final guidePt = latlng.LatLng(guide.lat, guide.lon);
      // На маршруте с позой — стрелка, не аватар «птички» (как на Яндексе).
      final showNavArrow = _navRouteActive && _navMotion.hasPose;
      markers.add(
        Marker(
          key: ValueKey(
            colocated && !showNavArrow
                ? 'car_location_${widget.car.id}'
                : 'nav_owner_guide_${widget.car.id}',
          ),
          point: guidePt,
          alignment: Alignment.topCenter,
          width: 56,
          height: 56,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: colocated
                ? () => _onCarMarkerTap(point: guidePt, carId: widget.car.id)
                : null,
            child: showNavArrow
                ? Transform.rotate(
                    // Стрелка смотрит по курсу движения.
                    angle: _navMotion.bearingDeg * math.pi / 180.0,
                    child: Icon(
                      Icons.navigation_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      size: 36,
                    ),
                  )
                : _buildFlutterMapCarMarkerChild(layout),
          ),
        ),
      );
      // При подтверждённом ведении трекер на карту не рисуем.
      if (!colocated &&
          !_navRouteConfirmed &&
          _trackerFix != null &&
          _trackerFix!.source == PositionSourceKind.tracker) {
        final tf = _trackerFix!;
        final carPt = latlng.LatLng(tf.lat, tf.lon);
        markers.add(
          Marker(
            key: ValueKey('car_location_${widget.car.id}'),
            point: carPt,
            alignment: Alignment.topCenter,
            width: 180,
            height: 72,
            child: GestureDetector(
              onTap: () =>
                  _onCarMarkerTap(point: carPt, carId: widget.car.id),
              child: _buildFlutterMapCarMarkerChild(layout),
            ),
          ),
        );
      }
    } else if (_carLocationPoint != null) {
      final car = _carLocationPoint!;
      markers.add(
        Marker(
          key: ValueKey('car_location_${widget.car.id}'),
          point: car,
          alignment: Alignment.topCenter,
          width: 180,
          height: 72,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _onCarMarkerTap(point: car, carId: widget.car.id),
            child: _buildFlutterMapCarMarkerChild(layout),
          ),
        ),
      );
    }

    final me = _navTask != null ? null : _myLocationPoint;
    if (me != null) {
      markers.add(
        Marker(
          key: const ValueKey('my_location'),
          point: me,
          alignment: Alignment.topCenter,
          width: 180,
          height: 72,
          child: GestureDetector(
            onTap: () => unawaited(_onMyLocationMarkerTap()),
            child: _buildFlutterMapMyLocationMarkerChild(layout),
          ),
        ),
      );
    }
    return markers;
  }

  List<Marker> _buildFlutterMapMarkers(double maxWidth) {
    final markers = <Marker>[];
    final replay = _trackReplayActive ? _trackReplayPoint : null;

    if (replay == null) {
      for (final entry in _overlayCarPoints.entries) {
        if (entry.key == widget.car.id) continue;
        if (!_overlayCarIds.contains(entry.key)) continue;
        final label = _overlayCarLabels[entry.key] ?? 'Авто';
        markers.add(
          Marker(
            key: ValueKey('car_location_overlay_${entry.key}'),
            point: entry.value,
            alignment: Alignment.topCenter,
            width: 180,
            height: 72,
            child: GestureDetector(
              onTap: () => _onCarMarkerTap(point: entry.value, carId: entry.key),
              child: _buildOverlayFlutterMapCarMarker(entry.key, label),
            ),
          ),
        );
      }
    }

    final parkCase = _parkCase;
    if (parkCase != null) {
      markers.add(
        Marker(
          key: const ValueKey('park_case'),
          point: latlng.LatLng(parkCase.lat, parkCase.lon),
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap: () => unawaited(_onParkCaseTap()),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1565C0),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.flag, color: Colors.white, size: 20),
            ),
          ),
        ),
      );
    }

    markers.addAll(_buildCommunityFlutterMarkers());
    markers.addAll(_buildSosFlutterMarkers());
    final navTask = _navTask;
    if (navTask != null && navTask.hasDestination) {
      final destLabel = (navTask.destinationLabel ?? navTask.title).trim();
      final label = destLabel.isEmpty ? 'Цель' : destLabel;
      markers.add(
        Marker(
          key: const ValueKey('nav_destination'),
          point: latlng.LatLng(
            navTask.destinationLat!,
            navTask.destinationLon!,
          ),
          width: 196,
          height: 64,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _kNavDestinationColor,
                  border: Border.all(color: Colors.white, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Container(
                constraints: const BoxConstraints(maxWidth: 180),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: HubTheme.pageBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF232326),
                    fontSize: 10.5,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final originPending = _routeFromPending;
    final originTask = _navTask;
    double? originLat;
    double? originLon;
    if (originPending != null) {
      originLat = originPending.lat;
      originLon = originPending.lon;
    } else if (_navAwaitingPhoneJoin &&
        originTask?.originLat != null &&
        originTask?.originLon != null) {
      originLat = originTask!.originLat;
      originLon = originTask.originLon;
    }
    if (originLat != null && originLon != null) {
      markers.add(
        Marker(
          key: const ValueKey('nav_route_origin'),
          point: latlng.LatLng(originLat, originLon),
          width: 36,
          height: 36,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1565C0),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const Text(
              'А',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),
        ),
      );
    }

    for (final p in _savedPlaces) {
      markers.add(
        Marker(
          key: ValueKey('place_${p.id}'),
          point: latlng.LatLng(p.latitude, p.longitude),
          width: _kSavedPlaceMarkerExtent,
          height: _kSavedPlaceMarkerExtent,
          child: GestureDetector(
            onTap: () => _showSavedPlaceNavSheet(p),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: _kMapCarCircleRadius,
                  height: _kMapCarCircleRadius,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(
                      color: _colorForPlace(p.iconId).withValues(alpha: 0.7),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.18),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _emojiForPlace(p.iconId),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _colorForPlace(p.iconId).withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    _normalizePlaceName(p.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      height: 1.05,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    for (final e in _poiResults.asMap().entries) {
      final r = e.value;
      markers.add(
        Marker(
          key: ValueKey(
            'poi_${e.key}_${r.point.latitude}_${r.point.longitude}',
          ),
          point: r.point,
          width: 40,
          height: 40,
          child: GestureDetector(
            onTap: () => _openExternalMap(
              r.point.latitude,
              r.point.longitude,
              r.name,
            ),
            child: const Icon(Icons.place, color: Colors.green, size: 30),
          ),
        ),
      );
    }
    markers.addAll(_buildTrackTapMarkers());
    return markers;
  }

  List<Marker> _buildTrackTapMarkers() {
    if (_trackData.length < 2) return const [];
    final sampled = _sampleTrackPointsForTapMarkers(_trackData);
    return sampled.asMap().entries.map((e) {
      final idx = e.key;
      final p = e.value;
      final borderColor = _trackSegmentColor(p.speed);
      return Marker(
        key: ValueKey('trk_${p.latLng.latitude}_${p.latLng.longitude}_$idx'),
        point: p.latLng,
        width: _kMapTrackMarkerExtent,
        height: _kMapTrackMarkerExtent,
        alignment: Alignment.center,
        child: GestureDetector(
          onTap: () => _showTrackPointDetails(p),
          child: Container(
            width: _kMapTrackInnerExtent,
            height: _kMapTrackInnerExtent,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.95),
              border: Border.all(
                color: borderColor,
                width: _kMapTrackBorderWidth,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.18),
                  blurRadius: 2,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  void _showTrackPointDetails(_TrackPointData p) {
    final ts = p.timestamp;
    final timeStr = ts != null
        ? _formatTelemetryTimeToLocal(ts.toUtc().toIso8601String())
        : '—';
    final speedStr = p.speed != null
        ? '${p.speed!.toStringAsFixed(1)} км/ч'
        : '—';
    final courseStr = p.course != null
        ? '${p.course!.toStringAsFixed(0)}°'
        : '—';
    final mileageStr = p.mileage != null ? '${p.mileage} км' : '—';

    var ign = p.ignition;
    if (ign == null && p.speed != null && p.speed! > 1.5) {
      ign = true;
    }
    final ignStr = ign == null
        ? 'нет данных'
        : (ign ? 'Включено' : 'Выключено');

    final altitudeStr = p.altitude != null
        ? '${p.altitude!.toStringAsFixed(0)} м'
        : '—';

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Точка трека',
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              _infoRow('Время', timeStr),
              _infoRow('Скорость', speedStr),
              _infoRow('Курс', courseStr),
              _infoRow('Пробег', mileageStr),
              _infoRow('Зажигание', ignStr),
              _infoRow('Высота', altitudeStr),
              _infoRow(
                'Координаты',
                '${p.latLng.latitude.toStringAsFixed(6)}, ${p.latLng.longitude.toStringAsFixed(6)}',
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickManualTrackFrom() async {
    final initialLocal = _manualTrackFromUtc.toLocal();
    final date = await showAppDatePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 90)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDate: DateTime(
        initialLocal.year,
        initialLocal.month,
        initialLocal.day,
      ),
    );
    if (date == null) return;

    final time = await showAppTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: initialLocal.hour,
        minute: initialLocal.minute,
      ),
    );
    if (time == null) return;

    final pickedLocal = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    final pickedUtc = pickedLocal.toUtc();

    setState(() {
      _manualTrackFromUtc = pickedUtc;
      if (_manualTrackFromUtc.isAfter(_manualTrackToUtc)) {
        _manualTrackToUtc = _manualTrackFromUtc;
      }
    });
  }

  Future<void> _pickManualTrackTo() async {
    final initialLocal = _manualTrackToUtc.toLocal();
    final date = await showAppDatePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 90)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDate: DateTime(
        initialLocal.year,
        initialLocal.month,
        initialLocal.day,
      ),
    );
    if (date == null) return;

    final time = await showAppTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: initialLocal.hour,
        minute: initialLocal.minute,
      ),
    );
    if (time == null) return;

    final pickedLocal = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    final pickedUtc = pickedLocal.toUtc();

    setState(() {
      _manualTrackToUtc = pickedUtc;
      if (_manualTrackFromUtc.isAfter(_manualTrackToUtc)) {
        _manualTrackFromUtc = _manualTrackToUtc;
      }
    });
  }

  Future<void> _loadTrackForRange({
    required DateTime fromUtc,
    required DateTime toUtc,
  }) async {
    if (!mounted) return;
    if (_trackReplayActive) {
      setState(_stopTrackReplay);
      _invalidateYandexMapObjectsCache();
    }
    var from = fromUtc;
    var to = toUtc;
    if (from.isAfter(to)) {
      final tmp = from;
      from = to;
      to = tmp;
    }

    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token') {
      await _applySyntheticDemoTrack(rangeFrom: from, rangeTo: to);
      return;
    }
    if (api.token == 'test2_token') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Трек доступен только при подключении к серверу'),
        ),
      );
      return;
    }

    try {
      final items = await TelemetryTrackLoader.fetchPoints(
        api: api,
        carId: widget.car.id,
        fromUtc: from,
        toUtc: to,
        pageLimit: 2500,
        maxPages: 80,
      );
      final trackData = _trackDataFromRawItems(
        items,
        rangeFrom: from,
        rangeTo: to,
      );
      await _appendTrackFromCurrentLocation(
        trackData,
        fallbackTime: to,
      );

      if (!mounted) return;

      if (trackData.isEmpty) {
        setState(() {
          _trackPoints = [];
          _trackData = [];
          _telemetryPanelVisible = false;
          _trackSummaryPeriodText = null;
          _trackSummaryPathKm = null;
        });
        unawaited(_prepareMapkitIcons());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              items.isEmpty
                  ? 'За выбранный диапазон нет точек телеметрии'
                  : 'В выбранном диапазоне пришли записи без координат',
            ),
          ),
        );
        return;
      }

      final normalized = await _normalizeTrackData(trackData);
      if (normalized.length <= 1) {
        final target = normalized.isNotEmpty
            ? normalized.first
            : trackData.first;
        setState(() {
          _telemetryPanelVisible = false;
          _trackData = normalized;
          _trackPoints = [target.latLng];
          _trackSummaryPeriodText = _formatTrackPeriodRange(from, to);
          _trackSummaryPathKm = 0;
        });
        unawaited(_prepareMapkitIcons());
        await _moveCameraTo(
          target.latLng.latitude,
          target.latLng.longitude,
          zoom: 15,
        );
        return;
      }

      final pathKmRange = _trackPathLengthKmFromData(normalized);
      setState(() {
        _telemetryPanelVisible = false;
        _trackData = normalized;
        _trackPoints = normalized.map((e) => e.latLng).toList();
        _trackSummaryPeriodText = _formatTrackPeriodRange(from, to);
        _trackSummaryPathKm = pathKmRange;
      });
      _rebuildTrackReplayTimeline();
      unawaited(_prepareMapkitIcons());
      final bounds = LatLngBounds.fromPoints(_trackPoints);
      final latSpan = (bounds.north - bounds.south).abs();
      final lonSpan = (bounds.east - bounds.west).abs();
      if (latSpan < 0.00001 && lonSpan < 0.00001) {
        await _moveCameraTo(
          _trackPoints.first.latitude,
          _trackPoints.first.longitude,
          zoom: 16,
        );
      } else {
        _runWhenFlutterMapReady(() {
          _mapController.fitCamera(
            CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(32)),
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (_isAuthExpiredError(e)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Сессия истекла. Пожалуйста, войдите заново.'),
          ),
        );
        return;
      }
      final msg = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка загрузки трека: $msg')));
    }
  }

  Widget _buildTrackControlsPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Трек',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  textStyle: const TextStyle(fontSize: 11),
                ),
                onPressed: () => _loadTrackForPeriod('1h'),
                child: const Text('1 ч'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  textStyle: const TextStyle(fontSize: 11),
                ),
                onPressed: () => _loadTrackForPeriod('24h'),
                child: const Text('сутки'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  textStyle: const TextStyle(fontSize: 11),
                ),
                onPressed: () => _loadTrackForPeriod('7d'),
                child: const Text('7 дн'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Выбор вручную (UTC)',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  textStyle: const TextStyle(fontSize: 11),
                ),
                onPressed: _pickManualTrackFrom,
                child: Text(
                  'От: ${_formatUtcForUi(_manualTrackFromUtc)}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  textStyle: const TextStyle(fontSize: 11),
                ),
                onPressed: _pickManualTrackTo,
                child: Text(
                  'До: ${_formatUtcForUi(_manualTrackToUtc)}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => _loadTrackForRange(
            fromUtc: _manualTrackFromUtc,
            toUtc: _manualTrackToUtc,
          ),
          child: const Text('Построить трек'),
        ),
      ],
    );
  }

  /// Заглушка для веб-версии (Chrome)
  Widget _buildPlaceholderBody(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.map_outlined, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text(
            'Яндекс.Карты доступны\nна Android и iOS',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildMapPlacesListPanel() {
    return MapPlacesActionsPanel(
      savedPlaces: _savedPlaces,
      formatPlaceName: _normalizePlaceName,
      onClose: () => setState(() => _listExpanded = false),
      onAddPlace: () {
        final center = _lastMapCenter ?? _carLocationPoint;
        if (center != null) {
          _showAddPlaceDialog(lat: center.latitude, lon: center.longitude);
        } else {
          _showAddPlaceDialog(lat: _kMapDefaultLat, lon: _kMapDefaultLon);
        }
      },
      onPlaceTap: (p) => _showSavedPlaceNavSheet(p),
      onEditPlace: _showEditPlaceDialog,
      onDeletePlace: (p) => unawaited(_deletePlace(p)),
      onRouteToPlace: (p) => unawaited(
        _startBackendRouteTo(
          lat: p.latitude,
          lon: p.longitude,
          label: _normalizePlaceName(p.name),
        ),
      ),
      onFuel: () => _openExternalSearch('АЗС рядом', 'заправки'),
      onSto: () => _openExternalSearch('СТО рядом', 'СТО'),
      onParking: () => _openExternalSearch('парковка рядом', 'парковки'),
    );
  }
}

/// Сообщает фактический Size ребёнка после layout (для зазора orb ↔ панель).
class _NavChromeSizeProbe extends SingleChildRenderObjectWidget {
  const _NavChromeSizeProbe({
    required this.onSize,
    required Widget child,
  }) : super(child: child);

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderNavChromeSizeProbe(onSize);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderNavChromeSizeProbe renderObject,
  ) {
    renderObject.onSize = onSize;
  }
}

class _RenderNavChromeSizeProbe extends RenderProxyBox {
  _RenderNavChromeSizeProbe(this.onSize);

  ValueChanged<Size> onSize;
  Size? _last;

  @override
  void performLayout() {
    super.performLayout();
    final s = size;
    if (_last == s) return;
    _last = s;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      onSize(s);
    });
  }
}
