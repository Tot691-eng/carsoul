import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/saved_place.dart';

/// Загрузка/сохранение личных точек карты (паритет Android `SavedPlacesStorage`).
/// Привязка к учётной записи (email), не к машине.
class SavedPlacesStorage {
  SavedPlacesStorage._();

  static const String keyBase = 'map_saved_places';

  static String normalizeEmail(String? userEmail) {
    final email = (userEmail ?? '').trim();
    return email.isEmpty ? 'anon' : email.toLowerCase();
  }

  /// Аккаунт-уровень: `map_saved_places:{email}`
  static String storageKey({required String userEmail}) {
    return '$keyBase:${normalizeEmail(userEmail)}';
  }

  static List<SavedPlace> _parseList(List<String>? jsonList) {
    if (jsonList == null || jsonList.isEmpty) return [];
    final out = <SavedPlace>[];
    for (final s in jsonList) {
      try {
        out.add(
          SavedPlace.fromJson(
            Map<String, dynamic>.from(jsonDecode(s) as Map),
          ),
        );
      } catch (_) {}
    }
    return out;
  }

  static String _placeDedupKey(SavedPlace p) {
    if (p.id.trim().isNotEmpty) return 'id:${p.id.trim()}';
    return 'geo:${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}:'
        '${p.name.trim().toLowerCase()}';
  }

  static List<SavedPlace> _mergeUnique(Iterable<List<SavedPlace>> batches) {
    final byKey = <String, SavedPlace>{};
    for (final batch in batches) {
      for (final p in batch) {
        byKey.putIfAbsent(_placeDedupKey(p), () => p);
      }
    }
    return byKey.values.toList();
  }

  static Future<List<SavedPlace>> load({
    required SharedPreferences prefs,
    required String userEmail,
    int? carId,
  }) async {
    final canonical = storageKey(userEmail: userEmail);
    var places = _parseList(prefs.getStringList(canonical));
    if (places.isNotEmpty) return places;

    final email = normalizeEmail(userEmail);
    final batches = <List<SavedPlace>>[];
    final keysToMigrate = <String>{};

    for (final key in prefs.getKeys()) {
      if (!key.startsWith('$keyBase:')) continue;
      if (key == canonical) continue;
      final rest = key.substring(keyBase.length + 1);
      final isLegacyForUser = rest.startsWith('$email:') ||
          rest.startsWith('anon:') ||
          rest.startsWith(':') ||
          (email != 'anon' && rest == 'anon');
      if (!isLegacyForUser && email != 'anon') {
        if (!rest.startsWith('anon:') && !rest.startsWith(':')) continue;
      }
      final parsed = _parseList(prefs.getStringList(key));
      if (parsed.isEmpty) continue;
      batches.add(parsed);
      keysToMigrate.add(key);
    }

    final explicit = <String>{
      '$keyBase::',
      '$keyBase:anon',
      if (email != 'anon') '$keyBase:$email',
    };
    if (carId != null && carId > 0) {
      explicit.addAll({
        '$keyBase::$carId',
        '$keyBase:anon:$carId',
        if (email != 'anon') '$keyBase:$email:$carId',
      });
    }
    for (final key in explicit) {
      if (key == canonical || keysToMigrate.contains(key)) continue;
      final parsed = _parseList(prefs.getStringList(key));
      if (parsed.isEmpty) continue;
      batches.add(parsed);
      keysToMigrate.add(key);
    }

    places = _mergeUnique(batches);
    if (places.isEmpty) return [];

    await prefs.setStringList(
      canonical,
      places.map((p) => jsonEncode(p.toJson())).toList(),
    );
    return places;
  }

  static Future<void> save({
    required SharedPreferences prefs,
    required String userEmail,
    required List<SavedPlace> places,
  }) async {
    final key = storageKey(userEmail: userEmail);
    await prefs.setStringList(
      key,
      places.map((p) => jsonEncode(p.toJson())).toList(),
    );
  }
}
