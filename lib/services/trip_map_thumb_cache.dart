import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/geo_point.dart';
import '../utils/constants.dart';

/// Миниатюра трека на реальных тайлах Яндекса (тот же ключ, что у карты).
class TripMapThumbCache {
  TripMapThumbCache._();

  static const _outW = 208;
  static const _outH = 156;
  /// Смена версии сбрасывает старые «смазанные» кэши после фиксов ресайза.
  static const _cacheVer = 'v2';
  static final Map<String, Future<File?>> _inflight = {};

  static Future<File?> ensure(List<GeoPoint> track) {
    if (track.length < 2) return Future.value(null);
    final key = _cacheKey(track);
    return _inflight.putIfAbsent(key, () => _build(track, key));
  }

  static String _cacheKey(List<GeoPoint> track) {
    final a = track.first;
    final b = track.last;
    final mid = track[track.length ~/ 2];
    return '${_cacheVer}_${track.length}_'
        '${a.lat.toStringAsFixed(4)}_${a.lon.toStringAsFixed(4)}_'
        '${mid.lat.toStringAsFixed(4)}_${mid.lon.toStringAsFixed(4)}_'
        '${b.lat.toStringAsFixed(4)}_${b.lon.toStringAsFixed(4)}';
  }

  static Future<File?> _build(List<GeoPoint> track, String key) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/trip_thumbs/$key.png');
      if (await file.exists() && await file.length() > 800) {
        return file;
      }
      await file.parent.create(recursive: true);

      var minLat = track.first.lat;
      var maxLat = minLat;
      var minLon = track.first.lon;
      var maxLon = minLon;
      for (final p in track) {
        if (p.lat < minLat) minLat = p.lat;
        if (p.lat > maxLat) maxLat = p.lat;
        if (p.lon < minLon) minLon = p.lon;
        if (p.lon > maxLon) maxLon = p.lon;
      }
      final latPad = ((maxLat - minLat).abs() * 0.2).clamp(0.003, 0.06);
      final lonPad = ((maxLon - minLon).abs() * 0.2).clamp(0.003, 0.06);
      minLat -= latPad;
      maxLat += latPad;
      minLon -= lonPad;
      maxLon += lonPad;

      final z = _zoomFor(minLat, maxLat, minLon, maxLon);
      final x0 = _lon2tile(minLon, z);
      final x1 = _lon2tile(maxLon, z);
      final y0 = _lat2tile(maxLat, z);
      final y1 = _lat2tile(minLat, z);
      final minX = math.min(x0, x1).floor();
      final maxX = math.max(x0, x1).ceil();
      final minY = math.min(y0, y1).floor();
      final maxY = math.max(y0, y1).ceil();

      final tilesX = (maxX - minX + 1).clamp(1, 3);
      final tilesY = (maxY - minY + 1).clamp(1, 3);
      final endX = minX + tilesX - 1;
      final endY = minY + tilesY - 1;

      const tile = 256;
      final mosaic = img.Image(width: tilesX * tile, height: tilesY * tile);
      img.fill(mosaic, color: img.ColorRgb8(230, 234, 238));

      final client = http.Client();
      try {
        for (var x = minX; x <= endX; x++) {
          for (var y = minY; y <= endY; y++) {
            final uri = Uri.parse(
              'https://tiles.api-maps.yandex.ru/v1/tiles/'
              '?x=$x&y=$y&z=$z&lang=ru_RU&l=map'
              '&apikey=${AppConstants.yandexTilesApiKey}',
            );
            try {
              final res =
                  await client.get(uri).timeout(const Duration(seconds: 6));
              if (res.statusCode != 200 || res.bodyBytes.isEmpty) continue;
              final decoded = img.decodeImage(res.bodyBytes);
              if (decoded == null) continue;
              img.compositeImage(
                mosaic,
                decoded,
                dstX: (x - minX) * tile,
                dstY: (y - minY) * tile,
              );
            } catch (_) {}
          }
        }
      } finally {
        client.close();
      }

      (int, int) project(GeoPoint p) {
        final xf = _lon2tile(p.lon, z);
        final yf = _lat2tile(p.lat, z);
        final px = ((xf - minX) * tile).round();
        final py = ((yf - minY) * tile).round();
        return (px.clamp(0, mosaic.width - 1), py.clamp(0, mosaic.height - 1));
      }

