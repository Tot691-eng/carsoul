import 'package:car_soul_flutter/navigation/active_route_session.dart';
import 'package:car_soul_flutter/navigation/navigation_task.dart';
import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

RoutePlan _plan(List<({double lat, double lon})> pts) {
  return RoutePlan(
    profile: 'car',
    geometry: [for (final p in pts) RouteLatLon(lat: p.lat, lon: p.lon)],
    distanceM: 1000,
    durationS: 120,
  );
}

NavigationTask _readyTask(RoutePlan plan) {
  return NavigationTask(
    title: 'Тест',
    createdAt: DateTime.now().toUtc(),
    phase: NavigationTaskPhase.ready,
    routerReady: true,
    destinationLat: plan.geometry.last.lat,
    destinationLon: plan.geometry.last.lon,
    originLat: plan.geometry.first.lat,
    originLon: plan.geometry.first.lon,
    routes: [plan],
    selectedRouteIndex: 0,
    points: [for (final p in plan.geometry) (lat: p.lat, lon: p.lon)],
  );
}

void main() {
  late ActiveRouteSession session;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    session = ActiveRouteSession.instance;
    session.clear();
  });

  test('adopt and persist / restore keeps geometry and progress', () async {
    final plan = _plan([
      (lat: 55.75, lon: 37.60),
      (lat: 55.76, lon: 37.61),
      (lat: 55.77, lon: 37.62),
    ]);
    expect(session.adoptTask(_readyTask(plan), confirmed: true), isTrue);
    session.updateProgress(120);
    final prefs = await SharedPreferences.getInstance();
    await session.persist(prefs);

    session.clear();
    expect(session.hasReadyRoute, isFalse);

    expect(await session.restore(prefs), isTrue);
    expect(session.hasReadyRoute, isTrue);
    expect(session.confirmed, isTrue);
    expect(session.progressMeters, closeTo(120, 0.1));
    expect(session.selectedRoute?.geometry.length, 3);
    expect(session.lastEvent, 'ROUTE_RESTORED');
  });

  test('empty routes rejected; tryReplace keeps previous', () {
    final plan = _plan([
      (lat: 55.75, lon: 37.60),
      (lat: 55.76, lon: 37.61),
    ]);
    session.adoptTask(_readyTask(plan), confirmed: true);
    expect(
      session.tryReplaceRoutes(
        const [],
        originLat: 55.75,
        originLon: 37.60,
      ),
      isFalse,
    );
    expect(session.hasReadyRoute, isTrue);
    expect(session.lastEvent, 'ROUTE_GEOMETRY_EMPTY');
  });

  test('progress regression blocked for large backward jump', () {
    final plan = _plan([
      (lat: 55.75, lon: 37.60),
      (lat: 55.76, lon: 37.61),
    ]);
    session.adoptTask(_readyTask(plan), confirmed: true);
    session.updateProgress(200);
    session.updateProgress(50);
    expect(session.progressMeters, closeTo(200, 0.1));
    expect(session.lastEvent, 'ROUTE_PROGRESS_REGRESSION_BLOCKED');
  });
}
