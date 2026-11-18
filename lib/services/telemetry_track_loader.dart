import 'api_service.dart';
import '../utils/telemetry_time_utils.dart';

/// Загрузка трека за интервал [fromUtc, toUtc].
///
/// Для суток и длиннее режем на суточные окна: иначе один равномерный sample
/// по всей неделе прореживает свежий день так, что GpsSegmentFilter рвёт
/// сегменты (ложные «телепорты»), и часть суточного трека пропадает.
///
/// Жёсткий [maxTotalPoints] обязателен: плотный DTM (~раз в 2 с) + старый
/// recursive split легко давали 50–100k+ точек → OOM / ANR на карте.
class TelemetryTrackLoader {
  /// Потолок точек на весь период (карта + sanitize + MapKit).
  static const int maxTotalPoints = 4500;

  static Future<List<Map<String, dynamic>>> fetchPoints({
    required ApiService api,
    required int carId,
    required DateTime fromUtc,
    required DateTime toUtc,
    int pageLimit = 2500,
    int maxPages = 40,
    int maxTotal = maxTotalPoints,
  }) async {
    var floor = fromUtc.toUtc();
    var ceiling = toUtc.toUtc();
    if (floor.isAfter(ceiling)) {
      final tmp = floor;
      floor = ceiling;
      ceiling = tmp;
    }

    final spanSec = ceiling.difference(floor).inSeconds;
    if (spanSec <= 0) return const [];

    final seen = <String>{};
    final all = <Map<String, dynamic>>[];

    void ingest(List<dynamic> items, {bool applyRange = true}) {
      for (final raw in items) {
        if (raw is! Map) continue;
        final m = Map<String, dynamic>.from(raw);
        final ts = TelemetryTimeUtils.parseUtc(m['timestamp']);
        final lat = m['latitude'];
        final lon = m['longitude'];
        if (applyRange && ts != null) {
          if (ts.isBefore(floor) || ts.isAfter(ceiling)) continue;
        }
        final key = ts != null
            ? '${ts.toIso8601String()}|$lat|$lon'
            : 'nots|$lat|$lon|${all.length}';
        if (!seen.add(key)) continue;
        all.add(m);
      }
    }

    // Длинные периоды — по суткам (свежий день не теряется в downsample).
    if (spanSec > 36 * 3600) {
      await _fetchDayChunks(
        api: api,
        carId: carId,
        floor: floor,
        ceiling: ceiling,
        pageLimit: pageLimit,
        maxPages: maxPages,
        maxTotal: maxTotal,
        ingest: ingest,
        currentCount: () => all.length,
      );
    } else {
      final effectiveLimit = _limitForSpan(spanSec, pageLimit)
          .clamp(1, maxTotal)
          .toInt();
      final first = await api.getTelemetryTrack(
        carId,
        fromIso: floor.toIso8601String(),
        toIso: ceiling.toIso8601String(),
        limit: effectiveLimit,
      );
      final firstItems = first['items'];
      if (firstItems is List) ingest(firstItems);

      // Split только если ответ «полный», но точек мало для отрисовки —
      // бэкенд при from+to уже отдаёт равномерный sample, поэтому глубокий
      // recursive split только раздувает объём и валит UI.
      if (firstItems is List &&
          firstItems.length >= effectiveLimit &&
          all.length < (maxTotal * 0.6).floor() &&
          maxPages > 1) {
        await _fetchSplitWindows(
          api: api,
          carId: carId,
          floor: floor,
          ceiling: ceiling,
          limit: effectiveLimit,
          depth: 0,
          maxDepth: 1,
          maxTotal: maxTotal,
          ingest: ingest,
          currentCount: () => all.length,
        );
      }
    }

    // Fallback: пагинация только по `to` (если with-range пусто).
    if (all.isEmpty && maxPages > 0) {
      final effectiveLimit = _limitForSpan(spanSec, pageLimit)
          .clamp(1, maxTotal)
          .toInt();
      var cursorTo = ceiling;
      for (var page = 0; page < maxPages; page++) {
        if (all.length >= maxTotal) break;
        final res = await api.getTelemetryTrack(
          carId,
          toIso: cursorTo.toIso8601String(),
          limit: effectiveLimit,
        );
        final items = res['items'];
        if (items is! List || items.isEmpty) break;

        DateTime? oldest;
        var added = 0;
        for (final raw in items) {
          if (raw is! Map) continue;
          final m = Map<String, dynamic>.from(raw);
          final ts = TelemetryTimeUtils.parseUtc(m['timestamp']);
          if (ts == null) continue;
          if (ts.isBefore(floor)) continue;
          if (ts.isAfter(cursorTo)) continue;
          final lat = m['latitude'];
          final lon = m['longitude'];
          final key = '${ts.toIso8601String()}|$lat|$lon';
          if (!seen.add(key)) continue;
          all.add(m);
          added++;
          if (oldest == null || ts.isBefore(oldest)) oldest = ts;
          if (all.length >= maxTotal) break;
        }

        if (oldest == null) break;
        if (!oldest.isAfter(floor)) break;
        final nextTo = oldest.subtract(const Duration(milliseconds: 1));
        if (!nextTo.isBefore(cursorTo)) break;
        cursorTo = nextTo;
        if (added == 0) continue;
      }
    }

    all.sort((a, b) {
      final ta = TelemetryTimeUtils.parseUtc(a['timestamp']);
      final tb = TelemetryTimeUtils.parseUtc(b['timestamp']);
      if (ta == null && tb == null) return 0;
      if (ta == null) return -1;
      if (tb == null) return 1;
      return ta.compareTo(tb);
    });
    return _downsampleMaps(all, maxTotal);
  }

