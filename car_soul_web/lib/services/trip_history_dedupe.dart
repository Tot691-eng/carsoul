/// Дедуп списка поездок телематики: один старт → одна запись.
/// Приоритет source, содержащего tracker/telem (не phone).
class TripHistoryDedupe {
  TripHistoryDedupe._();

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
