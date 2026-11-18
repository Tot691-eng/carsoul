import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../services/car_weather_engagement_service.dart';

const double _kDefaultLat = 55.751244;
const double _kDefaultLon = 37.618423;

/// Чип погоды на вкладке «Карта» (иконка + °, стрелка → прогноз).
class MapWeatherChip extends StatefulWidget {
  final int carId;
  /// Компактный вид для AppBar (стандартная высота панели).
  final bool compact;

  const MapWeatherChip({
    super.key,
    required this.carId,
    this.compact = false,
  });

  @override
  State<MapWeatherChip> createState() => _MapWeatherChipState();
}

class _MapWeatherChipState extends State<MapWeatherChip> {
  Map<String, dynamic>? _weatherJson;
  List<Map<String, dynamic>>? _forecastDays;
  bool _forecastLoading = false;
  bool _refreshing = false;
  String? _loadError;
  DateTime? _fetchedAt;
  double? _fetchedLat;
  double? _fetchedLon;
  final GlobalKey _chipKey = GlobalKey();

  static const Duration _minRefresh = Duration(minutes: 12);
  static const double _relocateKm = 40.0;

  static const List<String> _kWeekdayRu = [
    'Пн',
    'Вт',
    'Ср',
    'Чт',
    'Пт',
    'Сб',
    'Вс',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_kickoffLoad(force: true));
    });
  }

  @override
  void didUpdateWidget(MapWeatherChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.carId != widget.carId) {
      _weatherJson = null;
      _forecastDays = null;
      _loadError = null;
      unawaited(_kickoffLoad(force: true));
    }
  }

  Future<void> _kickoffLoad({bool force = false}) async {
    await _restoreCache();
    final coords = await _resolveCoords();
    await _refreshWeather(coords.$1, coords.$2, force: force);
  }

  Future<(double, double)> _resolveCoords() async {
    if (widget.carId <= 0) return (_kDefaultLat, _kDefaultLon);
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token' || api.token == 'test2_token') {
      return (_kDefaultLat, _kDefaultLon);
    }
    try {
      final loc = await api.getTelemetryLocation(widget.carId);
      final lat = (loc['latitude'] as num?)?.toDouble();
      final lon = (loc['longitude'] as num?)?.toDouble();
      if (lat != null && lon != null) return (lat, lon);
    } catch (_) {}
    try {
      final w = await api.getTelemetryWeather(widget.carId);
      final lat = (w['latitude'] as num?)?.toDouble();
      final lon = (w['longitude'] as num?)?.toDouble();
      if (lat != null && lon != null) return (lat, lon);
    } catch (_) {}
    return (_kDefaultLat, _kDefaultLon);
  }

  Map<String, dynamic> _normalize(Map<String, dynamic> raw) {
    final m = Map<String, dynamic>.from(raw);
    final t = m['temperature_c'];
    if (t is num) {
      m['temperature_c'] = t.toDouble();
    } else if (t is String) {
      m['temperature_c'] = double.tryParse(t.replaceAll(',', '.'));
    }
    final w = m['wind_kmh'];
    if (w is num) m['wind_kmh'] = w.toDouble();
    if (m['icon_key'] == null || m['icon_key'].toString().isEmpty) {
      final code = (m['weather_code'] as num?)?.toInt() ?? 0;
      final wind = (m['wind_kmh'] as num?)?.toDouble() ?? 0.0;
      m['icon_key'] = _openMeteoCodeToIconKey(code, wind);
    }
    return m;
  }

  Future<Map<String, dynamic>?> _readCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('car_${widget.carId}_weather_snapshot');
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = _normalize(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      if ((m['temperature_c'] as num?) == null) return null;
      return m;
    } catch (_) {
      return null;
    }
  }

  Future<void> _restoreCache() async {
    final m = await _readCache();
    if (m == null || !mounted) return;
    setState(() {
      _weatherJson = m;
      _loadError = null;
    });
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final p1 = lat1 * math.pi / 180.0;
    final p2 = lat2 * math.pi / 180.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLon = (lon2 - lon1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  Future<void> _refreshWeather(
    double lat,
    double lon, {
    bool force = false,
  }) async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final isDemo =
        api.token == 'demo_token' || api.token == 'test2_token';
    final now = DateTime.now();

    if (!force &&
        _fetchedAt != null &&
        _weatherJson != null &&
        now.difference(_fetchedAt!) < _minRefresh &&
        _fetchedLat != null &&
        _fetchedLon != null) {
      if (_haversineKm(_fetchedLat!, _fetchedLon!, lat, lon) < _relocateKm) {
        return;
      }
    }

    if (mounted) {
      setState(() {
        _refreshing = true;
        if (_weatherJson == null) _loadError = null;
      });
    }

    Map<String, dynamic>? data;
    String? err;

    if (!isDemo && widget.carId > 0) {
      try {
        data = _normalize(await api.getTelemetryWeather(widget.carId));
      } catch (e) {
        err = e.toString();
      }
    }

    if (data == null || (data['temperature_c'] as num?) == null) {
      try {
        data = _normalize(await _fetchOpenMeteoCurrent(lat, lon));
      } catch (e) {
        err = err != null ? '$err\n$e' : e.toString();
      }
    }

    if (!mounted) return;
    if (data == null || (data['temperature_c'] as num?) == null) {
      final cached = await _readCache();
      setState(() {
        _refreshing = false;
        if (cached != null) {
          _weatherJson = cached;
          _loadError = null;
        } else {
          _loadError = err ?? 'Не удалось загрузить погоду';
        }
      });
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await CarWeatherEngagementService.persistSnapshot(
      prefs,
      widget.carId,
      data,
    );
    setState(() {
      _weatherJson = data;
      _loadError = null;
      _refreshing = false;
      _fetchedAt = DateTime.now();
      _fetchedLat = lat;
      _fetchedLon = lon;
    });
    unawaited(_loadForecastIfNeeded());
  }

  Future<Map<String, dynamic>> _fetchOpenMeteoCurrent(
    double lat,
    double lon,
  ) async {
    final uri = Uri.parse('https://api.open-meteo.com/v1/forecast').replace(
      queryParameters: {
        'latitude': lat.toString(),
        'longitude': lon.toString(),
        'current': 'temperature_2m,weather_code,wind_speed_10m,is_day',
        'timezone': 'auto',
        'wind_speed_unit': 'kmh',
      },
    );
    final response =
        await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Open-Meteo ${response.statusCode}');
    }
    final body = json.decode(response.body) as Map<String, dynamic>;
    Map<String, dynamic> cur = body['current'] as Map<String, dynamic>? ?? {};
    if (cur.isEmpty) {
      final cw = body['current_weather'] as Map<String, dynamic>? ?? {};
      if (cw.isNotEmpty) cur = cw;
    }
    final code = (cur['weather_code'] as num?)?.toInt() ?? 0;
    final wind = (cur['wind_speed_10m'] as num?)?.toDouble() ?? 0.0;
    final temp = (cur['temperature_2m'] as num?)?.toDouble();
    if (temp == null) throw Exception('Open-Meteo: нет temperature_2m');
    return {
      'temperature_c': temp,
      'weather_code': code,
      'icon_key': _openMeteoCodeToIconKey(code, wind),
      'wind_kmh': wind,
      'is_day': cur['is_day'] != 0 && cur['is_day'] != false,
      'strong_wind': wind >= 40.0,
      'source': 'open_meteo_direct',
      'fetched_at': DateTime.now().toUtc().toIso8601String(),
    };
  }

  String _openMeteoCodeToIconKey(int code, double windKmh) {
    if (windKmh >= 55) return 'wind';
    if (code == 0) return 'clear';
    if (code == 1 || code == 2) return 'partly_cloudy';
    if (code == 3) return 'cloudy';
    if (code >= 51 && code <= 67) return 'rain';
    if (code >= 71 && code <= 77) return 'snow';
    if (code >= 95) return 'storm';
    return 'cloudy';
  }

  Future<void> _loadForecastIfNeeded({bool force = false}) async {
    if (!force && (_forecastDays != null || _forecastLoading)) return;
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final isDemo =
        api.token == 'demo_token' || api.token == 'test2_token';
    setState(() => _forecastLoading = true);
    try {
      if (!isDemo && widget.carId > 0) {
        final data = await api.getTelemetryWeatherForecast(widget.carId);
        if (!mounted) return;
        final items = data['items'];
        if (items is List && items.isNotEmpty) {
          setState(() {
            _forecastDays = items
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          });
          return;
        }
      }
      throw Exception('forecast fallback');
    } catch (_) {
      final coords = await _resolveCoords();
      try {
        final uri = Uri.parse('https://api.open-meteo.com/v1/forecast').replace(
          queryParameters: {
            'latitude': coords.$1.toString(),
            'longitude': coords.$2.toString(),
            'daily': 'weather_code,temperature_2m_max,temperature_2m_min',
            'timezone': 'auto',
            'forecast_days': '7',
          },
        );
        final r = await http.get(uri).timeout(const Duration(seconds: 15));
        if (r.statusCode == 200 && mounted) {
          final body = json.decode(r.body) as Map<String, dynamic>;
          final daily = body['daily'] as Map<String, dynamic>? ?? {};
          final dates = (daily['time'] as List?) ?? [];
          final codes = (daily['weather_code'] as List?) ?? [];
          final tmax = (daily['temperature_2m_max'] as List?) ?? [];
          final tmin = (daily['temperature_2m_min'] as List?) ?? [];
          final out = <Map<String, dynamic>>[];
          for (var i = 0; i < dates.length && i < 7; i++) {
            final code = (codes.length > i ? codes[i] : 0) as num;
            final mx = tmax.length > i ? tmax[i] : null;
            final mn = tmin.length > i ? tmin[i] : null;
            out.add({
              'date': dates[i].toString(),
              'icon_key': _openMeteoCodeToIconKey(code.toInt(), 0),
              'temperature_c': mx,
              'temperature_min_c': mn,
            });
          }
          setState(() => _forecastDays = out);
        }
      } catch (e) {
        if (kDebugMode) debugPrint('MapWeatherChip forecast: $e');
      }
    } finally {
      if (mounted) setState(() => _forecastLoading = false);
    }
  }

  String _formatForecastDateLabel(String isoDate) {
    try {
      final d = DateTime.parse(isoDate);
      final local = d.toLocal();
      final wd = _kWeekdayRu[local.weekday - 1];
      return '$wd ${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')}';
    } catch (_) {
      return isoDate;
    }
  }

  IconData _materialIcon(String iconKey, {required bool isDay}) {
    switch (iconKey) {
      case 'clear':
        return isDay ? Icons.wb_sunny_outlined : Icons.nightlight_round;
      case 'partly_cloudy':
        return Icons.wb_cloudy;
      case 'cloudy':
        return Icons.cloud_outlined;
      case 'fog':
        return Icons.blur_on_outlined;
      case 'rain':
      case 'heavy_rain':
      case 'ice_rain':
        return Icons.water_drop_outlined;
      case 'snow':
        return Icons.ac_unit;
      case 'storm':
        return Icons.thunderstorm_outlined;
      case 'wind':
        return Icons.air;
      default:
        return Icons.wb_cloudy;
    }
  }

  Future<void> _openForecastMenu() async {
    if (_forecastDays == null && !_forecastLoading) {
      await _loadForecastIfNeeded(force: true);
    }
    if (!mounted) return;

    final box = _chipKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final origin = box.localToGlobal(Offset.zero);
    final forecast = _forecastDays ?? [];

    await showMenu<void>(
      context: context,
      position: RelativeRect.fromLTRB(
        origin.dx,
        origin.dy + box.size.height + 4,
        origin.dx + box.size.width,
        origin.dy,
      ),
      items: [
        if (_forecastLoading)
          const PopupMenuItem<void>(
            enabled: false,
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (forecast.isEmpty)
          const PopupMenuItem<void>(
            enabled: false,
            child: Text('Нет прогноза', style: TextStyle(fontSize: 13)),
          )
        else
          ...forecast.take(7).map((day) {
            final dKey = (day['icon_key'] ?? 'cloudy').toString();
            final tMax = (day['temperature_c'] as num?)?.toDouble();
            final tMin = (day['temperature_min_c'] as num?)?.toDouble();
            final tempLabel = tMax != null && tMin != null
                ? '${tMax.round()}° / ${tMin.round()}°'
                : (tMax != null ? '${tMax.round()}°' : '—');
            return PopupMenuItem<void>(
              enabled: false,
              height: 40,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _formatForecastDateLabel((day['date'] ?? '').toString()),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  Icon(
                    _materialIcon(dKey, isDay: true),
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    tempLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  void _onRefreshTap() {
    unawaited(_kickoffLoad(force: true));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final w = _weatherJson;
    final compact = widget.compact;
    final iconSize = compact ? 22.0 : 29.0;
    final tempSize = compact ? 16.0 : 21.0;
    final hPad = compact ? 8.0 : 13.0;
    final vPad = compact ? 4.0 : 8.0;
    final radius = compact ? 14.0 : 18.0;

    Widget chipShell({required Widget child}) {
      return Material(
        key: _chipKey,
        elevation: compact ? 2 : 3,
        shadowColor: Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(radius),
        color: scheme.surface.withValues(alpha: 0.94),
        child: child,
      );
    }

    if (w == null) {
      return chipShell(
        child: InkWell(
          onTap: _onRefreshTap,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_loadError == null || _refreshing)
                  SizedBox(
                    width: compact ? 16 : 22,
                    height: compact ? 16 : 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: scheme.primary,
                    ),
                  )
                else
                  Icon(
                    Icons.cloud_off,
                    color: scheme.error,
                    size: compact ? 18 : 22,
                  ),
                if (!compact) ...[
                  const SizedBox(width: 8),
                  Text(
                    _loadError == null ? 'Погода…' : 'Обновить',
                    style: TextStyle(fontSize: 13, color: scheme.onSurface),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final temp = (w['temperature_c'] as num?)?.toDouble();
    final iconKey = (w['icon_key'] ?? 'cloudy').toString();
    final isDay = w['is_day'] != false;
    final wind = (w['wind_kmh'] as num?)?.toDouble() ?? 0.0;
    final strongWind = w['strong_wind'] == true || wind >= 40.0;
    final tempLabel = temp != null ? '${temp.round()}°' : '—°';

    return chipShell(
      child: InkWell(
        onTap: _onRefreshTap,
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: EdgeInsets.fromLTRB(hPad, vPad, compact ? 2 : 6, vPad),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _materialIcon(iconKey, isDay: isDay),
                size: iconSize,
                color: scheme.primary,
              ),
              if (strongWind && iconKey != 'wind') ...[
                SizedBox(width: compact ? 3 : 5),
                Icon(Icons.air, size: compact ? 16 : 23, color: scheme.tertiary),
              ],
              SizedBox(width: compact ? 4 : 8),
              Text(
                tempLabel,
                style: TextStyle(
                  fontSize: tempSize,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              if (_refreshing) ...[
                const SizedBox(width: 4),
                SizedBox(
                  width: compact ? 12 : 14,
                  height: compact ? 12 : 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: scheme.primary,
                  ),
                ),
              ],
              InkWell(
                onTap: () => unawaited(_openForecastMenu()),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: EdgeInsets.all(compact ? 2 : 4),
                  child: Icon(
                    Icons.keyboard_arrow_down,
                    size: compact ? 18 : 22,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
