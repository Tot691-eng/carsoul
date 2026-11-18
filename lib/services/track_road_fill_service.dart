import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

import '../utils/gps_segment_filter.dart';

/// Достройка больших разрывов трека по дорогам (Yandex Driving).
///
/// Если роутер недоступен / ошибка — линейный fallback (трек без дыр).
class TrackRoadFillService {
  TrackRoadFillService._();

  /// Макс. запросов маршрута на один показ трека (лимит API / UX).
  static const int maxRouteRequests = 8;

  /// Не гонять роутер на слишком длинные телепорты (км).
  static const double maxRouteGapKm = 80.0;

  static Future<List<SanitizedGpsPoint>> fillGapsAlongRoads(
    List<SanitizedGpsPoint> source,
  ) async {
    if (source.length < 2) return source;

    final out = <SanitizedGpsPoint>[source.first];
    var routesUsed = 0;

    for (var i = 1; i < source.length; i++) {
      final prev = out.last;
      final cur = source[i];

      final a = GpsTrackPoint(
        latitude: prev.latitude,
        longitude: prev.longitude,
        timestamp: prev.timestamp,
      );
      final b = GpsTrackPoint(
        latitude: cur.latitude,
        longitude: cur.longitude,
        timestamp: cur.timestamp,
      );
      final gapKm = _haversineKm(
        a.latitude,
        a.longitude,
        b.latitude,
        b.longitude,
      );

      int? gapSec;
      final ta = a.timestamp;
      final tb = b.timestamp;
      if (ta != null && tb != null) {
        gapSec = tb.difference(ta).inSeconds.abs();
      }

      // Долгое отсутствие данных / уже помеченный разрыв — не клеим «поездку».
      if (cur.breakBefore ||
          GpsSegmentFilter.isAbsenceGap(
            distanceKm: gapKm,
            dtSeconds: gapSec,
          )) {
        out.add(
          cur.copyWith(
            needsRoadFill: false,
            breakBefore: true,
          ),
        );
        continue;
      }

      if (!cur.needsRoadFill) {
        out.add(cur.copyWith(needsRoadFill: false, breakBefore: false));
        continue;
      }

      var fill = <SanitizedGpsPoint>[];
      if (routesUsed < maxRouteRequests &&
          GpsSegmentFilter.isFillableOutageGap(
            distanceKm: gapKm,
            dtSeconds: gapSec,
          ) &&
          gapKm <= maxRouteGapKm) {
        fill = await _routeFill(a, b);
        if (fill.isNotEmpty) routesUsed++;
      }
      if (fill.isEmpty &&
          GpsSegmentFilter.isFillableOutageGap(
            distanceKm: gapKm,
            dtSeconds: gapSec,
          )) {
        fill = GpsSegmentFilter.linearFillBetween(a, b);
      }
      // Нечего аккуратно достроить — лучше разрыв, чем фантастическая хорда.
      if (fill.isEmpty &&
          GpsSegmentFilter.isLargeDisplayGap(
            distanceKm: gapKm,
            dtSeconds: gapSec,
          )) {
        out.add(cur.copyWith(needsRoadFill: false, breakBefore: true));
        continue;
      }
      out.addAll(fill);
      out.add(cur.copyWith(needsRoadFill: false, breakBefore: false));
    }
    return out;
  }

  static Future<List<SanitizedGpsPoint>> _routeFill(
    GpsTrackPoint a,
    GpsTrackPoint b,
  ) async {
    ym.DrivingSession? session;
    try {
      final resultWithSession = await ym.YandexDriving.requestRoutes(
        points: [
          ym.RequestPoint(
            point: ym.Point(latitude: a.latitude, longitude: a.longitude),
            requestPointType: ym.RequestPointType.wayPoint,
          ),
          ym.RequestPoint(
            point: ym.Point(latitude: b.latitude, longitude: b.longitude),
            requestPointType: ym.RequestPointType.wayPoint,
          ),
        ],
        drivingOptions: const ym.DrivingOptions(
          routesCount: 1,
        ),
      );
      final futureResult = resultWithSession.$2;
      session = resultWithSession.$1;
      final result = await futureResult.timeout(const Duration(seconds: 8));
      final routes = result.routes;
      if (routes == null || routes.isEmpty) return const [];
      final pts = routes.first.geometry.points;
      if (pts.length < 2) return const [];

      final mid = <ym.Point>[
        for (var i = 1; i < pts.length - 1; i++) pts[i],
      ];
      final sampled = _downsample(mid, maxPoints: 48);
      if (sampled.isEmpty) return const [];

      final ta = a.timestamp;
      final tb = b.timestamp;
      final out = <SanitizedGpsPoint>[];
      for (var i = 0; i < sampled.length; i++) {
        final t = (i + 1) / (sampled.length + 1);
        DateTime? ts;
        if (ta != null && tb != null) {
          final ms = ta.millisecondsSinceEpoch +
              ((tb.millisecondsSinceEpoch - ta.millisecondsSinceEpoch) * t)
                  .round();
          ts = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: ta.isUtc);
        }
        final p = sampled[i];
        out.add(
          SanitizedGpsPoint(
            latitude: p.latitude,
            longitude: p.longitude,
            timestamp: ts,
            synthetic: true,
          ),
        );
      }
      return out;
    } catch (e, st) {
      debugPrint('TrackRoadFill: route failed: $e\n$st');
      return const [];
    } finally {
      try {
        await session?.close();
      } catch (_) {}
    }
  }

  static List<ym.Point> _downsample(
    List<ym.Point> pts, {
    required int maxPoints,
  }) {
    if (pts.length <= maxPoints) return pts;
    final out = <ym.Point>[];
    final step = pts.length / maxPoints;
    for (var i = 0; i < maxPoints; i++) {
      out.add(pts[(i * step).floor().clamp(0, pts.length - 1)]);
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
