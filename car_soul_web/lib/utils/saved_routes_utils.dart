import 'dart:math' as math;

import '../models/route_difficulty.dart';

/// Slim helpers for library routes (Android SavedRoutesStore thin/cap).
class SavedRoutesUtils {
  SavedRoutesUtils._();

  static const int maxKept = 40;
  static const int maxSketchPoints = 80;

  static List<List<double>> thinTrack(
    List<({double lat, double lon})> track, {
    int max = maxSketchPoints,
  }) {
    if (track.isEmpty) return const [];
    if (track.length <= max) {
      return [for (final p in track) [p.lat, p.lon]];
    }
    final out = <List<double>>[];
    final step = (track.length - 1) / (max - 1);
    for (var i = 0; i < max; i++) {
      final p = track[(i * step).round()];
      out.add([p.lat, p.lon]);
    }
    return out;
  }

  static double distanceKm(List<({double lat, double lon})> track) {
    if (track.length < 2) return 0;
    var sum = 0.0;
    for (var i = 1; i < track.length; i++) {
      sum += _haversine(
        track[i - 1].lat,
        track[i - 1].lon,
        track[i].lat,
        track[i].lon,
      );
    }
    return sum;
  }

  static List<({double lat, double lon})> parseTrack(dynamic raw) {
    final out = <({double lat, double lon})>[];
    if (raw is! List) return out;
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
      } else if (e is Map) {
        final m = Map<String, dynamic>.from(e);
        final latRaw = m['latitude'] ?? m['lat'];
        final lonRaw = m['longitude'] ?? m['lon'] ?? m['lng'];
        final lat =
            latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');
        final lon =
            lonRaw is num ? lonRaw.toDouble() : double.tryParse('$lonRaw');
        if (lat == null || lon == null) continue;
        if (lat.abs() > 90 || lon.abs() > 180) continue;
        out.add((lat: lat, lon: lon));
      }
    }
    return out;
  }

  static Map<String, dynamic> buildLibraryItem({
    required String title,
    required List<({double lat, double lon})> track,
    RouteDifficulty difficulty = RouteDifficulty.medium,
  }) {
    final thinned = thinTrack(track);
    final pts = [
      for (final p in thinned) (lat: p[0], lon: p[1]),
    ];
    final km = distanceKm(pts);
    return {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'title': title.trim().isEmpty ? 'Маршрут' : title.trim(),
      'meta': km > 0
          ? '${km.toStringAsFixed(1)} км · ${difficulty.label}'
          : difficulty.label,
      'distance_km': km,
      'difficulty': difficulty.apiName,
      'created_ms': DateTime.now().millisecondsSinceEpoch,
      'track': thinned,
      'is_library': true,
    };
  }

  static List<Map<String, dynamic>> capKept(List<Map<String, dynamic>> items) {
    if (items.length <= maxKept) return items;
    return items.sublist(0, maxKept);
  }

  static double _haversine(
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
    return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
  }

  static double _rad(double d) => d * math.pi / 180;
}
