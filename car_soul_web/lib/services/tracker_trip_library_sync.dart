import '../api_client.dart';
import '../local_store.dart';
import '../utils/saved_routes_utils.dart';
import 'trip_history_dedupe.dart';
import 'trip_track_quality.dart';

/// Вставка хороших tracker-поездок в локальную библиотеку маршрутов + purge junk.
class TrackerTripLibrarySync {
  TrackerTripLibrarySync._();

  static const notesPrefix = 'telemetry:';

  /// Удалить junk-маршруты с префиксом telemetry: по score.
  static List<Map<String, dynamic>> purgeJunkTrackerRoutes(
    List<Map<String, dynamic>> routes,
  ) {
    final out = <Map<String, dynamic>>[];
    for (final r in routes) {
      final meta = '${r['meta'] ?? ''}';
      final notes = '${r['notes'] ?? ''}';
      final isTracker =
          meta.contains(notesPrefix) || notes.startsWith(notesPrefix);
      if (!isTracker) {
        out.add(r);
        continue;
      }
      final track = SavedRoutesUtils.parseTrack(r['track']);
      if (track.length < 2) continue;
      final km = (r['distance_km'] is num)
          ? (r['distance_km'] as num).toDouble()
          : SavedRoutesUtils.distanceKm(track);
      if (TripTrackQuality.isRealTrip(
        track: track,
        distanceKm: km,
        timesMs: const [],
      )) {
        out.add(r);
      }
    }
    return out;
  }

  static Future<int> sync({
    required ApiClient api,
    required int carId,
  }) async {
    final raw = await api.telemetryTrips(carId, days: 30);
    final deduped = TripHistoryDedupe.dedupe(raw);
    var routes = await LocalStore.loadRoutes(carId);
    routes = purgeJunkTrackerRoutes(routes);

    final existingKeys = <String>{};
    for (final r in routes) {
      final n = '${r['notes'] ?? r['meta'] ?? ''}';
      if (n.contains(notesPrefix)) {
        existingKeys.add(n);
      }
    }

    var added = 0;
    for (final trip in deduped) {
      final started = DateTime.tryParse('${trip['started_at'] ?? ''}');
      if (started == null) continue;
      final key = '$notesPrefix${started.toUtc().toIso8601String()}';
      if (existingKeys.contains(key)) continue;

      var track = TripTrackQuality.trackFromTripItem(trip);
      if (track.length < 5 &&
          trip['ended_at'] != null &&
          TripTrackQuality.needsLazyTrack(trip)) {
        try {
          final ended = DateTime.parse('${trip['ended_at']}');
          final res = await api.telemetryTrack(
            carId,
            fromIso: started.toUtc().toIso8601String(),
            toIso: ended.toUtc().toIso8601String(),
            limit: 2500,
          );
          final parsed = ApiClient.parseTrackItems(res['items']);
          if (parsed.length >= 2) {
            track = [for (final p in parsed) (lat: p.lat, lon: p.lon)];
          }
        } catch (_) {}
      }
      if (track.length < 2) continue;
      final km = SavedRoutesUtils.distanceKm(track);
      if (!TripTrackQuality.isRealTrip(
        track: track,
        distanceKm: km,
        timesMs: const [],
      )) {
        continue;
      }
      final item = SavedRoutesUtils.buildLibraryItem(
        title:
            'Поездка ${started.toLocal().day.toString().padLeft(2, '0')}.'
            '${started.toLocal().month.toString().padLeft(2, '0')}',
        track: track,
      );
      item['meta'] = '$key · ${km.toStringAsFixed(1)} км';
      item['notes'] = key;
      item['is_library'] = false;
      routes.insert(0, item);
      existingKeys.add(key);
      added++;
    }
    routes = SavedRoutesUtils.capKept(routes);
    await LocalStore.saveRoutes(carId, routes);
    return added;
  }
}
