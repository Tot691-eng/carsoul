import 'dart:math' as math;

/// Точка GPS для расчёта пробега.
class GpsTrackPoint {
  final double latitude;
  final double longitude;
  final DateTime? timestamp;

  const GpsTrackPoint({
    required this.latitude,
    required this.longitude,
    this.timestamp,
  });
}

/// Точка для отрисовки трека после удаления прострелов.
class SanitizedGpsPoint {
  final double latitude;
  final double longitude;
  final DateTime? timestamp;
  /// true — вставлена между «хорошими» точками вместо прострела (не для маркеров).
  final bool synthetic;
  /// Короткий разрыв (глушение / outage): желательно достроить по дорогам.
  final bool needsRoadFill;
  /// Долгое отсутствие данных (сервис / стоянка днями): новый сегмент полилинии,
  /// без «фантастического» маршрута между далёкими якорями.
  final bool breakBefore;

  const SanitizedGpsPoint({
    required this.latitude,
    required this.longitude,
    this.timestamp,
    this.synthetic = false,
    this.needsRoadFill = false,
    this.breakBefore = false,
  });

  SanitizedGpsPoint copyWith({
    double? latitude,
    double? longitude,
    DateTime? timestamp,
    bool? synthetic,
    bool? needsRoadFill,
    bool? breakBefore,
  }) {
    return SanitizedGpsPoint(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      timestamp: timestamp ?? this.timestamp,
      synthetic: synthetic ?? this.synthetic,
      needsRoadFill: needsRoadFill ?? this.needsRoadFill,
      breakBefore: breakBefore ?? this.breakBefore,
    );
  }
}

/// Единые правила отсечения GPS-«прострелов» для трека, одометра и отрисовки.
class GpsSegmentFilter {
  static const double minSegmentKm = 0.02; // ~20 м
  static const double maxTeleportKm = 500.0;
  static const double maxSpeedKmh = 200.0;

  /// Чуть жёстче для карты: городские «телепорты» с правдоподобным Δt.
  static const double maxDisplaySpeedKmh = 160.0;

  /// Не достраивать прямой «хордой» большие разрывы в sanitize —
  /// их заполняет дорожный роутер (Yandex Driving), иначе линейно.
  static const double maxInterpolateGapKm = 1.2;
  static const int maxInterpolateGapSec = 90;

  /// Короткий outage (глушение в тоннеле и т.п.) — можно достроить по дорогам.
  /// Дольше / дальше — это отсутствие поездки, сегмент рвём.
  static const int maxRoadFillGapSec = 20 * 60; // 20 мин
  static const double maxRoadFillGapKm = 25.0;

  /// Нога прострела для соседского теста (км).
  static const double minSpikeLegKm = 0.7;

  /// Если путь через точку длиннее прямой «через соседей» в N раз — это шип.
  static const double spikeDetourRatio = 2.5;

  /// Короткий «улет и возврат» (сек) — почти наверняка GPS-прострел.
  static const int spikeShortSpanSec = 180;

  /// Соседи считаются «почти в одной точке» (км).
  static const double spikeNearChordKm = 0.35;

  /// После обрыва GPS: сколько взаимно согласованных точек вернуть в трек.
  static const int outageRecoveryMinPoints = 3;
  static const double outageRecoveryMinPathKm = 0.25;

  static bool isTrustworthyCoord(double lat, double lon) {
    if (lat.isNaN || lon.isNaN || lat.isInfinite || lon.isInfinite) {
      return false;
    }
    if (lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) {
      return false;
    }
    // Null Island и «почти ноль» после глушения GPS.
    if (lat.abs() < 0.01 && lon.abs() < 0.01) return false;
    return true;
  }

  /// Можно ли учитывать сегмент в пробеге / рисовать линию между точками.
  static bool isTrustworthySegmentKm({
    required double distanceKm,
    int? dtSeconds,
    double maxSpeed = maxSpeedKmh,
  }) {
    if (distanceKm < minSegmentKm) return false;
    if (distanceKm > maxTeleportKm) return false;
    if (dtSeconds != null) {
      if (dtSeconds <= 0) return false;
      final vKmh = distanceKm / (dtSeconds / 3600.0);
      if (vKmh > maxSpeed) return false;
      return true;
    }
    // Без времени — не доверяем длинным скачкам (как на карте трека).
    if (distanceKm > 20.0) return false;
    return true;
  }

