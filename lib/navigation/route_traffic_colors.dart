import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'route_plan.dart';
import 'route_polyline_smooth.dart';
import 'route_progress_cursor.dart';
import 'route_remaining.dart';

/// Цвета участков маршрута — как у Яндекса: куски разного цвета вдоль линии.
///
/// Красим только [provider_traffic_level] / [provider_measured].
/// Без достоверных данных — серый, не «весь маршрут зелёный».
class RouteTrafficColors {
  RouteTrafficColors._();

  static final RouteProgressCursor _progress = RouteProgressCursor();
  static String _progressSig = '';

  /// Кэш сглаженных/склеенных кусков до trim — чтобы GPS-тики не Chaikin'или заново.
  static String _prepKey = '';
  static List<({List<({double lat, double lon})> points, Color color})> _prep =
      const [];

  static void resetProgress() {
    _progress.reset();
    _progressSig = '';
    _prepKey = '';
    _prep = const [];
  }

  /// Палитра как у Яндекс.Навигатора: свободно → медленно → плотно → затор.
  static const Color free = Color(0xFF2ECC40);
  static const Color moderate = Color(0xFFFFD000);
  static const Color heavy = Color(0xFFFF8A00);
  static const Color severe = Color(0xFFE53935);
  /// Без данных пробок — мягкий зелёный, не серый/белый «провал» на ленте.
  static const Color unknown = Color(0xFF5CBF6A);

  /// Белая «рубашка» под цветной лентой.
  static const Color casing = Color(0xF2FFFFFF);

  /// Тонкий контур поверх линии (Яндекс MapKit outline).
  static const Color outline = Color(0xE6FFFFFF);

  static Color colorForLevel(String level) {
    switch (level) {
      case 'free':
        return free;
      case 'moderate':
        return moderate;
      case 'heavy':
        return heavy;
      case 'severe':
        return severe;
      default:
        return unknown;
    }
  }

  /// Сегменты для отрисовки; соседние одного цвета склеиваются.
  /// Сглаживание + softBlends кэшируются в [_prep] — GPS/trim их не пересчитывает.
  /// [softBlends] — ступенчатый lerp на стыке цветов (один раз при смене маршрута/пробок).
  ///
  /// Предпочтительный trim при навигации: [trimFraction] (доля пути motion) +
  /// [pinStartLat]/[pinStartLon] (= displayFix), чтобы лента начиналась у стрелки
  /// и не оставляла хвост из‑за расхождения Chaikin vs сырой геометрии.
  static List<({List<({double lat, double lon})> points, Color color})>
      coloredSegments(
    RoutePlan plan, {
    double? trimLat,
    double? trimLon,
    /// Обрезать по прогрессу стрелки (метры на сырой геометрии) — устаревший путь.
    double? trimProgressM,
    /// Длина сырого маршрута motion; вместе с [trimProgressM] даёт долю.
    double? trimRouteLengthM,
    /// Доля 0..1 вдоль маршрута (из NavigationMotion.progressFraction).
    double? trimFraction,
    /// Принудительный старт оставшейся ленты (= визуальная поза).
    double? pinStartLat,
    double? pinStartLon,
    bool softBlends = false,
    int smoothIterations = 0,
    int blendSteps = 8,
  }) {
    final iters = smoothIterations.clamp(0, 3);
    final steps = softBlends ? blendSteps.clamp(4, 16) : 0;
    // softBlends входит в ключ: не гоняем lerp на каждом trim GPS.
    final key = '${fingerprint(plan)}|$iters|$steps';
    if (key != _prepKey) {
      final raw = _rawPieces(plan);
      if (raw.isEmpty) {
        _prepKey = key;
        _prep = const [];
      } else {
        final merged = _coalesceShort(_mergeAdjacent(raw), minMeters: 45);
        var prepared = iters == 0
            ? [
                for (final s in merged)
                  (points: List.of(s.points), color: s.color),
              ]
            : _smoothWholeThenSplit(merged, iterations: iters);
        if (softBlends && steps > 0) {
          prepared = stitchEndpoints(
            _withSteppedRamp(
              prepared,
              steps: steps,
              blendMeters: 80,
            ),
          );
        }
        _prep = prepared;
        _prepKey = key;
      }
    }
    if (_prep.isEmpty) return const [];

    final List<({List<({double lat, double lon})> points, Color color})>
        clipped;
    final fraction = trimFraction ??
        ((trimProgressM != null &&
                trimRouteLengthM != null &&
                trimRouteLengthM > 1)
            ? (trimProgressM / trimRouteLengthM).clamp(0.0, 1.0)
            : null);
    if (fraction != null) {
      clipped = _clipByFraction(_prep, fraction: fraction);
    } else if (trimProgressM != null) {
      clipped = _clipByProgressM(_prep, progressM: trimProgressM);
    } else if (trimLat != null && trimLon != null) {
      clipped = _clipByVehicle(
        _prep,
        trimLat: trimLat,
        trimLon: trimLon,
        rubberBand: false,
      );
    } else {
      clipped = _prep;
    }

    final pinned = (pinStartLat != null &&
            pinStartLon != null &&
            pinStartLat.isFinite &&
            pinStartLon.isFinite)
        ? _pinStart(clipped, pinStartLat, pinStartLon)
        : clipped;

    // После trim НЕ coalesceShort: короткие ступени softBlends (~stepM)
    // иначе сливаются в один цвет и градиент пробок пропадает.
    // Только стыковка концов соседних кусков.
    return stitchEndpoints(pinned);
  }

