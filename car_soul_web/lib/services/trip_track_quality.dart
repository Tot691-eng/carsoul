import 'dart:math' as math;

/// Отделяет реальные поездки от GPS-прострелов (паритет Android `TripTrackQuality`).
class TripTrackQuality {
  TripTrackQuality._();

  static const double realTripThreshold = 0.62;

  /// Точка трека: lat/lon.
  static bool isRealTrip({
    required List<({double lat, double lon})> track,
    required double distanceKm,
    List<int> timesMs = const [],
  }) {
    return score(
          track: track,
          distanceKm: distanceKm,
          timesMs: timesMs,
        ) >=
        realTripThreshold;
  }

  /// 0…1: чем выше, тем больше похоже на реальный трек.
  static double score({
    required List<({double lat, double lon})> track,
    required double distanceKm,
    List<int> timesMs = const [],
  }) {
    if (track.length < 2) return 0;
    final km = distanceKm > 0 ? distanceKm : _pathKm(track);
    if (km < 0.45) return 0;
    if (track.length <= 3) return 0;

    final reach = _haversineKm(
      track.first.lat,
      track.first.lon,
      track.last.lat,
      track.last.lon,
    );

    var score = 1.0;

    if (track.length < 5 && km >= 1.0) score -= 0.6;
    if (track.length < 6 && km >= 8) score -= 0.4;
    if (track.length < 8 && km >= 3 && km < 8) score -= 0.25;
    if (track.length < 4) score -= 0.45;

    if (reach > 0.4) {
      final detour = km / reach;
      if (detour < 1.06 && track.length < 12 && km > 1.5) score -= 0.5;
      if (detour < 1.12 && track.length < 8 && km > 3) score -= 0.3;
      if (detour > 2.8 && track.length < 14 && km < 12) score -= 0.45;
    }

    final segs = <double>[];
    for (var i = 1; i < track.length; i++) {
      segs.add(
        _haversineKm(
          track[i - 1].lat,
          track[i - 1].lon,
          track[i].lat,
          track[i].lon,
        ),
      );
    }
    if (segs.isNotEmpty) {
      final maxSeg = segs.reduce(math.max);
      if (km > 0.5 && maxSeg / km > 0.65 && track.length < 14) {
        score -= 0.55;
      }
      if (maxSeg > 20) score -= 0.45;
    }

    if (timesMs.length >= 2) {
      final dtSec = (timesMs.last - timesMs.first) / 1000.0;
      if (dtSec > 0) {
        final avgKmh = km / (dtSec / 3600.0);
        if (avgKmh > 130) score -= 0.55;
        if (avgKmh > 100 && track.length < 12) score -= 0.3;
        if (dtSec < 120 && km > 3) score -= 0.45;
        if (dtSec < 60 && km > 1) score -= 0.4;
        if (dtSec < 360 && km < 3.5 && track.length < 20) score -= 0.35;
      }
    }

    if (timesMs.length == track.length && track.length >= 2) {
      var spike = 0;
      for (var i = 1; i < track.length; i++) {
        final dt = (timesMs[i] - timesMs[i - 1]) / 1000.0;
        if (dt <= 0) continue;
        final d = segs[i - 1];
        final kmh = d / dt * 3600;
        if (kmh > 150) spike++;
      }
      if (spike >= 2) score -= 0.45;
      if (spike >= 1 && track.length < 10) score -= 0.25;
    }

    return score.clamp(0.0, 1.0);
  }

