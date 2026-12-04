import 'dart:convert';
import 'dart:math' as math;

/// Bytes-only GPX parse/build (Android GpxService без dart:io).
class GpxReadResult {
  GpxReadResult({
    required this.points,
    this.title = '',
  });

  final List<({double lat, double lon})> points;
  final String title;
}

class GpxService {
  GpxService._();

  static const _maxPoints = 4000;

  static GpxReadResult? parseBytes(
    List<int> bytes, {
    String fallbackTitle = 'Маршрут',
  }) {
    final text = utf8.decode(bytes, allowMalformed: true);
    if (text.trim().isEmpty) return null;
    final title = _readTag(text, 'name') ?? fallbackTitle;
    final points = <({double lat, double lon})>[];
    final trkpt = RegExp(
      r'<trkpt[^>]*\slat="([^"]+)"\s+lon="([^"]+)"[^>]*(?:/>|>([\s\S]*?)</trkpt>)',
      multiLine: true,
    );
    for (final m in trkpt.allMatches(text)) {
      final lat = double.tryParse((m.group(1) ?? '').trim());
      final lon = double.tryParse((m.group(2) ?? '').trim());
      if (lat == null || lon == null) continue;
      if (lat.abs() > 90 || lon.abs() > 180) continue;
      if (lat.abs() < 0.01 && lon.abs() < 0.01) continue;
      points.add((lat: lat, lon: lon));
      if (points.length >= _maxPoints) break;
    }
    if (points.length < 2) {
      final wpt = RegExp(r'<wpt[^>]*\slat="([^"]+)"\s+lon="([^"]+)"');
      for (final m in wpt.allMatches(text)) {
        final lat = double.tryParse(m.group(1)!.trim());
        final lon = double.tryParse(m.group(2)!.trim());
        if (lat == null || lon == null) continue;
        if (lat.abs() > 90 || lon.abs() > 180) continue;
        points.add((lat: lat, lon: lon));
        if (points.length >= _maxPoints) break;
      }
    }
    if (points.length < 2) return null;
    final t = title.trim().isEmpty ? fallbackTitle : title.trim();
    return GpxReadResult(points: points, title: t);
  }

  static String buildXml({
    required String title,
    required List<({double lat, double lon})> points,
  }) {
    final buf = StringBuffer();
    buf.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buf.writeln(
      '<gpx version="1.1" creator="CarSoulWeb" xmlns="http://www.topografix.com/GPX/1/1">',
    );
    buf.writeln('<trk><name>${_xml(title)}</name><trkseg>');
    for (final p in points) {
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

  static String? _readTag(String xml, String tag) {
    final m = RegExp('<$tag>([^<]+)</$tag>').firstMatch(xml);
    return m?.group(1)?.trim();
  }

  static String _xml(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static double _haversine(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLon = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180) *
            math.cos(lat2 * math.pi / 180) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
  }
}
