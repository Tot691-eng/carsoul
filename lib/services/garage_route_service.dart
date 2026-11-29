import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/garage_route_attachment.dart';
import '../models/geo_point.dart';
import '../models/saved_route.dart';
import '../models/route_difficulty.dart';
import 'api_service.dart';
import 'gpx_service.dart';
import 'saved_routes_store.dart';

class GarageRouteService {
  static Future<String> uploadGpx(ApiService api, File gpxFile) async {
    return api.uploadGarageMedia(gpxFile.path, purpose: 'routes');
  }

  static Future<void> publishRouteToGarage({
    required ApiService api,
    required SavedRoute route,
    int? carId,
    String comment = '',
    List<String> photoUrls = const [],
    List<String> localPhotoPaths = const [],
  }) async {
    if (route.track.length < 2) {
      throw Exception('Мало точек для публикации маршрута');
    }
    final uploadedPhotos = <String>[...photoUrls];
    for (final path in localPhotoPaths) {
      if (uploadedPhotos.length >= 5) break;
      final p = path.trim();
      if (p.isEmpty) continue;
      if (p.startsWith('http://') || p.startsWith('https://')) {
        uploadedPhotos.add(p);
      } else {
        uploadedPhotos.add(await api.uploadGarageMedia(p));
      }
    }
    final gpx = await GpxService.writeTempFile(
      title: route.title,
      points: route.track,
      notes: route.notes,
      timesMs: route.trackTimesMs.isNotEmpty ? route.trackTimesMs : null,
    );
    final gpxUrl = await uploadGpx(api, gpx);
    final content = GarageRouteAttachment.hashtagBlock(
      route.title,
      comment.trim().isNotEmpty ? comment.trim() : route.notes,
    );
    final location = GarageRouteAttachment.buildLocationJson(route: route, gpxUrl: gpxUrl);
    await api.createSocialPost(
      content: content,
      photos: uploadedPhotos,
      carId: carId,
      location: location,
    );
  }

  static Future<SavedRoute?> saveRouteFromGaragePost({
    required GarageRouteAttachment attachment,
    required String authorNote,
    int? userId,
  }) async {
    List<GeoPoint> track = attachment.preview;
    List<int> times = const [];
    if (track.length < 2) {
      try {
        final res = await http.get(Uri.parse(attachment.gpxUrl)).timeout(
          const Duration(seconds: 45),
        );
        if (res.statusCode == 200) {
          final parsed = GpxService.parseBytes(res.bodyBytes);
          if (parsed != null && parsed.points.length >= 2) {
            track = parsed.points;
            times = parsed.timesMs;
          }
        }
      } catch (_) {}
    }
    if (track.length < 2) return null;
    final km = attachment.distanceKm > 0
        ? attachment.distanceKm
        : GpxService.trackLengthKm(track);
    return SavedRoutesStore.insert(
      userId: userId,
      draft: SavedRoute(
        id: 0,
        title: attachment.title,
        distanceKm: km,
        difficulty: RouteDifficulty.fromString(attachment.difficulty),
        notes: authorNote.isNotEmpty ? authorNote : 'Из «Мой гараж»',
        track: track,
        trackTimesMs: times,
        isLibraryRoute: true,
      ),
    );
  }
}