  /// Старт оставшейся ленты = поза стрелки; срезаем всё позади pin.
  static List<({List<({double lat, double lon})> points, Color color})>
      _pinStart(
    List<({List<({double lat, double lon})> points, Color color})> pieces,
    double lat,
    double lon,
  ) {
    if (pieces.isEmpty) return pieces;

    final flat = <({double lat, double lon})>[];
    final owner = <int>[];
    for (var i = 0; i < pieces.length; i++) {
      final pts = pieces[i].points;
      for (var j = 0; j < pts.length; j++) {
        if (flat.isNotEmpty &&
            j == 0 &&
            (flat.last.lat - pts[j].lat).abs() < 1e-9 &&
            (flat.last.lon - pts[j].lon).abs() < 1e-9) {
          continue;
        }
        flat.add(pts[j]);
        owner.add(i);
      }
    }
    if (flat.length < 2) return pieces;

    final detail = RouteRemaining.trimDetail(
      geometry: flat,
      lat: lat,
      lon: lon,
      maxSnapM: 250,
      rubberBand: false,
    );

    List<({double lat, double lon})> remaining;
    final int startEdge;
    if (detail.snapped && detail.points.length >= 2) {
      remaining = List.of(detail.points);
      final head = remaining.first;
      final chord = _haversineM(lat, lon, head.lat, head.lon);
      // Не больше ~40 м: иначе прямая через поле до дороги.
      if (chord <= 40) {
        remaining[0] = (lat: lat, lon: lon);
      }
      startEdge = detail.segmentIndex.clamp(0, owner.length - 1);
    } else {
      var bestI = 0;
      var bestD = double.infinity;
      for (var i = 0; i < flat.length; i++) {
        final d = _haversineM(lat, lon, flat[i].lat, flat[i].lon);
        if (d < bestD) {
          bestD = d;
          bestI = i;
        }
      }
      startEdge = bestI.clamp(0, owner.length - 1);
      // Далеко от ленты — без pin-хорды, только дорожная геометрия.
      if (bestD > 40) {
        return pieces;
      }
      final skip = bestI + (bestD < 4 && bestI + 1 < flat.length ? 1 : 0);
      remaining = <({double lat, double lon})>[
        (lat: lat, lon: lon),
        ...flat.skip(skip),
      ];
      if (remaining.length < 2) {
        remaining = [(lat: lat, lon: lon), flat.last];
      }
    }

    // Цвета: каждый кусок = вершины remaining с тем же owner.
    final out =
        <({List<({double lat, double lon})> points, Color color})>[];
    var buf = <({double lat, double lon})>[remaining.first];
    var curPiece = owner[startEdge];
    for (var i = 1; i < remaining.length; i++) {
      final flatIdx = (startEdge + i).clamp(0, owner.length - 1);
      final piece = owner[flatIdx];
      if (piece != curPiece && buf.length >= 2) {
        out.add((points: List.of(buf), color: pieces[curPiece].color));
        buf = <({double lat, double lon})>[buf.last, remaining[i]];
        curPiece = piece;
      } else {
        buf.add(remaining[i]);
      }
    }
    if (buf.length >= 2) {
      out.add((
        points: buf,
        color: pieces[curPiece.clamp(0, pieces.length - 1)].color,
      ));
    } else if (remaining.length >= 2) {
      out.add((points: remaining, color: pieces.first.color));
    }
    return out;
  }

