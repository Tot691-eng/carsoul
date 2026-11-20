import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'route_plan.dart';

/// Сохраняет «откуда» между картой и чатом (MapScreen может пересоздаться).
class RouteFromPendingStore {
  RouteFromPendingStore._();

  static const key = 'carsoul_route_from_pending_v1';

  static Future<RouteLatLon?> load(SharedPreferences prefs) async {
    final raw = (prefs.getString(key) ?? '').trim();
    if (raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      final lat = (map['lat'] as num?)?.toDouble();
      final lon = (map['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      final p = RouteLatLon(lat: lat, lon: lon);
      return p.isValid ? p : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(SharedPreferences prefs, RouteLatLon origin) async {
    if (!origin.isValid) {
      await clear(prefs);
      return;
    }
    await prefs.setString(
      key,
      jsonEncode({'lat': origin.lat, 'lon': origin.lon}),
    );
  }

  static Future<void> clear(SharedPreferences prefs) async {
    await prefs.remove(key);
  }
}
