import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/community_map_point.dart';
import 'saved_places_storage.dart';

/// Persist community layer + category filter (Android in-session → Web prefs).
class CommunityMapPrefs {
  CommunityMapPrefs._();

  static String _key(String userEmail) =>
      'community_map_prefs_v1:${SavedPlacesStorage.normalizeEmail(userEmail)}';

  static Future<({bool layerOn, Set<String> categories})> load(
    String? userEmail,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userEmail ?? ''));
    if (raw == null || raw.isEmpty) {
      return (
        layerOn: false,
        categories: {...CommunityMapCategories.allIds},
      );
    }
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final layerOn = map['layer_on'] == true;
      final catsRaw = map['categories'];
      final cats = <String>{};
      if (catsRaw is List) {
        for (final e in catsRaw) {
          final id = '$e'.trim();
          if (CommunityMapCategories.allIds.contains(id)) cats.add(id);
        }
      }
      if (cats.isEmpty) cats.addAll(CommunityMapCategories.allIds);
      return (layerOn: layerOn, categories: cats);
    } catch (_) {
      return (
        layerOn: false,
        categories: {...CommunityMapCategories.allIds},
      );
    }
  }

  static Future<void> save({
    required String? userEmail,
    required bool layerOn,
    required Set<String> categories,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode({
      'layer_on': layerOn,
      'categories': categories.toList()..sort(),
    });
    await prefs.setString(_key(userEmail ?? ''), payload);
  }
}
