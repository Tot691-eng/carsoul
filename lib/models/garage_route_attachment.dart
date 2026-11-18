import 'geo_point.dart';
import 'saved_route.dart';
import 'route_difficulty.dart';

class GarageRouteAttachment {
  const GarageRouteAttachment({
    required this.title,
    required this.gpxUrl,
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
  final List<GeoPoint> preview;

  static GarageRouteAttachment? parseFromLocation(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    if (map['type']?.toString() != 'route') return null;
    final gpx = (map['gpx_url'] ?? '').toString().trim();
    if (gpx.isEmpty) return null;
    final preview = <GeoPoint>[];
    final arr = map['preview'];
    if (arr is List) {
      for (final e in arr) {
        try {
          preview.add(GeoPoint.fromJson(e));
        } catch (_) {}
      }
    }
    return GarageRouteAttachment(
      title: (map['title'] ?? 'Маршрут').toString(),
      gpxUrl: gpx,
      distanceKm: (map['distance_km'] as num?)?.toDouble() ?? 0,
      pointsCount: (map['points_count'] as num?)?.toInt() ?? 0,
      difficulty: (map['difficulty'] ?? '').toString(),
      preview: preview,
    );
  }

  static Map<String, dynamic> buildLocationJson({
    required SavedRoute route,
    required String gpxUrl,
  }) {
    final preview = _samplePreview(route.track, maxPoints: 80);
    return {
      'type': 'route',
      'title': route.title.trim().isEmpty ? 'Маршрут' : route.title.trim(),
      'gpx_url': gpxUrl,
      'distance_km': route.distanceKm,
      'points_count': route.track.length,
      'difficulty': route.difficulty.apiName,
      'preview': preview.map((p) => [p.lat, p.lon]).toList(),
    };
  }

  static String hashtagBlock(String title, String notes) {
    const head = '#бездорожье #маршрут';
    final body = StringBuffer(title.trim().isEmpty ? 'Маршрут' : title.trim());
    if (notes.trim().isNotEmpty) {
      body.write('\n${notes.trim()}');
    }
    return '$head\n$body';
  }

  static List<GeoPoint> _samplePreview(List<GeoPoint> track, {int maxPoints = 80}) {
    if (track.isEmpty) return const [];
    if (track.length <= maxPoints) return track;
    final step = (track.length / maxPoints).ceil().clamp(1, track.length);
    final out = <GeoPoint>[];
    for (var i = 0; i < track.length - 1; i += step) {
      out.add(track[i]);
    }
    out.add(track.last);
    return out;
  }
}
