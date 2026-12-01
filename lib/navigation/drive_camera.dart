import 'dart:math' as math;

import 'route_remaining.dart';

/// Камера как в навигаторе: горизонт в верхней части кадра, стрелка ниже центра.
class DriveCamera {
  DriveCamera._();

  /// 0 — сверху, 90 — вдоль земли. 82° — «за спиной» машины: впереди дорога,
  /// стрелка в нижней трети. Жестом карту можно наклонить до 85°.
  static const double tiltDeg = 82;

  static double zoomForKmh(double kmh) {
    if (kmh < 8) return 18.8;
    if (kmh < 25) return 18.2;
    if (kmh < 50) return 17.6;
    return 17.0;
  }

  /// Тот же закон без ступенек: зум плавно уходит назад с ростом скорости,
  /// а не щёлкает на границах 8/25/50 км/ч.
  static double zoomForKmhSmooth(double kmh) {
    const pts = <(double, double)>[
      (0, 18.8),
      (8, 18.5),
      (25, 18.0),
      (50, 17.5),
      (90, 17.0),
      (130, 16.6),
    ];
    final v = kmh.isFinite ? kmh : 0.0;
    if (v <= pts.first.$1) return pts.first.$2;
    for (var i = 1; i < pts.length; i++) {
      if (v <= pts[i].$1) {
        final a = pts[i - 1];
        final b = pts[i];
        return a.$2 + (b.$2 - a.$2) * (v - a.$1) / (b.$1 - a.$1);
      }
    }
    return pts.last.$2;
  }

  /// Доля высоты экрана снизу, где должна оказаться стрелка при follow.
  /// ~0.26 — ниже центра: зритель «за спиной», маршрут уходит вверх кадра.
  static const double arrowFromBottomFraction = 0.26;

  /// Метры вперёд, чтобы машина оказалась ниже центра кадра.
  static double aheadMeters({
    required double zoom,
    required double lat,
    required double viewHeight,
  }) {
    final view = viewHeight < 80 ? 640.0 : viewHeight;
    final fromBottom = view * arrowFromBottomFraction;
    final belowCenter = (view / 2 - fromBottom).clamp(8.0, view * 0.45);
    // cos(tilt) слишком короткий на больших углах — пол не уводит стрелку под край.
    final tiltScale = math.max(0.48, math.cos(tiltDeg * math.pi / 180.0));
    final metresPerPixel =
        156543.03392 * math.cos(lat * math.pi / 180.0) / math.pow(2.0, zoom);
    return (belowCenter * metresPerPixel * tiltScale).clamp(6.0, 8000.0);
  }

  static ({double lat, double lon}) lookAhead({
    required double lat,
    required double lon,
    required double bearingDeg,
    required double meters,
  }) {
    const earth = 6378137.0;
    final br = bearingDeg * math.pi / 180.0;
    final d = meters / earth;
    final lat1 = lat * math.pi / 180.0;
    final lon1 = lon * math.pi / 180.0;
    final lat2 = math.asin(
      math.sin(lat1) * math.cos(d) +
          math.cos(lat1) * math.sin(d) * math.cos(br),
    );
    final lon2 = lon1 +
        math.atan2(
          math.sin(br) * math.sin(d) * math.cos(lat1),
          math.cos(d) - math.sin(lat1) * math.sin(lat2),
        );
    return (lat: lat2 * 180.0 / math.pi, lon: lon2 * 180.0 / math.pi);
  }

  /// 0 — север, по часовой.
  static double bearingDeg(
    double fromLat,
    double fromLon,
    double toLat,
    double toLon,
  ) {
    final lat1 = fromLat * math.pi / 180.0;
    final lat2 = toLat * math.pi / 180.0;
    final dLon = (toLon - fromLon) * math.pi / 180.0;
    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final deg = math.atan2(y, x) * 180.0 / math.pi;
    return (deg + 360.0) % 360.0;
  }

  /// Курс «вперёд по маршруту» из позиции машины — камера всегда смотрит
  /// вдоль ленты, а не вбок от устаревшего GPS course.
  static double? routeForwardBearing({
    required List<({double lat, double lon})> route,
    required double lat,
    required double lon,
    double lookAheadM = 55,
    double maxSnapM = 140,
  }) {
    if (route.length < 2 || !lat.isFinite || !lon.isFinite) return null;
    final rem = RouteRemaining.trim(
      geometry: route,
      lat: lat,
      lon: lon,
      maxSnapM: maxSnapM,
    );
    if (rem.length < 2) return null;

    var traveled = 0.0;
    for (var i = 0; i < rem.length - 1; i++) {
      final a = rem[i];
      final b = rem[i + 1];
      final segM = _haversineM(a.lat, a.lon, b.lat, b.lon);
      if (segM < 0.15) continue;
      if (traveled + segM >= lookAheadM) {
        final need = (lookAheadM - traveled).clamp(0.5, segM);
        final t = (need / segM).clamp(0.0, 1.0);
        final tLat = a.lat + (b.lat - a.lat) * t;
        final tLon = a.lon + (b.lon - a.lon) * t;
        return bearingDeg(lat, lon, tLat, tLon);
      }
      traveled += segM;
    }
    final end = rem.last;
    if (_haversineM(lat, lon, end.lat, end.lon) < 1.5) return null;
    return bearingDeg(lat, lon, end.lat, end.lon);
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
