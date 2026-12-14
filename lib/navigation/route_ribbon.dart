import 'dart:math' as math;
import 'dart:ui' show Color;

import 'route_plan.dart';
import 'route_polyline_smooth.dart';
import 'route_traffic_colors.dart';

typedef RibbonPoint = ({double lat, double lon});

/// Кусок ленты одного цвета: [startM]..[endM] вдоль общей геометрии.
class RouteRibbonChunk {
  const RouteRibbonChunk({
    required this.index,
    required this.color,
    required this.startM,
    required this.endM,
    required this.points,
  });

  final int index;
  final Color color;
  final double startM;
  final double endM;
  final List<RibbonPoint> points;
}

/// Лента маршрута: одна сглаженная линия + цвета пробок по метрам вдоль неё.
///
/// Стрелка, прогресс и отрисовка берут одну и ту же геометрию, поэтому
/// остаток ленты всегда начинается ровно в позе стрелки («Pac-Man»).
class RouteRibbon {
  RouteRibbon._({
    required this.signature,
    required this.geomKey,
    required this.points,
    required this.cum,
    required this.colorChunks,
    required this.casingChunks,
  });

  static final RouteRibbon empty = RouteRibbon._(
    signature: '',
    geomKey: '',
    points: const [],
    cum: const [],
    colorChunks: const [],
    casingChunks: const [],
  );

  final String signature;

  /// Ключ только геометрии (без пробок) — смена цветов не ломает identical points.
  final String geomKey;

  /// Сглаженная непрерывная геометрия (она же — маршрут для NavigationMotion).
  final List<RibbonPoint> points;

  /// Накопленная длина до каждой вершины, м.
  final List<double> cum;

  /// Цветные куски по порядку, без разрывов и нахлёстов.
  final List<RouteRibbonChunk> colorChunks;

  /// Куски белой подложки (только по длине, без цвета пробок).
  final List<RouteRibbonChunk> casingChunks;

  double get length => cum.isEmpty ? 0 : cum.last;
  bool get isEmpty => points.length < 2;

  static RouteRibbon? _cached;

  /// Ключ геометрии плана (без уровней пробок).
  static String geometryKey(RoutePlan plan) {
    final g = plan.geometry;
    if (g.isEmpty) return '0';
    final a = g.first;
    final z = g[g.length ~/ 2];
    final e = g.last;
    return '${plan.distanceM.toStringAsFixed(1)}:${g.length}:'
        '${a.lat.toStringAsFixed(5)},${a.lon.toStringAsFixed(5)};'
        '${z.lat.toStringAsFixed(5)},${z.lon.toStringAsFixed(5)};'
        '${e.lat.toStringAsFixed(5)},${e.lon.toStringAsFixed(5)}';
  }

  /// Лента для плана; пересчёт только при смене маршрута/пробок.
  static RouteRibbon forPlan(
    RoutePlan plan, {
    bool softBlends = true,
    int smoothIterations = 2,
    int blendSteps = 8,
  }) {
    final sig = '${RouteTrafficColors.fingerprint(plan)}|$softBlends|'
        '$smoothIterations|$blendSteps';
    final hit = _cached;
    if (hit != null && hit.signature == sig) return hit;
    final gKey = geometryKey(plan);
    // Перекраска пробок — только при том же smoothIterations (иначе
    // motion и лента разъедутся → pin-trim промахивается → хвост от А).
    final hitIters = hit == null
        ? null
        : RegExp(r'\|(true|false)\|(\d+)\|').firstMatch(hit.signature);
    final sameSmooth = hitIters != null &&
        hitIters.group(2) == '$smoothIterations';
    final reuse = hit != null &&
            sameSmooth &&
            hit.geomKey == gKey &&
            hit.points.length >= 2
        ? hit
        : null;
    final built = RouteRibbon.build(
      plan,
      softBlends: softBlends,
      smoothIterations: smoothIterations,
      blendSteps: blendSteps,
      signature: sig,
      geomKey: gKey,
      reusePoints: reuse?.points,
      reuseCum: reuse?.cum,
    );
    _cached = built;
    return built;
  }

  static void resetCache() => _cached = null;