      final thin = _thin(track, 60);
      for (var i = 1; i < thin.length; i++) {
        final a = project(thin[i - 1]);
        final b = project(thin[i]);
        img.drawLine(
          mosaic,
          x1: a.$1,
          y1: a.$2,
          x2: b.$1,
          y2: b.$2,
          color: img.ColorRgb8(255, 255, 255),
          thickness: 5,
        );
        img.drawLine(
          mosaic,
          x1: a.$1,
          y1: a.$2,
          x2: b.$1,
          y2: b.$2,
          color: img.ColorRgb8(179, 0, 0),
          thickness: 3,
        );
      }
      final s = project(thin.first);
      final e = project(thin.last);
      img.fillCircle(
        mosaic,
        x: s.$1,
        y: s.$2,
        radius: 5,
        color: img.ColorRgb8(31, 138, 91),
      );
      img.fillCircle(
        mosaic,
        x: e.$1,
        y: e.$2,
        radius: 5,
        color: img.ColorRgb8(179, 0, 0),
      );

      final cropped = _cropToBBox(
        mosaic,
        minLon: minLon,
        maxLon: maxLon,
        minLat: minLat,
        maxLat: maxLat,
        z: z,
        minX: minX,
        minY: minY,
        tile: tile,
      );
      // Равномерный масштаб + letterbox — без растяжения (оно «мылило» кадр).
      final out = _fitLetterbox(cropped, _outW, _outH);
      await file.writeAsBytes(img.encodePng(out), flush: true);
      return file;
    } catch (e) {
      debugPrint('trip thumb build failed: $e');
      return null;
    } finally {
      // оставляем Future в _inflight, чтобы повторные вызовы брали тот же result
    }
  }

  static img.Image _cropToBBox(
    img.Image mosaic, {
    required double minLon,
    required double maxLon,
    required double minLat,
    required double maxLat,
    required int z,
    required int minX,
    required int minY,
    required int tile,
  }) {
    final left =
        ((_lon2tile(minLon, z) - minX) * tile).round().clamp(0, mosaic.width - 2);
    final right = ((_lon2tile(maxLon, z) - minX) * tile)
        .round()
        .clamp(left + 1, mosaic.width);
    final top =
        ((_lat2tile(maxLat, z) - minY) * tile).round().clamp(0, mosaic.height - 2);
    final bottom = ((_lat2tile(minLat, z) - minY) * tile)
        .round()
        .clamp(top + 1, mosaic.height);
    return img.copyCrop(
      mosaic,
      x: left,
      y: top,
      width: right - left,
      height: bottom - top,
    );
  }

  static int _zoomFor(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon,
  ) {
    for (var z = 16; z >= 9; z--) {
      final xSpan = (_lon2tile(maxLon, z) - _lon2tile(minLon, z)).abs();
      final ySpan = (_lat2tile(minLat, z) - _lat2tile(maxLat, z)).abs();
      if (xSpan <= 2.2 && ySpan <= 2.2) return z;
    }
    return 11;
  }

  static double _lon2tile(double lon, int z) =>
      (lon + 180.0) / 360.0 * (1 << z);

  static double _lat2tile(double lat, int z) {
    final rad = lat * math.pi / 180.0;
    final n = 1 << z;
    return (1.0 - math.log(math.tan(rad) + 1.0 / math.cos(rad)) / math.pi) /
        2.0 *
        n;
  }

  static List<GeoPoint> _thin(List<GeoPoint> pts, int max) {
    if (pts.length <= max) return pts;
    final out = <GeoPoint>[];
    final step = (pts.length - 1) / (max - 1);
    for (var i = 0; i < max; i++) {
      out.add(pts[(i * step).round()]);
    }
    return out;
  }

  static img.Image _fitLetterbox(img.Image src, int w, int h) {
    if (src.width <= 0 || src.height <= 0) {
      return img.Image(width: w, height: h);
    }
    final scale = math.min(w / src.width, h / src.height);
    final rw = math.max(1, (src.width * scale).round());
    final rh = math.max(1, (src.height * scale).round());
    final resized = img.copyResize(
      src,
      width: rw,
      height: rh,
      interpolation: img.Interpolation.average,
    );
    final canvas = img.Image(width: w, height: h);
    img.fill(canvas, color: img.ColorRgb8(230, 234, 238));
    img.compositeImage(
      canvas,
      resized,
      dstX: ((w - rw) / 2).round(),
      dstY: ((h - rh) / 2).round(),
    );
    return canvas;
  }
}
