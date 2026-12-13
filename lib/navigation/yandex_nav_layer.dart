import 'dart:ui' show Color;

import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

import '../models/geo_point.dart';
import 'route_ribbon.dart' show RibbonPoint, RouteRibbon, RouteRibbonChunk;
import 'yandex_fast_objects.dart';

/// Остаток ленты маршрута для Yandex MapKit.
///
/// На кадр меняется только «голова» (от стрелки до конца текущего куска);
/// целые куски впереди лежат в неизменном вложенном слое и не пересылаются.
///
/// Важно для анти-мигания:
/// - id линий body стабильны (не зависят от trim) — MapKit не пересоздаёт всё;
/// - body не сбрасываем на каждом скачке trim вперёд;
/// - перекраска пробок не трогает белую рубашку (casing).
class YandexRibbonLayer {
  static const String casingHeadId = 'nav_route_case_head';
  static const String colorHeadId = 'nav_route_selected_head';
  static const String casingBodyId = 'nav_route_case_body';
  static const String colorBodyId = 'nav_route_selected_body';

  static const double casingZ = 40;
  static const double colorZ = 50;

  /// Сброс body только при откате или огромном snap (фон), не каждые ~40 м.
  static const double rewindClearMeters = 25;
  static const double snapClearMeters = 280;

  RouteRibbon? _ribbon;
  double _colorWidth = 0;
  double _casingWidth = 0;
  final Map<int, FastPolyline> _casing = {};
  final Map<int, FastPolyline> _color = {};
  FastCollection? _casingBody;
  int _casingBodyFrom = -1;
  FastCollection? _colorBody;
  int _colorBodyFrom = -1;
  final Map<int, FastPolyline> _casingMerged = {};
  final Map<int, FastPolyline> _colorMerged = {};
  double _lastTrimM = -1;
  double _lastProgressIn = -1;
  double? _lastPinLat;
  double? _lastPinLon;

  void reset() {
    _ribbon = null;
    _casing.clear();
    _color.clear();
    _casingBody = null;
    _casingBodyFrom = -1;
    _colorBody = null;
    _colorBodyFrom = -1;
    _casingMerged.clear();
    _colorMerged.clear();
    _lastTrimM = -1;
    _lastProgressIn = -1;
    _lastPinLat = null;
    _lastPinLon = null;
  }

  /// Добавляет в [out] остаток ленты от [progressM] (метры вдоль [ribbon]).
  /// [pinLat]/[pinLon] — поза стрелки для Pac-Man trim.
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
    } else if (!identical(ribbon, _ribbon)) {
      // Только пробки / softBlends: points те же.
      // Рубашку не трогаем — иначе кадр белых кусков без цвета.
      _ribbon = ribbon;
      _color.clear();
      _colorBody = null;
      _colorBodyFrom = -1;
    }
    final pin = (pinLat != null &&
            pinLon != null &&
            pinLat.isFinite &&
            pinLon.isFinite)
        ? (lat: pinLat, lon: pinLon)
        : null;
    // Тот же progress+pin — не гоняем projectAnywhere снова на кадр.
    final sameInput = _lastTrimM >= 0 &&
        (progressM - _lastProgressIn).abs() < 0.05 &&
        ((_lastPinLat == null && pin == null) ||
            (_lastPinLat != null &&
                pin != null &&
                (_lastPinLat! - pin.lat).abs() < 1e-8 &&
                (_lastPinLon! - pin.lon).abs() < 1e-8));
    var m = sameInput ? _lastTrimM : ribbon.trimStartM(progressM, pin: pin);
    // Монотонный trim: мелкий откат GPS не возвращает хвост на кадр.
    if (_lastTrimM >= 0 && m < _lastTrimM) {
      if (_lastTrimM - m < rewindClearMeters) {
        m = _lastTrimM;
      } else {
        // Реальный откат (перестроение / разворот) — пересоберём body.
        _clearBodies();
      }
    } else if (_lastTrimM >= 0 && m - _lastTrimM > snapClearMeters) {
      // Огромный snap после фона — иначе MapKit держит куски позади.
      _clearBodies();
    }
    _lastTrimM = m;
    _lastProgressIn = progressM;
    _lastPinLat = pin?.lat;
    _lastPinLon = pin?.lon;
    _append(out, ribbon, m, casing: true, pin: pin);
    _append(out, ribbon, m, casing: false, pin: pin);
  }

  void _clearBodies() {
    _casingBody = null;
    _casingBodyFrom = -1;
    _colorBody = null;
    _colorBodyFrom = -1;
    _casingMerged.clear();
    _colorMerged.clear();
    _casing.clear();
    _color.clear();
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
        (casing ? _casing : _color).removeWhere((i, _) => i < from);
      }
      out.add(body);
    }

    final head = chunks[first];
    final pts = ribbon.headPoints(head, m, pin: pin);
    if (pts.length < 2) {
      // На стыке кусков head может быть пуст на кадр — дотянем от trim
      // до следующего куска, иначе «дырка» / мигание.
      if (from < chunks.length) {
        final bridge = ribbon.slice(
          m,
          (chunks[from].startM + 2).clamp(m, ribbon.length),
        );
        if (bridge.length >= 2) {
          out.add(
            _line(
              casing ? casingHeadId : colorHeadId,
              bridge,
              head.color,
              casing: casing,
            ),
          );
        }
      }
      return;
    }
    out.add(
      _line(
        casing ? casingHeadId : colorHeadId,
        pts,
        head.color,
        casing: casing,
      ),
    );
  }

  /// Соседние куски одного цвета → одна линия.
  /// Id стабильны по index первого куска серии — не содержат trim/`from`,
  /// иначе MapKit на каждом съеденном куске пересоздаёт всё тело.
  /// Неизменные серии переиспользуем по ссылке — diff MapKit пустой.
  List<FastPolyline> _mergedBodyLines(
    List<RouteRibbonChunk> chunks,
    int from, {
    required bool casing,
  }) {
    final cache = casing ? _casingMerged : _colorMerged;
    final next = <int, FastPolyline>{};
    final out = <FastPolyline>[];
    var i = from;
    while (i < chunks.length) {
      final color = chunks[i].color;
      final runStart = chunks[i].index;
      final pts = <RibbonPoint>[...chunks[i].points];
      var j = i + 1;
      while (j < chunks.length && chunks[j].color == color) {
        final nextPts = chunks[j].points;
        if (nextPts.isEmpty) {
          j++;
          continue;
        }
        final skip = pts.isNotEmpty &&
                nextPts.isNotEmpty &&
                (pts.last.lat - nextPts.first.lat).abs() < 1e-9 &&
                (pts.last.lon - nextPts.first.lon).abs() < 1e-9
            ? 1
            : 0;
        pts.addAll(nextPts.skip(skip));
        j++;
      }
      if (pts.length >= 2) {
        final fresh = _line(
          '${casing ? 'nav_route_case_m' : 'nav_route_selected_m'}_$runStart',
          pts,
          color,
          casing: casing,
        );
        final kept = cache[runStart];
        final use = (kept != null && kept == fresh) ? kept : fresh;
        next[runStart] = use;
        out.add(use);
      }
      i = j;
    }
    cache
      ..clear()
      ..addAll(next);
    return out;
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
