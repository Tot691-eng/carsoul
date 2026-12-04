import 'dart:math' as math;

/// Точка GPS для расчёта пробега (паритет Android).
class GpsTrackPoint {
  const GpsTrackPoint({
    required this.latitude,
    required this.longitude,
    this.timestamp,
  });

  final double latitude;
  final double longitude;
  final DateTime? timestamp;
}

/// Минимальный порт правил сегментов GPS (Android GpsSegmentFilter).
class GpsSegmentFilter {
  GpsSegmentFilter._();

  static const double minSegmentKm = 0.02;
  static const double maxTeleportKm = 500.0;
  static const double maxSpeedKmh = 200.0;

  static bool isTrustworthyCoord(double lat, double lon) {
    if (lat.isNaN || lon.isNaN) return false;
    if (lat.abs() < 1e-5 && lon.abs() < 1e-5) return false;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return false;
    return true;
  }

  static bool isTrustworthySegmentKm({
    required double distanceKm,
    required int? dtSeconds,
  }) {
    if (distanceKm < minSegmentKm) return false;
    if (distanceKm > maxTeleportKm) return false;
    if (dtSeconds != null && dtSeconds > 0) {
      final hours = dtSeconds / 3600.0;
      if (hours > 0 && distanceKm / hours > maxSpeedKmh) return false;
    } else if (distanceKm > 20.0) {
      return false;
    }
    return true;
  }

  static double haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(lat1)) *
            math.cos(_rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(a));
  }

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
      final d = haversineKm(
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
      final km = haversineKm(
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

  static double _rad(double d) => d * math.pi / 180.0;

  /// Перед сохранением маршрута / отрисовкой: убрать мусор GPS, оставить плотный трек.
  static List<({double lat, double lon})> filterRouteTrack(
    List<({double lat, double lon})> raw, {
    double minStepM = 8,
  }) {
    if (raw.length < 2) return raw;
    final out = <({double lat, double lon})>[];
    for (final p in raw) {
      if (!isTrustworthyCoord(p.lat, p.lon)) continue;
      if (out.isEmpty) {
        out.add(p);
        continue;
      }
      final last = out.last;
      final dKm = haversineKm(last.lat, last.lon, p.lat, p.lon);
      if (dKm * 1000 < minStepM) continue;
      if (!isTrustworthySegmentKm(
        distanceKm: dKm,
        dtSeconds: null,
      )) {
        continue;
      }
      out.add(p);
    }
    return out.length >= 2 ? out : raw;
  }
}