  static bool isLargeDisplayGap({
    required double distanceKm,
    int? dtSeconds,
  }) {
    if (distanceKm >= maxInterpolateGapKm) return true;
    if (dtSeconds != null && dtSeconds >= maxInterpolateGapSec) return true;
    return false;
  }

  /// Разрыв ещё можно аккуратно достроить (глушение), а не «поездка за неделю».
  static bool isFillableOutageGap({
    required double distanceKm,
    int? dtSeconds,
  }) {
    if (distanceKm > maxRoadFillGapKm) return false;
    if (dtSeconds != null && dtSeconds > maxRoadFillGapSec) return false;
    // Без времени — не угадываем длинную стоянку дорожным маршрутом.
    if (dtSeconds == null && distanceKm > maxInterpolateGapKm) return false;
    return isLargeDisplayGap(distanceKm: distanceKm, dtSeconds: dtSeconds);
  }

  /// Долгое молчание телеметрии: не соединять полилинией.
  static bool isAbsenceGap({
    required double distanceKm,
    int? dtSeconds,
  }) {
    if (!isLargeDisplayGap(distanceKm: distanceKm, dtSeconds: dtSeconds)) {
      return false;
    }
    return !isFillableOutageGap(distanceKm: distanceKm, dtSeconds: dtSeconds);
  }

  /// Потолок точек для sanitize/отрисовки (защита от ANR/OOM на неделе DTM).
  static const int maxSanitizePoints = 4000;

  /// Равномерное прореживание с сохранением краёв.
  static List<GpsTrackPoint> downsampleForDisplay(
    List<GpsTrackPoint> source, {
    int maxPoints = maxSanitizePoints,
  }) {
    if (source.length <= maxPoints || maxPoints < 2) return source;
    final out = <GpsTrackPoint>[source.first];
    final inner = maxPoints - 2;
    if (inner <= 0) {
      out.add(source.last);
      return out;
    }
    final step = (source.length - 1) / (inner + 1);
    for (var i = 1; i <= inner; i++) {
      final idx = (i * step).round().clamp(1, source.length - 2);
      out.add(source[idx]);
    }
    out.add(source.last);
    return out;
  }