  static Future<void> _fetchDayChunks({
    required ApiService api,
    required int carId,
    required DateTime floor,
    required DateTime ceiling,
    required int pageLimit,
    required int maxPages,
    required int maxTotal,
    required void Function(List<dynamic> items) ingest,
    required int Function() currentCount,
  }) async {
    // Свежие сутки первыми — если лимит окон кончится, хвост не потеряем.
    final windows = <(DateTime, DateTime)>[];
    var cursor = ceiling;
    while (cursor.isAfter(floor)) {
      final start = cursor.subtract(const Duration(hours: 24));
      final a = start.isBefore(floor) ? floor : start;
      windows.add((a, cursor));
      cursor = a;
    }

    // На неделю достаточно 7 окон; бюджет точек делим поровну.
    final maxWindows = maxPages.clamp(1, 7);
    final dayBudget = (maxTotal / maxWindows).ceil().clamp(400, 1200);
    final dayLimit = _limitForSpan(24 * 3600, pageLimit)
        .clamp(1, dayBudget)
        .toInt();
    var used = 0;
    for (final (a, b) in windows) {
      if (used >= maxWindows) break;
      if (currentCount() >= maxTotal) break;
      if (!b.isAfter(a)) continue;
      used++;
      final remaining = maxTotal - currentCount();
      if (remaining <= 0) break;
      final reqLimit = dayLimit.clamp(1, remaining);
      final res = await api.getTelemetryTrack(
        carId,
        fromIso: a.toIso8601String(),
        toIso: b.toIso8601String(),
        limit: reqLimit,
      );
      final items = res['items'];
      if (items is! List || items.isEmpty) continue;
      ingest(items);
      // Не дробим сутки дальше: бэкенд уже отдал равномерный sample.
    }
  }

  static int _limitForSpan(int spanSec, int pageLimit) {
    if (spanSec <= 3600) return 3000; // 1 ч
    if (spanSec <= 86400) return 2500; // сутки
    if (spanSec <= 7 * 86400) return 2000;
    return pageLimit.clamp(800, 2500);
  }

  static Future<void> _fetchSplitWindows({
    required ApiService api,
    required int carId,
    required DateTime floor,
    required DateTime ceiling,
    required int limit,
    required int depth,
    required int maxDepth,
    required int maxTotal,
    required void Function(List<dynamic> items) ingest,
    required int Function() currentCount,
  }) async {
    if (depth >= maxDepth) return;
    if (currentCount() >= maxTotal) return;
    final mid = floor.add(
      Duration(milliseconds: ceiling.difference(floor).inMilliseconds ~/ 2),
    );
    if (!mid.isAfter(floor) && !mid.isBefore(ceiling)) return;

    for (final (a, b) in [(floor, mid), (mid, ceiling)]) {
      if (!b.isAfter(a)) continue;
      if (currentCount() >= maxTotal) return;
      final remaining = maxTotal - currentCount();
      if (remaining <= 0) return;
      final reqLimit = limit.clamp(1, remaining);
      final res = await api.getTelemetryTrack(
        carId,
        fromIso: a.toIso8601String(),
        toIso: b.toIso8601String(),
        limit: reqLimit,
      );
      final items = res['items'];
      if (items is! List || items.isEmpty) continue;
      ingest(items);
      // Глубина уже ограничена maxDepth=1 — без рекурсивного взрыва.
    }
  }

  /// Равномерное прореживание, сохраняя первую и последнюю точки.
  static List<Map<String, dynamic>> _downsampleMaps(
    List<Map<String, dynamic>> points,
    int maxPoints,
  ) {
    if (points.length <= maxPoints || maxPoints < 2) return points;
    final out = <Map<String, dynamic>>[points.first];
    final inner = maxPoints - 2;
    if (inner <= 0) {
      out.add(points.last);
      return out;
    }
    final step = (points.length - 1) / (inner + 1);
    for (var i = 1; i <= inner; i++) {
      final idx = (i * step).round().clamp(1, points.length - 2);
      out.add(points[idx]);
    }
    out.add(points.last);
    return out;
  }
}
