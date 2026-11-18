import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import 'car_life_engagement_service.dart';
import 'car_personality_voice.dart';
import 'car_routine_engagement_service.dart';

/// Редкое «дело» после парковки: точка рядом с машиной, не за рулём.
class CarParkCase {
  final String title;
  final String hint;
  final double lat;
  final double lon;
  final double distanceKm;

  const CarParkCase({
    required this.title,
    required this.hint,
    required this.lat,
    required this.lon,
    required this.distanceKm,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'hint': hint,
        'lat': lat,
        'lon': lon,
        'distance_km': distanceKm,
      };

  factory CarParkCase.fromJson(Map<String, dynamic> json) {
    return CarParkCase(
      title: (json['title'] ?? 'Место').toString(),
      hint: (json['hint'] ?? '').toString(),
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
    );
  }

  String get distanceLabel {
    if (distanceKm < 1) return '${(distanceKm * 1000).round()} м';
    return '${distanceKm.toStringAsFixed(1)} км';
  }
}

class CarParkCaseService {
  CarParkCaseService._();

  static const Duration minInterval = Duration(days: 4);
  static const String actionTypeOpenMap = 'open_map_case';
  static const String actionLabelOpenMap = 'Открыть на карте';

  static String _pendingKey(int carId) => 'car_${carId}_park_case_v1';
  static String _lastKey(int carId) => 'car_${carId}_park_case_last_at';

  static Future<CarParkCase?> loadPending(SharedPreferences prefs, int carId) async {
    final raw = prefs.getString(_pendingKey(carId));
    if (raw == null || raw.isEmpty) return null;
    try {
      return CarParkCase.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearPending(SharedPreferences prefs, int carId) async {
    await prefs.remove(_pendingKey(carId));
  }

  static Future<void> _savePending(
    SharedPreferences prefs,
    int carId,
    CarParkCase c,
  ) async {
    await prefs.setString(_pendingKey(carId), jsonEncode(c.toJson()));
    await prefs.setString(_lastKey(carId), DateTime.now().toIso8601String());
  }

  static Future<CarEngagementMessage?> maybeBuildAfterParking({
    required Car car,
    required SharedPreferences prefs,
    required double? lat,
    required double? lon,
  }) async {
    if (car.id <= 0) return null;
    if (lat == null || lon == null) return null;
    if (!CarRoutineEngagementService.hasDrivenToday(prefs, car.id)) return null;
    if (!CarRoutineEngagementService.looksParkedForEvening(prefs, car.id)) {
      return null;
    }
    final lastRaw = prefs.getString(_lastKey(car.id));
    final last = lastRaw != null ? DateTime.tryParse(lastRaw) : null;
    if (last != null && DateTime.now().difference(last) < minInterval) {
      return null;
    }
    if (await loadPending(prefs, car.id) != null) return null;

    final found = await _searchNearbyNamed(lat, lon);
    if (found == null) return null;

    await _savePending(prefs, car.id, found);
    final dn = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();
    final type = CarPersonalityVoice.resolveType(prefs, car);
    final lead = switch (type) {
      'humor' => 'Припарковались. Смотри, рядом ${found.title} — ${found.distanceLabel}.',
      'energetic' => 'Стоп. Рядом ${found.title} (${found.distanceLabel}) — отметила на карте.',
      'calm' => 'Мы на месте. Недалеко ${found.title} — ${found.distanceLabel}.',
      'attentive' => 'Остановка. Рядом ${found.title} (${found.distanceLabel}). Можно глянуть на карте, когда будет минутка.',
      _ => 'Мы остановились рядом с «${found.title}» — ${found.distanceLabel}.',
    };
    final hint = found.hint.trim();
    final extra = hint.isEmpty ? '' : ' $hint';
    return CarEngagementMessage(
      text: '$lead$extra\n\nЭто не срочно — только когда машина стоит.\n\n— $dn',
      emotion: ChatMessageEmotion.joy,
      actionLabel: actionLabelOpenMap,
      actionType: actionTypeOpenMap,
    );
  }

  static Future<CarParkCase?> _searchNearbyNamed(double lat, double lon) async {
    const radiusM = 700;
    final query = '[out:json][timeout:8];'
        '('
        'node(around:$radiusM,$lat,$lon)[name][tourism];'
        'node(around:$radiusM,$lat,$lon)[name][historic];'
        'node(around:$radiusM,$lat,$lon)[name][leisure=park];'
        'way(around:$radiusM,$lat,$lon)[name][leisure=park];'
        ');'
        'out center 10;';
    try {
      final res = await http
          .post(
            Uri.parse('https://overpass-api.de/api/interpreter'),
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
              'User-Agent': 'CarSoul/2.0.96 (park-case)',
            },
            body: 'data=${Uri.encodeQueryComponent(query)}',
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! Map) return null;
      final elements = decoded['elements'];
      if (elements is! List || elements.isEmpty) return null;

      CarParkCase? best;
      var bestKm = 99.0;
      for (final raw in elements) {
        if (raw is! Map) continue;
        final tags = raw['tags'];
        if (tags is! Map) continue;
        final name = (tags['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final elat = (raw['lat'] as num?)?.toDouble() ??
            (raw['center'] is Map
                ? (raw['center']['lat'] as num?)?.toDouble()
                : null);
        final elon = (raw['lon'] as num?)?.toDouble() ??
            (raw['center'] is Map
                ? (raw['center']['lon'] as num?)?.toDouble()
                : null);
        if (elat == null || elon == null) continue;
        final km = _haversineKm(lat, lon, elat, elon);
        if (km > 1.2) continue;
        if (km < bestKm) {
          bestKm = km;
          final kind = (tags['tourism'] ?? tags['historic'] ?? tags['leisure'] ?? '')
              .toString();
          best = CarParkCase(
            title: name,
            hint: kind.isEmpty ? '' : 'Это $kind.',
            lat: elat,
            lon: elon,
            distanceKm: km,
          );
        }
      }
      return best;
    } catch (_) {
      return null;
    }
  }

  static double _haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(lat1)) *
            math.cos(_rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _rad(double d) => d * math.pi / 180;
}