  /// Убрать прострелы. Короткие дыры — линия / дорожный роутер;
  /// долгое отсутствие данных — разрыв сегмента (без фантастического маршрута).
  ///
  /// Сырые точки в БД не трогаем — только вид трека. Пробег по-прежнему
  /// считает только реальные сегменты без synthetic-вставок.
  static List<SanitizedGpsPoint> sanitizeTrackForDisplay(
    List<GpsTrackPoint> source, {
    double maxSpeed = maxDisplaySpeedKmh,
    int maxPoints = maxSanitizePoints,
  }) {
    if (source.isEmpty) return const [];

    final cleaned = <GpsTrackPoint>[];
    for (final p in source) {
      if (!isTrustworthyCoord(p.latitude, p.longitude)) continue;
      cleaned.add(p);
    }
    var pts = downsampleForDisplay(
      dedupeConsecutive(cleaned),
      maxPoints: maxPoints,
    );
    if (pts.isEmpty) return const [];
    if (pts.length == 1) {
      return [
        SanitizedGpsPoint(
          latitude: pts.first.latitude,
          longitude: pts.first.longitude,
          timestamp: pts.first.timestamp,
        ),
      ];
    }

    pts = _trimEdgeOutliers(pts, maxSpeed: maxSpeed);
    if (pts.isEmpty) return const [];
    if (pts.length == 1) {
      return [
        SanitizedGpsPoint(
          latitude: pts.first.latitude,
          longitude: pts.first.longitude,
          timestamp: pts.first.timestamp,
        ),
      ];
    }

    final keep = List<bool>.filled(pts.length, true);

    var lastGood = 0;
    for (var i = 1; i < pts.length; i++) {
      final km = _haversineKm(
        pts[lastGood].latitude,
        pts[lastGood].longitude,
        pts[i].latitude,
        pts[i].longitude,
      );
      if (km < minSegmentKm) {
        lastGood = i;
        continue;
      }
      int? dtSec;
      final a = pts[lastGood].timestamp;
      final b = pts[i].timestamp;
      if (a != null && b != null) dtSec = b.difference(a).inSeconds;
      if (!isTrustworthySegmentKm(
        distanceKm: km,
        dtSeconds: dtSec,
        maxSpeed: maxSpeed,
      )) {
        keep[i] = false;
      } else {
        lastGood = i;
      }
    }

    _recoverOutageIslands(pts, keep, maxSpeed: maxSpeed);
    _markSpikeOutliers(pts, keep, maxSpeed: maxSpeed);
    _markSpikeOutliers(pts, keep, maxSpeed: maxSpeed);

    // Якоря интервала не отбрасываем (начало/конец выбранного периода).
    keep[0] = true;
    keep[pts.length - 1] = true;

    final keptIdx = <int>[];
    for (var i = 0; i < pts.length; i++) {
      if (keep[i]) keptIdx.add(i);
    }
    if (keptIdx.isEmpty) {
      return [
        SanitizedGpsPoint(
          latitude: pts.first.latitude,
          longitude: pts.first.longitude,
          timestamp: pts.first.timestamp,
        ),
        if (pts.length > 1)
          SanitizedGpsPoint(
            latitude: pts.last.latitude,
            longitude: pts.last.longitude,
            timestamp: pts.last.timestamp,
            breakBefore: true,
          ),
      ];
    }

    final out = <SanitizedGpsPoint>[];
    for (var k = 0; k < keptIdx.length; k++) {
      final i = keptIdx[k];
      final p = pts[i];
      var needsRoad = false;
      var breakBefore = false;
      if (k > 0) {
        final prev = keptIdx[k - 1];
        final gapKm = _haversineKm(
          pts[prev].latitude,
          pts[prev].longitude,
          p.latitude,
          p.longitude,
        );
        int? gapSec;
        final ta = pts[prev].timestamp;
        final tb = p.timestamp;
        if (ta != null && tb != null) {
          gapSec = tb.difference(ta).inSeconds.abs();
        }
        if (isAbsenceGap(distanceKm: gapKm, dtSeconds: gapSec)) {
          breakBefore = true;
        } else if (isFillableOutageGap(
          distanceKm: gapKm,
          dtSeconds: gapSec,
        )) {
          // Только короткий outage (глушение) — можно достроить по дорогам.
          needsRoad = true;
        }
      }
      out.add(
        SanitizedGpsPoint(
          latitude: p.latitude,
          longitude: p.longitude,
          timestamp: p.timestamp,
          needsRoadFill: needsRoad,
          breakBefore: breakBefore,
        ),
      );
      if (k + 1 >= keptIdx.length) break;
      final j = keptIdx[k + 1];
      if (j <= i + 1) continue;

      final gapKm = _haversineKm(
        pts[i].latitude,
        pts[i].longitude,
        pts[j].latitude,
        pts[j].longitude,
      );
      int? gapSec;
      final ta = pts[i].timestamp;
      final tb = pts[j].timestamp;
      if (ta != null && tb != null) {
        gapSec = tb.difference(ta).inSeconds.abs();
      }
      // Крупный / долгий разрыв — роутеру или разрыву сегмента, без хорды.
      if (isLargeDisplayGap(distanceKm: gapKm, dtSeconds: gapSec)) {
        continue;
      }
      out.addAll(
        _interpolateGap(
          pts[i],
          pts[j],
          gapPointCount: j - i - 1,
        ),
      );
    }
    return out;
  }

