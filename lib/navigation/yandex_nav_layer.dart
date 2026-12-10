import 'dart:ui' show Color;

import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

import '../models/geo_point.dart';
import 'route_ribbon.dart' show RibbonPoint, RouteRibbon, RouteRibbonChunk;
import 'yandex_fast_objects.dart';

/// Остаток ленты маршрута для Yandex MapKit.
///
/// На кадр меняется только «голова» (от стрелки до конца текущего куска);
/// целые куски впереди лежат в неизменном вложенном слое и не пересылаются.
class YandexRibbonLayer {
  static const String casingHeadId = 'nav_route_case_head';
  static const String colorHeadId = 'nav_route_selected_head';
  static const String casingBodyId = 'nav_route_case_body';
  static const String colorBodyId = 'nav_route_selected_body';

  static const double casingZ = 40;
  static const double colorZ = 50;

  RouteRibbon? _ribbon;
  double _colorWidth = 0;
  double _casingWidth = 0;
  final Map<int, FastPolyline> _casing = {};
  final Map<int, FastPolyline> _color = {};
  FastCollection? _casingBody;
  int _casingBodyFrom = -1;
  FastCollection? _colorBody;
  int _colorBodyFrom = -1;
  double _lastTrimM = -1;

  void reset() {
    _ribbon = null;
    _casing.clear();
    _color.clear();
    _casingBody = null;
    _casingBodyFrom = -1;
    _colorBody = null;
    _colorBodyFrom = -1;
    _lastTrimM = -1;
  }

  /// Добавляет в [out] остаток ленты от [progressM] (метры вдоль [ribbon]).
  /// [pinLat]/[pinLon] — поза стрелки: голова ленты начинается в ней же.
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
    // Сброс только при смене геометрии/ширины. Смена одних цветов пробок
    // обновляет куски без полного reset — иначе кадр белой «рубашки».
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
    } else if (!identical(ribbon, _ribbon)) {
      // Только пробки: те же points, новые цвета — без белой вспышки.
      _ribbon = ribbon;
      _casing.clear();
      _color.clear();
      _casingBody = null;
      _casingBodyFrom = -1;
      _colorBody = null;
      _colorBodyFrom = -1;
    }
    final pin = (pinLat != null &&
            pinLon != null &&
            pinLat.isFinite &&
            pinLon.isFinite)
        ? (lat: pinLat, lon: pinLon)
        : null;
    // Pac-Man: режем от проекции стрелки (широкий snap), не от отстающего
    // progress — иначе на перекрёстке/off-route остаётся красный хвост.
    final m = ribbon.trimStartM(progressM, pin: pin);
    // Большой скачок trim (snap после фона) — сбрасываем кэш body,
    // иначе MapKit держит старые куски позади стрелки.
    if (_lastTrimM >= 0 && (m - _lastTrimM).abs() > 40) {
      _casingBody = null;
      _casingBodyFrom = -1;
      _colorBody = null;
      _colorBodyFrom = -1;
      _casing.clear();
      _color.clear();
    }
    _lastTrimM = m;
    _append(out, ribbon, m, casing: true, pin: pin);
    _append(out, ribbon, m, casing: false, pin: pin);
  }

  void _append(
    List<ym.MapObject> out,
    RouteRibbon ribbon,
    double m, {
    required bool casing,
    RibbonPoint? pin,
  }) {
    final chunks = casing ? ribbon.casingChunks : ribbon.colorChunks;
    final first = RouteRibbon.firstChunkAt(chunks, m);
    if (first >= chunks.length) return;

    final from = first + 1;
    if (from < chunks.length) {
      var body = casing ? _casingBody : _colorBody;
      if (body == null || (casing ? _casingBodyFrom : _colorBodyFrom) != from) {
        // Склеиваем соседние куски одного цвета — иначе белые «волосы»
        // на стыках сотен коротких polyline в MapKit.
        body = FastCollection(
          mapId: ym.MapObjectId(casing ? casingBodyId : colorBodyId),
          zIndex: casing ? casingZ : colorZ,
          mapObjects: _mergedBodyLines(chunks, from, casing: casing),
        );
        if (casing) {
          _casingBody = body;
          _casingBodyFrom = from;
        } else {
          _colorBody = body;
          _colorBodyFrom = from;
        }
        // Съеденные куски больше не понадобятся.
        (casing ? _casing : _color).removeWhere((i, _) => i < from);
      }
      out.add(body);
    }

    final head = chunks[first];
    final pts = ribbon.headPoints(head, m, pin: pin);
    if (pts.length < 2) return;
    out.add(
      _line(
        casing ? casingHeadId : colorHeadId,
        pts,
        head.color,
        casing: casing,
      ),
    );
  }

  /// Соседние куски одного цвета → одна линия (без белых швов casing).
  List<FastPolyline> _mergedBodyLines(
    List<RouteRibbonChunk> chunks,
    int from, {
    required bool casing,
  }) {
    final out = <FastPolyline>[];
    var i = from;
    var mergeIdx = 0;
    while (i < chunks.length) {
      final color = chunks[i].color;
      final pts = <RibbonPoint>[...chunks[i].points];
      var j = i + 1;
      while (j < chunks.length && chunks[j].color == color) {
        final next = chunks[j].points;
        if (next.isEmpty) {
          j++;
          continue;
        }
        // Общая вершина стыка — не дублируем.
        final skip = pts.isNotEmpty &&
                next.isNotEmpty &&
                (pts.last.lat - next.first.lat).abs() < 1e-9 &&
                (pts.last.lon - next.first.lon).abs() < 1e-9
            ? 1
            : 0;
        pts.addAll(next.skip(skip));
        j++;
      }
      if (pts.length >= 2) {
        out.add(
          _line(
            '${casing ? 'nav_route_case_m' : 'nav_route_selected_m'}'
            '_${from}_$mergeIdx',
            pts,
            color,
            casing: casing,
          ),
        );
        mergeIdx++;
      }
      i = j;
    }
    return out;
  }

  FastPolyline _chunkLine(RouteRibbonChunk c, {required bool casing}) {
    final cache = casing ? _casing : _color;
    return cache[c.index] ??= _line(
      '${casing ? 'nav_route_case' : 'nav_route_selected'}_${c.index}',
      c.points,
      c.color,
      casing: casing,
    );
  }

  FastPolyline _line(
    String id,
    List<RibbonPoint> pts,
    Color color, {
    required bool casing,
  }) {
    return FastPolyline(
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
      // Геометрия уже сглажена; скругление плагина сдвинуло бы линию от стрелки.
      turnRadius: 0,
      isInnerOutlineEnabled: false,
    );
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
