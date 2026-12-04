import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Локальная история хаб-чата (slim Android ChatPersistenceService).
class ChatPersistenceService {
  ChatPersistenceService._();

  static const maxMessages = 48;

  static String _key(int carId) => 'web_hub_chat_v1_$carId';

  static Future<List<Map<String, dynamic>>> load(int carId) async {
    if (carId <= 0) return const [];
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(carId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final e in decoded)
          if (e is Map) Map<String, dynamic>.from(e),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> save(int carId, List<Map<String, dynamic>> messages) async {
    if (carId <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    var list = messages;
    if (list.length > maxMessages) {
      list = list.sublist(list.length - maxMessages);
    }
    await prefs.setString(_key(carId), jsonEncode(list));
  }

  static Future<void> clear(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(carId));
  }
}
