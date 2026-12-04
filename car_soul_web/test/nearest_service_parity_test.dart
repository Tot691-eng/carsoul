import 'dart:io';

import 'package:car_soul_web/services/nearby_poi_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('NearbyPoiKind covers STO / inspection / fuel', () {
    expect(NearbyPoiKind.values, contains(NearbyPoiKind.serviceStation));
    expect(NearbyPoiKind.values, contains(NearbyPoiKind.inspection));
    expect(NearbyPoiKind.values, contains(NearbyPoiKind.fuel));
  });

  test('Nearest screens exist and use correct kinds', () {
    final sto =
        File('lib/screens/nearest_service_stations_screen.dart').readAsStringSync();
    expect(sto, contains('NearbyPoiKind.serviceStation'));
    expect(sto, contains('radiusKm: 10'));
    expect(sto, contains('BROWSER_LIMIT'));

    final insp = File('lib/screens/nearest_inspection_stations_screen.dart')
        .readAsStringSync();
    expect(insp, contains('NearbyPoiKind.inspection'));
    expect(insp, contains('radiusKm: 10'));
  });

  test('ServiceScreen routes to nearest screens, not raw Yandex links', () {
    final src = File('lib/screens/service_screen.dart').readAsStringSync();
    expect(src, contains('NearestServiceStationsScreen'));
    expect(src, contains('NearestInspectionStationsScreen'));
    expect(
      src,
      isNot(contains("encodeComponent('автосервис')")),
    );
    expect(
      src,
      isNot(contains("encodeComponent('пункт техосмотра')")),
    );
  });
}
