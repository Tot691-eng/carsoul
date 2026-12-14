import 'dart:ui' show Color;

import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

import '../models/geo_point.dart';
import 'route_ribbon.dart' show RibbonPoint, RouteRibbon;
import 'route_traffic_colors.dart';
import 'yandex_fast_objects.dart';

/// Остаток ленты маршрута для Yandex MapKit.
///
/// Жёсткое правило: первая вершина цветной/белой линии = стрелка.
/// Без nested body-кэша: MapKit иначе оставлял съеденные куски позади
/// стрелки. Каждый кадр — только остаток от cut; пропавшие id уходят из дерева.
class YandexRibbonLayer {
  static const String casingHeadId = 'nav_route_case_head';
  static const String colorHeadId = 'nav_route_selected_head';
  static const String colorSegPrefix = 'nav_route_selected_seg_';
  /// Совместимость со старыми тестами/логами (body больше не используется).
  static const String casingBodyId = 'nav_route_case_body';
  static const String colorBodyId = 'nav_route_selected_body';

  static const double casingZ = 40;
  static const double colorZ = 50;

  static const double rewindClearMeters = 25;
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

  /// Добавляет в [out] остаток ленты от стрелки ([pinLat]/[pinLon]).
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

    // Cut = проекция стрелки; progress — пол. Монотонно вперёд.
    // lockStartToArrow сам отбрасывает геометрию позади pin и прячет
    // [arrowBodyClearMeters] под корпус — здесь только пол progress.
    var m = ribbon.trimStartM(progressM, pin: pin);
    if (_lastTrimM >= 0 && m < _lastTrimM) {
      if (_lastTrimM - m < rewindClearMeters) {
        m = _lastTrimM;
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

    // Рубашка: первая вершина = стрелка, дальше только вперёд.
    final casePts = ribbon.lockStartToArrow(
      ribbon.slice(m, ribbon.length),
      pin,
      cutM: m,
    );
    if (casePts.length >= 2) {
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

    // Цветные сегменты остатка; [0] начинается точно в стрелке.
    final segs = ribbon.remaining(m, pin: pin);
    if (segs.isEmpty) {
      final pts = ribbon.lockStartToArrow(
        ribbon.slice(m, ribbon.length),
        pin,
        cutM: m,
      );
      if (pts.length >= 2) {
        out.add(
          _reuseLine(
            colorHeadId,
            pts,
            RouteTrafficColors.severe,
            casing: false,
            live: live,
          ),
        );
      }
    } else {
      for (var i = 0; i < segs.length; i++) {
        final seg = segs[i];
        if (seg.points.length < 2) continue;
        final id = i == 0 ? colorHeadId : '$colorSegPrefix$i';
        out.add(
          _reuseLine(
            id,
            seg.points,
            seg.color,
            casing: false,
            live: live,
          ),
        );
      }
    }

    // Id, которых нет в этом кадре, больше не в дереве MapKit — хвост уходит.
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
    final kept = _lines[id];
    if (kept != null && kept == fresh) return kept;
    _lines[id] = fresh;
    return fresh;
  }
}

/// Трек идущей записи для Yandex MapKit: закрытые куски + открытый хвост.
///
/// Новая точка меняет только хвост, а не всю линию поездки.
class YandexRecordTrackLayer {
  YandexRecordTrackLayer({this.chunkPoints = 200});

  static const String bodyId = 'phone_record_body';
  static const String tailId = 'phone_record_track';
  static const double z = 30;

  /// Точек в закрытом куске (соседние делят одну точку).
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

  /// [range] отдаёт точки записи [start, end); [live] — текущая поза телефона.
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
