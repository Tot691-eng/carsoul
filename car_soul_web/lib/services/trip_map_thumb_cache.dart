import 'package:flutter/material.dart';

/// Векторные миниатюры трека (slim Android TripMapThumbCache без тайлов).
class TripMapThumbCache {
  TripMapThumbCache._();

  static final Map<String, List<({double lat, double lon})>> _cache = {};

  static List<({double lat, double lon})>? get(String key) => _cache[key];

  static void put(String key, List<({double lat, double lon})> track) {
    if (track.length < 2) return;
    _cache[key] = List.unmodifiable(track);
  }

  static void clear() => _cache.clear();

  static Widget buildThumb({
    required String key,
    required List<({double lat, double lon})> track,
    double size = 72,
  }) {
    final pts = track.length >= 2 ? track : (get(key) ?? const []);
    if (pts.length >= 2) {
      put(key, pts);
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: TripThumbPainter(pts)),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: Icon(Icons.route_outlined, color: Colors.grey.shade500),
    );
  }
}

class TripThumbPainter extends CustomPainter {
  TripThumbPainter(this.track);

  final List<({double lat, double lon})> track;

  @override
  void paint(Canvas canvas, Size size) {
    if (track.length < 2) return;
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
    final dLat = (maxLat - minLat).abs() < 1e-9 ? 1e-5 : (maxLat - minLat);
    final dLon = (maxLon - minLon).abs() < 1e-9 ? 1e-5 : (maxLon - minLon);
    const pad = 6.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;
    Offset map(double lat, double lon) {
      final x = pad + ((lon - minLon) / dLon) * w;
      final y = pad + (1 - (lat - minLat) / dLat) * h;
      return Offset(x, y);
    }

    final bg = Paint()..color = const Color(0xFFF3F5F7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(10),
      ),
      bg,
    );
    final line = Paint()
      ..color = const Color(0xFFB30000)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(map(track.first.lat, track.first.lon).dx,
        map(track.first.lat, track.first.lon).dy);
    for (var i = 1; i < track.length; i++) {
      final o = map(track[i].lat, track[i].lon);
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant TripThumbPainter oldDelegate) =>
      oldDelegate.track != track;
}
