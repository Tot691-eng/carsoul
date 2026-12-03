import 'dart:math' as math;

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

  static double _rad(double d) => d * math.pi / 180.0;
}
