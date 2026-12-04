import 'dart:convert';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// Тип точки интереса для поиска ближайших объектов.
enum NearbyPoiKind {
  /// Автосервис / СТО
  serviceStation,

  /// Пункт техосмотра
  inspection,

  /// АЗС
  fuel,

  /// Парковка
  parking,
}

/// Ближайшая точка интереса (СТО / ТО / АЗС).
class NearbyPoi {
  final String name;
  final String address;
  final double lat;
  final double lon;
  final double distanceKm;
  final String? phone;

  const NearbyPoi({
    required this.name,
    required this.address,
    required this.lat,
    required this.lon,
    required this.distanceKm,
    this.phone,
  });

  NearbyPoi copyWith({String? address}) {
    return NearbyPoi(
      name: name,
      address: address ?? this.address,
      lat: lat,
      lon: lon,
      distanceKm: distanceKm,
      phone: phone,
    );
  }

  String get distanceLabel {
    if (distanceKm < 1) {
      return '${(distanceKm * 1000).round()} м';
    }
    return '${distanceKm.toStringAsFixed(1)} км';
  }

  bool get hasRealAddress {
    final a = address.trim();
    return a.isNotEmpty && a != NearbyPoiService._missingAddress;
  }
}

/// Поиск ближайших СТО / ТО / АЗС.
/// Маршрут открывается deep-link в Яндекс Навигатор / Карты.
class NearbyPoiService {
  NearbyPoiService._();

  static const _missingAddress = 'Адрес уточняется…';
  static const _userAgent = 'CarSoul/2.0.22 (nearby-poi; contact@carsoul.app)';
  static const Duration _overpassTimeout = Duration(seconds: 12);
  static const Duration _nominatimTimeout = Duration(seconds: 5);
  static const Duration _searchCacheTtl = Duration(minutes: 4);
  static final Map<String, ({DateTime at, List<NearbyPoi> items})> _searchCache = {};
  static final Map<String, Future<List<NearbyPoi>>> _inFlight = {};

  static String _cacheKey({
    required NearbyPoiKind kind,
    required double radiusKm,
    required int limit,
    required double lat,
    required double lon,
  }) {
    return '${kind.name}|${radiusKm.toStringAsFixed(1)}|$limit|'
        '${lat.toStringAsFixed(3)}|${lon.toStringAsFixed(3)}';
  }