  /// Обрезка по доле длины сглаженной склейки (согласовано с motion fraction).
  static List<({List<({double lat, double lon})> points, Color color})>
      _clipByFraction(
    List<({List<({double lat, double lon})> points, Color color})> pieces, {
    required double fraction,
  }) {
    if (pieces.isEmpty) return pieces;
    final f = fraction.clamp(0.0, 1.0);
    if (f <= 0.0005) return pieces;
    if (f >= 0.999) return const [];

    final flat = <({double lat, double lon})>[];
    for (final piece in pieces) {
      for (final p in piece.points) {
        if (flat.isEmpty ||
            (flat.last.lat - p.lat).abs() > 1e-9 ||
            (flat.last.lon - p.lon).abs() > 1e-9) {
          flat.add(p);
        }
      }
    }
    if (flat.length < 2) return pieces;
    var total = 0.0;
    for (var i = 1; i < flat.length; i++) {
      total += _haversineM(
        flat[i - 1].lat,
        flat[i - 1].lon,
        flat[i].lat,
        flat[i].lon,
      );
    }
    if (total <= 1) return pieces;
    return _clipByProgressM(pieces, progressM: total * f);
  }

  /// Fillet+Chaikin на склейке всей геометрии, затем обратно куски по цвету.
  static List<({List<({double lat, double lon})> points, Color color})>
      _smoothWholeThenSplit(
    List<({List<({double lat, double lon})> points, Color color})> merged, {
    required int iterations,
  }) {
    if (merged.isEmpty) return const [];
    if (merged.length == 1) {
      return [
        (
          points: RoutePolylineSmooth.smooth(
            merged.first.points,
            iterations: iterations,
          ),
          color: merged.first.color,
        ),
      ];
    }
    final flat = <({double lat, double lon})>[];
    final owner = <int>[];
    for (var i = 0; i < merged.length; i++) {
      final pts = merged[i].points;
      for (var j = 0; j < pts.length; j++) {
        if (flat.isNotEmpty &&
            j == 0 &&
            (flat.last.lat - pts[j].lat).abs() < 1e-9 &&
            (flat.last.lon - pts[j].lon).abs() < 1e-9) {
          continue;
        }
        flat.add(pts[j]);
        owner.add(i);
      }
    }
    if (flat.length < 2) return merged;
    final smoothed = RoutePolylineSmooth.smooth(flat, iterations: iterations);
    final rebuilt =
        <({List<({double lat, double lon})> points, Color color})>[];
    var piecePts = <({double lat, double lon})>[smoothed.first];
    var pieceIdx = owner.first;
    for (var i = 1; i < smoothed.length; i++) {
      final srcIdx = _nearestOwnerIndex(smoothed[i], flat, owner);
      if (srcIdx != pieceIdx) {
        if (piecePts.length >= 2) {
          rebuilt.add((points: piecePts, color: merged[pieceIdx].color));
        }
        piecePts = <({double lat, double lon})>[
          piecePts.isNotEmpty ? piecePts.last : smoothed[i - 1],
          smoothed[i],
        ];
        pieceIdx = srcIdx;
      } else {
        piecePts.add(smoothed[i]);
      }
    }
    if (piecePts.length >= 2) {
      rebuilt.add((points: piecePts, color: merged[pieceIdx].color));
    }
    return rebuilt.isEmpty ? merged : rebuilt;
  }

