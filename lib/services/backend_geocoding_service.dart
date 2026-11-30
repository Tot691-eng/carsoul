import 'dart:math' as math;

import 'api_service.dart';
import '../navigation/route_plan.dart';

class GeocodeResult {
  const GeocodeResult({
    required this.title,
    required this.address,
    required this.lat,
    required this.lon,
    this.type = 'unknown',
    this.provider = '2gis',
    this.subtitle = '',
    this.distanceKm,
  });

  final String title;
  final String address;
  final double lat;
  final double lon;
  final String type;
  final String provider;
  final String subtitle;
  final double? distanceKm;

  String get label {
    final t = title.trim();
    final a = address.trim();
    if (t.isEmpty) return a;
    if (a.isEmpty || a == t) return t;
    return t;
  }

  String get labelWithDistance {
    final base = label;
    final d = distanceKm;
    if (d == null || !d.isFinite) return base;
    if (d < 1) return '$base · ${(d * 1000).round()} м';
    return '$base · ${d.toStringAsFixed(d < 10 ? 1 : 0)} км';
  }

  GeocodeResult copyWith({double? distanceKm}) {
    return GeocodeResult(
      title: title,
      address: address,
      lat: lat,
      lon: lon,
      type: type,
      provider: provider,
      subtitle: subtitle,
      distanceKm: distanceKm ?? this.distanceKm,
    );
  }

  factory GeocodeResult.fromJson(Map<String, dynamic> json) {
    return GeocodeResult(
      title: '${json['title'] ?? ''}',
      address: '${json['address'] ?? ''}',
      lat: (json['lat'] as num).toDouble(),
      lon: (json['lon'] as num).toDouble(),
      type: '${json['type'] ?? 'unknown'}',
      provider: '${json['provider'] ?? '2gis'}',
      subtitle: '${json['subtitle'] ?? ''}',
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
    );
  }
}

