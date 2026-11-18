import 'dart:io';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

import '../models/geo_point.dart';
import '../utils/gps_segment_filter.dart';

class GpxReadResult {
  GpxReadResult({
    required this.points,
    this.timesMs = const [],
    this.title = '',
  });

  final List<GeoPoint> points;
  final List<int> timesMs;
  final String title;
}

class GpxService {
  static const _maxPoints = 4000;

  static GpxReadResult? parseBytes(List<int> bytes, {String fallbackTitle = 'Маршрут'}) {
    final text = String.fromCharCodes(bytes);
    if (text.trim().isEmpty) return null;
    final title = _readTag(text, 'name') ?? fallbackTitle;
    final points = <GeoPoint>[];
    final times = <int>[];
    final trkpt = RegExp(
      r'<trkpt[^>]*\slat="([^"]+)"\s+lon="([^"]+)"[^>]*>([\s\S]*?)</trkpt>|<trkpt[^>]*\slat="([^"]+)"\s+lon="([^"]+)"\s*/>',
      multiLine: true,
    );
    for (final m in trkpt.allMatches(text)) {
      final latStr = m.group(1) ?? m.group(4);
      final lonStr = m.group(2) ?? m.group(5);
      if (latStr == null || lonStr == null) continue;
      final lat = double.tryParse(latStr.trim());
      final lon = double.tryParse(lonStr.trim());
      if (lat == null || lon == null) continue;
      if (!GpsSegmentFilter.isTrustworthyCoord(lat, lon)) continue;
      points.add(GeoPoint(lat, lon));
      final inner = m.group(3) ?? '';
      final timeRaw = RegExp(r'<time>([^<]+)</time>').firstMatch(inner)?.group(1);
      if (timeRaw != null) {
        final dt = DateTime.tryParse(timeRaw.trim());
        times.add(dt?.toUtc().millisecondsSinceEpoch ?? 0);
      } else {
        times.add(0);
      }
      if (points.length >= _maxPoints) break;
    }
    if (points.length < 2) {
      final wpt = RegExp(r'<wpt[^>]*\slat="([^"]+)"\s+lon="([^"]+)"');
      for (final m in wpt.allMatches(text)) {
        final lat = double.tryParse(m.group(1)!.trim());
        final lon = double.tryParse(m.group(2)!.trim());
        if (lat == null || lon == null) continue;
        if (!GpsSegmentFilter.isTrustworthyCoord(lat, lon)) continue;
        points.add(GeoPoint(lat, lon));
        times.add(0);
        if (points.length >= _maxPoints) break;
      }
    }
    if (points.length < 2) return null;
    return GpxReadResult(
      points: points,
      timesMs: times.length == points.length ? times : const [],
      title: title.trim().isEmpty ? fallbackTitle : title.trim(),
    );
  }

  /// Сколько trkpt/wpt в тексте (до фильтрации «доверенных» координат).
  static int countRawPointsInText(String text) {
    if (text.trim().isEmpty) return 0;
    final trk = RegExp(r'<trkpt\b', multiLine: true).allMatches(text).length;
    if (trk > 0) return trk;
    return RegExp(r'<wpt\b', multiLine: true).allMatches(text).length;
  }

  static int countRawPointsInBytes(List<int> bytes) {
    if (bytes.isEmpty) return 0;
    try {
      return countRawPointsInText(String.fromCharCodes(bytes));
    } catch (_) {
      return 0;
    }
  }

  static Future<GpxReadResult?> readFile(String path) async {
    final f = File(path);
    if (!await f.exists()) return null;
    final bytes = await f.readAsBytes();
    if (bytes.length > 24 * 1024 * 1024) return null;
    return parseBytes(bytes, fallbackTitle: _basename(path));
  }

  static String buildXml({
    required String title,
    required List<GeoPoint> points,
    String notes = '',
    List<int>? timesMs,
  }) {
    final safeName = _escapeXml(title.trim().isEmpty ? 'Маршрут CarSoul' : title.trim());
    final metaTime = DateTime.now().toUtc().toIso8601String();
    final buf = StringBuffer();
    buf.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buf.writeln(
      '<gpx version="1.1" creator="CarSoul" xmlns="http://www.topografix.com/GPX/1/1">',
    );
    buf.writeln('  <metadata>');
    buf.writeln('    <name>$safeName</name>');
    if (notes.trim().isNotEmpty) {
      buf.writeln('    <desc>${_escapeXml(notes.trim())}</desc>');
    }
    buf.writeln('    <time>$metaTime</time>');
    buf.writeln('  </metadata>');
    buf.writeln('  <trk>');
    buf.writeln('    <name>$safeName</name>');
    buf.writeln('    <trkseg>');
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final t = timesMs != null && i < timesMs.length && timesMs[i] > 0
          ? DateTime.fromMillisecondsSinceEpoch(timesMs[i], isUtc: true)
              .toIso8601String()
          : null;
      if (t != null) {
        buf.writeln(
          '      <trkpt lat="${p.lat}" lon="${p.lon}"><time>$t</time></trkpt>',
        );
      } else {
        buf.writeln('      <trkpt lat="${p.lat}" lon="${p.lon}"/>');
      }
    }
    buf.writeln('    </trkseg>');
    buf.writeln('  </trk>');
    buf.writeln('</gpx>');
    return buf.toString();
  }

  static Future<File> writeTempFile({
    required String title,
    required List<GeoPoint> points,
    String notes = '',
    List<int>? timesMs,
  }) async {
    final dir = await getTemporaryDirectory();
    final sub = Directory('${dir.path}/gpx');
    if (!await sub.exists()) await sub.create(recursive: true);
    final base = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9а-яё_-]+', caseSensitive: false), '_')
        .replaceAll(RegExp('_+'), '_')
        .trim();
    final name = '${base.isEmpty ? 'route' : base}_${DateTime.now().millisecondsSinceEpoch}.gpx';
    final file = File('${sub.path}/$name');
    await file.writeAsString(
      buildXml(title: title, points: points, notes: notes, timesMs: timesMs),
    );
    return file;
  }

  static double trackLengthKm(List<GeoPoint> points) {
    if (points.length < 2) return 0;
    var m = 0.0;
    for (var i = 1; i < points.length; i++) {
      m += Geolocator.distanceBetween(
        points[i - 1].lat,
        points[i - 1].lon,
        points[i].lat,
        points[i].lon,
      );
    }
    return m / 1000.0;
  }

  static String? _readTag(String xml, String tag) {
    final m = RegExp('<$tag[^>]*>([^<]*)</$tag>', caseSensitive: false)
        .firstMatch(xml);
    return m?.group(1)?.trim();
  }

  static String _escapeXml(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _basename(String path) {
    final i = path.replaceAll('\\', '/').lastIndexOf('/');
    return i >= 0 ? path.substring(i + 1) : path;
  }
}
