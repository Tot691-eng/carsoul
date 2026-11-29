import 'dart:math' as math;

import '../models/geo_point.dart';
import '../models/saved_route.dart';
import 'tracker_trip_history_sync.dart';

/// Отделяет реальные поездки от GPS-прострелов и «двухточечных» скачков.
class TripTrackQuality {
  TripTrackQuality._();

  /// Поездка выглядит как настоящая (не мусор).
  static bool isRealTrip(SavedRoute route) {
    return score(
          track: route.track,
          distanceKm: route.distanceKm,
          timesMs: route.trackTimesMs,
        ) >=
        0.62;
  }

  /// 0…1: чем выше, тем больше похоже на реальный трек.
  static double score({
    required List<GeoPoint> track,
    required double distanceKm,
    List<int> timesMs = const [],
  }) {
    if (track.length < 2) return 0;
    final km = distanceKm > 0 ? distanceKm : _pathKm(track);
    // Слишком короткие «поездки» и 2–3 точки — почти всегда GPS-мусор.
    if (km < 0.45) return 0;
    if (track.length <= 3) return 0;

    final reach = _haversineKm(
      track.first.lat,
      track.first.lon,
      track.last.lat,
      track.last.lon,
    );

    var score = 1.0;

    // Слишком мало точек при заметной дистанции — почти наверняка прострел.
    if (track.length < 5 && km >= 1.0) score -= 0.6;
    if (track.length < 6 && km >= 8) score -= 0.4;
    if (track.length < 8 && km >= 3 && km < 8) score -= 0.25;
    if (track.length < 4) score -= 0.45;

    // Почти прямая линия при длинной дистанции и малом числе точек.
    if (reach > 0.4) {
      final detour = km / reach;
      if (detour < 1.06 && track.length < 12 && km > 1.5) score -= 0.5;
      if (detour < 1.12 && track.length < 8 && km > 3) score -= 0.3;
      // «Пила» / зигзаг: путь намного длиннее прямой при малом числе точек.
      if (detour > 2.8 && track.length < 14 && km < 12) score -= 0.45;
    }

    // Одна гигантская «нога» доминирует в длине.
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
      if (maxSeg > 20) score -= 0.45; // >20 км одним сегментом
    }

    // Средняя скорость по времени.
    if (timesMs.length >= 2) {
      final dtSec = (timesMs.last - timesMs.first) / 1000.0;
      if (dtSec > 0) {
        final avgKmh = km / (dtSec / 3600.0);
        if (avgKmh > 130) score -= 0.55;
        if (avgKmh > 100 && track.length < 12) score -= 0.3;
        if (dtSec < 120 && km > 3) score -= 0.45;
        if (dtSec < 60 && km > 1) score -= 0.4;
        // Очень короткие «поездки» 2–4 км за пару минут — часто мусор.
        if (dtSec < 360 && km < 3.5 && track.length < 20) score -= 0.35;
      }
    }

    // Скачки скорости между соседними точками.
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

  /// Удалить уже сохранённые мусорные поездки трекера.
  static Future<int> purgeJunkTrackerRoutes({
    required Future<List<SavedRoute>> Function() load,
    required Future<void> Function(int id) delete,
  }) async {
    final all = await load();
    var n = 0;
    for (final r in all) {
      if (!TrackerTripHistorySync.isTrackerRoute(r)) continue;
      if (isRealTrip(r)) continue;
      await delete(r.id);
      n++;
    }
    return n;
  }

  static double _pathKm(List<GeoPoint> track) {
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
