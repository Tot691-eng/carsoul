import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';
import '../local_store.dart';
import '../map_tiles.dart';
import '../models/community_map_point.dart';
import '../models/saved_place.dart';
import '../services/car_telemetry_motion.dart';
import '../services/phone_route_recorder_web.dart';
import '../session.dart';
import '../ui/car_name_hint.dart';
import '../ui/hub_state_widgets.dart';
import '../ui/hub_theme.dart';
import '../utils/community_map_prefs.dart';
import '../utils/gps_segment_filter.dart';
import '../utils/saved_places_storage.dart';
import '../utils/saved_routes_utils.dart';
import '../utils/telemetry_link.dart';
import '../widgets/hub_voice_wave.dart';
import '../widgets/map_markers.dart';
import '../widgets/map_places_actions_panel.dart';
import '../widgets/free_tier_ui.dart';
import '../widgets/map_telemetry_panel.dart';
import '../widgets/map_weather_chip.dart';
import '../widgets/sos_help_sheet.dart';
import 'app_settings_screen.dart';
import 'cars_screen.dart';
import 'economy_fuel_deals_screen.dart';
import 'nearest_service_stations_screen.dart';
import 'nearest_parking_screen.dart';
import 'routes_screen.dart';
import 'tracker_benefits_screen.dart';
import 'trip_history_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.embedInShell = false,
    this.onBackToHub,
    this.initialTrack,
    this.trackLabel,
    this.initialPlaceIcon,
    this.startRecording = false,
  });

  final bool embedInShell;
  final VoidCallback? onBackToHub;

  /// Реальный трек поездки (из `/telemetry/{id}/track`), без demo.
  final List<LatLng>? initialTrack;
  final String? trackLabel;

  /// `home` / `work` — построить маршрут к сохранённому месту.
  final String? initialPlaceIcon;

  /// Открыть карту и начать foreground-запись трека.
  final bool startRecording;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  final _ask = TextEditingController();
  LatLng _center = const LatLng(55.751244, 37.618423);
  LatLng? _me;
  LatLng? _car;
  bool _loading = true;
  bool _cardOpen = true;
  bool _followMe = false;
  /// Как Android `_mapToolsExpanded`: «+» показывает/скрывает боковые FAB.
  bool _mapToolsExpanded = false;
  bool _musicOpen = false;
  bool _communityOn = false;
  String _provider = MapTiles.yandex;
  String? _geoStatus;
  String? _linkStatus;
  StreamSubscription<Position>? _posSub;
  Timer? _carPoll;
  List<CommunityMapPoint> _communityPoints = const [];
  Set<String> _communityEnabledCategories = {...CommunityMapCategories.allIds};
  List<SavedPlace> _savedPlaces = const [];
  Timer? _communityReloadDebounce;
  List<LatLng> _routeLine = const [];
  LatLng? _trackStart;
  LatLng? _trackEnd;
  String _cardText =
      'Нажми точку на карте или спроси Птичку. Долгое нажатие — метка.';

  /// `car` | `foot` — передаётся в `POST /routing/route` (`profile`).
  static const _routingProfileKey = 'map_routing_profile_v1';
  String _routingProfile = 'car';

  @override
  void initState() {
    super.initState();
    final seed = widget.initialTrack;
    if (seed != null && seed.length >= 2) {
      _routeLine = List<LatLng>.from(seed);
      _trackStart = seed.first;
      _trackEnd = seed.last;
      _center = seed[seed.length ~/ 2];
      _cardOpen = true;
      _cardText = widget.trackLabel?.trim().isNotEmpty == true
          ? widget.trackLabel!.trim()
          : 'Трек поездки · ${seed.length} точек';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final routePrefs = await SharedPreferences.getInstance();
      final prof = routePrefs.getString(_routingProfileKey);
      if (prof == 'foot' && mounted) {
        setState(() => _routingProfile = 'foot');
      }
      _provider = await LocalStore.loadMapProvider();
      final email = _userEmail();
      final prefs = await CommunityMapPrefs.load(email);
      if (mounted) {
        setState(() {
          _communityOn = prefs.layerOn;
          _communityEnabledCategories = prefs.categories;
        });
      }
      if (mounted && _communityOn) {
        unawaited(_loadCommunity());
      }
      if (mounted) setState(() {});
      await _load();
      if (_routeLine.length >= 2) {
        _fitTrack();
      }
      _carPoll = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!mounted) return;
        unawaited(_locateCar(context.read<Session>(), silent: true));
      });
      final icon = widget.initialPlaceIcon?.trim();
      if (icon != null && icon.isNotEmpty) {
        unawaited(_routeToPlaceIcon(icon));
      }
      if (widget.startRecording) {
        unawaited(_beginRecording());
      }
    });
  }

  Future<void> _routeToPlaceIcon(String iconId) async {
    await _loadSavedPlaces();
    if (!mounted) return;
    SavedPlace? place;
    for (final p in _savedPlaces) {
      if (p.iconId == iconId) {
        place = p;
        break;
      }
    }
    if (place == null) {
      final label = iconId == SavedPlaceIcons.home
          ? 'Дом'
          : (iconId == SavedPlaceIcons.work ? 'Работа' : iconId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Точка «$label» не сохранена. Добавьте её в местах на карте.',
          ),
        ),
      );
      return;
    }
    await _routeToSavedPlace(place);
  }

  Future<void> _beginRecording() async {
    final ok = await PhoneRouteRecorderWeb.start();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Нет доступа к геолокации телефона. Запись phone-GPS только при '
                'открытой карте (BROWSER_LIMIT). Геозоны мест — по трекеру '
                'во вкладке (300 м / 180 с).',
          ),
        ),
      );
      return;
    }
    setState(() {
      _cardOpen = true;
      _cardText = 'Запись маршрута… оставьте вкладку открытой';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Запись начата. Фон браузера недоступен — не сворачивайте вкладку.',
        ),
      ),
    );
  }

  Future<void> _toggleRoutingProfile() async {
    final next = _routingProfile == 'car' ? 'foot' : 'car';
    setState(() => _routingProfile = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_routingProfileKey, next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          next == 'foot'
              ? 'Маршрут пешком (profile=foot). Если сервер вернёт ошибку — LIMIT: только car.'
              : 'Маршрут на машине (profile=car).',
        ),
      ),
    );
  }

  List<({double lat, double lon})> _sanitizeTrack(
    List<({double lat, double lon})> track,
  ) =>
      GpsSegmentFilter.filterRouteTrack(track);

  Future<Map<String, dynamic>> _fetchRoute({
    required double fromLat,
    required double fromLon,
    required double toLat,
    required double toLon,
  }) async {
    final api = context.read<Session>().api;
    try {
      return await api.route(
        fromLat: fromLat,
        fromLon: fromLon,
        toLat: toLat,
        toLon: toLon,
        profile: _routingProfile,
      );
    } catch (e) {
      if (_routingProfile == 'foot') {
        setState(() => _routingProfile = 'car');
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_routingProfileKey, 'car');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Пеший профиль недоступен на сервере — переключено на автомобиль (LIMIT).',
              ),
            ),
          );
        }
        return api.route(
          fromLat: fromLat,
          fromLon: fromLon,
          toLat: toLat,
          toLon: toLon,
          profile: 'car',
        );
      }
      rethrow;
    }
  }

  Future<void> _stopRecordingAndSave() async {
    if (!PhoneRouteRecorderWeb.isActive) return;
    var track = await PhoneRouteRecorderWeb.stop();
    track = _sanitizeTrack(track);
    if (!mounted) return;
    if (track.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Мало точек для сохранения')),
      );
      return;
    }
    final pts = [for (final p in track) LatLng(p.lat, p.lon)];
    setState(() {
      _routeLine = pts;
      _trackStart = pts.first;
      _trackEnd = pts.last;
      _cardText = 'Запись остановлена · ${pts.length} точек';
    });
    _fitTrack();
    final session = context.read<Session>();
    final item = SavedRoutesUtils.buildLibraryItem(
      title: 'Запись ${DateTime.now().day}.${DateTime.now().month}',
      track: track,
    );
    final items = await LocalStore.loadRoutes(session.selectedCar?['id']);
    items.insert(0, item);
    await LocalStore.saveRoutes(
      session.selectedCar?['id'],
      SavedRoutesUtils.capKept(items),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Маршрут сохранён: ${item['title']}')),
    );
  }

  Future<void> _persistCommunityPrefs() async {
    await CommunityMapPrefs.save(
      userEmail: _userEmail(),
      layerOn: _communityOn,
      categories: _communityEnabledCategories,
    );
  }

  Future<void> _saveCurrentRouteToLibrary() async {
    if (_routeLine.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Нет маршрута для сохранения')),
      );
      return;
    }
    final titleCtrl = TextEditingController(
      text: (widget.trackLabel ?? '').trim().isEmpty
          ? 'Маршрут'
          : widget.trackLabel!.trim(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Сохранить маршрут'),
        content: TextField(
          controller: titleCtrl,
          decoration: const InputDecoration(labelText: 'Название'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final session = context.read<Session>();
    final carId = session.selectedCar?['id'];
    final track = _sanitizeTrack([
      for (final p in _routeLine) (lat: p.latitude, lon: p.longitude),
    ]);
    final item = SavedRoutesUtils.buildLibraryItem(
      title: titleCtrl.text.trim(),
      track: track,
    );
    final items = await LocalStore.loadRoutes(carId);
    items.insert(0, item);
    await LocalStore.saveRoutes(carId, SavedRoutesUtils.capKept(items));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Сохранено: ${item['title']}')),
    );
  }

  void _fitTrack() {
    final pts = _routeLine;
    if (pts.length < 2) return;
    try {
      _map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(pts),
          padding: const EdgeInsets.all(48),
          maxZoom: 16,
        ),
      );
    } catch (_) {
      try {
        _map.move(_center, 13);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _carPoll?.cancel();
    _communityReloadDebounce?.cancel();
    _ask.dispose();
    super.dispose();
  }

  String get _carLabel {
    final session = context.read<Session>();
    final c = session.selectedCar;
    final name = session.carTitle;
    final plate = (c?['license_plate'] ?? c?['plate'] ?? '').toString().trim();
    if (plate.isEmpty) return name;
    return '$name $plate';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _geoStatus = null;
    });
    final session = context.read<Session>();
    await Future.wait([
      _locatePhone(),
      _locateCar(session),
      _loadSavedPlaces(),
    ]);
    if (!mounted) return;
    setState(() => _loading = false);
    // Если уже показан трек поездки — не перебиваем камеру на авто/я.
    if (_routeLine.length >= 2 && widget.initialTrack != null) {
      _startPositionStream();
      return;
    }
    final target = _car ?? _me ?? _center;
    _center = target;
    try {
      _map.move(target, (_car != null || _me != null) ? 15 : 11);
    } catch (_) {}
    _startPositionStream();
  }

  Future<void> _locatePhone() async {
    try {
      if (!kIsWeb) {
        final enabled = await Geolocator.isLocationServiceEnabled();
        if (!enabled) {
          _geoStatus = 'Службы геолокации выключены';
          return;
        }
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        if (perm == LocationPermission.denied ||
            perm == LocationPermission.deniedForever) {
          _geoStatus = 'Нет доступа к геолокации';
          return;
        }
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      _me = LatLng(pos.latitude, pos.longitude);
      _geoStatus = null;
    } on TimeoutException {
      _geoStatus = 'Таймаут GPS — нажми «я» ещё раз';
    } catch (e) {
      final msg = '$e';
      if (msg.toLowerCase().contains('denied')) {
        _geoStatus =
            'Геолокация запрещена. Safari: Настройки → Геопозиция';
      } else {
        _geoStatus = 'Не удалось получить GPS';
      }
    }
  }

  Future<void> _locateCar(Session session, {bool silent = false}) async {
    final carId = session.selectedCar?['id'];
    if (carId == null) {
      if (!silent) _linkStatus = 'авто не выбрано';
      return;
    }
    final id = carId is int ? carId : int.tryParse('$carId');
    if (id == null) return;
    final loc = await session.api.carLocation(id);
    final sensors = await session.api.carSensors(id);
    final (lat, lon) = ApiClient.parseLatLon(loc);
    final pointAt = TelemetryLink.parsePointTime(loc?['timestamp']) ??
        TelemetryLink.parsePointTime(sensors?['timestamp']);
    await CarTelemetryMotion.ingest(
      carId: id,
      location: loc,
      sensors: sensors,
    );
    final linkLine = await CarTelemetryMotion.mapLinkLine(
      carId: id,
      pointAt: pointAt,
    );
    if (!mounted) return;
    if (lat != null && lon != null) {
      final next = LatLng(lat, lon);
      setState(() {
        _car = next;
        // Даже с координатами: если точка старше 45 мин — «нет связи N».
        _linkStatus =
            TelemetryLink.classify(pointAt, now: DateTime.now()) ==
                    TelemetryLinkKind.fresh
                ? null
                : linkLine;
      });
    } else if (!silent) {
      setState(() => _linkStatus = linkLine);
    }
  }

  void _startPositionStream() {
    _posSub?.cancel();
    _posSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 6,
      ),
    ).listen(
      (pos) {
        if (!mounted) return;
        final next = LatLng(pos.latitude, pos.longitude);
        setState(() {
          _me = next;
          _geoStatus = null;
        });
        if (_followMe) {
          try {
            _map.move(next, _map.camera.zoom < 13 ? 15 : _map.camera.zoom);
          } catch (_) {}
        }
      },
      onError: (_) {},
    );
  }

  Future<void> _setProvider(String id) async {
    setState(() => _provider = id);
    await LocalStore.saveMapProvider(id);
  }

  void _toggleMapTools() {
    setState(() {
      _mapToolsExpanded = !_mapToolsExpanded;
      if (_mapToolsExpanded) {
        _cardOpen = false;
      }
    });
  }

  void _sheet(String title, List<Widget> children) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: HubTheme.primary,
                ),
              ),
              const SizedBox(height: 10),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  String _userEmail() {
    final me = context.read<Session>().me;
    return (me?['email'] ?? me?['username'] ?? '').toString();
  }

  String _normalizePlaceName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return trimmed;
    return trimmed.length <= 10 ? trimmed : trimmed.substring(0, 10);
  }

  Future<void> _loadSavedPlaces() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final places = await SavedPlacesStorage.load(
      prefs: prefs,
      userEmail: _userEmail(),
      carId: context.read<Session>().selectedCarId,
    );
    if (!mounted) return;
    setState(() => _savedPlaces = places);
  }

  Future<void> _saveSavedPlaces() async {
    final prefs = await SharedPreferences.getInstance();
    await SavedPlacesStorage.save(
      prefs: prefs,
      userEmail: _userEmail(),
      places: _savedPlaces,
    );
  }

  Future<void> _openMyObjects() async {
    await _loadSavedPlaces();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return SafeArea(
          child: MapPlacesActionsPanel(
            savedPlaces: _savedPlaces,
            formatPlaceName: _normalizePlaceName,
            onClose: () => Navigator.pop(ctx),
            onAddPlace: () {
              Navigator.pop(ctx);
              final c = _map.camera.center;
              _showAddPlaceDialog(lat: c.latitude, lon: c.longitude);
            },
            onPlaceTap: (p) {
              Navigator.pop(ctx);
              _focusSavedPlace(p);
            },
            onEditPlace: (p) {
              Navigator.pop(ctx);
              _showEditPlaceDialog(p);
            },
            onDeletePlace: (p) {
              Navigator.pop(ctx);
              unawaited(_deletePlace(p));
            },
            onRouteToPlace: (p) {
              Navigator.pop(ctx);
              unawaited(_routeToSavedPlace(p));
            },
            onFuel: () {
              Navigator.pop(ctx);
              final car = context.read<Session>().selectedCar ??
                  <String, dynamic>{'nickname': 'авто'};
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EconomyFuelDealsScreen(car: car),
                ),
              );
            },
            onSto: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const NearestServiceStationsScreen(),
                ),
              );
            },
            onParking: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const NearestParkingScreen(),
                ),
              );
            },
            onOpenRoutes: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RoutesScreen()),
              );
            },
          ),
        );
      },
    );
  }

  void _focusSavedPlace(SavedPlace place) {
    final point = LatLng(place.latitude, place.longitude);
    setState(() {
      _center = point;
      _cardOpen = true;
      _cardText = 'Место: ${_normalizePlaceName(place.name)}';
      _followMe = false;
    });
    try {
      _map.move(point, 15);
    } catch (_) {}
  }

  Future<void> _routeToSavedPlace(SavedPlace place) async {
    final origin = _me ?? _car ?? _center;
    final dest = LatLng(place.latitude, place.longitude);
    final label = _normalizePlaceName(place.name);
    setState(() {
      _cardOpen = true;
      _cardText = 'Строю маршрут: $label…';
    });
    try {
      final route = await _fetchRoute(
        fromLat: origin.latitude,
        fromLon: origin.longitude,
        toLat: place.latitude,
        toLon: place.longitude,
      );
      final pts = <LatLng>[];
      final routes = route['routes'];
      if (routes is List && routes.isNotEmpty && routes.first is Map) {
        final geom = (routes.first as Map)['geometry'] ??
            (routes.first as Map)['points'];
        if (geom is List) {
          for (final g in geom) {
            if (g is Map) {
              final glat = g['lat'] ?? g['latitude'];
              final glon = g['lon'] ?? g['longitude'] ?? g['lng'];
              final a = glat is num
                  ? glat.toDouble()
                  : double.tryParse('$glat');
              final b = glon is num
                  ? glon.toDouble()
                  : double.tryParse('$glon');
              if (a != null && b != null) pts.add(LatLng(a, b));
            } else if (g is List && g.length >= 2) {
              final a = g[0] is num ? (g[0] as num).toDouble() : null;
              final b = g[1] is num ? (g[1] as num).toDouble() : null;
              if (a != null && b != null) {
                if (a.abs() <= 90 && b.abs() <= 180) {
                  pts.add(LatLng(a, b));
                } else {
                  pts.add(LatLng(b, a));
                }
              }
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _routeLine = pts.isEmpty ? [origin, dest] : pts;
        _trackStart = _routeLine.first;
        _trackEnd = _routeLine.last;
        _center = dest;
        _cardText = 'Маршрут: $label';
        _followMe = false;
      });
      try {
        _map.move(dest, 14);
      } catch (_) {}
    } catch (e) {
      if (!mounted) return;
      setState(() => _cardText = 'Не удалось построить маршрут: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Маршрут недоступен: $e')),
      );
    }
  }

  void _showAddPlaceDialog({required double lat, required double lon}) {
    var name = '';
    var selectedIconId = SavedPlaceIcons.other;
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
                      maxLength: 12,
                      decoration: const InputDecoration(
                        labelText: 'Название',
                        hintText: 'Дом, работа...',
                      ),
                      onChanged: (v) => name = v,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Иконка',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final e in SavedPlaceIcons.list)
                          ChoiceChip(
                            label: Icon(
                              SavedPlaceIcons.iconData(e['id']!),
                              size: 22,
                            ),
                            selected: selectedIconId == e['id'],
                            onSelected: (_) => setDialogState(
                              () => selectedIconId = e['id']!,
                            ),
                          ),
                      ],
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
                    setState(() => _savedPlaces = [..._savedPlaces, place]);
                    await _saveSavedPlaces();
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    if (!mounted) return;
                    _focusSavedPlace(place);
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

  void _showEditPlaceDialog(SavedPlace place) {
    final nameController = TextEditingController(text: place.name);
    var selectedIconId = place.iconId;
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
                      controller: nameController,
                      maxLength: 12,
                      decoration: const InputDecoration(
                        labelText: 'Название',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Иконка',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final e in SavedPlaceIcons.list)
                          ChoiceChip(
                            label: Icon(
                              SavedPlaceIcons.iconData(e['id']!),
                              size: 22,
                            ),
                            selected: selectedIconId == e['id'],
                            onSelected: (_) => setDialogState(
                              () => selectedIconId = e['id']!,
                            ),
                          ),
                      ],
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
                        const SnackBar(
                          content: Text('Введите название места'),
                        ),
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
                    setState(() {
                      _savedPlaces = [
                        for (final p in _savedPlaces)
                          if (p.id == place.id) updated else p,
                      ];
                    });
                    await _saveSavedPlaces();
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(nameController.dispose);
  }

  Future<void> _deletePlace(SavedPlace place) async {
    setState(() {
      _savedPlaces = _savedPlaces.where((p) => p.id != place.id).toList();
    });
    await _saveSavedPlaces();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Удалено: ${_normalizePlaceName(place.name)}'),
      ),
    );
  }

  void _showSavedPlaceNavSheet(SavedPlace place) {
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
              leading: const Icon(Icons.center_focus_strong_outlined),
              title: const Text('Показать на карте'),
              onTap: () {
                Navigator.pop(ctx);
                _focusSavedPlace(place);
              },
            ),
            ListTile(
              leading: const Icon(Icons.directions_car_outlined),
              title: const Text('Построить маршрут'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(_routeToSavedPlace(place));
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

  void _showLongPressPlaceSheet(LatLng point) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.bookmark_add_outlined),
              title: const Text('Личная точка'),
              subtitle: const Text('Только для вас'),
              onTap: () {
                Navigator.pop(ctx);
                _showAddPlaceDialog(
                  lat: point.latitude,
                  lon: point.longitude,
                );
              },
            ),
            if (_communityOn)
              ListTile(
                leading: const Icon(Icons.groups),
                title: const Text('Общественная точка'),
                subtitle: const Text('Для всех пользователей'),
                onTap: () {
                  Navigator.pop(ctx);
                  unawaited(
                    _showAddCommunityPointDialog(
                      lat: point.latitude,
                      lon: point.longitude,
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openTrackPanel() {
    _sheet(
      'Построить трек',
      [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.history, color: HubTheme.primary),
          title: const Text('История поездок'),
          subtitle: const Text('Треки с телефона и трекера'),
          onTap: () {
            Navigator.pop(context);
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TripHistoryScreen()),
            );
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.gps_fixed_outlined, color: HubTheme.primary),
          title: const Text('Возможности с трекером'),
          subtitle: const Text('Что даёт телематика после подключения'),
          onTap: () {
            Navigator.pop(context);
            TrackerBenefitsScreen.open(context);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.timeline, color: HubTheme.primary),
          title: const Text('Трек за сегодня'),
          subtitle: Text(
            _car == null
                ? 'Нужны координаты авто'
                : 'Авто: ${_car!.latitude.toStringAsFixed(4)}, '
                    '${_car!.longitude.toStringAsFixed(4)}',
          ),
          onTap: () {
            Navigator.pop(context);
            unawaited(_focusCar());
          },
        ),
      ],
    );
  }

  List<CommunityMapPoint> get _filteredCommunityPoints =>
      CommunityMapCategories.filter(
        _communityPoints,
        _communityEnabledCategories,
      );

  /// Как Android `_scheduleCommunityReload`: debounce после жеста карты.
  void _scheduleCommunityReload() {
    _communityReloadDebounce?.cancel();
    _communityReloadDebounce = Timer(const Duration(milliseconds: 600), () {
      if (!mounted || !_communityOn) return;
      unawaited(_loadCommunity());
    });
  }

  Widget _buildCommunityCategoryFilterRail() {
    final allIds = CommunityMapCategories.list.map((e) => e['id']!).toList();
    final allOn = _communityEnabledCategories.length >= allIds.length;
    final muted = HubTheme.mutedTextOf(context);
    return Material(
      elevation: 3,
      color: Colors.white.withValues(alpha: 0.94),
      borderRadius: const BorderRadius.only(
        topRight: Radius.circular(12),
        bottomRight: Radius.circular(12),
      ),
      child: SizedBox(
        width: 46,
        child: Column(
          children: [
            Tooltip(
              message: allOn ? 'Скрыть все' : 'Показать все',
              child: InkWell(
                onTap: () {
                  setState(() {
                    if (allOn) {
                      _communityEnabledCategories = {};
                    } else {
                      _communityEnabledCategories = {
                        ...CommunityMapCategories.allIds,
                      };
                    }
                  });
                  unawaited(_persistCommunityPrefs());
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Icon(
                    allOn ? Icons.layers_clear : Icons.layers,
                    size: 20,
                    color: HubTheme.primary,
                  ),
                ),
              ),
            ),
            Container(height: 1, color: HubTheme.hairlineOf(context)),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: CommunityMapCategories.list.length,
                itemBuilder: (context, index) {
                  final e = CommunityMapCategories.list[index];
                  final id = e['id']!;
                  final on = _communityEnabledCategories.contains(id);
                  return Tooltip(
                    message: e['label']!,
                    preferBelow: false,
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          final next = {..._communityEnabledCategories};
                          if (on) {
                            next.remove(id);
                          } else {
                            next.add(id);
                          }
                          _communityEnabledCategories = next;
                        });
                        unawaited(_persistCommunityPrefs());
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Center(
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: on
                                  ? HubTheme.primary.withValues(alpha: 0.12)
                                  : Colors.transparent,
                              border: Border.all(
                                color: on
                                    ? HubTheme.primary
                                    : muted.withValues(alpha: 0.35),
                                width: on ? 2 : 1,
                              ),
                            ),
                            child: Icon(
                              CommunityMapCategories.iconFor(id),
                              size: 17,
                              color: on ? HubTheme.primary : muted,
                            ),
                          ),
                        ),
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

  Future<void> _loadCommunity() async {
    final origin = _me ?? _car ?? _center;
    final session = context.read<Session>();
    final points = await session.api.communityMapPoints(
      lat: origin.latitude,
      lon: origin.longitude,
      radiusKm: 45,
    );
    final parsed = <CommunityMapPoint>[];
    for (final p in points) {
      final item = CommunityMapPoint.tryParse(p);
      if (item != null) parsed.add(item);
    }
    if (!mounted) return;
    final shown = CommunityMapCategories.filter(
      parsed,
      _communityEnabledCategories,
    );
    setState(() {
      _communityPoints = parsed;
      _cardText = parsed.isEmpty
          ? 'Слой сообщества: точек рядом нет'
          : 'Слой сообщества: ${shown.length} из ${parsed.length}';
      _cardOpen = true;
    });
  }

  Future<void> _showCommunityVoteDialog(CommunityMapPoint point) async {
    final trustHint = point.isRed
        ? 'Подтвердили несколько человек'
        : 'Подтвердил один человек';
    final choice = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          point.displayTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        content: Text(
          'Объект всё ещё на этом месте?\n$trustHint',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Нет'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Да'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final api = context.read<Session>().api;
    try {
      final res = await api.voteCommunityMapPoint(
        pointId: point.id,
        exists: choice,
      );
      if (res['status'] == 'hidden') {
        setState(() {
          _communityPoints =
              _communityPoints.where((p) => p.id != point.id).toList();
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Метка снята по голосам пользователей'),
            ),
          );
        }
      } else {
        await _loadCommunity();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Не удалось отправить голос: ${e.message}'),
            duration: const Duration(seconds: 6),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Не удалось отправить голос: $e'),
            duration: const Duration(seconds: 6),
          ),
        );
      }
    }
  }

  Future<void> _showAddCommunityPointDialog({
    required double lat,
    required double lon,
  }) async {
    final api = context.read<Session>().api;
    final token = api.accessToken;
    if (token == null ||
        token.isEmpty ||
        token == 'demo_token' ||
        token == 'test2_token') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Добавление меток — только с серверным входом'),
        ),
      );
      return;
    }

    var quotaUsed = 0;
    var quotaLimit = 100;
    try {
      final q = await api.communityMapQuota();
      quotaUsed = (q['used'] as num?)?.toInt() ?? 0;
      quotaLimit = (q['limit'] as num?)?.toInt() ?? 100;
    } catch (_) {}
    if (!mounted) return;

    var selectedCategory = CommunityMapCategories.pothole;
    final customTitleCtrl = TextEditingController();
    final atLimit = quotaUsed >= quotaLimit;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Общая метка для всех'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Увидели на дороге — отметьте. Другие пользователи подтвердят.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ваши активные метки: $quotaUsed / $quotaLimit'
                  '${atLimit ? ' (лимит). Слот освободится, когда подтвердят, что объекта больше нет.' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: atLimit
                        ? Colors.orange.shade800
                        : HubTheme.mutedTextOf(context),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey(selectedCategory),
                  initialValue: selectedCategory,
                  decoration: const InputDecoration(labelText: 'Тип'),
                  items: CommunityMapCategories.list
                      .map(
                        (e) => DropdownMenuItem(
                          value: e['id'],
                          child: Row(
                            children: [
                              Icon(
                                CommunityMapCategories.iconFor(e['id']!),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Flexible(child: Text(e['label']!)),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: atLimit
                      ? null
                      : (v) {
                          if (v != null) {
                            setLocal(() => selectedCategory = v);
                          }
                        },
                ),
                if (selectedCategory == CommunityMapCategories.custom) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: customTitleCtrl,
                    enabled: !atLimit,
                    decoration: const InputDecoration(
                      labelText: 'Название',
                      hintText: 'Например: Узкий проезд',
                    ),
                    maxLength: 60,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: atLimit
                  ? null
                  : () async {
                      Navigator.pop(ctx);
                      try {
                        await api.createCommunityMapPoint(
                          category: selectedCategory,
                          latitude: lat,
                          longitude: lon,
                          title: selectedCategory ==
                                  CommunityMapCategories.custom
                              ? customTitleCtrl.text
                              : null,
                        );
                        if (!mounted) return;
                        if (!_communityOn) {
                          setState(() => _communityOn = true);
                        }
                        await _loadCommunity();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Метка добавлена (жёлтая — ждёт подтверждений)',
                              ),
                            ),
                          );
                        }
                      } on ApiException catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Ошибка: ${e.message}')),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Ошибка: $e')),
                          );
                        }
                      }
                    },
              child: const Text('Добавить'),
            ),
          ],
        ),
      ),
    ).whenComplete(customTitleCtrl.dispose);
  }

  void _openCommunity() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            void bump(VoidCallback fn) {
              setState(fn);
              setSheet(() {});
            }

            final shown = CommunityMapCategories.filter(
              _communityPoints,
              _communityEnabledCategories,
            );
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Общие объекты',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          color: HubTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _communityOn,
                        activeThumbColor: HubTheme.primary,
                        title: const Text('Показывать слой сообщества'),
                        subtitle:
                            const Text('Точки других водителей Car Soul'),
                        onChanged: (v) {
                          bump(() {
                            _communityOn = v;
                            if (v && _communityEnabledCategories.isEmpty) {
                              _communityEnabledCategories = {
                                ...CommunityMapCategories.allIds,
                              };
                            }
                          });
                          unawaited(_persistCommunityPrefs());
                          if (v) unawaited(_loadCommunity());
                        },
                      ),
                      Text(
                        _communityOn
                            ? (_communityPoints.isEmpty
                                ? 'Слой включён. Загружаю /community-map…'
                                : 'Показано: ${shown.length} из '
                                    '${_communityPoints.length}')
                            : 'Слой выключен.',
                        style: TextStyle(
                          color: HubTheme.mutedTextOf(context),
                        ),
                      ),
                      if (_communityOn) ...[
                        const SizedBox(height: 8),
                        FilledButton.tonalIcon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            unawaited(
                              _showAddCommunityPointDialog(
                                lat: _center.latitude,
                                lon: _center.longitude,
                              ),
                            );
                          },
                          icon: const Icon(Icons.add_location_alt_outlined),
                          label: const Text('Добавить метку в центре карты'),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Или долгий тап по карте — создать метку в точке',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: HubTheme.mutedTextOf(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            TextButton(
                              onPressed: () {
                                bump(() {
                                  _communityEnabledCategories = {
                                    ...CommunityMapCategories.allIds,
                                  };
                                });
                                unawaited(_persistCommunityPrefs());
                              },
                              child: const Text('Все'),
                            ),
                            TextButton(
                              onPressed: () {
                                bump(() => _communityEnabledCategories = {});
                                unawaited(_persistCommunityPrefs());
                              },
                              child: const Text('Скрыть'),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () {
                                Navigator.pop(ctx);
                                unawaited(_loadCommunity());
                              },
                              child: const Text('Обновить'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Категории (клиентский фильтр, без смены API)',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: HubTheme.mutedTextOf(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final e in CommunityMapCategories.list)
                              FilterChip(
                                avatar: Icon(
                                  CommunityMapCategories.iconFor(e['id']!),
                                  size: 16,
                                ),
                                label: Text(e['label']!),
                                selected: _communityEnabledCategories
                                    .contains(e['id']),
                                onSelected: (sel) {
                                  bump(() {
                                    final next = {
                                      ..._communityEnabledCategories,
                                    };
                                    if (sel) {
                                      next.add(e['id']!);
                                    } else {
                                      next.remove(e['id']);
                                    }
                                    _communityEnabledCategories = next;
                                  });
                                  unawaited(_persistCommunityPrefs());
                                },
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    unawaited(_persistCommunityPrefs());
    if (_communityOn) unawaited(_loadCommunity());
  }

  Future<void> _openTelemetryPanel() async {
    final session = context.read<Session>();
    if (FreeTierUi.isFreeMe(session.me)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Телематика трекера на Free ограничена — смотрите возможности трекера',
          ),
        ),
      );
      if (!mounted) return;
      await TrackerBenefitsScreen.open(context);
      return;
    }
    final raw = session.selectedCar?['id'];
    final id = raw is int ? raw : int.tryParse('$raw');
    if (id == null || id <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Выберите автомобиль для телематики')),
      );
      return;
    }
    await MapTelemetryPanel.open(context, carId: id);
  }

  Future<void> _openSos() async {
    final session = context.read<Session>();
    final p = _me ?? _car;
    final coords = p == null
        ? null
        : '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
    await showSosHelpSheet(
      context: context,
      vehicleLabel: session.carTitle,
      coordsLine: coords,
      onServerSos: (message) async {
        final point = _me ?? _car;
        if (point == null) {
          throw Exception('Нет координат для SOS');
        }
        await session.api.postSos(
          latitude: point.latitude,
          longitude: point.longitude,
          message: message ?? 'SOS с карты Web',
          carId: session.selectedCarId,
        );
        if (!mounted) return;
        setState(() {
          _cardOpen = true;
          _cardText =
              'SOS отправлен: ${point.latitude.toStringAsFixed(5)}, '
              '${point.longitude.toStringAsFixed(5)}';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('SOS отправлен на сервер')),
        );
      },
    );
  }

  Future<void> _askBird(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    setState(() {
      _cardOpen = true;
      _cardText = 'Ищу: $q…';
      _ask.clear();
    });
    final session = context.read<Session>();
    final origin = _me ?? _car ?? _center;
    try {
      final places = await session.api.geocodeSearch(
        q,
        lat: origin.latitude,
        lon: origin.longitude,
      );
      if (places.isNotEmpty) {
        final first = places.first;
        final (lat, lon) = ApiClient.parseLatLon(first);
        final title = (first['title'] ??
                first['name'] ??
                first['address'] ??
                q)
            .toString();
        if (lat != null && lon != null) {
          final dest = LatLng(lat, lon);
          try {
            final route = await _fetchRoute(
              fromLat: origin.latitude,
              fromLon: origin.longitude,
              toLat: lat,
              toLon: lon,
            );
            final pts = <LatLng>[];
            final routes = route['routes'];
            if (routes is List && routes.isNotEmpty && routes.first is Map) {
              final geom = (routes.first as Map)['geometry'] ??
                  (routes.first as Map)['points'];
              if (geom is List) {
                for (final g in geom) {
                  if (g is Map) {
                    final glat = g['lat'] ?? g['latitude'];
                    final glon = g['lon'] ?? g['longitude'] ?? g['lng'];
                    final a = glat is num
                        ? glat.toDouble()
                        : double.tryParse('$glat');
                    final b = glon is num
                        ? glon.toDouble()
                        : double.tryParse('$glon');
                    if (a != null && b != null) pts.add(LatLng(a, b));
                  } else if (g is List && g.length >= 2) {
                    final a = g[0] is num ? (g[0] as num).toDouble() : null;
                    final b = g[1] is num ? (g[1] as num).toDouble() : null;
                    // GeoJSON часто [lon, lat]
                    if (a != null && b != null) {
                      if (a.abs() <= 90 && b.abs() <= 180) {
                        pts.add(LatLng(a, b));
                      } else {
                        pts.add(LatLng(b, a));
                      }
                    }
                  }
                }
              }
            }
            if (!mounted) return;
            setState(() {
              _routeLine = pts.isEmpty ? [origin, dest] : pts;
              _trackStart = _routeLine.first;
              _trackEnd = _routeLine.last;
              _cardText = 'Маршрут: $title';
              _center = dest;
            });
            try {
              _map.move(dest, 14);
            } catch (_) {}
            return;
          } catch (_) {
            if (!mounted) return;
            setState(() {
              _center = dest;
              _cardText = 'Нашла точку: $title (маршрут недоступен)';
            });
            try {
              _map.move(dest, 15);
            } catch (_) {}
            return;
          }
        }
      }
      final reply = await session.api.chat(
        q,
        carInfo: session.selectedCar,
      );
      if (!mounted) return;
      setState(() => _cardText = reply);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _cardText = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cardText = 'Не удалось: $e');
    }
  }

  void _openMusic() {
    setState(() => _musicOpen = !_musicOpen);
  }

  void _back() {
    if (widget.onBackToHub != null) {
      widget.onBackToHub!();
      return;
    }
    Navigator.of(context).maybePop();
  }

  Future<void> _focusMe() async {
    setState(() {
      _followMe = true;
      _loading = true;
    });
    await _locatePhone();
    if (!mounted) return;
    setState(() => _loading = false);
    if (_me != null) {
      try {
        _map.move(_me!, 16);
      } catch (_) {}
      _startPositionStream();
    }
  }

  Future<void> _focusCar() async {
    setState(() => _followMe = false);
    await _locateCar(context.read<Session>());
    if (_car != null) {
      try {
        _map.move(_car!, 16);
      } catch (_) {}
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Координаты авто пока недоступны')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final name = session.carTitle;
    final markers = <Marker>[
      if (_me != null)
        Marker(
          point: _me!,
          width: 88,
          height: 72,
          alignment: Alignment.center,
          child: const MapMeMarker(),
        ),
      if (_car != null)
        Marker(
          point: _car!,
          width: 160,
          height: 78,
          alignment: Alignment.center,
          child: MapCarMarker(label: _carLabel),
        ),
      if (_trackStart != null)
        Marker(
          point: _trackStart!,
          width: 36,
          height: 36,
          alignment: Alignment.center,
          child: _EndpointDot(
            color: const Color(0xFF2E7D32),
            label: 'А',
          ),
        ),
      if (_trackEnd != null &&
          (_trackStart == null ||
              _trackEnd!.latitude != _trackStart!.latitude ||
              _trackEnd!.longitude != _trackStart!.longitude))
        Marker(
          point: _trackEnd!,
          width: 36,
          height: 36,
          alignment: Alignment.center,
          child: _EndpointDot(
            color: HubTheme.primary,
            label: 'Б',
          ),
        ),
      if (_communityOn)
        for (final p in _filteredCommunityPoints)
          Marker(
            point: LatLng(p.lat, p.lon),
            width: 40,
            height: 40,
            alignment: Alignment.center,
            child: GestureDetector(
              onTap: () => unawaited(_showCommunityVoteDialog(p)),
              child: Tooltip(
                message: p.displayTitle,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: p.isRed
                          ? const Color(0xFFD32F2F)
                          : const Color(0xFFFFC107),
                      width: 3,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Icon(
                    CommunityMapCategories.iconFor(p.category),
                    size: 18,
                    color: HubTheme.primary,
                  ),
                ),
              ),
            ),
          ),
      for (final sp in _savedPlaces)
        Marker(
          point: LatLng(sp.latitude, sp.longitude),
          width: 44,
          height: 44,
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () => _showSavedPlaceNavSheet(sp),
            child: Tooltip(
              message: _normalizePlaceName(sp.name),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: HubTheme.primary, width: 2.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Icon(
                  SavedPlaceIcons.iconData(sp.iconId),
                  size: 20,
                  color: HubTheme.primary,
                ),
              ),
            ),
          ),
        ),
    ];

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.panelOf(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: HubTheme.textOf(context),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _back,
        ),
        title: const Text(
          'Карта',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          Builder(
            builder: (ctx) {
              final id = ctx.watch<Session>().selectedCarId;
              if (id == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: MapWeatherChip(carId: id),
              );
            },
          ),
          if (PhoneRouteRecorderWeb.isActive)
            IconButton(
              tooltip: 'Остановить запись',
              icon: const Icon(Icons.stop_circle_outlined, color: Colors.redAccent),
              onPressed: () => unawaited(_stopRecordingAndSave()),
            ),
          IconButton(
            tooltip: _routingProfile == 'foot'
                ? 'Режим: пешком'
                : 'Режим: на машине',
            icon: Icon(
              _routingProfile == 'foot'
                  ? Icons.directions_walk_outlined
                  : Icons.directions_car_outlined,
            ),
            onPressed: _toggleRoutingProfile,
          ),
          if (_routeLine.length >= 2)
            IconButton(
              tooltip: 'Сохранить маршрут',
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: () => unawaited(_saveCurrentRouteToLibrary()),
            ),
          IconButton(
            tooltip: 'Профиль',
            icon: const Icon(Icons.badge_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CarsScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Авто',
            icon: const Icon(Icons.directions_car_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CarsScreen()),
              );
            },
          ),
          PopupMenuButton<String>(
            tooltip: 'Слой карты',
            initialValue: _provider,
            onSelected: _setProvider,
            itemBuilder: (_) => [
              for (final e in MapTiles.labels.entries)
                PopupMenuItem(value: e.key, child: Text(e.value)),
            ],
            icon: const Icon(Icons.layers_outlined),
          ),
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AppSettingsScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Выйти',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => context.read<Session>().logout(),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 12,
              onPositionChanged: (pos, hasGesture) {
                if (hasGesture && _followMe) {
                  setState(() => _followMe = false);
                }
                if (hasGesture && _communityOn) {
                  _scheduleCommunityReload();
                }
              },
              onLongPress: (tap, point) {
                setState(() {
                  _center = point;
                  _cardOpen = true;
                  _cardText =
                      'Метка: ${point.latitude.toStringAsFixed(5)}, '
                      '${point.longitude.toStringAsFixed(5)}';
                  _followMe = false;
                });
                _map.move(point, _map.camera.zoom);
                _showLongPressPlaceSheet(point);
              },
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              MapTiles.layer(_provider),
              if (_routeLine.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _routeLine,
                      color: HubTheme.primary,
                      strokeWidth: 4.2,
                    ),
                  ],
                ),
              MarkerLayer(markers: markers),
            ],
          ),
          if (_communityOn)
            Positioned(
              left: 0,
              top: 72,
              bottom: 120,
              child: _buildCommunityCategoryFilterRail(),
            ),

          // Имя + статус — скрываем при открытом «+» (как Android).
          if (!_mapToolsExpanded) ...[
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: Column(
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: HubTheme.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      shadows: [Shadow(color: Colors.white, blurRadius: 8)],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFE8D6),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: HubTheme.softShadow,
                    ),
                    child: Text(
                      _car != null
                          ? (_me != null ? 'на связи' : 'авто на карте')
                          : (_linkStatus ??
                              (_me != null ? 'я на карте' : 'нет связи')),
                      style: TextStyle(
                        color: _car != null || _me != null
                            ? const Color(0xFFC45C1A)
                            : const Color(0xFFE67E22),
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  if (_geoStatus != null) ...[
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: _focusMe,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 28),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: HubTheme.panelOf(context),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: HubTheme.softShadow,
                        ),
                        child: Text(
                          '$_geoStatus · нажми',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Positioned(
              top: 14,
              right: 14,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: HubTheme.panelOf(context),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: HubTheme.softShadow,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_outlined,
                        color: HubTheme.primary, size: 18),
                    SizedBox(width: 4),
                    Text(
                      '—°',
                      style: TextStyle(
                        color: HubTheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Icon(Icons.expand_more, color: HubTheme.primary, size: 18),
                  ],
                ),
              ),
            ),
          ],

          // Боковые FAB — только когда «+» раскрыт.
          if (_mapToolsExpanded)
            Positioned(
              right: 10,
              top: 56,
              bottom: 100,
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MapSideFab(
                        tooltip: 'BLOCKED: MapKit 3D',
                        active: false,
                        onTap: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'BLOCKED: Native MapKit 3D на Web недоступен — '
                                'только raster-тайлы',
                              ),
                            ),
                          );
                        },
                        child: Text(
                          '3D',
                          style: TextStyle(
                            color: HubTheme.mutedTextOf(context),
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      MapSideFab(
                        icon: Icons.directions_car_outlined,
                        tooltip: 'Авто на карте',
                        active: _car != null && !_followMe,
                        onTap: () => unawaited(_focusCar()),
                      ),
                      const SizedBox(height: 6),
                      MapSideFab(
                        icon: Icons.person_pin_circle_outlined,
                        tooltip: 'Моё местоположение',
                        active: _followMe,
                        onTap: () => unawaited(_focusMe()),
                      ),
                      const SizedBox(height: 6),
                      MapSideFab(
                        icon: Icons.music_note_rounded,
                        tooltip: 'Музыка',
                        active: _musicOpen,
                        onTap: _openMusic,
                      ),
                      const SizedBox(height: 6),
                      MapSideFab(
                        icon: Icons.signpost_outlined,
                        tooltip: 'Маршруты',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const RoutesScreen(),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      MapSideFab(
                        icon: Icons.timeline_outlined,
                        tooltip: 'Трек',
                        onTap: _openTrackPanel,
                      ),
                      const SizedBox(height: 6),
                      Builder(
                        builder: (context) {
                          final free = FreeTierUi.isFreeMe(
                            context.watch<Session>().me,
                          );
                          return FreeTierLock(
                            locked: free,
                            child: MapSideFab(
                              icon: Icons.sensors_outlined,
                              tooltip: free
                                  ? 'Телематика (Free — смотрите тариф)'
                                  : 'Телематика',
                              onTap: () => unawaited(_openTelemetryPanel()),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      MapSideFab(
                        icon: Icons.bookmark_border,
                        tooltip: 'Мои места',
                        active: _savedPlaces.isNotEmpty,
                        onTap: () => unawaited(_openMyObjects()),
                      ),
                      const SizedBox(height: 6),
                      MapSideFab(
                        icon: Icons.groups_outlined,
                        tooltip: 'Общие объекты',
                        active: _communityOn,
                        onTap: _openCommunity,
                      ),
                      const SizedBox(height: 6),
                      MapSideFab(
                        icon: Icons.sos,
                        tooltip: 'SOS — запрос помощи',
                        onTap: () => unawaited(_openSos()),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          if (!_mapToolsExpanded)
            Positioned(
              right: 16,
              bottom: _cardOpen ? 200 : 96,
              child: Material(
                color: HubTheme.primary,
                shape: const CircleBorder(),
                elevation: 5,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    final target = _car ?? _me ?? _center;
                    setState(() => _followMe = _me != null && _car == null);
                    try {
                      _map.move(target, 15);
                    } catch (_) {}
                  },
                  child: const SizedBox(
                    width: 58,
                    height: 58,
                    child: Icon(Icons.navigation_rounded, color: Colors.white),
                  ),
                ),
              ),
            ),

          if (_musicOpen && !_mapToolsExpanded)
            Positioned(
              left: 14,
              right: 14,
              bottom: _cardOpen ? 200 : 96,
              child: Material(
                color: HubTheme.panelOf(context),
                borderRadius: BorderRadius.circular(16),
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.music_note, color: HubTheme.primary),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Плеер Android на Web не перенесён',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() => _musicOpen = false),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          if (_cardOpen)
            Positioned(
              left: 14,
              right: 14,
              bottom: 78,
              child: Material(
                color: HubTheme.panelOf(context),
                borderRadius: BorderRadius.circular(18),
                elevation: 3,
                shadowColor: Colors.black26,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          ClipOval(
                            child: Image.asset(
                              'assets/swallow.png',
                              width: 36,
                              height: 36,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const CircleAvatar(
                                radius: 18,
                                backgroundColor: Color(0x22B30000),
                                child:
                                    Icon(Icons.pets, color: HubTheme.primary),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Птичка',
                              style: TextStyle(
                                color: HubTheme.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() => _cardOpen = false),
                            icon: Icon(
                              Icons.keyboard_arrow_up_rounded,
                              color: HubTheme.mutedTextOf(context),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8, bottom: 4),
                        child: Text(
                          _cardText,
                          style: TextStyle(
                            color: HubTheme.textOf(context),
                            height: 1.35,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton(
                          onPressed: () => setState(() => _cardOpen = false),
                          icon:
                              const Icon(Icons.close, color: HubTheme.primary),
                        ),
                      ),
                      SizedBox(
                        height: 28,
                        child: HubVoiceWave(
                          onTap: () {},
                          moodKey: 'calm',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          Positioned(
            left: 14,
            right: 14,
            bottom: 16,
            child: Container(
              decoration: BoxDecoration(
                color: HubTheme.panelOf(context),
                borderRadius: BorderRadius.circular(28),
                boxShadow: HubTheme.softShadow,
              ),
              padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
              child: AnimatedBuilder(
                animation: _ask,
                builder: (context, _) {
                  final hasText = _ask.text.trim().isNotEmpty;
                  return Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ask,
                          decoration: InputDecoration(
                            hintText: carNameAccusativeHint(name),
                            hintStyle: TextStyle(
                              color: HubTheme.secondaryText
                                  .withValues(alpha: 0.55),
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                          onSubmitted: (v) => unawaited(_askBird(v)),
                        ),
                      ),
                      if (hasText)
                        IconButton(
                          onPressed: () => unawaited(_askBird(_ask.text)),
                          icon: const Icon(Icons.send_rounded),
                          color: HubTheme.primary,
                        )
                      else
                        IconButton(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Голосовой ввод на карте: ограничение браузера — введи текст',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.mic_none_rounded),
                          color: HubTheme.primary,
                        ),
                      IconButton(
                        tooltip: _mapToolsExpanded
                            ? 'Скрыть инструменты'
                            : 'Показать инструменты',
                        onPressed: _toggleMapTools,
                        icon: AnimatedRotation(
                          turns: _mapToolsExpanded ? 0.125 : 0,
                          duration: const Duration(milliseconds: 220),
                          child: const Icon(Icons.add_rounded),
                        ),
                        color: HubTheme.textOf(context),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),

          if (_loading)
            const Positioned.fill(
              child: IgnorePointer(
                child: HubLoading(),
              ),
            ),
        ],
      ),
    );
  }
}

class _EndpointDot extends StatelessWidget {
  const _EndpointDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}