class GeocodeException implements Exception {
  const GeocodeException(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

/// Клиент `POST /api/v1/geocoding/search`.
class BackendGeocodingService {
  BackendGeocodingService(this._api);

  final ApiService _api;

  /// Убрать «найди ближайший» и голосовой мусор перед поиском.
  static String stripSearchQuery(String raw) {
    var q = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (q.isEmpty) return q;
    q = q.replaceAll('ё', 'е').replaceAll('Ё', 'Е');
    final prefixes = <RegExp>[
      RegExp(r'^(пожалуйста|pls|please)\s+', caseSensitive: false),
      RegExp(r'^(найди|найти|покажи|показать|открой|открыть|подскажи|где)\s+',
          caseSensitive: false),
      RegExp(
        r'^(построй|построить|проложи|проложить|сделай)\s+маршрут\s+(до|к|на)\s+',
        caseSensitive: false,
      ),
      RegExp(r'^(маршрут|навигация)\s+(до|к|на)\s+', caseSensitive: false),
      RegExp(r'^(поехали|едем|веди|съезди)\s+(до|к|на)\s+', caseSensitive: false),
      RegExp(r'^(до|к|на)\s+', caseSensitive: false),
    ];
    // \w в Dart не матчит кириллицу — явные окончания.
    final nearest = RegExp(
      r'(ближайш[а-яё]*|рядом|поблизости|недалеко|около\s+меня|возле\s+меня)',
      caseSensitive: false,
    );
    for (var i = 0; i < 4; i++) {
      final prev = q;
      for (final p in prefixes) {
        q = q.replaceFirst(p, '').trim();
      }
      q = q.replaceAll(nearest, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      q = q.replaceAll(RegExp(r'^[,\.\-\s]+|[,\.\-\s]+$'), '');
      if (q == prev) break;
    }
    if (q.isEmpty) return raw.trim();
    return canonicalizePoiQuery(q);
  }

  /// Однозначные запросы для 2ГИС: «сервис» ≠ строймагазин.
  static String canonicalizePoiQuery(String q) {
    final t = q.toLowerCase().replaceAll('ё', 'е').trim();
    if (t.isEmpty) return q;
    // \w в Dart не покрывает кириллицу — только [а-яё]*.
    if (RegExp(
      r'^(азс|заправк[а-яё]*|заправ[а-яё]*|бензоколонк[а-яё]*|бензин)$',
    ).hasMatch(t)) {
      return 'АЗС';
    }
    if (RegExp(
      r'^(сто|автосервис[а-яё]*|авто\s*сервис[а-яё]*|техобслуживан[а-яё]*|то\s*сервис)$',
    ).hasMatch(t)) {
      return 'автосервис';
    }
    // Голое «сервис» в навигации → автосервис (не «сервисный центр» стройки).
    if (RegExp(r'^сервис[ауеом]?$').hasMatch(t)) {
      return 'автосервис';
    }
    if (RegExp(r'^(шиномонтаж[а-яё]*|шины)$').hasMatch(t)) {
      return 'шиномонтаж';
    }
    if (RegExp(r'^(автомойк[а-яё]*|мойк[а-яё]*)$').hasMatch(t)) {
      return 'автомойка';
    }
    if (RegExp(r'^(парковк[а-яё]*|паркинг)$').hasMatch(t)) {
      return 'парковка';
    }
    return q;
  }

  static bool looksLikeNearestIntent(String raw) {
    final t = raw.toLowerCase().replaceAll('ё', 'е');
    return t.contains('ближайш') ||
        t.contains('рядом') ||
        t.contains('поблизости') ||
        t.contains('недалеко');
  }

  static double haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final p1 = lat1 * math.pi / 180;
    final p2 = lat2 * math.pi / 180;
    final dPhi = (lat2 - lat1) * math.pi / 180;
    final dLmb = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dPhi / 2) * math.sin(dPhi / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dLmb / 2) * math.sin(dLmb / 2);
    return 2 * r * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
  }

  static List<GeocodeResult> sortByDistance(
    List<GeocodeResult> results,
    RouteLatLon? origin,
  ) {
    if (origin == null || !origin.isValid || results.isEmpty) return results;
    final withDist = results.map((r) {
      final d = r.distanceKm ??
          haversineKm(origin.lat, origin.lon, r.lat, r.lon);
      return r.copyWith(distanceKm: d);
    }).toList();
    withDist.sort((a, b) {
      final da = a.distanceKm ?? 1e9;
      final db = b.distanceKm ?? 1e9;
      return da.compareTo(db);
    });
    return withDist;
  }

  Future<List<GeocodeResult>> search({
    required String query,
    RouteLatLon? location,
    int limit = 5,
  }) async {
    final q = stripSearchQuery(query);
    if (q.length < 2) {
      throw const GeocodeException('Слишком короткий запрос', code: 'BAD_QUERY');
    }
    final body = <String, dynamic>{
      'query': q,
      'language': 'ru-RU',
      'limit': limit.clamp(1, 10),
      if (location != null && location.isValid) 'location': location.toJson(),
    };
    try {
      final json = await _api.post(
        '/geocoding/search',
        body,
        timeout: const Duration(seconds: 20),
      );
      final raw = json['results'];
      final out = <GeocodeResult>[];
      if (raw is List) {
        for (final item in raw) {
          if (item is Map) {
            final r = GeocodeResult.fromJson(Map<String, dynamic>.from(item));
            if (r.lat.isFinite && r.lon.isFinite) out.add(r);
          }
        }
      }
      return sortByDistance(out, location);
    } on ApiUnauthorizedException {
      rethrow;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('404') || msg.contains('NOT_FOUND')) {
        throw const GeocodeException(
          'Геокодер на сервере ещё не доступен',
          code: 'NOT_FOUND',
        );
      }
      final low = msg.toLowerCase();
      if (low.contains('429') ||
          low.contains('rpm') ||
          low.contains('rate') ||
          low.contains('local_rpm')) {
        throw const GeocodeException(
          'Слишком много поисков адреса. Подождите около минуты.',
          code: 'RATE_LIMIT',
        );
      }
      throw GeocodeException(
        'Не удалось найти адрес. Попробуй уточнить запрос.',
        code: 'GEOCODE_FAILED',
      );
    }
  }
}
