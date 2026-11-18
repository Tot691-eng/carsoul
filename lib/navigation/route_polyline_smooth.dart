import 'dart:math' as math;

/// Сглаживание полилинии маршрута: острые углы → плавные повороты без разрывов.
class RoutePolylineSmooth {
  RoutePolylineSmooth._();

  /// Сначала скругление острых вершин, затем Chaikin.
  static List<({double lat, double lon})> smooth(
    List<({double lat, double lon})> points, {
    int iterations = 2,
  }) {
    if (points.length < 3) return List.of(points);
    var cur = _dedupe(points);
    cur = _filletSharpCorners(cur);
    for (var i = 0; i < iterations; i++) {
      cur = _chaikin(cur);
    }
    return cur;
  }

  static List<({double lat, double lon})> _dedupe(
    List<({double lat, double lon})> pts,
  ) {
    final out = <({double lat, double lon})>[pts.first];
    for (var i = 1; i < pts.length; i++) {
      final p = pts[i];
      final prev = out.last;
      if ((p.lat - prev.lat).abs() > 1e-9 || (p.lon - prev.lon).abs() > 1e-9) {
        out.add(p);
      }
    }
    return out;
  }

  /// Скругляет повороты от ~22°: мягкие углы — дуга, крутые ~90°+ — без разрыва ленты.
  static List<({double lat, double lon})> _filletSharpCorners(
    List<({double lat, double lon})> pts, {
    double sharpDeg = 22,
    double radiusM = 18,
    int arcSteps = 7,
  }) {
    if (pts.length < 3) return pts;
    final out = <({double lat, double lon})>[pts.first];
    for (var i = 1; i < pts.length - 1; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      final c = pts[i + 1];
      final turn = _turnDeg(a, b, c).abs();
      if (turn < sharpDeg) {
        out.add(b);
        continue;
      }
      final dIn = _haversineM(a.lat, a.lon, b.lat, b.lon);
      final dOut = _haversineM(b.lat, b.lon, c.lat, c.lon);
      final r = math.min(radiusM, math.min(dIn, dOut) * 0.42);
      if (r < 2.5) {
        out.add(b);
        continue;
      }
      final tIn = (1.0 - r / dIn).clamp(0.05, 0.95);
      final tOut = (r / dOut).clamp(0.05, 0.95);
      final p0 = (
        lat: a.lat + (b.lat - a.lat) * tIn,
        lon: a.lon + (b.lon - a.lon) * tIn,
      );
      final p1 = (
        lat: b.lat + (c.lat - b.lat) * tOut,
        lon: b.lon + (c.lon - b.lon) * tOut,
      );
      out.add(p0);
      for (var s = 1; s < arcSteps; s++) {
        final t = s / arcSteps;
        // Квадратичная Безье через вершину — гладкий угол без дырки.
        final omt = 1 - t;
        out.add((
          lat: omt * omt * p0.lat + 2 * omt * t * b.lat + t * t * p1.lat,
          lon: omt * omt * p0.lon + 2 * omt * t * b.lon + t * t * p1.lon,
        ));
      }
      out.add(p1);
    }
    out.add(pts.last);
    return _dedupe(out);
  }

  static double _turnDeg(
    ({double lat, double lon}) a,
    ({double lat, double lon}) b,
    ({double lat, double lon}) c,
  ) {
    final b1 = _bearingDeg(a.lat, a.lon, b.lat, b.lon);
    final b2 = _bearingDeg(b.lat, b.lon, c.lat, c.lon);
    var d = (b2 - b1) % 360.0;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }

  static double _bearingDeg(
    double aLat,
    double aLon,
    double bLat,
    double bLon,
  ) {
    final lat1 = aLat * math.pi / 180.0;
    final lat2 = bLat * math.pi / 180.0;
    final dLon = (bLon - aLon) * math.pi / 180.0;
    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    return (math.atan2(y, x) * 180.0 / math.pi + 360.0) % 360.0;
  }

  static List<({double lat, double lon})> _chaikin(
    List<({double lat, double lon})> pts,
  ) {
    if (pts.length < 3) return pts;
    final out = <({double lat, double lon})>[pts.first];
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      out.add((
        lat: a.lat * 0.75 + b.lat * 0.25,
        lon: a.lon * 0.75 + b.lon * 0.25,
      ));
      out.add((
        lat: a.lat * 0.25 + b.lat * 0.75,
        lon: a.lon * 0.25 + b.lon * 0.75,
      ));
    }
    out.add(pts.last);
    return _dedupe(out);
  }

  /// Длина полилинии в метрах (для тестов / отладки).
  static double lengthM(List<({double lat, double lon})> pts) {
    var sum = 0.0;
    for (var i = 0; i < pts.length - 1; i++) {
      sum += _haversineM(pts[i].lat, pts[i].lon, pts[i + 1].lat, pts[i + 1].lon);
    }
    return sum;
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
