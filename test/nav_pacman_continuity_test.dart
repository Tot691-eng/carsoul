import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_ribbon.dart';
import 'package:car_soul_flutter/navigation/yandex_nav_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

RouteTrafficSegmentDto _seg(List<RouteLatLon> g, String level) =>
    RouteTrafficSegmentDto(
      geometry: g,
      level: level,
      dataKind: 'provider_traffic_level',
    );

/// Длинный маршрут с softBlends — раньше давал gap при headHorizon/n>=4.
RoutePlan _longPlan() {
  final pts = <RouteLatLon>[
    for (var i = 0; i <= 40; i++)
      RouteLatLon(lat: 55.75 + i * 0.0008, lon: 37.60),
    for (var i = 1; i <= 30; i++)
      RouteLatLon(lat: 55.75 + 40 * 0.0008, lon: 37.60 + i * 0.001),
  ];
  final segs = <RouteTrafficSegmentDto>[];
  for (var i = 0; i < pts.length - 1; i++) {
    final level = switch (i % 4) {
      0 => 'free',
      1 => 'light',
      2 => 'heavy',
      _ => 'severe',
    };
    segs.add(_seg([pts[i], pts[i + 1]], level));
  }
  return RoutePlan(
    profile: 'car',
    geometry: pts,
    distanceM: 8000,
    durationS: 900,
    trafficSegments: segs,
  );
}

double _polyLen(ym.PolylineMapObject line) {
  final pts = line.polyline.points;
  var s = 0.0;
  for (var i = 1; i < pts.length; i++) {
    s += RouteRibbon.haversineM(
      pts[i - 1].latitude,
      pts[i - 1].longitude,
      pts[i].latitude,
      pts[i].longitude,
    );
  }
  return s;
}

bool _isColorRouteId(String id) =>
    id == YandexRibbonLayer.colorHeadId ||
    id == YandexRibbonLayer.colorBodyId ||
    id.startsWith('nav_route_selected_seg_') ||
    id.startsWith(YandexRibbonLayer.colorBodySegPrefix);

({ym.Point? headFirst, ym.Point? headLast, double drawn}) _colorDrawn(
  List<ym.MapObject> objects,
) {
  ym.Point? first;
  ym.Point? last;
  var s = 0.0;
  for (final o in objects) {
    if (o is! ym.PolylineMapObject) continue;
    final id = o.mapId.value;
    if (!_isColorRouteId(id)) continue;
    if (id == YandexRibbonLayer.colorHeadId) {
      first = o.polyline.points.first;
      last = o.polyline.points.last;
    }
    s += _polyLen(o);
  }
  return (headFirst: first, headLast: last, drawn: s);
}

