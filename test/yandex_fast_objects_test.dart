import 'dart:typed_data';
import 'dart:ui';

import 'package:car_soul_flutter/navigation/yandex_fast_objects.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yandex_mapkit/yandex_mapkit.dart' as ym;

ym.PlacemarkIcon _icon(Uint8List bytes, {double scale = 1}) =>
    ym.PlacemarkIcon.single(
      ym.PlacemarkIconStyle(
        image: ym.BitmapDescriptor.fromBytes(bytes),
        scale: scale,
        rotationType: ym.RotationType.rotate,
      ),
    );

ym.PolylineMapObject _line(String id, List<double> lats) => ym.PolylineMapObject(
      mapId: ym.MapObjectId(id),
      polyline: ym.Polyline(
        points: [for (final l in lats) ym.Point(latitude: l, longitude: 37.6)],
      ),
      strokeColor: const Color(0xFF2ECC40),
      strokeWidth: 6,
      zIndex: 50,
    );

/// То же, что делает YandexMap.didUpdateWidget: diff корневых коллекций.
Map<String, dynamic> _diff(List<ym.MapObject> before, List<ym.MapObject> after) {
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

void main() {
  final png = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));

  test('wrapped objects keep the plugin JSON contract', () {
    final plain = _line('a', [55.75, 55.76]);
    final fast = fastMapObject(plain);
    expect(fast, isA<FastPolyline>());
    expect(fast.toJson(), plain.toJson());

    final mark = ym.PlacemarkMapObject(
      mapId: const ym.MapObjectId('m'),
      point: const ym.Point(latitude: 55.75, longitude: 37.6),
      icon: _icon(png),
      opacity: 1,
      direction: 42,
      zIndex: 70,
    );
    final fastMark = fastMapObject(mark);
    expect(fastMark, isA<FastPlacemark>());
    expect(fastMark.toJson(), mark.toJson());
    // Повторная обёртка ничего не меняет.
    expect(identical(fastMapObject(fastMark), fastMark), isTrue);
  });

  test('identical layers produce an empty update', () {
    final layer = fastMapObjects([
      _line('a', [55.75, 55.76]),
      ym.PlacemarkMapObject(
        mapId: const ym.MapObjectId('m'),
        point: const ym.Point(latitude: 55.75, longitude: 37.6),
        icon: _icon(png),
      ),
    ]);
    final d = _diff(layer, List.of(layer));
    expect(d['toAdd'], isEmpty);
    expect(d['toChange'], isEmpty);
    expect(d['toRemove'], isEmpty);
  });

  test('rebuilt but equal objects are not resent', () {
    final a = fastMapObjects([
      _line('a', [55.75, 55.76, 55.77]),
      ym.PlacemarkMapObject(
        mapId: const ym.MapObjectId('m'),
        point: const ym.Point(latitude: 55.75, longitude: 37.6),
        icon: _icon(png),
      ),
    ]);
    final b = fastMapObjects([
      _line('a', [55.75, 55.76, 55.77]),
      ym.PlacemarkMapObject(
        mapId: const ym.MapObjectId('m'),
        point: const ym.Point(latitude: 55.75, longitude: 37.6),
        icon: _icon(png),
      ),
    ]);
    expect(_diff(a, b)['toChange'], isEmpty);
  });

  test('only the eaten head and the marker travel to the platform', () {
    final body = fastMapObject(_line('chunk_1', [55.76, 55.77, 55.78]));
    final other = fastMapObject(_line('track', [55.70, 55.71]));
    FastPlacemark marker(double lat, {required bool sendIcon}) => FastPlacemark(
          mapId: const ym.MapObjectId('nav_arrow'),
          point: ym.Point(latitude: lat, longitude: 37.6),
          icon: _icon(png),
          opacity: 1,
          direction: 10,
          sendIcon: sendIcon,
        );

    final before = <ym.MapObject>[
      other,
      body,
      fastMapObject(_line('chunk_0', [55.7500, 55.755, 55.76])),
      marker(55.7500, sendIcon: true),
    ];
    final after = <ym.MapObject>[
      other,
      body,
      fastMapObject(_line('chunk_0', [55.7501, 55.755, 55.76])),
      marker(55.7501, sendIcon: false),
    ];
    final d = _diff(before, after);
    expect(d['toAdd'], isEmpty);
    expect(d['toRemove'], isEmpty);
    final changed = (d['toChange'] as List).cast<Map>();
    expect(changed.map((m) => m['id']).toSet(), {'chunk_0', 'nav_arrow'});
    final arrow = changed.firstWhere((m) => m['id'] == 'nav_arrow');
    // Поза без PNG: натив оставляет прежнюю иконку.
    expect(arrow['icon'], isNull);
    expect(arrow['type'], 'PlacemarkMapObject');
    expect((arrow['point'] as Map)['latitude'], 55.7501);
  });

  test('icon change is detected without comparing bytes', () {
    final other = Uint8List.fromList(png);
    FastPlacemark m(Uint8List bytes, {double scale = 1}) => FastPlacemark(
          mapId: const ym.MapObjectId('m'),
          point: const ym.Point(latitude: 55.75, longitude: 37.6),
          icon: _icon(bytes, scale: scale),
        );
    expect(m(png) == m(png), isTrue);
    expect(m(png).hashCode, m(png).hashCode);
    // Другой буфер или масштаб — иконку надо отправить заново.
    expect(m(png) == m(other), isFalse);
    expect(m(png) == m(png, scale: 0.8), isFalse);
  });

  test('eaten chunk is removed, the next one becomes the head', () {
    final before = fastMapObjects([
      _line('chunk_0', [55.7599, 55.76]),
      _line('chunk_1', [55.76, 55.77]),
    ]);
    final after = fastMapObjects([
      _line('chunk_1', [55.7601, 55.77]),
    ]);
    final d = _diff(before, after);
    expect((d['toRemove'] as List).single['id'], 'chunk_0');
    expect((d['toChange'] as List).single['id'], 'chunk_1');
  });
}
