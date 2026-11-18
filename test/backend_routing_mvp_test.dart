import 'package:car_soul_flutter/navigation/navigation_task.dart';
import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/traffic_overlay_model.dart';
import 'package:car_soul_flutter/services/backend_routing_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> sampleRouteJson({
    double distance = 24600,
    double duration = 2100,
    double? traffic = 2400,
    String provider = '2gis',
  }) {
    return {
      'profile': 'car',
      'geometry': [
        {'lat': 55.75, 'lon': 37.62},
        {'lat': 55.76, 'lon': 37.64},
        {'lat': 55.77, 'lon': 37.66},
      ],
      'distance_m': distance,
      'duration_s': duration,
      if (traffic != null) 'duration_with_traffic_s': traffic,
      'maneuvers': [
        {
          'instruction': 'Прямо',
          'distance_m': 100,
          'begin_index': 0,
        },
      ],
      'provider': provider,
      'traffic_confidence': 'MEDIUM',
      'matched_segment_count': 0,
      'explanation': 'Быстрее с учётом пробок',
      'extra': {
        'traffic_mode': 'jam',
        'eta_source': 'provider_jam',
      },
    };
  }

  test('RoutePlanOut parse keeps geometry distance ETA alternatives metadata', () {
    final response = RoutePlansResponse.fromJson({
      'routes': [
        sampleRouteJson(),
        sampleRouteJson(distance: 26000, duration: 2000, traffic: 2500),
      ],
      'failure': null,
    });
    expect(response.routes, hasLength(2));
    final first = response.routes.first;
    expect(first.geometry, hasLength(3));
    expect(first.distanceM, 24600);
    expect(first.durationWithTrafficS, 2400);
    expect(first.etaSeconds, 2400);
    expect(first.provider, '2gis');
    expect(first.trafficMode, 'jam');
    expect(first.etaSource, 'provider_jam');
    expect(first.explanation, contains('пробок'));
  });

  test('empty or broken geometry is dropped from response', () {
    final response = RoutePlansResponse.fromJson({
      'routes': [
        {
          'profile': 'car',
          'geometry': [
            {'lat': 55.75, 'lon': 37.62},
          ],
          'distance_m': 1,
          'duration_s': 1,
        },
        sampleRouteJson(),
      ],
    });
    expect(response.routes, hasLength(1));
  });

  test('RouteRequest JSON matches Backend RouteRequestIn', () {
    final req = RouteRequest(
      waypoints: const [
        RouteLatLon(lat: 55.75, lon: 37.62),
        RouteLatLon(lat: 55.8, lon: 37.7),
      ],
      alternatives: true,
    );
    final json = req.toJson();
    expect(json['profile'], 'car');
    expect(json['alternatives'], isTrue);
    expect(json['language'], 'ru-RU');
    expect(json['waypoints'], hasLength(2));
    expect((json['waypoints'] as List).first['lat'], 55.75);
  });

  test('origin and destination reject 0,0', () {
    expect(const RouteLatLon(lat: 0, lon: 0).isValid, isFalse);
    expect(const RouteLatLon(lat: 55.75, lon: 37.62).isValid, isTrue);
  });

  test('NavigationTask persists ready route and selected alternative', () {
    final planA = RoutePlan.fromJson(sampleRouteJson());
    final planB = RoutePlan.fromJson(
      sampleRouteJson(distance: 30000, duration: 3000),
    );
    final task = NavigationTask.forDestination(
      title: 'Дом',
      lat: 55.8,
      lon: 37.7,
      label: 'Дом',
    ).copyWith(
      phase: NavigationTaskPhase.ready,
      routerReady: true,
      routes: [planA, planB],
      selectedRouteIndex: 1,
      originLat: 55.75,
      originLon: 37.62,
    );
    final restored = NavigationTask.fromJson(task.toJson());
    expect(restored.routerReady, isTrue);
    expect(restored.phase, NavigationTaskPhase.ready);
    expect(restored.routes, hasLength(2));
    expect(restored.selectedRouteIndex, 1);
    expect(restored.selectedRoute!.distanceM, 30000);
    expect(restored.hasDestination, isTrue);
  });

  test('waiting task stays honest without geometry', () {
    final task = NavigationTask.waiting('домой');
    expect(task.routerReady, isFalse);
    expect(task.phase, NavigationTaskPhase.waiting);
    expect(task.routes, isEmpty);
  });

  test('TrafficOverlayModel does not paint without credible data', () {
    const overlay = TrafficOverlayModel(
      segments: [
        TrafficOverlaySegment(
          geometry: [
            (lat: 55.75, lon: 37.62),
            (lat: 55.76, lon: 37.63),
          ],
          congestion: TrafficCongestionLevel.heavy,
          confidence: 'NO_DATA',
          dataKind: TrafficDataKind.tiDerived,
        ),
        TrafficOverlaySegment(
          geometry: [
            (lat: 55.75, lon: 37.62),
            (lat: 55.76, lon: 37.63),
          ],
          congestion: TrafficCongestionLevel.heavy,
          confidence: 'HIGH',
          dataKind: TrafficDataKind.providerEta,
        ),
      ],
    );
    expect(overlay.paintableSegments, isEmpty);
  });

  test('RoutingException carries UI message without stack', () {
    const e = RoutingException(
      'Нет связи с сервером. Маршрут не построен.',
      code: 'NETWORK',
    );
    expect(e.code, 'NETWORK');
    expect(e.toString(), contains('Нет связи'));
  });

  test('building phase is not restored after restart', () {
    final json = NavigationTask.forDestination(
      title: 'Точка',
      lat: 55.8,
      lon: 37.7,
    ).copyWith(phase: NavigationTaskPhase.building).toJson();
    final restored = NavigationTask.fromJson(json);
    expect(restored.phase, isNot(NavigationTaskPhase.building));
  });
}
