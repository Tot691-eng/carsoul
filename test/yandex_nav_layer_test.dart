import 'dart:ui';

import 'package:car_soul_flutter/models/geo_point.dart';
import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_ribbon.dart';
import 'package:car_soul_flutter/navigation/yandex_fast_objects.dart';
import 'package:car_soul_flutter/navigation/yandex_nav_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

RouteTrafficSegmentDto _seg(List<RouteLatLon> g, String level) =>
    RouteTrafficSegmentDto(
      geometry: g,
      level: level,
      dataKind: 'provider_traffic_level',
    );

/// «Г»-образный маршрут ~1 км с четырьмя участками пробок.
RoutePlan _plan() {
  const a = RouteLatLon(lat: 55.7500, lon: 37.6000);
  const b = RouteLatLon(lat: 55.7520, lon: 37.6000);
  const c = RouteLatLon(lat: 55.7540, lon: 37.6000);
  const d = RouteLatLon(lat: 55.7540, lon: 37.6050);
  const e = RouteLatLon(lat: 55.7540, lon: 37.6100);
  return RoutePlan(
    profile: 'car',
    geometry: const [a, b, c, d, e],
    distanceM: 1070,
    durationS: 120,
    trafficSegments: [
      _seg(const [a, b], 'free'),
      _seg(const [b, c], 'heavy'),
      _seg(const [c, d], 'severe'),
      _seg(const [d, e], 'free'),
    ],
  );
}

/// То же, что делает YandexMap.didUpdateWidget: diff корневых коллекций.
Map<String, dynamic> _rootDiff(
  List<ym.MapObject> before,
  List<ym.MapObject> after,
) {
  final root = ym.MapObjectCollection(
    mapId: const ym.MapObjectId('root'),
    mapObjects: before,
  );
  final next = root.copyWith(mapObjects: after);
  final json = ym.MapObjectUpdates.from({root}, {next}).toJson();
  final changed = json['toChange'] as List;
  if (changed.isEmpty) {
    return {'toAdd': const [], 'toChange': const [], 'toRemove': const []};
  }
  return (changed.single as Map)['mapObjects'] as Map<String, dynamic>;
}

List<String> _ids(Object? list) =>
    [for (final m in (list as List).cast<Map>()) m['id'] as String];