  static int _nearestOwnerIndex(
    ({double lat, double lon}) p,
    List<({double lat, double lon})> flat,
    List<int> owner,
  ) {
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < flat.length; i++) {
      final dLat = p.lat - flat[i].lat;
      final dLon = p.lon - flat[i].lon;
      final d = dLat * dLat + dLon * dLon;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return owner[best.clamp(0, owner.length - 1)];
  }

  static double approxLengthM(List<({double lat, double lon})> pts) {
    return RoutePolylineSmooth.lengthM(pts);
  }

  /// Куски по цвету пробок без сглаживания и trim — исходник для [RouteRibbon].
  static List<({List<({double lat, double lon})> points, Color color})>
      basePieces(RoutePlan plan) {
    final raw = _rawPieces(plan);
    if (raw.isEmpty) return const [];
    return _coalesceShort(_mergeAdjacent(raw), minMeters: 45);
  }

  /// Общий стык координат между соседними кусками — иначе round-cap = «дырка»/бусина.
  static List<({List<({double lat, double lon})> points, Color color})>
      stitchEndpoints(
    List<({List<({double lat, double lon})> points, Color color})> pieces,
  ) {
    if (pieces.length < 2) return pieces;
    final out =
        <({List<({double lat, double lon})> points, Color color})>[
      (points: List.of(pieces.first.points), color: pieces.first.color),
    ];
    for (var i = 1; i < pieces.length; i++) {
      final prev = out.last.points;
      final cur = List<({double lat, double lon})>.of(pieces[i].points);
      if (prev.isNotEmpty && cur.isNotEmpty) {
        final a = prev.last;
        final b = cur.first;
        if ((a.lat - b.lat).abs() > 1e-9 || (a.lon - b.lon).abs() > 1e-9) {
          cur.insert(0, a);
        } else {
          cur[0] = a;
        }
      }
      out.add((points: cur, color: pieces[i].color));
    }
    return out;
  }

  static List<({List<({double lat, double lon})> points, Color color})>
      _rawPieces(RoutePlan plan) {
    final segs = plan.trafficSegments;
    if (segs.isNotEmpty) {
      final out =
          <({List<({double lat, double lon})> points, Color color})>[];
      for (final seg in segs) {
        if (seg.geometry.length < 2) continue;
        final points = [
          for (final p in seg.geometry) (lat: p.lat, lon: p.lon),
        ];
        final color =
            seg.hasProviderLevel ? colorForLevel(seg.level) : unknown;
        out.add((points: points, color: color));
      }
      if (out.isNotEmpty) return out;
    }

    final points = [
      for (final p in plan.geometry) (lat: p.lat, lon: p.lon),
    ];
    if (points.length < 2) return const [];
    return [(points: points, color: unknown)];
  }

