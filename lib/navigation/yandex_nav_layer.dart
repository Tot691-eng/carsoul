import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

import '../models/geo_point.dart';
import 'navigation_motion.dart';
import 'route_ribbon.dart' show RibbonPoint, RouteRibbon;
import 'route_traffic_colors.dart';
import 'yandex_fast_objects.dart';

/// Остаток ленты для Yandex MapKit — модель DrivingRoute.position.
///
/// Голова ([headHorizonM] от cut) обновляется на каждом шаге cut: первая
/// вершина всегда у position → хвоста за стрелкой нет.
/// Тело дальше головы пересобирается реже ([bodyCellM]) — меньше JSON в
/// канал MapKit, стрелка не обгоняет ленту из‑за лагов платформы.
class YandexRibbonLayer {
  static const String casingHeadId = 'nav_route_case_head';
  static const String colorHeadId = 'nav_route_selected_head';
  static const String colorSegPrefix = 'nav_route_selected_seg_';
  static const String casingBodyId = 'nav_route_case_body';
  static const String colorBodyId = 'nav_route_selected_body';
  static const String colorBodySegPrefix = 'nav_route_body_seg_';

  static const double casingZ = 40;
  static const double colorZ = 50;

  /// Горизонт «быстрой» головы: всегда от текущего cut.
  static const double headHorizonM = 140;

  /// Ячейка пересборки тела (как NavigationMotion.routeTrimCellMeters).
  static const double bodyCellM = NavigationMotion.routeTrimCellMeters;

  static const double rewindClearMeters = 25;
  static const double snapClearMeters = 280;

  /// Макс. точек в теле одного сегмента (прореживание длинных маршрутов).
  static const int bodyMaxPoints = 72;

  RouteRibbon? _ribbon;
  double _colorWidth = 0;
  double _casingWidth = 0;
  double _lastTrimM = -1;
  int _bodyCell = -1;
  final Map<String, FastPolyline> _lines = {};
  final Map<String, FastPolyline> _bodyLines = {};

  void reset() {
    _ribbon = null;
    _colorWidth = 0;
    _casingWidth = 0;
    _lastTrimM = -1;
    _bodyCell = -1;
    _lines.clear();
    _bodyLines.clear();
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

    // Один closest на кадр. Hint = max(прошлый cut, progress), чтобы окно
    // не отставало от pin при скачке ячейки/GPS.
    final hint = math.max(
      progressM.isFinite ? progressM : 0.0,
      _lastTrimM >= 0 ? _lastTrimM : 0.0,
    );
    var m = ribbon.trimStartM(
      progressM,
      pin: pin,
      hintM: hint,
    );
    if (_lastTrimM >= 0 && m < _lastTrimM) {
      if (_lastTrimM - m < rewindClearMeters) {
        m = _lastTrimM;
      } else {
        _lines.clear();
        _bodyLines.clear();
        _bodyCell = -1;
      }
    } else if (_lastTrimM >= 0 && m - _lastTrimM > snapClearMeters) {
      _lines.clear();
      _bodyLines.clear();
      _bodyCell = -1;
    }
    _lastTrimM = m;

    if (m >= ribbon.length - RouteRibbon.headMinMeters) {
      _lines.clear();
      _bodyLines.clear();
      _bodyCell = -1;
      return;
    }

    final clear = RouteRibbon.arrowBodyClearMeters;
    final cut = (m + clear).clamp(0.0, ribbon.length);
    if (cut >= ribbon.length - RouteRibbon.headMinMeters) {
      _lines.clear();
      _bodyLines.clear();
      return;
    }

    final headEnd = (cut + headHorizonM).clamp(cut, ribbon.length);
    final live = <String>{};

    // --- HEAD: от текущего position, каждый кадр ---
    final headCase = ribbon.slice(cut, headEnd);
    if (headCase.length >= 2) {
      out.add(
        _reuseLine(
          casingHeadId,
          headCase,
          RouteTrafficColors.casing,
          casing: true,
          live: live,
          store: _lines,
        ),
      );
    }

    final headSegs = ribbon.colorRange(cut, headEnd);
    if (headSegs.isEmpty) {
      if (headCase.length >= 2) {
        out.add(
          _reuseLine(
            colorHeadId,
            headCase,
            RouteTrafficColors.severe,
            casing: false,
            live: live,
            store: _lines,
          ),
        );
      }
    } else {
      for (var i = 0; i < headSegs.length; i++) {
        final seg = headSegs[i];
        if (seg.points.length < 2) continue;
        final id = i == 0 ? colorHeadId : '$colorSegPrefix$i';
        out.add(
          _reuseLine(
            id,
            seg.points,
            seg.color,
            casing: false,
            live: live,
            store: _lines,
          ),
        );
      }
    }

    // --- BODY: дальше головы, редко ---
    final cell = (cut / bodyCellM).floor();
    if (cell != _bodyCell || _bodyLines.isEmpty) {
      _bodyCell = cell;
      _bodyLines.clear();
      if (headEnd < ribbon.length - RouteRibbon.headMinMeters) {
        final bodyCase = _decimate(ribbon.slice(headEnd, ribbon.length));
        if (bodyCase.length >= 2) {
          _bodyLines[casingBodyId] = _makeLine(
            casingBodyId,
            bodyCase,
            RouteTrafficColors.casing,
            casing: true,
          );
        }
        final bodySegs = ribbon.colorRange(headEnd, ribbon.length);
        if (bodySegs.isEmpty) {
          if (bodyCase.length >= 2) {
            _bodyLines[colorBodyId] = _makeLine(
              colorBodyId,
              bodyCase,
              RouteTrafficColors.severe,
              casing: false,
            );
          }
        } else {
          for (var i = 0; i < bodySegs.length; i++) {
            final seg = bodySegs[i];
            if (seg.points.length < 2) continue;
            final id = i == 0 ? colorBodyId : '$colorBodySegPrefix$i';
            _bodyLines[id] = _makeLine(
              id,
              _decimate(seg.points),
              seg.color,
              casing: false,
            );
          }
        }
      }
    }

    for (final line in _bodyLines.values) {
      live.add(line.mapId.value);
      out.add(line);
    }

    _lines.removeWhere((id, _) => !live.contains(id));
  }

  /// Прореживание длинного хвоста: меньше точек → быстрее MapKit diff.
  static List<RibbonPoint> _decimate(List<RibbonPoint> pts) {
    if (pts.length <= bodyMaxPoints) return pts;
    final out = <RibbonPoint>[pts.first];
    final step = (pts.length - 2) / (bodyMaxPoints - 2);
    for (var k = 1; k < bodyMaxPoints - 1; k++) {
      out.add(pts[(k * step).round().clamp(1, pts.length - 2)]);
    }
    out.add(pts.last);
    return out;
  }

  FastPolyline _makeLine(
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
      turnRadius: 0,
      isInnerOutlineEnabled: false,
    );
  }

  FastPolyline _reuseLine(
    String id,
    List<RibbonPoint> pts,
    Color color, {
    required bool casing,
    required Set<String> live,
    required Map<String, FastPolyline> store,
  }) {
    live.add(id);
    final fresh = _makeLine(id, pts, color, casing: casing);
    final kept = store[id];
    if (kept != null && kept == fresh) return kept;
    store[id] = fresh;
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