  /// Разбор `track` из элемента `/telemetry/.../trips` (как Android sync).
  static List<({double lat, double lon})> trackFromTripItem(
    Map<String, dynamic> map,
  ) {
    final out = <({double lat, double lon})>[];
    final raw = map['track'];
    if (raw is List) {
      for (final e in raw) {
        if (e is List && e.length >= 2) {
          final lat = e[0] is num
              ? (e[0] as num).toDouble()
              : double.tryParse('${e[0]}');
          final lon = e[1] is num
              ? (e[1] as num).toDouble()
              : double.tryParse('${e[1]}');
          if (lat == null || lon == null) continue;
          if (lat.abs() > 90 || lon.abs() > 180) continue;
          out.add((lat: lat, lon: lon));
          continue;
        }
        if (e is Map) {
          final m = Map<String, dynamic>.from(e);
          final latRaw = m['latitude'] ?? m['lat'];
          final lonRaw = m['longitude'] ?? m['lon'] ?? m['lng'];
          final lat = latRaw is num
              ? latRaw.toDouble()
              : double.tryParse('$latRaw');
          final lon = lonRaw is num
              ? lonRaw.toDouble()
              : double.tryParse('$lonRaw');
          if (lat == null || lon == null) continue;
          if (lat.abs() > 90 || lon.abs() > 180) continue;
          out.add((lat: lat, lon: lon));
        }
      }
    }
    if (out.length >= 2) return out;

    final slat = (map['start_lat'] as num?)?.toDouble();
    final slon = (map['start_lon'] as num?)?.toDouble();
    final elat = (map['end_lat'] as num?)?.toDouble();
    final elon = (map['end_lon'] as num?)?.toDouble();
    if (slat != null && slon != null && elat != null && elon != null) {
      return [(lat: slat, lon: slon), (lat: elat, lon: elon)];
    }
    return out;
  }

  /// Вшить точки трека в trip map (для scoring без встроенного track).
  static Map<String, dynamic> enrichTripWithTrack(
    Map<String, dynamic> trip,
    List<({double lat, double lon})> points,
  ) {
    if (points.length < 2) return trip;
    final copy = Map<String, dynamic>.from(trip);
    copy['track'] = [
      for (final p in points) [p.lat, p.lon],
    ];
    return copy;
  }

  /// Нужен ли lazy `/track`: встроенный track слишком короткий.
  static bool needsLazyTrack(Map<String, dynamic> trip) {
    final embedded = trackFromTripItem(trip);
    // Только start/end (2 pts) или пусто — догружаем полный трек.
    if (embedded.length >= 5) return false;
    final started = DateTime.tryParse('${trip['started_at'] ?? ''}');
    final ended = DateTime.tryParse('${trip['ended_at'] ?? ''}');
    return started != null && ended != null;
  }

  /// Фильтр сырых trips после dedupe: km≥0.3, track≥2, score≥0.62.
  static List<Map<String, dynamic>> keepRealTrips(
    List<Map<String, dynamic>> items,
  ) {
    final out = <Map<String, dynamic>>[];
    for (final m in items) {
      final track = trackFromTripItem(m);
      if (track.length < 2) continue;
      final km = (m['distance_km'] is num)
          ? (m['distance_km'] as num).toDouble()
          : _pathKm(track);
      if (km < 0.3) continue;

      final started = DateTime.tryParse('${m['started_at'] ?? ''}');
      final ended = DateTime.tryParse('${m['ended_at'] ?? ''}');
      final startMs = started?.millisecondsSinceEpoch ?? 0;
      final endMs = ended?.millisecondsSinceEpoch ??
          (startMs > 0 ? startMs + 20 * 60 * 1000 : 0);
      final times = <int>[
        if (startMs > 0 && track.length >= 2)
          for (var i = 0; i < track.length; i++)
            startMs + ((endMs - startMs) * i / (track.length - 1)).round(),
      ];

      if (!isRealTrip(track: track, distanceKm: km, timesMs: times)) {
        continue;
      }
      out.add(m);
    }
    return out;
  }

  static double _pathKm(List<({double lat, double lon})> track) {
    var km = 0.0;
    for (var i = 1; i < track.length; i++) {
      km += _haversineKm(
        track[i - 1].lat,
        track[i - 1].lon,
        track[i].lat,
        track[i].lon,
      );
    }
    return km;
  }

  static double _haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0088;
    final p1 = lat1 * math.pi / 180;
    final p2 = lat2 * math.pi / 180;
    final dp = p2 - p1;
    final dl = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dp / 2) * math.sin(dp / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
    return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
  }
}