  /// Обрезка по метрам вдоль склейки — та же прогрессия, что у стрелки.
  static List<({List<({double lat, double lon})> points, Color color})>
      _clipByProgressM(
    List<({List<({double lat, double lon})> points, Color color})> pieces, {
    required double progressM,
  }) {
    if (pieces.isEmpty || progressM <= 0) return pieces;
    final flat = <({double lat, double lon})>[];
    final owner = <int>[];
    for (var i = 0; i < pieces.length; i++) {
      final pts = pieces[i].points;
      for (var j = 0; j < pts.length; j++) {
        if (flat.isNotEmpty &&
            j == 0 &&
            (flat.last.lat - pts[j].lat).abs() < 1e-9 &&
            (flat.last.lon - pts[j].lon).abs() < 1e-9) {
          continue;
        }
        flat.add(pts[j]);
        owner.add(i);
      }
    }
    if (flat.length < 2) return pieces;

    final cum = List<double>.filled(flat.length, 0);
    var total = 0.0;
    for (var i = 1; i < flat.length; i++) {
      total += _haversineM(
        flat[i - 1].lat,
        flat[i - 1].lon,
        flat[i].lat,
        flat[i].lon,
      );
      cum[i] = total;
    }
    final m = progressM.clamp(0.0, total);
    if (m >= total - 1) return const [];

    var i = 0;
    while (i < cum.length - 1 && cum[i + 1] < m) {
      i++;
    }
    final a = flat[i];
    final b = flat[(i + 1).clamp(0, flat.length - 1)];
    final segStart = cum[i];
    final segLen = (cum[(i + 1).clamp(0, cum.length - 1)] - segStart)
        .clamp(0.05, double.infinity);
    final t = ((m - segStart) / segLen).clamp(0.0, 1.0);
    final start = (
      lat: a.lat + (b.lat - a.lat) * t,
      lon: a.lon + (b.lon - a.lon) * t,
    );

    final remainingFlat = <({double lat, double lon})>[start];
    for (var j = i + 1; j < flat.length; j++) {
      final p = flat[j];
      final prev = remainingFlat.last;
      if ((p.lat - prev.lat).abs() < 1e-9 &&
          (p.lon - prev.lon).abs() < 1e-9) {
        continue;
      }
      remainingFlat.add(p);
    }
    if (remainingFlat.length < 2) return const [];

    final startEdge = i;
    final out =
        <({List<({double lat, double lon})> points, Color color})>[];
    var pieceIdx = owner[startEdge.clamp(0, owner.length - 1)];
    final firstPts = <({double lat, double lon})>[remainingFlat.first];
    for (var fi = startEdge + 1; fi < flat.length; fi++) {
      if (owner[fi] != pieceIdx) break;
      firstPts.add(flat[fi]);
    }
    if (firstPts.length >= 2) {
      out.add((points: firstPts, color: pieces[pieceIdx].color));
    } else if (remainingFlat.length >= 2) {
      out.add((
        points: List.of(remainingFlat),
        color: pieces[pieceIdx].color,
      ));
      return out;
    }

    var nextPiece = pieceIdx + 1;
    while (nextPiece < pieces.length) {
      final pts = pieces[nextPiece].points;
      if (pts.length >= 2) {
        out.add((points: List.of(pts), color: pieces[nextPiece].color));
      }
      nextPiece++;
    }
    return out;
  }

  /// Проекция машины на склейку всех кусков → отбросить пройденное.
  static List<({List<({double lat, double lon})> points, Color color})>
      _clipByVehicle(
    List<({List<({double lat, double lon})> points, Color color})> pieces, {
    required double trimLat,
    required double trimLon,
    bool rubberBand = false,
  }) {
    final flat = <({double lat, double lon})>[];
    final owner = <int>[];
    for (var i = 0; i < pieces.length; i++) {
      final pts = pieces[i].points;
      for (var j = 0; j < pts.length; j++) {
        if (flat.isNotEmpty &&
            j == 0 &&
            (flat.last.lat - pts[j].lat).abs() < 1e-9 &&
            (flat.last.lon - pts[j].lon).abs() < 1e-9) {
          continue;
        }
        flat.add(pts[j]);
        owner.add(i);
      }
    }
    if (flat.length < 2) return pieces;

    final sig =
        '${flat.length}:${flat.first.lat.toStringAsFixed(5)},${flat.first.lon.toStringAsFixed(5)}:'
        '${flat.last.lat.toStringAsFixed(5)},${flat.last.lon.toStringAsFixed(5)}';
    if (sig != _progressSig) {
      _progress.reset();
      _progressSig = sig;
    }

    final remainingFlat = _progress.trimForward(
      geometry: flat,
      lat: trimLat,
      lon: trimLon,
      rubberBand: rubberBand,
    );
    if (remainingFlat.length < 2) return const [];

    // Старт ленты = первая точка remaining (проекция/display на маршруте),
    // цвета — по owner вершин исходной склейки.
    final detail = RouteRemaining.trimDetail(
      geometry: flat,
      lat: remainingFlat.first.lat,
      lon: remainingFlat.first.lon,
    );
    final startEdge = detail.snapped
        ? detail.segmentIndex
        : owner.first;
    final out =
        <({List<({double lat, double lon})> points, Color color})>[];
    var pieceIdx = owner[startEdge.clamp(0, owner.length - 1)];

    final firstPts = <({double lat, double lon})>[remainingFlat.first];
    for (var fi = startEdge + 1; fi < flat.length; fi++) {
      if (owner[fi] != pieceIdx) break;
      firstPts.add(flat[fi]);
    }
    if (firstPts.length >= 2) {
      out.add((points: firstPts, color: pieces[pieceIdx].color));
    } else if (remainingFlat.length >= 2) {
      // Короткий хвост текущего цвета — берём remaining целиком одного куска.
      out.add((
        points: List.of(remainingFlat),
        color: pieces[pieceIdx].color,
      ));
      return out;
    }

    var nextPiece = pieceIdx + 1;
    while (nextPiece < pieces.length) {
      final pts = pieces[nextPiece].points;
      if (pts.length >= 2) {
        out.add((points: List.of(pts), color: pieces[nextPiece].color));
      }
      nextPiece++;
    }
    return out;
  }

