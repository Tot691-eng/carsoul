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

RoutePlan _plan() {
  final pts = <RouteLatLon>[
    for (var i = 0; i <= 50; i++)
      RouteLatLon(lat: 55.75 + i * 0.0005, lon: 37.60),
    for (var i = 1; i <= 40; i++)
      RouteLatLon(lat: 55.75 + 50 * 0.0005, lon: 37.60 + i * 0.0006),
  ];
  return RoutePlan(
    profile: 'car',
    geometry: pts,
    distanceM: 7000,
    durationS: 800,
    trafficSegments: [
      for (var i = 0; i < pts.length - 1; i++)
        _seg([pts[i], pts[i + 1]], switch (i % 4) {
          0 => 'free',
          1 => 'moderate',
          2 => 'heavy',
          _ => 'severe',
        }),
    ],
  );
}

({ym.Point? colorFirst, ym.Point? caseFirst, int colorLines, double drawn})
    _drawn(List<ym.MapObject> objects) {
  ym.Point? colorFirst;
  ym.Point? caseFirst;
  var colorLines = 0;
  var drawn = 0.0;
  for (final o in objects) {
    if (o is! ym.PolylineMapObject) continue;
    final id = o.mapId.value;
    final pts = o.polyline.points;
    if (id == YandexRibbonLayer.casingHeadId) {
      caseFirst = pts.first;
    }
    if (id == YandexRibbonLayer.colorHeadId ||
        id.startsWith('nav_route_selected_seg_')) {
      colorLines++;
      if (id == YandexRibbonLayer.colorHeadId) colorFirst = pts.first;
      for (var i = 1; i < pts.length; i++) {
        drawn += RouteRibbon.haversineM(
          pts[i - 1].latitude,
          pts[i - 1].longitude,
          pts[i].latitude,
          pts[i].longitude,
        );
      }
    }
  }
  return (
    colorFirst: colorFirst,
    caseFirst: caseFirst,
    colorLines: colorLines,
    drawn: drawn,
  );
}

void main() {
  test('arrow and track stay bonded: head == pin, casing == color start', () {
    final ribbon = RouteRibbon.build(
      _plan(),
      softBlends: true,
      smoothIterations: 1,
      blendSteps: 8,
    );
    final layer = YandexRibbonLayer();
    for (final frac in [0.05, 0.2, 0.4, 0.55, 0.7, 0.88]) {
      final m = ribbon.length * frac;
      final pin = ribbon.pointAt(m);
      // Progress впереди стрелки (ложный trimFloor) — cut обязан сесть на pin.
      final out = <ym.MapObject>[];
      layer.appendTo(
        out,
        ribbon,
        m + 40,
        colorWidth: 6.5,
        casingWidth: 9,
        pinLat: pin.lat,
        pinLon: pin.lon,
      );
      expect(ribbon.trimStartM(m + 40, pin: pin), greaterThanOrEqualTo(m - 1));
      final d = _drawn(out);
      expect(d.colorFirst, isNotNull, reason: 'frac=$frac');
      expect(d.caseFirst, isNotNull, reason: 'frac=$frac');
      // Старт цвета = старт рубашки = стрелка.
      expect(d.colorFirst!.latitude, closeTo(pin.lat, 1e-5),
          reason: 'color must start at arrow');
      expect(d.colorFirst!.longitude, closeTo(pin.lon, 1e-5));
      expect(d.caseFirst!.latitude, closeTo(d.colorFirst!.latitude, 1e-9));
      expect(d.caseFirst!.longitude, closeTo(d.colorFirst!.longitude, 1e-9));
      // Нет хвоста: нарисовано ≈ остаток от pin.
      expect(d.drawn, closeTo(ribbon.length - m, 8),
          reason: 'no rear tail / no forward hole');
    }
  });

  test('lagging progress still bonds track to arrow (no mid-track arrow)', () {
    final ribbon = RouteRibbon.build(_plan(), softBlends: true, blendSteps: 6);
    final layer = YandexRibbonLayer();
    final m = ribbon.length * 0.42;
    final pin = ribbon.pointAt(m);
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
    final d = _drawn(out);
    expect(d.colorFirst!.latitude, closeTo(pin.lat, 1e-5));
    expect(d.colorFirst!.longitude, closeTo(pin.lon, 1e-5));
    expect(d.drawn, lessThan(ribbon.length - m + 5));
    expect(d.drawn, greaterThan(ribbon.length - m - 5));
  });

  test('softBlends does not explode into tiny white-seam polylines', () {
    final hard = RouteRibbon.build(_plan(), softBlends: false);
    final soft = RouteRibbon.build(
      _plan(),
      softBlends: true,
      blendSteps: 8,
    );
    // После coalesce микро-ступеней кусков не на порядки больше hard.
    expect(soft.colorChunks.length, lessThan(hard.colorChunks.length * 4 + 20));
    expect(soft.colorChunks.length, lessThan(80));
  });

  test('drawCutM never sits ahead of the arrow pin', () {
    final ribbon = RouteRibbon.build(_plan(), softBlends: false);
    final m = ribbon.length * 0.3;
    final pin = ribbon.pointAt(m);
    // trimFloor ускакал вперёд — drawCut обязан вернуться к pin.
    expect(ribbon.drawCutM(m + 55, pin: pin), closeTo(m, 1.5));
    expect(ribbon.trimStartM(m + 55, pin: pin), closeTo(m + 55, 1.5));
  });
}
