import 'package:shared_preferences/shared_preferences.dart';

/// Безопасное чтение int из SharedPreferences (старые сборки могли писать строку).
int? prefsTryGetInt(SharedPreferences prefs, String key) {
  try {
    final v = prefs.getInt(key);
    if (v != null) return v;
  } catch (_) {}
  final s = prefs.getString(key);
  if (s == null || s.trim().isEmpty) return null;
  return int.tryParse(s.trim());
}

int prefsGetInt(SharedPreferences prefs, String key, {int fallback = 0}) {
  return prefsTryGetInt(prefs, key) ?? fallback;
}

int? parseJsonInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw.toString().trim());
}

int parseJsonIntOr(dynamic raw, int fallback) =>
    parseJsonInt(raw) ?? fallback;
