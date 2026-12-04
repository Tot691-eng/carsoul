import 'package:latlong2/latlong.dart';

import '../models/route_difficulty.dart';

/// Маршрут из `post.location` (type==route), как Android GarageRouteAttachment.
class FeedRouteAttachment {
  const FeedRouteAttachment({
    required this.title,
    this.gpxUrl = '',
    this.distanceKm = 0,
    this.pointsCount = 0,
    this.difficulty = '',
    this.preview = const [],
  });

  final String title;
  final String gpxUrl;
  final double distanceKm;
  final int pointsCount;
  final String difficulty;
  final List<LatLng> preview;

  static FeedRouteAttachment? fromPost(Map<String, dynamic> post) {
    final loc = post['location'];
    return parseFromLocation(loc);
  }

  static FeedRouteAttachment? parseFromLocation(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    if (map['type']?.toString() != 'route') return null;
    final preview = <LatLng>[];
    final arr = map['preview'];
    if (arr is List) {
      for (final e in arr) {
        if (e is List && e.length >= 2) {
          final lat = e[0] is num
              ? (e[0] as num).toDouble()
              : double.tryParse('${e[0]}');
          final lon = e[1] is num
              ? (e[1] as num).toDouble()
              : double.tryParse('${e[1]}');
          if (lat != null && lon != null) preview.add(LatLng(lat, lon));
        } else if (e is Map) {
          final m = Map<String, dynamic>.from(e);
          final latRaw = m['latitude'] ?? m['lat'];
          final lonRaw = m['longitude'] ?? m['lon'] ?? m['lng'];
          final lat =
              latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');
          final lon =
              lonRaw is num ? lonRaw.toDouble() : double.tryParse('$lonRaw');
          if (lat != null && lon != null) preview.add(LatLng(lat, lon));
        }
      }
    }
    final gpx = (map['gpx_url'] ?? map['gpxUrl'] ?? '').toString().trim();
    if (gpx.isEmpty && preview.isEmpty) return null;
    return FeedRouteAttachment(
      title: (map['title'] ?? 'Маршрут').toString(),
      gpxUrl: gpx,
      distanceKm: (map['distance_km'] as num?)?.toDouble() ??
          (map['distanceKm'] as num?)?.toDouble() ??
          0,
      pointsCount: (map['points_count'] as num?)?.toInt() ??
          (map['pointsCount'] as num?)?.toInt() ??
          preview.length,
      difficulty: (map['difficulty'] ?? '').toString(),
      preview: preview,
    );
  }

  RouteDifficulty get difficultyEnum =>
      RouteDifficulty.fromString(difficulty);
}