  static List<({List<({double lat, double lon})> points, Color color})>
      _mergeAdjacent(
    List<({List<({double lat, double lon})> points, Color color})> pieces,
  ) {
    if (pieces.isEmpty) return const [];
    final out =
        <({List<({double lat, double lon})> points, Color color})>[];
    var curPts = List<({double lat, double lon})>.of(pieces.first.points);
    var curColor = pieces.first.color;
    for (var i = 1; i < pieces.length; i++) {
      final p = pieces[i];
      if (p.color == curColor) {
        for (final pt in p.points) {
          if (curPts.isNotEmpty &&
              (curPts.last.lat - pt.lat).abs() < 1e-9 &&
              (curPts.last.lon - pt.lon).abs() < 1e-9) {
            continue;
          }
          curPts.add(pt);
        }
      } else {
        if (curPts.length >= 2) {
          out.add((points: curPts, color: curColor));
        }
        curPts = List.of(p.points);
        curColor = p.color;
      }
    }
    if (curPts.length >= 2) {
      out.add((points: curPts, color: curColor));
    }
    return out;
  }

  /// Короткие «колбаски» (< minMeters) вливаются в соседа — иначе round-cap = бусины.
  static List<({List<({double lat, double lon})> points, Color color})>
      _coalesceShort(
    List<({List<({double lat, double lon})> points, Color color})> pieces, {
    double minMeters = 32,
  }) {
    if (pieces.length < 2) return pieces;
    final out =
        <({List<({double lat, double lon})> points, Color color})>[];
    for (final p in pieces) {
      if (out.isEmpty) {
        out.add((points: List.of(p.points), color: p.color));
        continue;
      }
      final len = approxLengthM(p.points);
      final prevLen = approxLengthM(out.last.points);
      if (len < minMeters || (p.color == out.last.color)) {
        final merged = List<({double lat, double lon})>.of(out.last.points);
        for (final pt in p.points) {
          if (merged.isNotEmpty &&
              (merged.last.lat - pt.lat).abs() < 1e-9 &&
              (merged.last.lon - pt.lon).abs() < 1e-9) {
            continue;
          }
          merged.add(pt);
        }
        // Цвет короткого куска поглощаем в более длинный сосед.
        final color = prevLen >= len ? out.last.color : p.color;
        out[out.length - 1] = (points: merged, color: color);
      } else {
        out.add((points: List.of(p.points), color: p.color));
      }
    }
    return out;
  }