void main() {
  test('Pac-Man: pin eats the tail — no drawn meters behind the arrow', () {
    final ribbon = RouteRibbon.build(
      _longPlan(),
      softBlends: true,
      smoothIterations: 2,
    );
    expect(ribbon.length, greaterThan(1000));
    final layer = YandexRibbonLayer();
    for (final frac in [0.1, 0.25, 0.4, 0.55, 0.7, 0.85]) {
      final m = ribbon.length * frac;
      final pin = ribbon.pointAt(m);
      final out = <ym.MapObject>[];
      layer.appendTo(
        out,
        ribbon,
        m - 25, // отстающий progress — как на кадре с лагом GPS
        colorWidth: 6.5,
        casingWidth: 9,
        pinLat: pin.lat,
        pinLon: pin.lon,
      );
      final d = _colorDrawn(out);
      expect(d.headFirst, isNotNull);
      // Голова на дороге у position+clear, не на отстающем progress и не pin-хорда.
      final want = ribbon.pointAt(m + RouteRibbon.arrowBodyClearMeters);
      expect(d.headFirst!.latitude, closeTo(want.lat, 1e-5));
      expect(d.headFirst!.longitude, closeTo(want.lon, 1e-5));
      expect(d.drawn, closeTo(ribbon.length - m, 5.0));
      expect(d.drawn, lessThan(ribbon.length - m + 5));
      expect(d.drawn, greaterThan(ribbon.length - m - 5));
    }
  });

  test('Pac-Man: head+body cover remainder without a forward gap', () {
    final ribbon = RouteRibbon.build(
      _longPlan(),
      softBlends: true,
      smoothIterations: 2,
    );
    final layer = YandexRibbonLayer();
    for (var m = 30.0; m < ribbon.length - 80; m += 47) {
      final out = <ym.MapObject>[];
      final pin = ribbon.pointAt(m);
      layer.appendTo(
        out,
        ribbon,
        m,
        colorWidth: 6.5,
        casingWidth: 9,
        pinLat: pin.lat,
        pinLon: pin.lon,
      );
      final d = _colorDrawn(out);
      // Полный остаток без «дыры» между головой и телом.
      expect(
        d.drawn,
        closeTo(ribbon.length - m, 1.5),
        reason: 'gap/tail at m=$m drawn=${d.drawn} want=${ribbon.length - m}',
      );
    }
  });

  test('fast ribbon then full softBlends keeps the same geomKey/points', () {
    final plan = _longPlan();
    RouteRibbon.resetCache();
    // Как в map_screen: softBlends догоняет при том же smoothIterations:1.
    // Разные iters раньше «переиспользовали» чужие points → pin-trim врал.
    final fast = RouteRibbon.forPlan(
      plan,
      softBlends: false,
      smoothIterations: 1,
    );
    final full = RouteRibbon.forPlan(
      plan,
      softBlends: true,
      smoothIterations: 1,
    );
    expect(full.geomKey, fast.geomKey);
    expect(identical(full.points, fast.points), isTrue);
    expect(full.length, closeTo(fast.length, 1e-9));
  });

  test('different smoothIterations do not reuse points', () {
    final plan = _longPlan();
    RouteRibbon.resetCache();
    final a = RouteRibbon.forPlan(
      plan,
      softBlends: false,
      smoothIterations: 1,
    );
    final b = RouteRibbon.forPlan(
      plan,
      softBlends: false,
      smoothIterations: 2,
    );
    expect(a.geomKey, b.geomKey);
    expect(identical(a.points, b.points), isFalse);
  });

  test('straight road: lagging progress trims to closest pin, not near-progress', () {
    // Как на МКАД: стрелка на дороге, progress на 80–120 м позади.
    // projectNear вокруг progress может вернуть точку позади pin
    // (вся прямая в пределах 220 м) — closest обязан выиграть.
    final ribbon = RouteRibbon.build(
      _longPlan(),
      softBlends: false,
      smoothIterations: 1,
    );
    final m = ribbon.length * 0.18; // ещё северная прямая
    final pin = ribbon.pointAt(m);
    final trim = ribbon.trimStartM(m - 90, pin: pin);
    expect(trim, closeTo(m, 4),
        reason: 'ribbon must start at the arrow, not 90 m behind');

    final layer = YandexRibbonLayer();
    final out = <ym.MapObject>[];
    layer.appendTo(
      out,
      ribbon,
      m - 90,
      colorWidth: 6.5,
      casingWidth: 9,
      pinLat: pin.lat,
      pinLon: pin.lon,
    );
    final d = _colorDrawn(out);
    expect(d.headFirst, isNotNull);
    final want = ribbon.pointAt(m + RouteRibbon.arrowBodyClearMeters);
    expect(d.headFirst!.latitude, closeTo(want.lat, 1e-5));
    expect(d.headFirst!.longitude, closeTo(want.lon, 1e-5));
    expect(d.drawn, closeTo(ribbon.length - m, 5));
  });

  test('trimStartM advances past lagging progress even with lateral GPS offset', () {
    final ribbon = RouteRibbon.build(
      _longPlan(),
      softBlends: false,
      smoothIterations: 1,
    );
    final m = ribbon.length * 0.4;
    final onRoad = ribbon.pointAt(m);
    // ~80 м в сторону (по долготе) — старый порог 60 м оставлял весь хвост.
    const metersPerLon = 111320.0 * 0.56; // cos(~55.75°)
    final pin = (lat: onRoad.lat, lon: onRoad.lon + 80 / metersPerLon);
    final trim = ribbon.trimStartM(m - 40, pin: pin);
    expect(trim, greaterThan(m - 5));
    expect(trim, lessThan(m + 30));

    final layer = YandexRibbonLayer();
    final out = <ym.MapObject>[];
    layer.appendTo(
      out,
      ribbon,
      m - 40,
      colorWidth: 6.5,
      casingWidth: 9,
      pinLat: pin.lat,
      pinLon: pin.lon,
    );
    final d = _colorDrawn(out);
    expect(d.drawn, lessThan(ribbon.length - (m - 20)));
    expect(d.drawn, closeTo(ribbon.length - trim, 3));
  });

  test('trimStartM does not roll back onto a hairpin behind the arrow', () {
    final ribbon = RouteRibbon.build(
      _longPlan(),
      softBlends: false,
      smoothIterations: 1,
    );
    final m = ribbon.length * 0.55;
    final behind = ribbon.pointAt(m - 25);
    final trim = ribbon.trimStartM(m, pin: behind);
    expect(trim, closeTo(m, 1.0));
  });

  test('trimStartM: progress frozen at start + pin ahead → eats full tail', () {
    final ribbon = RouteRibbon.build(
      _longPlan(),
      softBlends: false,
      smoothIterations: 1,
    );
    final m = ribbon.length * 0.45;
    final pin = ribbon.pointAt(m);
    // Раньше projectNear при промахе возвращал progress=0 → хвост от А.
    final trim = ribbon.trimStartM(0, pin: pin);
    expect(trim, greaterThan(m - 5));
    expect(trim, lessThan(m + 20));

    final layer = YandexRibbonLayer();
    final out = <ym.MapObject>[];
    layer.appendTo(
      out,
      ribbon,
      0,
      colorWidth: 6.5,
      casingWidth: 9,
      pinLat: pin.lat,
      pinLon: pin.lon,
    );
    final d = _colorDrawn(out);
    expect(d.drawn, lessThan(ribbon.length * 0.6));
    expect(d.headFirst, isNotNull);
    final headGap = RouteRibbon.haversineM(
      d.headFirst!.latitude,
      d.headFirst!.longitude,
      pin.lat,
      pin.lon,
    );
    expect(headGap, lessThan(RouteRibbon.arrowBodyClearMeters + 2.0));
  });

  test('projectNear miss (far lateral) falls through to projectAnywhere', () {
    final ribbon = RouteRibbon.build(
      _longPlan(),
      softBlends: false,
      smoothIterations: 1,
    );
    final m = ribbon.length * 0.5;
    final onRoad = ribbon.pointAt(m);
    const metersPerLon = 111320.0 * 0.56;
    // Дальше trimMaxDistMeters — локальный поиск обязан вернуть null.
    final pin = (lat: onRoad.lat, lon: onRoad.lon + 220 / metersPerLon);
    expect(
      ribbon.projectNear(
        pin,
        aroundM: 0,
        behindM: 8,
        maxDistM: RouteRibbon.trimMaxDistMeters,
        aheadM: RouteRibbon.trimAheadMeters,
      ),
      isNull,
    );
    final any = ribbon.projectAnywhere(
      pin,
      maxDistM: RouteRibbon.trimAnywhereMaxMeters,
    );
    expect(any, isNotNull);
    expect(any!, greaterThan(m - 30));
    final trim = ribbon.trimStartM(0, pin: pin);
    expect(trim, greaterThan(m - 30));
  });
}
