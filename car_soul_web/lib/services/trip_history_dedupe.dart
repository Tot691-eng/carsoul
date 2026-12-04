import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Дедуп списка поездок телематики: один старт → одна запись.
/// Приоритет source, содержащего tracker/telem (не phone).
class TripHistoryDedupe {
  TripHistoryDedupe._();

  static String _hiddenKey(int carId) => 'trip_history_hidden_ids_$carId';

  static Future<Set<String>> loadHiddenTripIds(int carId) async {
    if (carId <= 0) return {};
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_hiddenKey(carId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final list = jsonDecode(raw);
      if (list is List) {
        return list.map((e) => '$e').where((e) => e.isNotEmpty).toSet();
      }
    } catch (_) {}
    return {};
  }

  static Future<void> hideTripId(int carId, String tripId) async {
    if (carId <= 0 || tripId.isEmpty) return;
    final set = await loadHiddenTripIds(carId);
    set.add(tripId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_hiddenKey(carId), jsonEncode(set.toList()));
  }

  static String tripIdOf(Map<String, dynamic> m) {
    final id = m['id'] ?? m['trip_id'] ?? m['uuid'];
    if (id != null && '$id'.trim().isNotEmpty) return '$id';
    return _startKey(m);
  }

  static List<Map<String, dynamic>> applyHidden(
    List<Map<String, dynamic>> raw, {
    required Set<String> hidden,
  }) {
    if (hidden.isEmpty) return raw;
    return [
      for (final m in raw)
        if (!hidden.contains(tripIdOf(m))) m,
    ];
  }

  static bool _isTrackerSource(String? raw) {
    final s = (raw ?? '').toLowerCase();
    if (s.isEmpty) return true; // backend default — трекер
    if (s.contains('phone') || s.contains('device') || s.contains('app')) {
      return false;
    }
    return true;
  }

  static String _startKey(Map<String, dynamic> m) {
    final started = '${m['started_at'] ?? m['start'] ?? ''}'.trim();
    if (started.isEmpty) return '${m.hashCode}';
    final dt = DateTime.tryParse(started);
    if (dt == null) return started;
    final utc = dt.toUtc();
    // Окно 1 мин — защита от дублей с разным ms.
    return '${utc.year}-${utc.month}-${utc.day}T${utc.hour}:${utc.minute}';
  }

  static List<Map<String, dynamic>> dedupe(List<Map<String, dynamic>> raw) {
    final best = <String, Map<String, dynamic>>{};
    for (final m in raw) {
      final key = _startKey(m);
      final prev = best[key];
      if (prev == null) {
        best[key] = m;
        continue;
      }
      final prevTracker = _isTrackerSource(
        '${prev['source'] ?? prev['provider'] ?? ''}',
      );
      final nextTracker = _isTrackerSource(
        '${m['source'] ?? m['provider'] ?? ''}',
      );
      if (nextTracker && !prevTracker) {
        best[key] = m;
      }
    }
    return best.values.toList();
  }
}