  /// Ступенчатый lerp на стыке: N коротких кусков с общей точкой стыка.
  /// Каждый шаг ≥ ~stepM — не 2-точечные «бусины».
  static List<({List<({double lat, double lon})> points, Color color})>
      _withSteppedRamp(
    List<({List<({double lat, double lon})> points, Color color})> pieces, {
    int steps = 8,
    double blendMeters = 72,
  }) {
    if (pieces.length < 2 || steps < 2) return pieces;
    final out =
        <({List<({double lat, double lon})> points, Color color})>[];
    final half = blendMeters / 2;
    final stepM = (blendMeters / steps).clamp(6.0, 14.0);

    for (var i = 0; i < pieces.length; i++) {
      final cur = pieces[i];
      var body = List<({double lat, double lon})>.of(cur.points);

      if (i > 0) {
        final prev = pieces[i - 1];
        final bridge = <({double lat, double lon})>[
          ..._takeTailMeters(prev.points, half),
        ];
        for (final p in _takeHeadMeters(body, half)) {
          if (bridge.isEmpty ||
              (bridge.last.lat - p.lat).abs() > 1e-9 ||
              (bridge.last.lon - p.lon).abs() > 1e-9) {
            bridge.add(p);
          }
        }
        final densified = _resampleByMeters(bridge, stepM: stepM);
        if (densified.length >= 2) {
          // Окна по 3+ точки на шаг — не 2-точечные «сосиски» с round-cap.
          final last = densified.length - 1;
          for (var s = 0; s < steps; s++) {
            final a = ((s * last) / steps).floor();
            final b = (((s + 1) * last) / steps).ceil().clamp(a + 1, last);
            final slice = densified.sublist(a, b + 1);
            if (slice.length < 2) continue;
            final t = (s + 0.5) / steps;
            out.add((
              points: slice,
              color: Color.lerp(prev.color, cur.color, t)!,
            ));
          }
        }
        body = _dropHeadMeters(body, half);
      }

      if (i < pieces.length - 1) {
        body = _dropTailMeters(body, half);
      }
      if (body.length >= 2 && approxLengthM(body) >= 10) {
        out.add((points: body, color: cur.color));
      }
    }
    return out;
  }

