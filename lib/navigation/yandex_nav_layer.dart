import 'dart:ui' show Color;

import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

import '../models/geo_point.dart';
import 'route_ribbon.dart' show RibbonPoint, RouteRibbon;
import 'route_traffic_colors.dart';
import 'yandex_fast_objects.dart';

/// Остаток ленты для Yandex MapKit — стрелка и трек одно целое.
///
/// Cut = проекция стрелки. Casing и цвет начинаются в одной точке (pin).
/// Без nested body-кэша и без hold cut впереди pin (дыры/белые куски).
class YandexRibbonLayer {
  static const String casingHeadId = 'nav_route_case_head';
  static const String colorHeadId = 'nav_route_selected_head';
  static const String colorSegPrefix = 'nav_route_selected_seg_';
  static const String casingSegPrefix = 'nav_route_case_seg_';
  static const String casingBodyId = 'nav_route_case_body';
  static const String colorBodyId = 'nav_route_selected_body';

  static const double casingZ = 40;
  static const double colorZ = 50;

  static const double rewindClearMeters = 12;
  static const double snapClearMeters = 280;

  RouteRibbon? _ribbon;
  double _colorWidth = 0;
  double _casingWidth = 0;
  double _lastTrimM = -1;
  final Map<String, FastPolyline> _lines = {};

  void reset() {
    _ribbon = null;
    _colorWidth = 0;
    _casingWidth = 0;
    _lastTrimM = -1;
    _lines.clear();
  }

