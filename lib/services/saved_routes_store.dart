import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/geo_point.dart';
import '../models/route_difficulty.dart';
import '../models/saved_route.dart';

class SavedRoutesStore {
  static String _key(int? userId) => 'user_${userId ?? 0}_saved_routes_v1';

  static Future<List<SavedRoute>> load({int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId));
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => SavedRoute.fromJson(Map<String, dynamic>.from(e)))
          .toList()
        ..sort((a, b) => b.createdMs.compareTo(a.createdMs));
    } catch (_) {
      return [];
    }
  }

  /// Явно сохранённые маршруты / GPX — раздел «Маршруты».
  static Future<List<SavedRoute>> loadLibrary({int? userId}) async {
    final all = await load(userId: userId);
    return all.where((r) => r.isLibraryRoute).toList();
  }

  /// Поездки (телефон / трекер) — «История», не библиотека маршрутов.
  static Future<List<SavedRoute>> loadTrips({int? userId}) async {
    final all = await load(userId: userId);
    return all.where((r) => !r.isLibraryRoute).toList();
  }

  static Future<void> saveAll(List<SavedRoute> routes, {int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(routes.map((r) => r.toJson()).toList());
    await prefs.setString(_key(userId), encoded);
  }

  static Future<SavedRoute> insert({
    required SavedRoute draft,
    int? userId,
  }) async {
    final all = await load(userId: userId);
    final id = all.isEmpty
        ? 1
        : all.map((e) => e.id).reduce((a, b) => a > b ? a : b) + 1;
    final route = draft.copyWith(
      id: id,
      track: thin(draft.track, maxSketchPoints),
      trackTimesMs: thin(draft.trackTimesMs, maxSketchPoints),
      createdMs: draft.createdMs > 0
          ? draft.createdMs
          : DateTime.now().millisecondsSinceEpoch,
    );
    all.insert(0, route);
    all.sort((a, b) => b.createdMs.compareTo(a.createdMs));
    if (all.length > maxKept) all.removeRange(maxKept, all.length);
    await saveAll(all, userId: userId);
    return route;
  }

  static const int maxKept = 40;
  static const int maxSketchPoints = 80;

  static List<T> thin<T>(List<T> items, int max) {
    if (items.length <= max) return items;
    final out = <T>[];
    final step = (items.length - 1) / (max - 1);
    for (var i = 0; i < max; i++) {
      out.add(items[(i * step).round()]);
    }
    return out;
  }

  static Future<void> update(SavedRoute route, {int? userId}) async {
    final all = await load(userId: userId);
    final ix = all.indexWhere((e) => e.id == route.id);
    if (ix < 0) return;
    all[ix] = route;
    await saveAll(all, userId: userId);
  }

  static Future<void> delete(int id, {int? userId}) async {
    final all = await load(userId: userId);
    all.removeWhere((e) => e.id == id);
    await saveAll(all, userId: userId);
  }

  /// Три вымышленных маршрута по Москве для входа demo/demo. Один раз.
  static Future<void> ensureDemoSamples({int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final flag = 'demo_routes_seeded_v1_${userId ?? 0}';
    if (prefs.getBool(flag) == true) return;
    final existing = await load(userId: userId);
    if (existing.isEmpty) {
      for (final draft in _demoDrafts()) {
        await insert(draft: draft, userId: userId);
      }
    }
    await prefs.setBool(flag, true);
  }

  static List<SavedRoute> _demoDrafts() {
    final now = DateTime.now().millisecondsSinceEpoch;
    SavedRoute route({
      required String title,
      required RouteDifficulty difficulty,
      required String notes,
      required List<GeoPoint> track,
      required double distanceKm,
      required int ageHours,
    }) {
      final start = now - ageHours * 3600 * 1000;
      return SavedRoute(
        id: 0,
        title: title,
        distanceKm: distanceKm,
        difficulty: difficulty,
        notes: notes,
        track: track,
        trackTimesMs: [
          for (var i = 0; i < track.length; i++)
            start + (i * 4 * 60 * 1000),
        ],
        createdMs: start,
        isLibraryRoute: true,
      );
    }

    return [
      route(
        title: 'Демо: вечер по центру',
        difficulty: RouteDifficulty.easy,
        notes: 'Короткая петля вокруг Кремля. Вымышленный маршрут, без трекера.',
        distanceKm: 6.4,
        ageHours: 5,
        track: const [
          GeoPoint(55.7558, 37.6173),
          GeoPoint(55.7608, 37.6235),
          GeoPoint(55.7632, 37.6320),
          GeoPoint(55.7584, 37.6405),
          GeoPoint(55.7510, 37.6388),
          GeoPoint(55.7462, 37.6280),
          GeoPoint(55.7488, 37.6165),
          GeoPoint(55.7558, 37.6173),
        ],
      ),
      route(
        title: 'Демо: Кремль — ВДНХ',
        difficulty: RouteDifficulty.medium,
        notes: 'Прогулочный выезд на северо-восток. Вымышленный маршрут.',
        distanceKm: 12.8,
        ageHours: 30,
        track: const [
          GeoPoint(55.7558, 37.6173),
          GeoPoint(55.7680, 37.6280),
          GeoPoint(55.7820, 37.6360),
          GeoPoint(55.7980, 37.6385),
          GeoPoint(55.8160, 37.6340),
          GeoPoint(55.8295, 37.6330),
        ],
      ),
      route(
        title: 'Демо: на дачу, Киевское',
        difficulty: RouteDifficulty.hard,
        notes: 'Дальняя поездка на юго-запад. Вымышленный маршрут.',
        distanceKm: 28.5,
        ageHours: 54,
        track: const [
          GeoPoint(55.7520, 37.6100),
          GeoPoint(55.7400, 37.5750),
          GeoPoint(55.7220, 37.5300),
          GeoPoint(55.6980, 37.4700),
          GeoPoint(55.6720, 37.4100),
          GeoPoint(55.6480, 37.3550),
        ],
      ),
    ];
  }
}
