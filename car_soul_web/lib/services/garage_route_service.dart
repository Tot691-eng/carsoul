import 'dart:convert';
import 'dart:math' as math;

import '../api_client.dart';
import '../models/route_difficulty.dart';

/// Публикация поездки/трека в гараж (slim паритет Android GarageRouteService).
class GarageRouteService {
  GarageRouteService._();

  static String buildGpx({
    required String title,
    required List<({double lat, double lon})> track,
  }) {
    final buf = StringBuffer();
    buf.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buf.writeln(
      '<gpx version="1.1" creator="CarSoulWeb" xmlns="http://www.topografix.com/GPX/1/1">',
    );
    buf.writeln('<trk><name>${_xml(title)}</name><trkseg>');
    for (final p in track) {
      buf.writeln(
        '<trkpt lat="${p.lat.toStringAsFixed(6)}" lon="${p.lon.toStringAsFixed(6)}"></trkpt>',
      );
    }
    buf.writeln('</trkseg></trk></gpx>');
    return buf.toString();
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

  static List<List<double>> preview(
    List<({double lat, double lon})> track, {
    int maxPoints = 80,
  }) {
    if (track.isEmpty) return const [];
    if (track.length <= maxPoints) {
      return [for (final p in track) [p.lat, p.lon]];
    }
    final step = (track.length / maxPoints).ceil().clamp(1, track.length);
    final out = <List<double>>[];
    for (var i = 0; i < track.length - 1; i += step) {
      out.add([track[i].lat, track[i].lon]);
    }
    out.add([track.last.lat, track.last.lon]);
    return out;
  }

  static Map<String, dynamic> buildLocationJson({
    required String title,
    required String gpxUrl,
    required List<({double lat, double lon})> track,
    RouteDifficulty difficulty = RouteDifficulty.medium,
  }) {
    return {
      'type': 'route',
      'title': title.trim().isEmpty ? 'Маршрут' : title.trim(),
      'gpx_url': gpxUrl,
      'distance_km': distanceKm(track),
      'points_count': track.length,
      'difficulty': difficulty.apiName,
      'preview': preview(track),
    };
  }

  static String hashtagContent(String title, {String? meta}) {
    final body = StringBuffer(title.trim().isEmpty ? 'Поездка' : title.trim());
    if (meta != null && meta.trim().isNotEmpty) {
      body.write('\n${meta.trim()}');
    }
    return '#бездорожье #маршрут\n$body';
  }

  static Future<void> publishTrip({
    required ApiClient api,
    required String title,
    required List<({double lat, double lon})> track,
    String? meta,
    int? carId,
    RouteDifficulty difficulty = RouteDifficulty.medium,
  }) async {
    if (track.length < 2) {
      throw ApiException('Нужно минимум 2 точки трека');
    }
    final gpx = buildGpx(title: title, track: track);
    final gpxUrl = await api.uploadMediaBytes(
      utf8.encode(gpx),
      filename: 'trip_${DateTime.now().millisecondsSinceEpoch}.gpx',
      purpose: 'routes',
      contentType: 'application/gpx+xml',
    );
    final location = buildLocationJson(
      title: title,
      gpxUrl: gpxUrl,
      track: track,
      difficulty: difficulty,
    );
    await api.createSocialPost(
      content: hashtagContent(title, meta: meta),
      photos: const [],
      carId: carId,
      location: location,
    );
  }

  static String _xml(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static double _haversine(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final p1 = lat1 * math.pi / 180;
    final p2 = lat2 * math.pi / 180;
    final dp = (lat2 - lat1) * math.pi / 180;
    final dl = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dp / 2) * math.sin(dp / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
    return 2 * r * math.asin(math.sqrt(a));
  }
}