  static List<({double lat, double lon})> _resampleByMeters(
    List<({double lat, double lon})> pts, {
    required double stepM,
  }) {
    if (pts.length < 2 || stepM <= 0.5) return List.of(pts);
    final out = <({double lat, double lon})>[pts.first];
    var carry = 0.0;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final seg = _haversineM(a.lat, a.lon, b.lat, b.lon);
      if (seg <= 0.05) continue;
      var pos = stepM - carry;
      while (pos < seg) {
        final t = pos / seg;
        out.add((
          lat: a.lat + (b.lat - a.lat) * t,
          lon: a.lon + (b.lon - a.lon) * t,
        ));
        pos += stepM;
      }
      carry = seg - (pos - stepM);
      if (i == pts.length - 2) out.add(b);
    }
    if (out.length < 2) return List.of(pts);
    return out;
  }

  static List<({double lat, double lon})> _dropHeadMeters(
    List<({double lat, double lon})> pts,
    double meters,
  ) {
    if (pts.length < 2 || meters <= 0) return pts;
    var left = meters;
    var start = 0;
    var startLat = pts.first.lat;
    var startLon = pts.first.lon;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final seg = _haversineM(a.lat, a.lon, b.lat, b.lon);
      if (seg <= 0.05) continue;
      if (seg >= left) {
        final t = left / seg;
        startLat = a.lat + (b.lat - a.lat) * t;
        startLon = a.lon + (b.lon - a.lon) * t;
        start = i + 1;
        break;
      }
      left -= seg;
      start = i + 1;
      startLat = b.lat;
      startLon = b.lon;
    }
    if (start >= pts.length) {
      return [pts.last, pts.last];
    }
    return [(lat: startLat, lon: startLon), ...pts.sublist(start)];
  }

  static List<({double lat, double lon})> _dropTailMeters(
    List<({double lat, double lon})> pts,
    double meters,
  ) {
    if (pts.length < 2 || meters <= 0) return pts;
    var left = meters;
    var end = pts.length - 1;
    var endLat = pts.last.lat;
    var endLon = pts.last.lon;
    for (var i = pts.length - 1; i > 0; i--) {
      final b = pts[i];
      final a = pts[i - 1];
      final seg = _haversineM(a.lat, a.lon, b.lat, b.lon);
      if (seg <= 0.05) continue;
      if (seg >= left) {
        final t = 1.0 - (left / seg);
        endLat = a.lat + (b.lat - a.lat) * t;
        endLon = a.lon + (b.lon - a.lon) * t;
        end = i - 1;
        break;
      }
      left -= seg;
      end = i - 1;
      endLat = a.lat;
      endLon = a.lon;
    }
    if (end < 0) return [pts.first, pts.first];
    return [...pts.sublist(0, end + 1), (lat: endLat, lon: endLon)];
  }

  static List<({double lat, double lon})> _takeHeadMeters(
    List<({double lat, double lon})> pts,
    double meters,
  ) {
    if (pts.length < 2 || meters <= 0) return const [];
    final out = <({double lat, double lon})>[pts.first];
    var left = meters;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final seg = _haversineM(a.lat, a.lon, b.lat, b.lon);
      if (seg <= 0.05) continue;
      if (seg >= left) {
        final t = left / seg;
        out.add((
          lat: a.lat + (b.lat - a.lat) * t,
          lon: a.lon + (b.lon - a.lon) * t,
        ));
        break;
      }
      out.add(b);
      left -= seg;
    }
    return out;
  }

  static List<({double lat, double lon})> _takeTailMeters(
    List<({double lat, double lon})> pts,
    double meters,
  ) {
    if (pts.length < 2 || meters <= 0) return const [];
    final out = <({double lat, double lon})>[pts.last];
    var left = meters;
    for (var i = pts.length - 1; i > 0; i--) {
      final b = pts[i];
      final a = pts[i - 1];
      final seg = _haversineM(a.lat, a.lon, b.lat, b.lon);
      if (seg <= 0.05) continue;
      if (seg >= left) {
        final t = 1.0 - (left / seg);
        out.add((
          lat: a.lat + (b.lat - a.lat) * t,
          lon: a.lon + (b.lon - a.lon) * t,
        ));
        break;
      }
      out.add(a);
      left -= seg;
    }
    return out.reversed.toList();
  }

  static double _haversineM(
    double aLat,
    double aLon,
    double bLat,
    double bLon,
  ) {
    const r = 6371000.0;
    final dLat = (bLat - aLat) * math.pi / 180.0;
    final dLon = (bLon - aLon) * math.pi / 180.0;
    final la1 = aLat * math.pi / 180.0;
    final la2 = bLat * math.pi / 180.0;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(la1) * math.cos(la2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(h));
  }

  static bool hasSevereOrHeavy(RoutePlan plan) {
    for (final s in plan.trafficSegments) {
      if (!s.hasProviderLevel) continue;
      if (s.level == 'heavy' || s.level == 'severe') return true;
    }
    return false;
  }

  static String? jamRoadHint(RoutePlan plan) {
    if (!hasSevereOrHeavy(plan)) return null;
    for (final m in plan.maneuvers) {
      final t = m.instruction.trim();
      if (t.isNotEmpty && t.length < 80) return t;
    }
    return null;
  }

  /// Отпечаток для кэша map objects: цвета и число кусков.
  static String fingerprint(RoutePlan? plan) {
    if (plan == null) return '0';
    // Геометрия обязательна: иначе альтернативы с похожими пробками
    // делят один _prep и лента «не переключается».
    final b = StringBuffer(
      '${plan.distanceM.toStringAsFixed(1)}:${plan.geometry.length}:',
    );
    if (plan.geometry.isNotEmpty) {
      final a = plan.geometry.first;
      final z = plan.geometry[plan.geometry.length ~/ 2];
      final e = plan.geometry.last;
      b.write(
        '${a.lat.toStringAsFixed(5)},${a.lon.toStringAsFixed(5)};'
        '${z.lat.toStringAsFixed(5)},${z.lon.toStringAsFixed(5)};'
        '${e.lat.toStringAsFixed(5)},${e.lon.toStringAsFixed(5)};',
      );
    }
    b.write('${plan.trafficSegments.length}:');
    for (final s in plan.trafficSegments.take(40)) {
      final lvl = s.level.isEmpty ? '?' : s.level[0];
      b.write('$lvl${s.geometry.length},');
    }
    return b.toString();
  }
}
