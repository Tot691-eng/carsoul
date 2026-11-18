import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/saved_place.dart';
import 'constants.dart';

/// Загрузка пользовательских точек с карты.
/// Привязка к учётной записи (email), не к машине.
class SavedPlacesStorage {
  SavedPlacesStorage._();

  static String normalizeEmail(String? userEmail) {
    final email = (userEmail ?? '').trim();
    return email.isEmpty ? 'anon' : email;
  }

  /// Аккаунт-уровень: `map_saved_places:{email}`
  static String storageKey({required String userEmail}) {
    return '${AppConstants.savedPlacesKeyBase}:${normalizeEmail(userEmail)}';
  }

  @Deprecated('Places are account-scoped; use storageKey(userEmail:)')
  static String storageKeyForCar({required String userEmail, required int carId}) {
    return '${storageKey(userEmail: userEmail)}:$carId';
  }

  static List<SavedPlace> _parseList(List<String>? jsonList) {
    if (jsonList == null || jsonList.isEmpty) return [];
    final out = <SavedPlace>[];
    for (final s in jsonList) {
      try {
        out.add(SavedPlace.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map)));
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
    @Deprecated('Ignored: places are account-scoped') int? carId,
  }) async {
    final canonical = storageKey(userEmail: userEmail);
    var places = _parseList(prefs.getStringList(canonical));
    if (places.isNotEmpty) return places;

    final email = normalizeEmail(userEmail);
    final batches = <List<SavedPlace>>[];
    final keysToMigrate = <String>{};

    // Старые ключи: per-car и пустой email.
    for (final key in prefs.getKeys()) {
      if (!key.startsWith('${AppConstants.savedPlacesKeyBase}:')) continue;
      if (key == canonical) continue;
      final rest = key.substring(AppConstants.savedPlacesKeyBase.length + 1);
      // Форматы: `{email}:{carId}` | `:{carId}` | `anon:{carId}` | `{email}`
      if (rest == email) continue;
      final isLegacyForUser = rest.startsWith('$email:') ||
          rest.startsWith('anon:') ||
          rest.startsWith(':') ||
          (email != 'anon' && rest == 'anon');
      if (!isLegacyForUser && email != 'anon') {
        // Чужой аккаунт не трогаем.
        if (!rest.startsWith('anon:') && !rest.startsWith(':')) continue;
      }
      final parsed = _parseList(prefs.getStringList(key));
      if (parsed.isEmpty) continue;
      batches.add(parsed);
      keysToMigrate.add(key);
    }

    // Явные legacy-варианты на случай пустого getKeys фильтра.
    final explicit = <String>{
      '${AppConstants.savedPlacesKeyBase}::',
      '${AppConstants.savedPlacesKeyBase}:anon',
      if (email != 'anon') '${AppConstants.savedPlacesKeyBase}:$email',
    };
    if (carId != null && carId > 0) {
      explicit.addAll({
        '${AppConstants.savedPlacesKeyBase}::$carId',
        '${AppConstants.savedPlacesKeyBase}:anon:$carId',
        if (email != 'anon') '${AppConstants.savedPlacesKeyBase}:$email:$carId',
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
}