  static Future<Position?> currentPosition() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<NearbyPoi>> search({
    required NearbyPoiKind kind,
    required double radiusKm,
    int limit = 5,
    double? lat,
    double? lon,
  }) async {
    double? useLat = lat;
    double? useLon = lon;
    if (useLat == null || useLon == null) {
      final pos = await currentPosition();
      if (pos == null) {
        throw Exception(
          'Не удалось получить геолокацию. Разрешите доступ к местоположению.',
        );
      }
      useLat = pos.latitude;
      useLon = pos.longitude;
    }

    final key = _cacheKey(
      kind: kind,
      radiusKm: radiusKm,
      limit: limit,
      lat: useLat,
      lon: useLon,
    );
    final cached = _searchCache[key];
    if (cached != null && DateTime.now().difference(cached.at) < _searchCacheTtl) {
      return cached.items;
    }
    final pending = _inFlight[key];
    if (pending != null) return pending;

    final future = _runSearch(
      key: key,
      kind: kind,
      radiusKm: radiusKm,
      limit: limit,
      lat: useLat,
      lon: useLon,
    );
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  static Future<List<NearbyPoi>> _runSearch({
    required String key,
    required NearbyPoiKind kind,
    required double radiusKm,
    required int limit,
    required double lat,
    required double lon,
  }) async {
    var list = await _searchOverpass(
      kind: kind,
      radiusKm: radiusKm,
      lat: lat,
      lon: lon,
      limit: limit * 3,
    );
    // Overpass часто таймаутит/режет — запасной текстовый поиск Nominatim.
    if (list.isEmpty) {
      final (queries, fallbackName) = switch (kind) {
        NearbyPoiKind.fuel => (
            const ['АЗС', 'заправка', 'gas station', 'fuel'],
            'АЗС',
          ),
        NearbyPoiKind.serviceStation => (
            const ['СТО', 'автосервис', 'car service', 'автосервис рядом'],
            'Автосервис',
          ),
        NearbyPoiKind.inspection => (
            const ['техосмотр', 'пункт техосмотра', 'ПТО'],
            'Пункт техосмотра',
          ),
        NearbyPoiKind.parking => (
            const ['парковка', 'parking', 'автостоянка'],
            'Парковка',
          ),
      };
      list = await _searchNominatimNearby(
        queries: queries,
        lat: lat,
        lon: lon,
        radiusKm: radiusKm,
        limit: limit * 2,
        fallbackName: fallbackName,
      );
    }

    list.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    final top = list.take(limit).toList(growable: false);
    final result = _withFallbackAddresses(top);
    _searchCache[key] = (at: DateTime.now(), items: result);
    return result;
  }

  static Future<List<NearbyPoi>> _searchOverpass({
    required NearbyPoiKind kind,
    required double radiusKm,
    required double lat,
    required double lon,
    required int limit,
  }) async {
    final radiusM = (radiusKm * 1000).round().clamp(500, 50000);
    final filter = _overpassFilter(kind, radiusM, lat, lon);
    final overpassQuery = '[out:json][timeout:12];($filter);out center 50;';

    const headers = {
      'User-Agent': _userAgent,
      'Accept': 'application/json',
      'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
    };
    final body = 'data=${Uri.encodeQueryComponent(overpassQuery)}';
    final hosts = [
      'overpass-api.de',
      'lz4.overpass-api.de',
      'overpass.kumi.systems',
      'overpass.openstreetmap.ru',
    ];

    http.Response? response;
    for (final host in hosts) {
      try {
        final uri = Uri.https(host, '/api/interpreter');
        final resp = await http
            .post(uri, headers: headers, body: body)
            .timeout(_overpassTimeout);
        if (resp.statusCode == 200) {
          response = resp;
          break;
        }
      } catch (_) {}
    }
    // Пустой список → вызывающий код попробует Nominatim.
    if (response == null || response.statusCode != 200) {
      return const [];
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final elements = (data['elements'] as List?) ?? [];
    final list = <NearbyPoi>[];
    final seen = <String>{};

    for (final e in elements) {
      if (e is! Map) continue;
      final map = Map<String, dynamic>.from(e);
      double? pLat;
      double? pLon;
      if (map['lat'] != null && map['lon'] != null) {
        pLat = (map['lat'] as num).toDouble();
        pLon = (map['lon'] as num).toDouble();
      } else if (map['center'] is Map) {
        final c = Map<String, dynamic>.from(map['center'] as Map);
        pLat = (c['lat'] as num?)?.toDouble();
        pLon = (c['lon'] as num?)?.toDouble();
      }
      if (pLat == null || pLon == null) continue;

      final dist = _haversineKm(lat, lon, pLat, pLon);
      if (dist > radiusKm + 0.05) continue;

      final dedupe = '${pLat.toStringAsFixed(5)},${pLon.toStringAsFixed(5)}';
      if (!seen.add(dedupe)) continue;

      final tags = map['tags'] is Map
          ? Map<String, dynamic>.from(map['tags'] as Map)
          : <String, dynamic>{};
      final name = _resolveName(tags, kind);
      final address = _resolveAddress(tags);
      final phone = (tags['phone'] ?? tags['contact:phone'] ?? tags['contact:mobile'])
          ?.toString();

      list.add(
        NearbyPoi(
          name: name,
          address: address,
          lat: pLat,
          lon: pLon,
          distanceKm: dist,
          phone: (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null,
        ),
      );
      if (list.length >= limit) break;
    }
    return list;
  }

  /// Текстовый поиск рядом (для пунктов ТО, где теги на карте редкие).
  static Future<List<NearbyPoi>> _searchNominatimNearby({
    required List<String> queries,
    required double lat,
    required double lon,
    required double radiusKm,
    required int limit,
    required String fallbackName,
  }) async {
    final deg = radiusKm / 111.0;
    final viewbox =
        '${lon - deg},${lat + deg},${lon + deg},${lat - deg}';
    final list = <NearbyPoi>[];
    final seen = <String>{};

    for (final q in queries) {
      try {
        final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
          'q': q,
          'format': 'json',
          'addressdetails': '1',
          'limit': '12',
          'viewbox': viewbox,
          'bounded': '1',
          'accept-language': 'ru',
        });
        final resp = await http
            .get(
              uri,
              headers: const {
                'User-Agent': _userAgent,
                'Accept': 'application/json',
              },
            )
            .timeout(_nominatimTimeout);
        if (resp.statusCode != 200) continue;

        final data = jsonDecode(resp.body);
        if (data is! List) continue;
        for (final e in data) {
          if (e is! Map) continue;
          final map = Map<String, dynamic>.from(e);
          final pLat = double.tryParse(map['lat']?.toString() ?? '');
          final pLon = double.tryParse(map['lon']?.toString() ?? '');
          if (pLat == null || pLon == null) continue;
          final dist = _haversineKm(lat, lon, pLat, pLon);
          if (dist > radiusKm + 0.05) continue;
          final dedupe = '${pLat.toStringAsFixed(5)},${pLon.toStringAsFixed(5)}';
          if (!seen.add(dedupe)) continue;

          final name = (map['name'] ?? map['display_name'] ?? fallbackName)
              .toString()
              .trim();
          final shortName = name.contains(',')
              ? name.split(',').first.trim()
              : name;
          final address = _addressFromNominatim(map) ??
              (map['display_name']?.toString().trim().isNotEmpty == true
                  ? map['display_name'].toString().trim()
                  : _missingAddress);

          list.add(
            NearbyPoi(
              name: shortName.isNotEmpty ? shortName : fallbackName,
              address: address,
              lat: pLat,
              lon: pLon,
              distanceKm: dist,
            ),
          );
        }
      } catch (_) {}
      if (list.length >= limit) break;
    }

    list.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return list.take(limit).toList(growable: false);
  }

  static String? _addressFromNominatim(Map<String, dynamic> map) {
    final addr = map['address'] is Map
        ? Map<String, dynamic>.from(map['address'] as Map)
        : null;
    if (addr == null) return null;

    final streetParts = <String>[];
    for (final k in ['road', 'pedestrian', 'footway', 'residential']) {
      final v = addr[k]?.toString().trim();
      if (v != null && v.isNotEmpty) {
        streetParts.add(v);
        break;
      }
    }
    final house = addr['house_number']?.toString().trim();
    if (house != null && house.isNotEmpty) streetParts.add(house);

    final placeParts = <String>[];
    for (final k in ['suburb', 'city_district', 'city', 'town', 'village', 'municipality']) {
      final v = addr[k]?.toString().trim();
      if (v != null && v.isNotEmpty && !placeParts.contains(v)) {
        placeParts.add(v);
      }
    }

    if (streetParts.isNotEmpty && placeParts.isNotEmpty) {
      return '${streetParts.join(', ')}, ${placeParts.take(2).join(', ')}';
    }
    if (streetParts.isNotEmpty) return streetParts.join(', ');
    if (placeParts.isNotEmpty) return placeParts.take(2).join(', ');
    return null;
  }

  static List<NearbyPoi> _withFallbackAddresses(List<NearbyPoi> list) {
    return list
        .map((p) => p.hasRealAddress
            ? p
            : p.copyWith(
                address:
                    'Координаты: ${p.lat.toStringAsFixed(5)}, ${p.lon.toStringAsFixed(5)}',
              ))
        .toList(growable: false);
  }

  static String _overpassFilter(
    NearbyPoiKind kind,
    int radiusM,
    double lat,
    double lon,
  ) {
    switch (kind) {
      case NearbyPoiKind.serviceStation:
        return '''
nwr["amenity"="car_repair"](around:$radiusM,$lat,$lon);
nwr["shop"="car_repair"](around:$radiusM,$lat,$lon);
''';
      case NearbyPoiKind.inspection:
        // Без тяжёлого regex по name — иначе Overpass часто падает по timeout.
        return '''
nwr["amenity"="vehicle_inspection"](around:$radiusM,$lat,$lon);
nwr["office"="vehicle_inspection"](around:$radiusM,$lat,$lon);
''';
      case NearbyPoiKind.fuel:
        return '''
nwr["amenity"="fuel"](around:$radiusM,$lat,$lon);
''';
      case NearbyPoiKind.parking:
        return '''
nwr["amenity"="parking"](around:$radiusM,$lat,$lon);
nwr["amenity"="parking_entrance"](around:$radiusM,$lat,$lon);
''';
    }
  }

  static String _resolveName(Map<String, dynamic> tags, NearbyPoiKind kind) {
    final raw = (tags['name'] ?? tags['brand'] ?? tags['operator'] ?? '')
        .toString()
        .trim();
    if (raw.isNotEmpty) return raw;
    switch (kind) {
      case NearbyPoiKind.serviceStation:
        return 'Автосервис';
      case NearbyPoiKind.inspection:
        return 'Пункт техосмотра';
      case NearbyPoiKind.fuel:
        return 'АЗС';
      case NearbyPoiKind.parking:
        return 'Парковка';
    }
  }

  static String _resolveAddress(Map<String, dynamic> tags) {
    final full = (tags['addr:full'] ?? tags['address'] ?? '').toString().trim();
    if (full.isNotEmpty) return full;

    final street = (tags['addr:street'] ?? tags['contact:street'] ?? '')
        .toString()
        .trim();
    final house = (tags['addr:housenumber'] ?? tags['contact:housenumber'] ?? '')
        .toString()
        .trim();
    final place = (tags['addr:city'] ??
            tags['addr:town'] ??
            tags['addr:place'] ??
            tags['addr:suburb'] ??
            '')
        .toString()
        .trim();

    if (street.isNotEmpty && house.isNotEmpty) {
      return place.isNotEmpty ? '$street, $house, $place' : '$street, $house';
    }
    if (street.isNotEmpty) {
      return place.isNotEmpty ? '$street, $place' : street;
    }
    if (place.isNotEmpty) return place;
    return _missingAddress;
  }

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(lat1)) *
            math.cos(_rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  static double _rad(double deg) => deg * math.pi / 180.0;

  /// Открыть точку в картах (Web: HTTPS first, без native deep links).
  static Future<bool> openInNavigator({
    required double lat,
    required double lon,
    String? name,
  }) async {
    final label = Uri.encodeComponent(name ?? 'Точка');
    final candidates = <Uri>[
      Uri.parse('https://yandex.ru/maps/?pt=$lon,$lat&z=16&l=map'),
      Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lon',
      ),
      Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lon($label)',
      ),
    ];
    for (final uri in candidates) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  /// Поиск текстом во внешних картах (Web HTTPS).
  static Future<bool> openExternalSearch(String query) async {
    final encoded = Uri.encodeComponent(query);
    final candidates = <Uri>[
      Uri.parse('https://yandex.ru/maps/?text=$encoded'),
      Uri.parse('https://www.google.com/maps/search/?api=1&query=$encoded'),
    ];
    for (final uri in candidates) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  static Future<void> callPhone(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: clean);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }
}
