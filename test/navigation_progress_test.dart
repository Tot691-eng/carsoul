import 'package:car_soul_flutter/navigation/navigation_progress.dart';
import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('remaining distance shrinks with progress', () {
    final rem = NavigationProgress.remainingDistanceM(
      routeLengthM: 10000,
      progressM: 2500,
    );
    expect(rem, closeTo(7500, 0.1));
  });

  test('remaining ETA falls as progress grows', () {
    final plan = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.75, lon: 37.60),
        RouteLatLon(lat: 55.76, lon: 37.61),
      ],
      distanceM: 10000,
      durationS: 600,
      durationWithTrafficS: 2400, // 40 мин
    );
    final start = NavigationProgress.remainingEtaSeconds(
      plan: plan,
      routeLengthM: 10000,
      progressM: 0,
      speedMps: 10,
    );
    final mid = NavigationProgress.remainingEtaSeconds(
      plan: plan,
      routeLengthM: 10000,
      progressM: 5000,
      speedMps: 10,
    );
    expect(start, greaterThan(mid));
    expect(mid, lessThan(2400));
  });
}