  /// Вернуть «острова» после GPS-outage: точки, отвергнутые относительно
  /// старого якоря, но согласованные между собой.
  static void _recoverOutageIslands(
    List<GpsTrackPoint> pts,
    List<bool> keep, {
    required double maxSpeed,
  }) {
    var i = 0;
    while (i < pts.length) {
      if (keep[i]) {
        i++;
        continue;
      }
      final start = i;
      while (i < pts.length && !keep[i]) {
        i++;
      }
      final end = i; // exclusive
      final n = end - start;
      if (n < outageRecoveryMinPoints) continue;

      var pathKm = 0.0;
      var ok = true;
      for (var k = start + 1; k < end; k++) {
        final leg = _haversineKm(
          pts[k - 1].latitude,
          pts[k - 1].longitude,
          pts[k].latitude,
          pts[k].longitude,
        );
        if (leg < minSegmentKm) continue;
        int? dt;
        final ta = pts[k - 1].timestamp;
        final tb = pts[k].timestamp;
        if (ta != null && tb != null) dt = tb.difference(ta).inSeconds;
        if (!isTrustworthySegmentKm(
          distanceKm: leg,
          dtSeconds: dt,
          maxSpeed: maxSpeed,
        )) {
          ok = false;
          break;
        }
        pathKm += leg;
      }
      if (!ok) continue;
      if (pathKm < outageRecoveryMinPathKm && n < outageRecoveryMinPoints + 2) {
        continue;
      }
      for (var k = start; k < end; k++) {
        keep[k] = true;
      }
    }
  }

  /// Пометить GPS-прострелы в [keep] (false = выбросить).
  static void _markSpikeOutliers(
    List<GpsTrackPoint> pts,
    List<bool> keep, {
    required double maxSpeed,
  }) {
    for (final w in const [1, 2, 3]) {
      for (var i = w; i < pts.length - w; i++) {
        if (!keep[i]) continue;
        final prev = i - w;
        final next = i + w;
        if (!keep[prev] || !keep[next]) continue;

        var betweenKept = 0;
        for (var k = prev + 1; k < next; k++) {
          if (keep[k]) betweenKept++;
        }
        if (betweenKept == 0) continue;

        final ta = pts[prev].timestamp;
        final tb = pts[next].timestamp;
        if (ta == null || tb == null) continue;
        final spanSec = tb.difference(ta).inSeconds.abs();

        final dSkip = _haversineKm(
          pts[prev].latitude,
          pts[prev].longitude,
          pts[next].latitude,
          pts[next].longitude,
        );

        var pathKm = 0.0;
        var maxLegKmh = 0.0;
        var anyLegTooFast = false;
        var cursor = prev;
        for (var k = prev + 1; k <= next; k++) {
          if (!keep[k]) continue;
          final leg = _haversineKm(
            pts[cursor].latitude,
            pts[cursor].longitude,
            pts[k].latitude,
            pts[k].longitude,
          );
          pathKm += leg;
          final tc = pts[cursor].timestamp;
          final tk = pts[k].timestamp;
          if (tc != null && tk != null) {
            final dt = tk.difference(tc).inSeconds.abs();
            if (dt > 0) {
              final v = leg / (dt / 3600.0);
              if (v > maxLegKmh) maxLegKmh = v;
              if (v > maxSpeed) anyLegTooFast = true;
            } else if (leg > minSpikeLegKm) {
              anyLegTooFast = true;
            }
          }
          cursor = k;
        }

        final isDetour = dSkip < minSegmentKm
            ? pathKm > minSpikeLegKm
            : pathKm > spikeDetourRatio * dSkip && pathKm > minSpikeLegKm;
        if (!isDetour) continue;

        if (betweenKept >= 5 && !anyLegTooFast && spanSec >= spikeShortSpanSec) {
          continue;
        }

        final thinReturn = dSkip <= spikeNearChordKm && pathKm >= minSpikeLegKm;
        final shortBurst = spanSec < spikeShortSpanSec;
        final mediumBurst = thinReturn &&
            betweenKept <= 4 &&
            spanSec < 600 &&
            pathKm >= 1.2;
        final sparseButPlausible = betweenKept <= 2 &&
            spanSec >= spikeShortSpanSec &&
            !anyLegTooFast &&
            maxLegKmh <= maxSpeed;

        if (sparseButPlausible && !mediumBurst) continue;

        if (shortBurst || anyLegTooFast || mediumBurst) {
          for (var k = prev + 1; k < next; k++) {
            keep[k] = false;
          }
        }
      }
    }
  }