  /// Добавляет остаток ленты от стрелки ([pinLat]/[pinLon]).
  void appendTo(
    List<ym.MapObject> out,
    RouteRibbon ribbon,
    double progressM, {
    required double colorWidth,
    required double casingWidth,
    double? pinLat,
    double? pinLon,
  }) {
    if (ribbon.isEmpty) return;
    final sameGeom = _ribbon != null &&
        (_ribbon!.geomKey == ribbon.geomKey ||
            identical(ribbon.points, _ribbon!.points)) &&
        (ribbon.length - _ribbon!.length).abs() < 0.5;
    if (!sameGeom ||
        colorWidth != _colorWidth ||
        casingWidth != _casingWidth) {
      reset();
      _ribbon = ribbon;
      _colorWidth = colorWidth;
      _casingWidth = casingWidth;
    } else {
      _ribbon = ribbon;
    }

    final pin = (pinLat != null &&
            pinLon != null &&
            pinLat.isFinite &&
            pinLon.isFinite)
        ? (lat: pinLat, lon: pinLon)
        : null;

    // Одна проекция стрелки на кадр: окно вдоль progress, не полный скан.
    final pinM = pin == null
        ? null
        : ribbon.projectPin(pin, aroundM: progressM);
    // Единый cut: не впереди стрелки (см. RouteRibbon.drawCutM).
    var m = ribbon.drawCutM(progressM, pin: pin, pinM: pinM);
    if (_lastTrimM >= 0 && m < _lastTrimM) {
      if (_lastTrimM - m < rewindClearMeters) {
        // Мелкий откат GPS: держим прошлый cut, но не впереди pin.
        m = ribbon.drawCutM(_lastTrimM, pin: pin, pinM: pinM);
      } else {
        _lines.clear();
      }
    } else if (_lastTrimM >= 0 && m - _lastTrimM > snapClearMeters) {
      _lines.clear();
    }
    _lastTrimM = m;

    if (m >= ribbon.length - RouteRibbon.headMinMeters) {
      _lines.clear();
      return;
    }

    final live = <String>{};

    // Casing кусками: каждый кадр меняется только голова у стрелки,
    // хвост остатка не пересобирается целиком (иначе MapKit тормозит).
    RibbonPoint? caseStart;
    RibbonPoint? caseEnd;
    final caseChunks = ribbon.casingChunks;
    if (caseChunks.isEmpty) {
      final casePts = ribbon.lockStartToArrow(
        const [],
        pin,
        cutM: m,
        pinM: pinM,
      );
      if (casePts.length >= 2) {
        caseStart = casePts.first;
        caseEnd = casePts.last;
        out.add(
          _reuseLine(
            casingHeadId,
            casePts,
            RouteTrafficColors.casing,
            casing: true,
            live: live,
          ),
        );
      }
    } else {
      final first = RouteRibbon.firstChunkAt(caseChunks, m);
      var attached = false;
      var bodyI = 0;
      for (var i = first; i < caseChunks.length; i++) {
        final chunk = caseChunks[i];
        late final List<RibbonPoint> pts;
        late final String id;
        if (!attached) {
          pts = ribbon.lockStartToArrow(
            const [],
            pin,
            cutM: m,
            toM: chunk.endM,
            pinM: pinM,
          );
          if (pts.length < 2) continue;
          attached = true;
          id = casingHeadId;
          caseStart = pts.first;
        } else {
          pts = List<RibbonPoint>.of(chunk.points);
          if (caseEnd != null && pts.isNotEmpty) pts[0] = caseEnd;
          id = '$casingSegPrefix$bodyI';
          bodyI++;
        }
        if (pts.length < 2) continue;
        caseEnd = pts.last;
        out.add(
          _reuseLine(
            id,
            pts,
            RouteTrafficColors.casing,
            casing: true,
            live: live,
          ),
        );
      }
    }

    // Цвет теми же кусками, что подложка: хвост длинного участка
    // не пересобирается на каждом кадре, старт совпадает с casing.
    final colorChunks = ribbon.colorChunks;
    var colorDrawn = false;
    if (colorChunks.isNotEmpty) {
      final first = RouteRibbon.firstChunkAt(colorChunks, m);
      var attached = false;
      var bodyI = 0;
      RibbonPoint? colorEnd;
      for (var i = first; i < colorChunks.length; i++) {
        final chunk = colorChunks[i];
        late final List<RibbonPoint> pts;
        late final String id;
        if (!attached) {
          pts = ribbon.lockStartToArrow(
            const [],
            pin,
            cutM: m,
            toM: chunk.endM,
            pinM: pinM,
          );
          if (pts.length < 2) continue;
          if (caseStart != null) pts[0] = caseStart;
          attached = true;
          id = colorHeadId;
        } else {
          pts = List<RibbonPoint>.of(chunk.points);
          if (colorEnd != null && pts.isNotEmpty) pts[0] = colorEnd;
          id = '$colorSegPrefix$bodyI';
          bodyI++;
        }
        if (pts.length < 2) continue;
        colorEnd = pts.last;
        colorDrawn = true;
        out.add(
          _reuseLine(
            id,
            pts,
            chunk.color,
            casing: false,
            live: live,
          ),
        );
      }
    }
    if (!colorDrawn) {
      final casePts = caseStart == null
          ? const <RibbonPoint>[]
          : ribbon.lockStartToArrow(const [], pin, cutM: m, pinM: pinM);
      if (casePts.length >= 2) {
        out.add(
          _reuseLine(
            colorHeadId,
            casePts,
            RouteTrafficColors.severe,
            casing: false,
            live: live,
          ),
        );
      }
    }

    _lines.removeWhere((id, _) => !live.contains(id));
  }

  FastPolyline _reuseLine(
    String id,
    List<RibbonPoint> pts,
    Color color, {
    required bool casing,
    required Set<String> live,
  }) {
    live.add(id);
    final kept = _lines[id];
    if (kept != null &&
        kept.strokeColor == color &&
        kept.strokeWidth == (casing ? _casingWidth : _colorWidth) &&
        _samePoints(kept, pts)) {
      return kept;
    }
    final fresh = FastPolyline(
      mapId: ym.MapObjectId(id),
      polyline: ym.Polyline(
        points: [
          for (final p in pts) ym.Point(latitude: p.lat, longitude: p.lon),
        ],
      ),
      strokeWidth: casing ? _casingWidth : _colorWidth,
      strokeColor: color,
      outlineColor: const Color(0x00FFFFFF),
      outlineWidth: 0,
      zIndex: casing ? casingZ : colorZ,
      turnRadius: 0,
      isInnerOutlineEnabled: false,
    );
    if (kept != null && kept == fresh) return kept;
    _lines[id] = fresh;
    return fresh;
  }