double _lineLength(ym.PolylineMapObject line) {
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

/// Суммарная длина нарисованной ленты одного вида (голова + сегменты).
double _drawnLength(List<ym.MapObject> objects, {required bool casing}) {
  final headId = casing
      ? YandexRibbonLayer.casingHeadId
      : YandexRibbonLayer.colorHeadId;
  final segPrefix = casing ? 'nav_route_case_seg_' : 'nav_route_selected_seg_';
  var s = 0.0;
  for (final o in objects) {
    if (o is! ym.PolylineMapObject) continue;
    final id = o.mapId.value;
    if (id == headId || id.startsWith(segPrefix)) {
      s += _lineLength(o);
    }
  }
  return s;
}

ym.PolylineMapObject _head(List<ym.MapObject> objects, String id) =>
    objects.whereType<ym.PolylineMapObject>().firstWhere(
          (o) => o.mapId.value == id,
        );

void main() {
  group('FastCollection', () {
    FastPolyline line(String id, double lat) => FastPolyline(
          mapId: ym.MapObjectId(id),
          polyline: ym.Polyline(
            points: [
              ym.Point(latitude: lat, longitude: 37.6),
              ym.Point(latitude: lat + 0.01, longitude: 37.6),
            ],
          ),
        );

    test('the same instance costs nothing on a navigation frame', () {
      final layer = FastCollection(
        mapId: const ym.MapObjectId('static'),
        mapObjects: [line('a', 55.7), line('b', 55.8)],
      );
      final d = _rootDiff(
        [layer, line('head', 55.75)],
        [layer, line('head', 55.7501)],
      );
      expect(d['toAdd'], isEmpty);
      expect(d['toRemove'], isEmpty);
      // Меняется только голова: неподвижный слой в обновление не попал.
      expect(_ids(d['toChange']), ['head']);
    });

    test('a rebuilt layer sends only what changed inside it', () {
      final keep = line('a', 55.7);
      final before = FastCollection(
        mapId: const ym.MapObjectId('static'),
        mapObjects: [keep, line('b', 55.8)],
      );
      final after = FastCollection(
        mapId: const ym.MapObjectId('static'),
        mapObjects: [line('a', 55.7), line('b', 55.81), line('c', 55.9)],
      );
      final d = _rootDiff([before], [after]);
      expect(d['toAdd'], isEmpty);
      expect(d['toRemove'], isEmpty);
      final layer = (d['toChange'] as List).single as Map;
      expect(layer['id'], 'static');
      expect(layer['type'], 'MapObjectCollection');
      final inner = layer['mapObjects'] as Map;
      expect(_ids(inner['toAdd']), ['c']);
      expect(_ids(inner['toChange']), ['b']);
      expect(inner['toRemove'], isEmpty);
    });

    test('a new layer is created with all of its children', () {
      final layer = FastCollection(
        mapId: const ym.MapObjectId('static'),
        mapObjects: [line('a', 55.7), line('b', 55.8)],
      );
      final d = _rootDiff(const [], [layer]);
      final created = (d['toAdd'] as List).single as Map;
      expect(created['id'], 'static');
      expect(_ids((created['mapObjects'] as Map)['toAdd']), ['a', 'b']);
    });
  });

  group('YandexRibbonLayer', () {
    List<ym.MapObject> frame(YandexRibbonLayer layer, RouteRibbon r, double m) {
      final out = <ym.MapObject>[];
      layer.appendTo(out, r, m, colorWidth: 6.5, casingWidth: 9);
      return out;
    }

    test('the remainder starts exactly at the vehicle and shrinks with it', () {
      final ribbon = RouteRibbon.build(_plan());
      final layer = YandexRibbonLayer();
      var prev = double.infinity;
      for (var m = 0.0; m < ribbon.length; m += 7.3) {
        final objects = frame(layer, ribbon, m);
        final pose = ribbon.pointAt(m);
        for (final id in [
          YandexRibbonLayer.casingHeadId,
          YandexRibbonLayer.colorHeadId,
        ]) {
          final first = _head(objects, id).polyline.points.first;
          expect(first.latitude, closeTo(pose.lat, 1e-9), reason: '$id @ $m');
          expect(first.longitude, closeTo(pose.lon, 1e-9), reason: '$id @ $m');
        }
        final left = ribbon.length - m;
        expect(_drawnLength(objects, casing: false), closeTo(left, 0.05));
        expect(_drawnLength(objects, casing: true), closeTo(left, 0.05));
        expect(left, lessThan(prev));
        prev = left;
      }
    });

    test('a frame inside one chunk resends only the heads', () {
      final ribbon = RouteRibbon.build(_plan());
      final layer = YandexRibbonLayer();
      final a = frame(layer, ribbon, 3);
      final b = frame(layer, ribbon, 3.4);
      final d = _rootDiff(a, b);
      expect(d['toAdd'], isEmpty);
      // Старые seg_* с тем же id могут остаться; меняются головы.
      expect(_ids(d['toChange']).toSet().containsAll({
        YandexRibbonLayer.casingHeadId,
        YandexRibbonLayer.colorHeadId,
      }), isTrue);
    });

    test('an eaten chunk leaves no geometry behind the cut', () {
      final ribbon = RouteRibbon.build(_plan());
      expect(ribbon.colorChunks.length, greaterThan(2));
      final layer = YandexRibbonLayer();
      final second = ribbon.colorChunks[1];
      final after = frame(layer, ribbon, second.startM + 1);
      expect(_drawnLength(after, casing: false),
          closeTo(ribbon.length - second.startM - 1, 0.05));
      final head = _head(after, YandexRibbonLayer.colorHeadId)
          .polyline
          .points
          .first;
      final cut = ribbon.pointAt(second.startM + 1);
      expect(head.latitude, closeTo(cut.lat, 1e-8));
      expect(head.longitude, closeTo(cut.lon, 1e-8));
    });

    test('nothing is drawn at the destination and a new route resets', () {
      final ribbon = RouteRibbon.build(_plan());
      final layer = YandexRibbonLayer();
      expect(frame(layer, ribbon, ribbon.length), isEmpty);
      final other = RouteRibbon.build(_plan());
      final again = frame(layer, other, 0);
      expect(_drawnLength(again, casing: false), closeTo(other.length, 0.05));
    });

    test('traffic colours survive trimming', () {
      final ribbon = RouteRibbon.build(_plan());
      final layer = YandexRibbonLayer();
      final objects = frame(layer, ribbon, 120);
      final colors = <Color>{
        for (final o in objects.whereType<ym.PolylineMapObject>())
          if (o.mapId.value == YandexRibbonLayer.colorHeadId ||
              o.mapId.value.startsWith('nav_route_selected_seg_'))
            o.strokeColor,
      };
      expect(colors.length, greaterThanOrEqualTo(3));
    });

    test('arrow pin hard-locks head; no geometry behind the arrow', () {
      final ribbon = RouteRibbon.build(_plan());
      final layer = YandexRibbonLayer();
      final m = ribbon.length * 0.35;
      final pin = ribbon.pointAt(m);
      final out = <ym.MapObject>[];
      // Progress отстаёт на 80 м — cut обязан догнать pin.
      layer.appendTo(
        out,
        ribbon,
        m - 80,
        colorWidth: 6.5,
        casingWidth: 9,
        pinLat: pin.lat,
        pinLon: pin.lon,
      );
      final head = _head(out, YandexRibbonLayer.colorHeadId).polyline.points.first;
      expect(head.latitude, closeTo(pin.lat, 1e-8));
      expect(head.longitude, closeTo(pin.lon, 1e-8));
      expect(_drawnLength(out, casing: false), closeTo(ribbon.length - m, 1.5));
    });

    test('softBlends swap keeps casing head without a blank frame', () {
      final hard = RouteRibbon.build(_plan(), softBlends: false);
      final soft = RouteRibbon.build(_plan(), softBlends: true);
      expect(hard.geomKey, soft.geomKey);
      final layer = YandexRibbonLayer();
      final a = frame(layer, hard, 80);
      final casingA = _head(a, YandexRibbonLayer.casingHeadId);
      final b = frame(layer, soft, 80);
      final casingB = _head(b, YandexRibbonLayer.casingHeadId);
      // Та же geomKey — рубашка может быть новым экземпляром, но не пустая.
      expect(casingB.polyline.points.length, greaterThanOrEqualTo(2));
      expect(
        b.any((o) =>
            o is ym.PolylineMapObject &&
            o.mapId.value == YandexRibbonLayer.colorHeadId),
        isTrue,
      );
      expect(_lineLength(casingB), closeTo(_lineLength(casingA), 2.0));
    });

    test('small forward trim reuses the color tail instance', () {
      final pts = <RouteLatLon>[
        for (var i = 0; i <= 80; i++)
          RouteLatLon(lat: 55.75 + i * 0.0007, lon: 37.60),
      ];
      final ribbon = RouteRibbon.build(
        RoutePlan(
          profile: 'car',
          geometry: pts,
          distanceM: 6200,
          durationS: 600,
          trafficSegments: [
            _seg(pts, 'free'),
          ],
        ),
        softBlends: false,
      );
      expect(ribbon.colorChunks.length, greaterThan(1));
      final layer = YandexRibbonLayer();
      final a = frame(layer, ribbon, 12);
      final b = frame(layer, ribbon, 18);
      ym.PolylineMapObject? tail(List<ym.MapObject> objects) {
        for (final o in objects) {
          if (o is ym.PolylineMapObject &&
              o.mapId.value.startsWith(YandexRibbonLayer.colorSegPrefix)) {
            return o;
          }
        }
        return null;
      }

      final tailA = tail(a);
      final tailB = tail(b);
      expect(tailA, isNotNull);
      expect(identical(tailA, tailB), isTrue);
      final headA = _head(a, YandexRibbonLayer.colorHeadId);
      final headB = _head(b, YandexRibbonLayer.colorHeadId);
      expect(identical(headA, headB), isFalse);
    });

    test('small forward trim reuses the casing tail instance', () {
      final ribbon = RouteRibbon.build(_plan());
      expect(ribbon.casingChunks.length, greaterThan(1));
      final layer = YandexRibbonLayer();
      final a = frame(layer, ribbon, 12);
      final b = frame(layer, ribbon, 18);
      ym.PolylineMapObject? tail(List<ym.MapObject> objects) {
        for (final o in objects) {
          if (o is ym.PolylineMapObject &&
              o.mapId.value.startsWith(YandexRibbonLayer.casingSegPrefix)) {
            return o;
          }
        }
        return null;
      }

      final tailA = tail(a);
      final tailB = tail(b);
      expect(tailA, isNotNull);
      expect(identical(tailA, tailB), isTrue);
      final headA = _head(a, YandexRibbonLayer.casingHeadId);
      final headB = _head(b, YandexRibbonLayer.casingHeadId);
      expect(identical(headA, headB), isFalse);
      expect(
        headA.polyline.points.first.latitude,
        isNot(headB.polyline.points.first.latitude),
      );
    });

    test('small trim rewind is ignored (no brief rear tail)', () {
      final ribbon = RouteRibbon.build(_plan());
      final layer = YandexRibbonLayer();
      final ahead = frame(layer, ribbon, 200);
      final startAhead =
          _head(ahead, YandexRibbonLayer.colorHeadId).polyline.points.first;
      // GPS откатил progress на 8 м — раньше голова уезжала назад на кадр.
      final back = frame(layer, ribbon, 192);
      final startBack =
          _head(back, YandexRibbonLayer.colorHeadId).polyline.points.first;
      expect(startBack.latitude, startAhead.latitude);
      expect(startBack.longitude, startAhead.longitude);
      expect(
        _drawnLength(back, casing: false),
        closeTo(_drawnLength(ahead, casing: false), 0.05),
      );
    });
  });

  group('YandexRecordTrackLayer', () {
    List<GeoPoint> track(int n) => [
          for (var i = 0; i < n; i++) GeoPoint(55.75 + i * 1e-4, 37.6),
        ];

    List<ym.MapObject> frame(
      YandexRecordTrackLayer layer,
      List<GeoPoint> pts, {
      GeoPoint? live,
      Object session = 'trip',
    }) {
      final out = <ym.MapObject>[];
      layer.appendTo(
        out,
        session: session,
        pointCount: pts.length,
        range: (a, b) => pts.sublist(a.clamp(0, pts.length), b.clamp(0, pts.length)),
        live: live,
        color: const Color(0xFFD32F2F),
        width: 5,
      );
      return out;
    }

    int totalPoints(List<ym.MapObject> objects) {
      var n = 0;
      for (final o in objects) {
        if (o is ym.PolylineMapObject) n += o.polyline.points.length;
        if (o is ym.MapObjectCollection) {
          for (final c in o.mapObjects) {
            n += (c as ym.PolylineMapObject).polyline.points.length;
          }
        }
      }
      return n;
    }

    test('a new point touches only the open tail', () {
      final layer = YandexRecordTrackLayer(chunkPoints: 50);
      final pts = track(120);
      final a = frame(layer, pts);
      final b = frame(layer, [...pts, const GeoPoint(55.7621, 37.6)]);
      final d = _rootDiff(a, b);
      expect(d['toAdd'], isEmpty);
      expect(d['toRemove'], isEmpty);
      expect(_ids(d['toChange']), [YandexRecordTrackLayer.tailId]);
    });

    test('closed chunks and the tail cover every recorded point once', () {
      final layer = YandexRecordTrackLayer(chunkPoints: 50);
      final pts = track(120);
      final objects = frame(layer, pts);
      final body = objects.whereType<FastCollection>().single;
      expect(body.mapObjects.length, 2);
      // Соседние куски делят одну точку стыка — разрывов в линии нет.
      expect(totalPoints(objects), pts.length + body.mapObjects.length);
      final tail = objects.whereType<ym.PolylineMapObject>().single;
      expect(tail.polyline.points.last.latitude, pts.last.lat);
    });

    test('the tail follows the live fix between stored points', () {
      final layer = YandexRecordTrackLayer(chunkPoints: 50);
      final pts = track(10);
      final a = frame(layer, pts, live: const GeoPoint(55.7600, 37.6001));
      final b = frame(layer, pts, live: const GeoPoint(55.7601, 37.6001));
      final tail = b.whereType<ym.PolylineMapObject>().single;
      expect(tail.polyline.points.length, pts.length + 1);
      expect(tail.polyline.points.last.latitude, 55.7601);
      expect(_ids(_rootDiff(a, b)['toChange']), [YandexRecordTrackLayer.tailId]);
      // Тот же кадр ещё раз — тот же объект, обновления нет.
      final c = frame(layer, pts, live: const GeoPoint(55.7601, 37.6001));
      expect(_rootDiff(b, c)['toChange'], isEmpty);
    });

    test('a new trip starts from scratch', () {
      final layer = YandexRecordTrackLayer(chunkPoints: 50);
      frame(layer, track(120));
      final fresh = frame(layer, track(3), session: 'next');
      expect(fresh.whereType<FastCollection>(), isEmpty);
      expect(
        fresh.whereType<ym.PolylineMapObject>().single.polyline.points.length,
        3,
      );
    });
  });
}
