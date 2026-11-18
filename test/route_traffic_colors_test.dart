import 'package:car_soul_flutter/navigation/route_plan.dart';
import 'package:car_soul_flutter/navigation/route_traffic_colors.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('levels map to green yellow orange red gray', () {
    expect(RouteTrafficColors.colorForLevel('free'), RouteTrafficColors.free);
    expect(
      RouteTrafficColors.colorForLevel('moderate'),
      RouteTrafficColors.moderate,
    );
    expect(RouteTrafficColors.colorForLevel('heavy'), RouteTrafficColors.heavy);
    expect(
      RouteTrafficColors.colorForLevel('severe'),
      RouteTrafficColors.severe,
    );
    expect(
      RouteTrafficColors.colorForLevel('unknown'),
      RouteTrafficColors.unknown,
    );
  });

  test('without provider levels route stays gray, not fake green', () {
    final plan = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.75, lon: 37.60),
        RouteLatLon(lat: 55.76, lon: 37.61),
      ],
      distanceM: 1000,
      durationS: 120,
      durationWithTrafficS: 180,
    );
    final segs = RouteTrafficColors.coloredSegments(plan);
    expect(segs, hasLength(1));
    expect(segs.first.color, RouteTrafficColors.unknown);
  });

  test('provider pieces keep color changes like Yandex ribbon', () {
    final plan = RoutePlan(
      profile: 'car',
      geometry: const [
        RouteLatLon(lat: 55.75, lon: 37.60),
        RouteLatLon(lat: 55.751, lon: 37.60),
        RouteLatLon(lat: 55.752, lon: 37.60),
        RouteLatLon(lat: 55.753, lon: 37.60),
        RouteLatLon(lat: 55.754, lon: 37.60),
      ],
      distanceM: 400,
      durationS: 80,
      trafficSegments: const [
        RouteTrafficSegmentDto(
          geometry: [
            RouteLatLon(lat: 55.75, lon: 37.60),
            RouteLatLon(lat: 55.751, lon: 37.60),
          ],
          level: 'free',
          dataKind: 'provider_traffic_level',
          providerColor: 'fast',
        ),
        RouteTrafficSegmentDto(
          geometry: [
            RouteLatLon(lat: 55.751, lon: 37.60),
            RouteLatLon(lat: 55.752, lon: 37.60),
          ],
          level: 'free',
          dataKind: 'provider_traffic_level',
          providerColor: 'fast',
        ),
        RouteTrafficSegmentDto(
          geometry: [
            RouteLatLon(lat: 55.752, lon: 37.60),
            RouteLatLon(lat: 55.753, lon: 37.60),
          ],
          level: 'heavy',
          dataKind: 'provider_traffic_level',
          providerColor: 'slow',
        ),
        RouteTrafficSegmentDto(
          geometry: [
            RouteLatLon(lat: 55.753, lon: 37.60),
            RouteLatLon(lat: 55.754, lon: 37.60),
          ],
          level: 'severe',
          dataKind: 'provider_traffic_level',
          providerColor: 'ignore',
        ),
      ],
    );
    final segs = RouteTrafficColors.coloredSegments(plan);
    // Два free склеились, heavy и severe остались отдельными.
    expect(segs.length, 3);
    expect(segs[0].color, RouteTrafficColors.free);
    expect(segs[1].color, RouteTrafficColors.heavy);
    expect(segs[2].color, RouteTrafficColors.severe);
    expect(plan.hasProviderTrafficColors, isTrue);
  });
}
