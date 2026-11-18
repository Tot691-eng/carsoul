import 'dart:io';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/geo_point.dart';

/// PNG-превью трека для обложки поста в «Мой гараж».
class RouteMapPreviewService {
  static const int _width = 960;
  static const int _height = 720;

  static Future<File> writeTempFile(
    List<GeoPoint> track, {
    String title = 'Маршрут',
  }) async {
    if (track.length < 2) {
      throw Exception('Мало точек для превью маршрута');
    }
    final bytes = _renderPng(track);
    final dir = await getTemporaryDirectory();
    final sub = Directory('${dir.path}/route_previews');
    if (!await sub.exists()) await sub.create(recursive: true);
    final safe = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9а-яё_-]+', caseSensitive: false), '_')
        .replaceAll(RegExp('_+'), '_')
        .trim();
    final name =
        '${safe.isEmpty ? 'route' : safe}_${DateTime.now().millisecondsSinceEpoch}.png';
    final file = File('${sub.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static List<int> _renderPng(List<GeoPoint> track) {
    final image = img.Image(width: _width, height: _height);
    img.fill(image, color: img.ColorRgb8(235, 231, 226));

    var minLat = track.first.lat;
    var maxLat = track.first.lat;
    var minLon = track.first.lon;
    var maxLon = track.first.lon;
    for (final p in track) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    }
    var latSpan = (maxLat - minLat).abs();
    var lonSpan = (maxLon - minLon).abs();
    if (latSpan < 1e-6) latSpan = 1e-6;
    if (lonSpan < 1e-6) lonSpan = 1e-6;

    const pad = 0.12;
    minLat -= latSpan * pad;
    maxLat += latSpan * pad;
    minLon -= lonSpan * pad;
    maxLon += lonSpan * pad;
    latSpan = maxLat - minLat;
    lonSpan = maxLon - minLon;

    (int x, int y) project(GeoPoint p) {
      final x = ((p.lon - minLon) / lonSpan * (_width - 40) + 20).round();
      final y = (_height - 40 - (p.lat - minLat) / latSpan * (_height - 40) + 20)
          .round();
      return (
        x.clamp(0, _width - 1),
        y.clamp(0, _height - 1),
      );
    }

    final lineColor = img.ColorRgb8(45, 45, 48);
    for (var i = 1; i < track.length; i++) {
      final a = project(track[i - 1]);
      final b = project(track[i]);
      img.drawLine(
        image,
        x1: a.$1,
        y1: a.$2,
        x2: b.$1,
        y2: b.$2,
        color: lineColor,
        thickness: 5,
      );
    }

    void dot(GeoPoint p, img.ColorRgb8 color) {
      final c = project(p);
      img.fillCircle(image, x: c.$1, y: c.$2, radius: 10, color: color);
      img.drawCircle(
        image,
        x: c.$1,
        y: c.$2,
        radius: 10,
        color: img.ColorRgb8(255, 255, 255),
      );
    }

    dot(track.first, img.ColorRgb8(46, 125, 50));
    dot(track.last, img.ColorRgb8(198, 40, 40));

    return img.encodePng(image);
  }
}