  factory RouteRibbon.build(
    RoutePlan plan, {
    bool softBlends = true,
    int smoothIterations = 2,
    int blendSteps = 8,
    double blendMeters = 80,
    double chunkMeters = 320,
    double casingChunkMeters = 480,
    String signature = '',
    String geomKey = '',
    List<RibbonPoint>? reusePoints,
    List<double>? reuseCum,
  }) {
    final pieces = RouteTrafficColors.basePieces(plan);
    if (pieces.isEmpty) return empty;

    // Склейка сырых кусков + расстояние до конца каждого (граница цвета).
    final flat = <RibbonPoint>[];
    final rawBoundaryM = <double>[];
    final boundaryPts = <RibbonPoint>[];
    var rawTotal = 0.0;
    for (final piece in pieces) {
      for (final p in piece.points) {
        if (flat.isNotEmpty) {
          final prev = flat.last;
          if ((prev.lat - p.lat).abs() < 1e-9 &&
              (prev.lon - p.lon).abs() < 1e-9) {
            continue;
          }
          rawTotal += haversineM(prev.lat, prev.lon, p.lat, p.lon);
        }
        flat.add(p);
      }
      rawBoundaryM.add(rawTotal);
      boundaryPts.add(flat.last);
    }
    if (flat.length < 2 || rawTotal <= 0.5) return empty;

    late final List<RibbonPoint> smoothed;
    late final List<double> cum;
    late final double total;
    if (reusePoints != null &&
        reuseCum != null &&
        reusePoints.length >= 2 &&
        reuseCum.length == reusePoints.length) {
      // Кэш геометрии: только перекраска кусков.
      smoothed = reusePoints;
      cum = reuseCum;
      total = reuseCum.last;
    } else {
      final iters = smoothIterations.clamp(0, 3);
      smoothed = _simplify(
        iters == 0 ? flat : RoutePolylineSmooth.smooth(flat, iterations: iters),
      );
      if (smoothed.length < 2) return empty;
      final builtCum = List<double>.filled(smoothed.length, 0);
      var t = 0.0;
      for (var i = 1; i < smoothed.length; i++) {
        t += haversineM(
          smoothed[i - 1].lat,
          smoothed[i - 1].lon,
          smoothed[i].lat,
          smoothed[i].lon,
        );
        builtCum[i] = t;
      }
      cum = builtCum;
      total = t;
    }
    if (total <= 0.5) return empty;

    final ribbon = RouteRibbon._(
      signature: signature,
      geomKey: geomKey.isEmpty ? geometryKey(plan) : geomKey,
      points: smoothed,
      cum: cum,
      colorChunks: <RouteRibbonChunk>[],
      casingChunks: <RouteRibbonChunk>[],
    );

    // Границы цветов на сглаженной линии: проекция только вперёд.
    final runs = <_Run>[];
    var prevM = 0.0;
    var fromSeg = 0;
    for (var i = 0; i < pieces.length; i++) {
      double endM;
      if (i == pieces.length - 1) {
        endM = total;
      } else {
        final est = rawBoundaryM[i] / rawTotal * total;
        final hit = ribbon._locateForward(boundaryPts[i], fromSeg, est);
        endM = hit.m.clamp(prevM, total);
        fromSeg = hit.seg;
      }
      if (endM - prevM >= 0.5) {
        if (runs.isNotEmpty && runs.last.color == pieces[i].color) {
          runs.last.end = endM;
        } else {
          runs.add(_Run(pieces[i].color, prevM, endM));
        }
        prevM = endM;
      }
    }
    if (runs.isEmpty) {
      runs.add(_Run(pieces.first.color, 0, total));
    } else {
      runs.first.start = 0;
      runs.last.end = total;
    }

    final ramped = softBlends && blendSteps >= 2
        ? _withRamp(runs, steps: blendSteps.clamp(2, 16), blendM: blendMeters)
        : runs;

    // Один кусок на цвет (склейка в YandexRibbonLayer тоже есть).
    // Дробление давало белые швы casing между сотнями коротких polyline.
    final colorStep = math.max(chunkMeters * 2.5, total / 24);
    final casingStep = math.max(casingChunkMeters * 2.0, total / 16);

    var idx = 0;
    for (final run in ramped) {
      final len = run.end - run.start;
      if (len < 0.05) continue;
      final parts = len <= colorStep * 1.25
          ? 1
          : (len / colorStep).ceil();
      for (var k = 0; k < parts; k++) {
        final a = run.start + len * k / parts;
        final b = k == parts - 1 ? run.end : run.start + len * (k + 1) / parts;
        ribbon.colorChunks.add(
          RouteRibbonChunk(
            index: idx++,
            color: run.color,
            startM: a,
            endM: b,
            points: ribbon.slice(a, b),
          ),
        );
      }
    }

    final casingParts = math.max(1, (total / casingStep).ceil());
    for (var k = 0; k < casingParts; k++) {
      final a = total * k / casingParts;
      final b = k == casingParts - 1 ? total : total * (k + 1) / casingParts;
      ribbon.casingChunks.add(
        RouteRibbonChunk(
          index: k,
          color: RouteTrafficColors.casing,
          startM: a,
          endM: b,
          points: ribbon.slice(a, b),
        ),
      );
    }
    return ribbon;
  }

