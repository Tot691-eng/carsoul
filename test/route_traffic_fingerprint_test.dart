import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_traffic_colors.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('alternative routes get distinct fingerprints', () {
    final a = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.75, lon: 37.60),
        RouteLatLon(lat: 55.76, lon: 37.61),
      ],
      distanceM: 1200,
      durationS: 180,
      trafficSegments: const [
        RouteTrafficSegmentDto(
          geometry: [
            RouteLatLon(lat: 55.75, lon: 37.60),
            RouteLatLon(lat: 55.76, lon: 37.61),
          ],
          level: 'free',
          dataKind: 'provider_traffic_level',
        ),
      ],
    );
    final b = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.75, lon: 37.60),
        RouteLatLon(lat: 55.755, lon: 37.62),
        RouteLatLon(lat: 55.76, lon: 37.61),
      ],
      distanceM: 1600,
      durationS: 220,
      trafficSegments: const [
        RouteTrafficSegmentDto(
          geometry: [
            RouteLatLon(lat: 55.75, lon: 37.60),
            RouteLatLon(lat: 55.755, lon: 37.62),
            RouteLatLon(lat: 55.76, lon: 37.61),
          ],
          level: 'free',
          dataKind: 'provider_traffic_level',
        ),
      ],
    );
    expect(
      RouteTrafficColors.fingerprint(a),
      isNot(RouteTrafficColors.fingerprint(b)),
    );
  });
}
