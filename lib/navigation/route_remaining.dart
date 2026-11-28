import 'dart:math' as math;

/// Оставляет только непройденную часть линии маршрута: от проекции
/// текущей позиции на полилинию до конца.
class RouteRemaining {
  RouteRemaining._();

  /// [maxSnapM] — если машина далеко от линии, не режем (ещё не стартовали / съехали).
  static List<({double lat, double lon})> trim({
    required List<({double lat, double lon})> geometry,
    required double lat,
    required double lon,
    double maxSnapM = 90,
    bool rubberBand = false,
  }) {
    return trimDetail(
      geometry: geometry,
      lat: lat,
      lon: lon,
      maxSnapM: maxSnapM,
      rubberBand: rubberBand,
    ).points;
  }

  /// То же, что [trim], плюс индекс сегмента проекции на исходной линии.
  static ({
    List<({double lat, double lon})> points,
    int segmentIndex,
    double t,
    bool snapped,
  }) trimDetail({
    required List<({double lat, double lon})> geometry,
    required double lat,
    required double lon,
    double maxSnapM = 90,
    bool rubberBand = false,
  }) {
    if (geometry.length < 2) {
      return (
        points: List.of(geometry),
        segmentIndex: 0,
        t: 0,
        snapped: false,
      );
    }
    if (!lat.isFinite || !lon.isFinite) {
      return (
        points: List.of(geometry),
        segmentIndex: 0,
        t: 0,
        snapped: false,
      );
    }

    var bestDist = double.infinity;
    var bestSeg = 0;
    var bestT = 0.0;
    var bestLat = geometry.first.lat;
    var bestLon = geometry.first.lon;

    for (var i = 0; i < geometry.length - 1; i++) {
      final a = geometry[i];
      final b = geometry[i + 1];
      final hit = _project(lat, lon, a.lat, a.lon, b.lat, b.lon);
      if (hit.distM < bestDist) {
        bestDist = hit.distM;
        bestSeg = i;
        bestT = hit.t;
        bestLat = hit.lat;
        bestLon = hit.lon;
      }
    }

    if (bestDist > maxSnapM) {
      if (rubberBand) {
        // Далеко от ленты — тянем старт к машине (может восстановить «хвост»).
        final pts = <({double lat, double lon})>[
          (lat: lat, lon: lon),
          ...geometry,
        ];
        return (
          points: pts,
          segmentIndex: 0,
          t: 0,
          snapped: false,
        );
      }
      // Навигация: не возвращаем всю геометрию (это снова рисует хвост
      // позади машины). Без snap — пусто; caller держит прошлый remaining.
      return (
        points: const [],
        segmentIndex: 0,
        t: 0,
        snapped: false,
      );
    }

    if (bestSeg >= geometry.length - 2 && bestT > 0.98) {
      final end = geometry.last;
      final pts = _haversineM(lat, lon, end.lat, end.lon) < 4
          ? <({double lat, double lon})>[(lat: end.lat, lon: end.lon), end]
          : <({double lat, double lon})>[(lat: lat, lon: lon), end];
      return (
        points: pts,
        segmentIndex: bestSeg,
        t: bestT,
        snapped: true,
      );
    }

    // Старт от проекции на ленте — оставшаяся линия начинается у стрелки, не позади.
    final out = <({double lat, double lon})>[
      (lat: bestLat, lon: bestLon),
    ];
    for (var i = bestSeg + 1; i < geometry.length; i++) {
      final p = geometry[i];
      final prev = out.last;
      if ((p.lat - prev.lat).abs() < 1e-9 && (p.lon - prev.lon).abs() < 1e-9) {
        continue;
      }
      out.add(p);
    }
    if (out.length < 2 && geometry.length >= 2) {
      out.add(geometry.last);
    }
    return (
      points: out,
      segmentIndex: bestSeg,
      t: bestT,
      snapped: true,
    );
  }

  static ({double lat, double lon, double t, double distM}) _project(
    double lat,
    double lon,
    double aLat,
    double aLon,
    double bLat,
    double bLon,
  ) {
    // Локальная метрическая проекция около точки A.
    final cosLat = math.cos(aLat * math.pi / 180.0).clamp(0.2, 1.0);
    final ax = 0.0;
    final ay = 0.0;
    final bx = (bLon - aLon) * cosLat;
    final by = bLat - aLat;
    final px = (lon - aLon) * cosLat;
    final py = lat - aLat;
    final denom = bx * bx + by * by;
    var t = denom <= 1e-18 ? 0.0 : ((px * bx + py * by) / denom);
    if (t < 0) t = 0;
    if (t > 1) t = 1;
    final qx = ax + t * bx;
    final qy = ay + t * by;
    final qLat = aLat + qy;
    final qLon = aLon + qx / cosLat;
    // Примерный масштаб градусов → метры.
    final distDeg = math.sqrt((px - qx) * (px - qx) + (py - qy) * (py - qy));
    final distM = distDeg * 111320.0;
    return (lat: qLat, lon: qLon, t: t, distM: distM);
  }

  static double _haversineM(
    double aLat,
    double aLon,
    double bLat,
    double bLon,
  ) {
    const r = 6371000.0;
    final dLat = (bLat - aLat) * math.pi / 180.0;
    final dLon = (bLon - aLon) * math.pi / 180.0;
    final la1 = aLat * math.pi / 180.0;
    final la2 = bLat * math.pi / 180.0;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(la1) * math.cos(la2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(h));
  }
}
