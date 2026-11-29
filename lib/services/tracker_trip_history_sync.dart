import 'dart:math' as math;

import '../models/car.dart';
import '../models/geo_point.dart';
import '../models/route_difficulty.dart';
import '../models/saved_route.dart';
import '../utils/feature_flags.dart';
import 'api_service.dart';
import 'saved_routes_store.dart';
import 'trip_track_quality.dart';

/// Подтягивает поездки трекера в [SavedRoutesStore], чтобы «История поездок»
/// показывала не только ручную запись с телефона.
class TrackerTripHistorySync {
  TrackerTripHistorySync._();

  static const notesPrefix = 'telemetry:';

  static Future<int> sync({
    required ApiService api,
    required Car car,
    int? userId,
    int days = 45,
  }) async {
    if (car.id <= 0 || !FeatureFlags.carHasTracker(car)) return 0;
    if (api.token == null ||
        api.token == 'demo_token' ||
        api.token == 'test2_token') {
      return 0;
    }

    Map<String, dynamic> res;
    try {
      res = await api.getTelemetryTrips(car.id, days: days);
    } catch (_) {
      return 0;
    }
    final items = res['items'];
    if (items is! List || items.isEmpty) return 0;

    // Убрать уже сохранённые прострелы от прошлых синков.
    await TripTrackQuality.purgeJunkTrackerRoutes(
      load: () => SavedRoutesStore.load(userId: userId),
      delete: (id) => SavedRoutesStore.delete(id, userId: userId),
    );

    final existing = await SavedRoutesStore.load(userId: userId);
    final knownKeys = <String>{
      for (final r in existing)
        if (r.notes.startsWith(notesPrefix)) r.notes,
    };

    var added = 0;
    for (final raw in items) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final started = DateTime.tryParse('${map['started_at'] ?? ''}');
      if (started == null) continue;
      final startMs = started.toLocal().millisecondsSinceEpoch;
      final key = '$notesPrefix$startMs';
      if (knownKeys.contains(key)) continue;

      final ended = DateTime.tryParse('${map['ended_at'] ?? ''}');
      final endMs = (ended ?? started.add(const Duration(minutes: 20)))
          .toLocal()
          .millisecondsSinceEpoch;
      final overlapsPhone = existing.any((r) {
        if (r.notes.startsWith(notesPrefix)) return false;
        final a = r.createdMs > 0
            ? r.createdMs
            : (r.trackTimesMs.isNotEmpty ? r.trackTimesMs.first : 0);
        if (a <= 0) return false;
        final b = r.trackTimesMs.length >= 2
            ? r.trackTimesMs.last
            : a + 20 * 60 * 1000;
        return startMs < b && endMs > a;
      });
      if (overlapsPhone) {
        knownKeys.add(key);
        continue;
      }

      final track = _trackFromItem(map);
      if (track.length < 2) continue;
      final km = (map['distance_km'] is num)
          ? (map['distance_km'] as num).toDouble()
          : _lengthKm(track);
      if (km < 0.3) continue;

      final times = <int>[
        for (var i = 0; i < track.length; i++)
          startMs + ((endMs - startMs) * i / (track.length - 1)).round(),
      ];

      final quality = TripTrackQuality.score(
        track: track,
        distanceKm: km,
        timesMs: times,
      );
      if (quality < 0.62) {
        knownKeys.add(key);
        continue;
      }

      await SavedRoutesStore.insert(
        userId: userId,
        draft: SavedRoute(
          id: 0,
          title: 'Поездка',
          distanceKm: km,
          difficulty: RouteDifficulty.medium,
          notes: key,
          track: track,
          trackTimesMs: times,
          createdMs: startMs,
          isLibraryRoute: false,
        ),
      );
      knownKeys.add(key);
      added++;
    }
    return added;
  }

  static bool isTrackerRoute(SavedRoute route) =>
      route.notes.startsWith(notesPrefix);

  static List<GeoPoint> _trackFromItem(Map<String, dynamic> map) {
    final raw = map['track'];
    final out = <GeoPoint>[];
    if (raw is List) {
      for (final e in raw) {
        try {
          if (e is List && e.length >= 2) {
            out.add(GeoPoint(
              (e[0] as num).toDouble(),
              (e[1] as num).toDouble(),
            ));
          } else if (e is Map) {
            out.add(GeoPoint.fromJson(Map<String, dynamic>.from(e)));
          }
        } catch (_) {}
      }
    }
    if (out.length >= 2) return out;

    final slat = (map['start_lat'] as num?)?.toDouble();
    final slon = (map['start_lon'] as num?)?.toDouble();
    final elat = (map['end_lat'] as num?)?.toDouble();
    final elon = (map['end_lon'] as num?)?.toDouble();
    if (slat != null && slon != null && elat != null && elon != null) {
      return [
        GeoPoint(slat, slon),
        GeoPoint(elat, elon),
      ];
    }
    return out;
  }

  static double _lengthKm(List<GeoPoint> track) {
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