  static List<GpsTrackPoint> _trimEdgeOutliers(
    List<GpsTrackPoint> pts, {
    required double maxSpeed,
  }) {
    if (pts.length < 2) return pts;
    var start = 0;
    var end = pts.length - 1;
    var trimmedFromStart = 0;
    const maxStartTrim = 2;

    while (start + 2 <= end && trimmedFromStart < maxStartTrim) {
      final bad01 = !_segmentOk(pts[start], pts[start + 1], maxSpeed: maxSpeed);
      final ok12 = _segmentOk(pts[start + 1], pts[start + 2], maxSpeed: maxSpeed);
      if (bad01 && ok12) {
        start++;
        trimmedFromStart++;
        continue;
      }
      break;
    }

    var trimmedFromEnd = 0;
    const maxEndTrim = 2;
    while (end - 2 >= start && trimmedFromEnd < maxEndTrim) {
      final badLast = !_segmentOk(pts[end - 1], pts[end], maxSpeed: maxSpeed);
      final okPrev = _segmentOk(pts[end - 2], pts[end - 1], maxSpeed: maxSpeed);
      if (badLast && okPrev) {
        end--;
        trimmedFromEnd++;
        continue;
      }
      break;
    }

    if (start == 0 && end == pts.length - 1) return pts;
    return pts.sublist(start, end + 1);
  }

  static bool _segmentOk(
    GpsTrackPoint a,
    GpsTrackPoint b, {
    required double maxSpeed,
  }) {
    final km = _haversineKm(
      a.latitude,
      a.longitude,
      b.latitude,
      b.longitude,
    );
    if (km < minSegmentKm) return true;
    int? dt;
    final ta = a.timestamp;
    final tb = b.timestamp;
    if (ta != null && tb != null) dt = tb.difference(ta).inSeconds;
    return isTrustworthySegmentKm(
      distanceKm: km,
      dtSeconds: dt,
      maxSpeed: maxSpeed,
    );
  }

  /// Публичная линейная достройка между якорями (fallback, если роутер недоступен).
  static List<SanitizedGpsPoint> linearFillBetween(
    GpsTrackPoint a,
    GpsTrackPoint b, {
    int gapPointCount = 0,
  }) {
    return _interpolateGap(a, b, gapPointCount: gapPointCount);
  }

