import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Локальный кэш графика пробега (Экономика) — снижает нагрузку на сервер.
class EconomyMileageCache {
  EconomyMileageCache._();

  static const _version = 1;
  static const defaultMaxAge = Duration(hours: 6);

  static String _key(int carId) => 'economy_mileage_cache_v${_version}_$carId';

  static DateTime _dayKey(DateTime d) =>
      DateTime(d.year, d.month, d.day);

  static String _dayIso(DateTime d) {
    final k = _dayKey(d);
    return '${k.year.toString().padLeft(4, '0')}-'
        '${k.month.toString().padLeft(2, '0')}-'
        '${k.day.toString().padLeft(2, '0')}';
  }

  static DateTime? _parseDayIso(String raw) {
    final parts = raw.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static Future<MileageChartCacheSnapshot?> load(int carId) async {
    if (carId <= 0) return null;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(carId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if ((map['version'] as num?)?.toInt() != _version) return null;
      if ((map['carId'] as num?)?.toInt() != carId) return null;

      final fetchedAtMs = (map['fetchedAtMs'] as num?)?.toInt();
      if (fetchedAtMs == null) return null;

      final kmByDay = <DateTime, int>{};
      final odoEndByDay = <DateTime, int>{};
      final daily = <(DateTime, int)>[];
      final odoLine = <int?>[];

      final rows = map['daily'];
      if (rows is List) {
        for (final row in rows) {
          if (row is! Map) continue;
          final day = _parseDayIso('${row['d'] ?? ''}');
          if (day == null) continue;
          final km = (row['km'] as num?)?.toInt() ?? 0;
          final odoRaw = row['odo'];
          final odo = odoRaw == null ? null : (odoRaw as num?)?.toInt();
          final key = _dayKey(day);
          kmByDay[key] = km;
          if (odo != null) odoEndByDay[key] = odo;
          daily.add((day, km));
          odoLine.add(odo);
        }
      }

      if (daily.isEmpty) return null;

      return MileageChartCacheSnapshot(
        carId: carId,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(fetchedAtMs),
        kmByDay: kmByDay,
        odoEndByDay: odoEndByDay,
        dailySeries: daily,
        odometerLine: odoLine,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> save({
    required int carId,
    required Map<DateTime, int> kmByDay,
    required Map<DateTime, int> odoEndByDay,
    required List<(DateTime, int)> dailySeries,
    required List<int?> odometerLine,
  }) async {
    if (carId <= 0 || dailySeries.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < dailySeries.length; i++) {
      final day = dailySeries[i].$1;
      final km = dailySeries[i].$2;
      final key = _dayKey(day);
      final row = <String, dynamic>{
        'd': _dayIso(day),
        'km': km,
      };
      if (i < odometerLine.length && odometerLine[i] != null) {
        row['odo'] = odometerLine[i];
      } else if (odoEndByDay.containsKey(key)) {
        row['odo'] = odoEndByDay[key];
      }
      rows.add(row);
    }
    final payload = {
      'version': _version,
      'carId': carId,
      'fetchedAtMs': DateTime.now().millisecondsSinceEpoch,
      'daily': rows,
    };
    await prefs.setString(_key(carId), jsonEncode(payload));
  }

  static Future<void> clear(int carId) async {
    if (carId <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(carId));
  }

  static bool isFresh(MileageChartCacheSnapshot? snap, {Duration? maxAge}) {
    if (snap == null) return false;
    final age = DateTime.now().difference(snap.fetchedAt);
    return age <= (maxAge ?? defaultMaxAge);
  }
}

class MileageChartCacheSnapshot {
  const MileageChartCacheSnapshot({
    required this.carId,
    required this.fetchedAt,
    required this.kmByDay,
    required this.odoEndByDay,
    required this.dailySeries,
    required this.odometerLine,
  });

  final int carId;
  final DateTime fetchedAt;
  final Map<DateTime, int> kmByDay;
  final Map<DateTime, int> odoEndByDay;
  final List<(DateTime, int)> dailySeries;
  final List<int?> odometerLine;
}