  static bool _samePoints(FastPolyline line, List<RibbonPoint> pts) {
    final a = line.polyline.points;
    if (a.length != pts.length) return false;
    for (var i = 0; i < pts.length; i++) {
      if (a[i].latitude != pts[i].lat || a[i].longitude != pts[i].lon) {
        return false;
      }
    }
    return true;
  }
}

/// Трек идущей записи для Yandex MapKit: закрытые куски + открытый хвост.
class YandexRecordTrackLayer {
  YandexRecordTrackLayer({this.chunkPoints = 200});

  static const String bodyId = 'phone_record_body';
  static const String tailId = 'phone_record_track';
  static const double z = 30;

  final int chunkPoints;

  Object? _session;
  final List<FastPolyline> _closed = [];
  FastCollection? _body;
  int _bodyCount = -1;
  FastPolyline? _tail;
  int _tailCount = -1;
  double _tailLat = 0;
  double _tailLon = 0;

  void reset() {
    _session = null;
    _closed.clear();
    _body = null;
    _bodyCount = -1;
    _tail = null;
    _tailCount = -1;
  }

  void appendTo(
    List<ym.MapObject> out, {
    required Object? session,
    required int pointCount,
    required List<GeoPoint> Function(int start, int end) range,
    required GeoPoint? live,
    required Color color,
    required double width,
  }) {
    final stride = chunkPoints - 1;
    if (stride < 1) return;
    if (session != _session || pointCount < _closed.length * stride + 1) {
      reset();
      _session = session;
    }
    if (pointCount < 1) return;

    final closedWanted = (pointCount - 1) ~/ stride;
    while (_closed.length < closedWanted) {
      final k = _closed.length;
      final pts = range(k * stride, k * stride + chunkPoints);
      if (pts.length < 2) break;
      _closed.add(_line('phone_record_$k', pts, null, color, width));
    }
    if (_closed.isNotEmpty) {
      if (_body == null || _bodyCount != _closed.length) {
        _body = FastCollection(
          mapId: const ym.MapObjectId(bodyId),
          zIndex: z,
          mapObjects: List.of(_closed),
        );
        _bodyCount = _closed.length;
      }
      out.add(_body!);
    }

    final liveLat = live?.lat ?? 0;
    final liveLon = live?.lon ?? 0;
    if (_tail == null ||
        _tailCount != pointCount ||
        _tailLat != liveLat ||
        _tailLon != liveLon) {
      final pts = range(_closed.length * stride, pointCount);
      GeoPoint? extra;
      if (live != null &&
          (pts.isEmpty ||
              (pts.last.lat - live.lat).abs() > 1e-7 ||
              (pts.last.lon - live.lon).abs() > 1e-7)) {
        extra = live;
      }
      _tail = pts.length + (extra == null ? 0 : 1) >= 2
          ? _line(tailId, pts, extra, color, width)
          : null;
      _tailCount = pointCount;
      _tailLat = liveLat;
      _tailLon = liveLon;
    }
    final tail = _tail;
    if (tail != null) out.add(tail);
  }

  FastPolyline _line(
    String id,
    List<GeoPoint> pts,
    GeoPoint? extra,
    Color color,
    double width,
  ) {
    return FastPolyline(
      mapId: ym.MapObjectId(id),
      polyline: ym.Polyline(
        points: [
          for (final p in pts) ym.Point(latitude: p.lat, longitude: p.lon),
          if (extra != null)
            ym.Point(latitude: extra.lat, longitude: extra.lon),
        ],
      ),
      strokeWidth: width,
      strokeColor: color,
      zIndex: z,
    );
  }
}