  /// Индекс сегмента, содержащего метр [m] (бинарный поиск).
  int segmentAt(double m) {
    if (cum.length < 2) return 0;
    var lo = 0;
    var hi = cum.length - 2;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (cum[mid + 1] < m) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  RibbonPoint pointAt(double m) {
    if (points.isEmpty) return (lat: 0, lon: 0);
    if (points.length == 1 || length <= 0) return points.first;
    final x = m.clamp(0.0, length);
    final i = segmentAt(x);
    final a = points[i];
    final b = points[i + 1];
    final segLen = cum[i + 1] - cum[i];
    final t = segLen <= 1e-6 ? 0.0 : ((x - cum[i]) / segLen).clamp(0.0, 1.0);
    return (
      lat: a.lat + (b.lat - a.lat) * t,
      lon: a.lon + (b.lon - a.lon) * t,
    );
  }

  /// Точки ленты от [fromM] до [toM] с точными концами.
  List<RibbonPoint> slice(double fromM, double toM) {
    if (points.length < 2) return const [];
    final a = fromM.clamp(0.0, length);
    final b = toM.clamp(a, length);
    final out = <RibbonPoint>[pointAt(a)];
    final first = segmentAt(a) + 1;
    for (var i = first; i < points.length && cum[i] < b - 1e-6; i++) {
      if (cum[i] <= a + 1e-6) continue;
      out.add(points[i]);
    }
    final end = pointAt(b);
    final last = out.last;
    if ((last.lat - end.lat).abs() > 1e-10 ||
        (last.lon - end.lon).abs() > 1e-10 ||
        out.length < 2) {
      out.add(end);
    }
    return out;
  }

  /// Первый кусок, который ещё не съеден целиком на прогрессе [m].
  static int firstChunkAt(List<RouteRibbonChunk> chunks, double m) {
    var lo = 0;
    var hi = chunks.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (chunks[mid].endM <= m + headMinMeters) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// Остаток куска короче этого не рисуем — сразу следующий кусок.
  static const double headMinMeters = 0.02;

  /// Остаток куска от [progressM]/pin до конца куска (или до [toM]).
  /// Первая точка = стрелка ([pin]), если она рядом с проекцией на ленте.
  List<RibbonPoint> headPoints(
    RouteRibbonChunk chunk,
    double progressM, {
    RibbonPoint? pin,
    double? toM,
  }) {
    final from = trimStartM(progressM, pin: pin);
    final end = toM == null ? chunk.endM : math.min(chunk.endM, toM);
    final start = math.max(from, chunk.startM);
    if (end <= start + headMinMeters) return const [];
    final full = start <= chunk.startM + 1e-4 && end >= chunk.endM - 1e-4;
    final pts = full ? List<RibbonPoint>.of(chunk.points) : slice(start, end);
    return lockStartToArrow(pts, pin, cutM: from, toM: end);
  }

  /// Метры вдоль ленты около [aroundM] для точки [p] (локальный поиск).
  /// [behindM] — насколько назад можно смотреть. На шпильке ближайшая
  /// точка часто лежит на уже пройденном плече; дальше окна не откатываемся.
  ///
  /// Важно: при промахе возвращаем `null`, а не [aroundM]. Иначе
  /// [trimStartM] думает, что pin «нашёлся» у progress, не зовёт
  /// [projectAnywhere] и оставляет весь красный хвост за стрелкой.
  double? projectNear(
    RibbonPoint p, {
    required double aroundM,
    double behindM = 20,
    double maxDistM = 60,
    double aheadM = 150,
  }) {
    if (isEmpty) return null;
    final center = aroundM.clamp(0.0, length);
    final back = behindM.isFinite ? behindM.clamp(0.0, 80.0) : 20.0;
    final fromSeg = segmentAt((center - back).clamp(0.0, length));
    final hit = _locateForward(
      p,
      fromSeg,
      center,
      maxDistM: maxDistM,
      aheadM: aheadM,
    );
    // _locateForward при промахе отдаёт estM=center — для границ цвета.
    // Для pin это ложный успех: проверяем реальное боковое расстояние.
    if (!hit.m.isFinite || hit.distM > maxDistM) return null;
    if (hit.m < center - back - 0.5) return null;
    return hit.m.clamp(0.0, length);
  }

  /// Cut meter: remaining ribbon starts at the arrow's projection on geometry.
  ///
  /// Как MapKit PolylineIndex.closest / DrivingRoute.position: только вперёд
  /// от [progressM]. [hintM] ускоряет поиск окном вокруг последнего cut.
  double trimStartM(double progressM, {RibbonPoint? pin, double? hintM}) {
    var m = progressM.isFinite ? progressM.clamp(0.0, length) : 0.0;
    if (pin == null || !pin.lat.isFinite || !pin.lon.isFinite) return m;
    final any = projectAnywhere(
      pin,
      maxDistM: trimAnywhereMaxMeters,
      hintM: hintM ?? m,
    );
    if (any != null && any > m) return any;
    return m;
  }

  /// Closest point on the ribbon (MapKit PolylineIndex.closest).
  /// С [hintM] сначала узкое окно — полный проход только при промахе.
  ///
  /// Важно: в окне порог бокового отклонения жёсткий (~80 м). Иначе при
  /// прыжке pin далеко вперёд «ближайшая» точка на краю окна (сотни метров
  /// вдоль ленты) считается успехом и полный closest не вызывается — cut
  /// застывает позади стрелки (хвост на скрине).
  double? projectAnywhere(
    RibbonPoint p, {
    double maxDistM = 250,
    double? hintM,
    double windowM = 450,
  }) {
    if (isEmpty) return null;
    if (hintM != null && hintM.isFinite) {
      final from = (hintM - windowM).clamp(0.0, length);
      final to = (hintM + windowM).clamp(0.0, length);
      final local = _projectRange(
        p,
        fromM: from,
        toM: to,
        maxDistM: math.min(maxDistM, 80),
      );
      if (local != null) return local;
    }
    return _projectRange(p, fromM: 0, toM: length, maxDistM: maxDistM);
  }

  double? _projectRange(
    RibbonPoint p, {
    required double fromM,
    required double toM,
    required double maxDistM,
  }) {
    if (points.length < 2 || toM <= fromM) return null;
    final i0 = segmentAt(fromM);
    final i1 = segmentAt(toM);
    var bestD = double.infinity;
    var bestM = fromM;
    for (var i = i0; i <= i1 && i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final cosLat = math.cos(a.lat * math.pi / 180.0).clamp(0.2, 1.0);
      final bx = (b.lon - a.lon) * cosLat;
      final by = b.lat - a.lat;
      final px = (p.lon - a.lon) * cosLat;
      final py = p.lat - a.lat;
      final denom = bx * bx + by * by;
      var t = denom <= 1e-18 ? 0.0 : ((px * bx + py * by) / denom);
      if (t < 0) t = 0;
      if (t > 1) t = 1;
      final qx = t * bx;
      final qy = t * by;
      final dist = math.sqrt((px - qx) * (px - qx) + (py - qy) * (py - qy)) *
          111320.0;
      final m = cum[i] + t * (cum[i + 1] - cum[i]);
      if (m < fromM - 0.5 || m > toM + 0.5) continue;
      if (dist < bestD) {
        bestD = dist;
        bestM = m;
      }
    }
    if (!bestD.isFinite || bestD > maxDistM) return null;
    return bestM.clamp(0.0, length);
  }

  /// Допуск бокового отклонения GPS/сглаживания при Pac-Man trim.
  static const double trimMaxDistMeters = 220;

  /// Глобальный поиск pin, когда progress застыл у старта / free-режим.
  static const double trimAnywhereMaxMeters = 900;

  /// Окно поиска pin вперёд от progress. Большое: при free-режиме progress
  /// может застыть у старта, а стрелка уже на сотни метров впереди.
  static const double trimAheadMeters = 8000;

  /// Макс. длина «хвоста» pin→дорога. Дальше — off-route: не рисуем хорду,
  /// оставляем геометрию по дороге до пересчёта маршрута.
  static const double maxPinChordMeters = 40;

  /// Чуть вперёд от position: round-cap MapKit прячется под носом стрелки.
  /// Без длинного clear — иначе «дыра» перед стрелкой; хвост лечится head-слоем.
  static const double arrowBodyClearMeters = 1.25;

  /// Как DrivingRoute.position: остаток строго по дороге от cut.
  /// Первая вершина = pointAt(attach), без хорды pin→дорога (она давала
  /// хвост/зигзаг при отстающем progress).
  List<RibbonPoint> lockStartToArrow(
    List<RibbonPoint> pts,
    RibbonPoint? pin, {
    required double cutM,
    double? toM,
    double? hintM,
  }) {
    final endM = (toM ?? length).clamp(0.0, length);
    var attachM = cutM.clamp(0.0, length);
    if (pin != null && pin.lat.isFinite && pin.lon.isFinite) {
      final pinM = projectAnywhere(
        pin,
        maxDistM: trimAnywhereMaxMeters,
        hintM: hintM ?? cutM,
      );
      if (pinM != null) {
        // Шпилька: pin позади cut — не откатываемся.
        if (pinM < cutM - 1.0) {
          if (attachM >= endM - headMinMeters) return const [];
          return slice(attachM, endM);
        }
        attachM = math.max(attachM, pinM);
      }
    }
    final geomM =
        (attachM + arrowBodyClearMeters).clamp(0.0, length);
    if (geomM >= endM - headMinMeters) return const [];
    return slice(geomM, endM);
  }

  /// Цветные куски на интервале [[fromM], [toM]] — только дорога, без pin.
  List<({List<RibbonPoint> points, Color color})> colorRange(
    double fromM,
    double toM,
  ) {
    if (isEmpty || colorChunks.isEmpty) return const [];
    final a0 = fromM.clamp(0.0, length);
    final b0 = toM.clamp(a0, length);
    if (b0 <= a0 + headMinMeters) return const [];
    final out = <({List<RibbonPoint> points, Color color})>[];
    final first = firstChunkAt(colorChunks, a0);
    for (var i = first; i < colorChunks.length; i++) {
      final c = colorChunks[i];
      if (c.startM >= b0 - headMinMeters) break;
      final a = math.max(a0, c.startM);
      final b = math.min(b0, c.endM);
      if (b <= a + headMinMeters) continue;
      final pts = slice(a, b);
      if (pts.length < 2) continue;
      if (out.isNotEmpty && out.last.color == c.color) {
        out.last.points.addAll(pts.skip(1));
      } else {
        out.add((points: List.of(pts), color: c.color));
      }
    }
    return out;
  }

  /// Остаток ленты от [progressM] (Navigator: [position .. end]).
  List<({List<RibbonPoint> points, Color color})> remaining(
    double progressM, {
    RibbonPoint? pin,
  }) {
    if (isEmpty) return const [];
    final m = trimStartM(progressM, pin: pin);
    final geomM = (m + arrowBodyClearMeters).clamp(0.0, length);
    return colorRange(geomM, length);
  }

  /// Остаток подложки от [progressM] одной линией.
  List<RibbonPoint> remainingLine(double progressM, {RibbonPoint? pin}) {
    if (isEmpty) return const [];
    final m = trimStartM(progressM, pin: pin);
    if (m >= length - headMinMeters) return const [];
    return lockStartToArrow(const [], pin, cutM: m);
  }

  ({double m, int seg, double distM}) _locateForward(
    RibbonPoint p,
    int fromSeg,
    double estM, {
    double maxDistM = 60,
    double aheadM = 150,
  }) {
    var bestD = double.infinity;
    var bestM = estM;
    var bestSeg = fromSeg;
    final limit = estM + aheadM;
    for (var i = fromSeg; i < points.length - 1; i++) {
      if (cum[i] > limit && i > fromSeg) break;
      final a = points[i];
      final b = points[i + 1];
      final cosLat = math.cos(a.lat * math.pi / 180.0).clamp(0.2, 1.0);
      final bx = (b.lon - a.lon) * cosLat;
      final by = b.lat - a.lat;
      final px = (p.lon - a.lon) * cosLat;
      final py = p.lat - a.lat;
      final denom = bx * bx + by * by;
      final t = denom <= 1e-18
          ? 0.0
          : ((px * bx + py * by) / denom).clamp(0.0, 1.0);
      final dx = px - t * bx;
      final dy = py - t * by;
      final d = math.sqrt(dx * dx + dy * dy) * 111320.0;
      if (d < bestD) {
        bestD = d;
        bestM = cum[i] + t * (cum[i + 1] - cum[i]);
        bestSeg = i;
      }
    }
    // Далеко от линии — для границ цвета берём estM; distM = факт промаха.
    if (bestD > maxDistM) {
      return (m: estM, seg: fromSeg, distM: bestD);
    }
    return (m: bestM, seg: bestSeg, distM: bestD);
  }

  /// Ступени смешения цвета вокруг стыка; окно не длиннее 45% соседей.
  static List<_Run> _withRamp(
    List<_Run> runs, {
    required int steps,
    required double blendM,
  }) {
    if (runs.length < 2) return runs;
    final halves = List<double>.filled(runs.length - 1, 0);
    for (var i = 0; i < runs.length - 1; i++) {
      final la = runs[i].end - runs[i].start;
      final lb = runs[i + 1].end - runs[i + 1].start;
      halves[i] = math.min(blendM / 2, math.min(la, lb) * 0.45);
    }
    final out = <_Run>[];
    for (var i = 0; i < runs.length; i++) {
      final r = runs[i];
      final cutHead = i > 0 ? halves[i - 1] : 0.0;
      final cutTail = i < runs.length - 1 ? halves[i] : 0.0;
      final useHead = cutHead >= 3 ? cutHead : 0.0;
      final useTail = cutTail >= 3 ? cutTail : 0.0;
      out.add(_Run(r.color, r.start + useHead, r.end - useTail));
      if (useTail > 0) {
        final next = runs[i + 1];
        final from = r.end - useTail;
        final span = useTail * 2;
        for (var s = 0; s < steps; s++) {
          out.add(
            _Run(
              Color.lerp(r.color, next.color, (s + 0.5) / steps)!,
              from + span * s / steps,
              from + span * (s + 1) / steps,
            ),
          );
        }
      }
    }
    return out;
  }

  /// Убирает вершины на прямых (отклонение < 0.1 м) — меньше точек в канале.
  static List<RibbonPoint> _simplify(List<RibbonPoint> pts) {
    if (pts.length < 3) return List.of(pts);
    final out = <RibbonPoint>[pts.first];
    for (var i = 1; i < pts.length - 1; i++) {
      final a = out.last;
      final b = pts[i];
      final c = pts[i + 1];
      final cosLat = math.cos(a.lat * math.pi / 180.0).clamp(0.2, 1.0);
      final cx = (c.lon - a.lon) * cosLat * 111320.0;
      final cy = (c.lat - a.lat) * 111320.0;
      final bx = (b.lon - a.lon) * cosLat * 111320.0;
      final by = (b.lat - a.lat) * 111320.0;
      final acLen = math.sqrt(cx * cx + cy * cy);
      if (acLen < 1e-6) continue;
      final dev = (bx * cy - by * cx).abs() / acLen;
      final along = (bx * cx + by * cy) / acLen;
      if (dev < 0.1 && acLen < 80 && along > 0 && along < acLen) continue;
      out.add(b);
    }
    out.add(pts.last);
    return out;
  }

  static double haversineM(double aLat, double aLon, double bLat, double bLon) {
    const r = 6371000.0;
    final dLat = (bLat - aLat) * math.pi / 180.0;
    final dLon = (bLon - aLon) * math.pi / 180.0;
    final la1 = aLat * math.pi / 180.0;
    final la2 = bLat * math.pi / 180.0;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(la1) * math.cos(la2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(h));
  }
}

class _Run {
  _Run(this.color, this.start, this.end);

  final Color color;
  double start;
  double end;
}