  /// Линейная интерполяция lat/lon (+ времени) между якорями.
  static List<SanitizedGpsPoint> _interpolateGap(
    GpsTrackPoint a,
    GpsTrackPoint b, {
    required int gapPointCount,
  }) {
    final gapKm = _haversineKm(
      a.latitude,
      a.longitude,
      b.latitude,
      b.longitude,
    );
    if (gapKm < minSegmentKm) return const [];

    var steps = (gapKm / 0.3).ceil();
    if (steps < 1) steps = 1;
    if (steps > 24) steps = 24;
    if (gapPointCount > 0 && steps > gapPointCount + 2) {
      steps = gapPointCount + 2;
      if (steps > 24) steps = 24;
    }

    final out = <SanitizedGpsPoint>[];
    final ta = a.timestamp;
    final tb = b.timestamp;
    for (var s = 1; s <= steps; s++) {
      final t = s / (steps + 1);
      DateTime? ts;
      if (ta != null && tb != null) {
        final ms = ta.millisecondsSinceEpoch +
            ((tb.millisecondsSinceEpoch - ta.millisecondsSinceEpoch) * t)
                .round();
        ts = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: ta.isUtc);
      }
      out.add(
        SanitizedGpsPoint(
          latitude: a.latitude + (b.latitude - a.latitude) * t,
          longitude: a.longitude + (b.longitude - a.longitude) * t,
          timestamp: ts,
          synthetic: true,
        ),
      );
    }
    return out;
  }

  /// Км за календарный день по цепочке GPS-точек.
  static Map<DateTime, int> dailyKmByDay(List<GpsTrackPoint> points) {
    if (points.length < 2) return {};
    final deduped = dedupeConsecutive(points);
    final byDayKm = <DateTime, double>{};
    for (var i = 1; i < deduped.length; i++) {
      final prev = deduped[i - 1];
      final cur = deduped[i];
      if (!isTrustworthyCoord(prev.latitude, prev.longitude) ||
          !isTrustworthyCoord(cur.latitude, cur.longitude)) {
        continue;
      }
      final km = _haversineKm(
        prev.latitude,
        prev.longitude,
        cur.latitude,
        cur.longitude,
      );
      int? dtSec;
      final tsPrev = prev.timestamp;
      final tsCur = cur.timestamp;
      if (tsPrev != null && tsCur != null) {
        dtSec = tsCur.difference(tsPrev).inSeconds;
      }
      if (!isTrustworthySegmentKm(distanceKm: km, dtSeconds: dtSec)) {
        continue;
      }
      final ts = cur.timestamp ?? prev.timestamp;
      if (ts == null) continue;
      final day = DateTime(ts.year, ts.month, ts.day);
      byDayKm[day] = (byDayKm[day] ?? 0) + km;
    }
    final out = <DateTime, int>{};
    for (final e in byDayKm.entries) {
      if (e.value >= 0.5) out[e.key] = e.value.round();
    }
    return out;
  }

  /// Км/день из сырых точек API (`latitude`, `longitude`, `timestamp`).
  static Map<DateTime, int> dailyKmFromTrackItems(List<Map<String, dynamic>> items) {
    final pts = <GpsTrackPoint>[];
    for (final m in items) {
      final tsRaw = m['timestamp'];
      DateTime? ts;
      if (tsRaw is String) {
        ts = DateTime.tryParse(tsRaw)?.toLocal();
      }
      final lat = (m['latitude'] as num?)?.toDouble();
      final lon = (m['longitude'] as num?)?.toDouble();
      if (ts == null || lat == null || lon == null) continue;
      if (!isTrustworthyCoord(lat, lon)) continue;
      pts.add(GpsTrackPoint(latitude: lat, longitude: lon, timestamp: ts));
    }
    if (pts.length < 2) return {};
    pts.sort((a, b) {
      final at = a.timestamp;
      final bt = b.timestamp;
      if (at == null && bt == null) return 0;
      if (at == null) return -1;
      if (bt == null) return 1;
      return at.compareTo(bt);
    });
    return dailyKmByDay(pts);
  }

  /// Длина маршрута по цепочке точек (км).
  static double pathLengthKm(List<GpsTrackPoint> points) {
    if (points.length < 2) return 0.0;
    var sum = 0.0;
    for (var i = 1; i < points.length; i++) {
      final prev = points[i - 1];
      final cur = points[i];
      if (!isTrustworthyCoord(prev.latitude, prev.longitude) ||
          !isTrustworthyCoord(cur.latitude, cur.longitude)) {
        continue;
      }
      final d = _haversineKm(
        prev.latitude,
        prev.longitude,
        cur.latitude,
        cur.longitude,
      );
      int? dtSec;
      final tsPrev = prev.timestamp;
      final tsCur = cur.timestamp;
      if (tsPrev != null && tsCur != null) {
        dtSec = tsCur.difference(tsPrev).inSeconds;
      }
      if (isTrustworthySegmentKm(distanceKm: d, dtSeconds: dtSec)) {
        sum += d;
      }
    }
    return sum;
  }

  /// Убрать подряд идущие дубликаты координат (шум GPS на месте).
  static List<GpsTrackPoint> dedupeConsecutive(List<GpsTrackPoint> source) {
    if (source.isEmpty) return const [];
    final out = <GpsTrackPoint>[source.first];
    for (var i = 1; i < source.length; i++) {
      final p = source[i];
      final last = out.last;
      if ((p.latitude - last.latitude).abs() < 1e-9 &&
          (p.longitude - last.longitude).abs() < 1e-9) {
        continue;
      }
      out.add(p);
    }
    return out;
  }

  static double _haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final p1 = lat1 * math.pi / 180.0;
    final p2 = lat2 * math.pi / 180.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLon = (lon2 - lon1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return r * (2 * math.atan2(math.sqrt(a), math.sqrt(1 - a)));
  }
}
