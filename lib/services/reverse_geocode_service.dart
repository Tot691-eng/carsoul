import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Обратное геокодирование GPS → адрес (Nominatim), с кэшем в памяти и prefs.
class ReverseGeocodeService {
  ReverseGeocodeService._();

  static final Map<String, String> _memoryCache = {};

  static String _key(double lat, double lon) =>
      '${lat.toStringAsFixed(4)},${lon.toStringAsFixed(4)}';

  static Future<String?> resolveAddress({
    required double lat,
    required double lon,
    SharedPreferences? prefs,
    int? carId,
  }) async {
    final key = _key(lat, lon);
    if (_memoryCache.containsKey(key)) {
      return _memoryCache[key];
    }

    if (prefs != null && carId != null) {
      final cached = prefs.getString('car_${carId}_geocode_$key')?.trim();
      if (cached != null && cached.isNotEmpty) {
        _memoryCache[key] = cached;
        return cached;
      }
    }

    try {
      final uri = Uri.https(
        'nominatim.openstreetmap.org',
        '/reverse',
        {
          'lat': lat.toString(),
          'lon': lon.toString(),
          'format': 'json',
          'accept-language': 'ru',
          'zoom': '18',
        },
      );
      final resp = await http
          .get(
            uri,
            headers: const {'User-Agent': 'CarSoulFlutter/1.0 (telemetry address)'},
          )
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode != 200) return null;

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final addr = data['address'] is Map
          ? Map<String, dynamic>.from(data['address'] as Map)
          : <String, dynamic>{};

      final streetParts = <String>[];
      for (final k in ['road', 'pedestrian', 'footway']) {
        final v = addr[k]?.toString().trim();
        if (v != null && v.isNotEmpty) streetParts.add(v);
      }
      final house = addr['house_number']?.toString().trim();
      if (house != null && house.isNotEmpty) streetParts.add(house);

      final cityParts = <String>[];
      for (final k in ['suburb', 'city_district', 'city', 'town', 'village']) {
        final v = addr[k]?.toString().trim();
        if (v != null && v.isNotEmpty && !cityParts.contains(v)) {
          cityParts.add(v);
        }
      }

      String? result;
      if (streetParts.isNotEmpty && cityParts.isNotEmpty) {
        result = '${streetParts.take(2).join(', ')}, ${cityParts.take(2).join(', ')}';
      } else if (streetParts.isNotEmpty) {
        result = streetParts.take(2).join(', ');
      } else if (cityParts.isNotEmpty) {
        result = cityParts.take(2).join(', ');
      } else {
        final display = data['display_name']?.toString().trim();
        if (display != null && display.isNotEmpty) result = display;
      }

      if (result == null || result.isEmpty) return null;

      _memoryCache[key] = result;
      if (prefs != null && carId != null) {
        await prefs.setString('car_${carId}_geocode_$key', result);
        await prefs.setString('car_${carId}_last_address', result);
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  /// Дополняет merged адресом, если API вернул только координаты.
  static Future<Map<String, dynamic>> enrichMergedWithAddress({
    required Map<String, dynamic> merged,
    required int carId,
    SharedPreferences? prefs,
  }) async {
    final existing = (merged['address'] ??
            merged['addr'] ??
            merged['location_address'])
        ?.toString()
        .trim();
    if (existing != null && existing.isNotEmpty) {
      return merged;
    }

    final lat = (merged['latitude'] as num?)?.toDouble() ??
        double.tryParse(merged['latitude']?.toString() ?? '');
    final lon = (merged['longitude'] as num?)?.toDouble() ??
        double.tryParse(merged['longitude']?.toString() ?? '');
    if (lat == null || lon == null) return merged;

    final p = prefs ?? await SharedPreferences.getInstance();
    final address = await resolveAddress(lat: lat, lon: lon, prefs: p, carId: carId);
    if (address == null || address.isEmpty) return merged;

    final out = Map<String, dynamic>.from(merged);
    out['address'] = address;
    return out;
  }
}
