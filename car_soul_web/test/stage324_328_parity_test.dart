import 'dart:io';

import 'package:car_soul_web/services/engine_run_state.dart';
import 'package:car_soul_web/services/garage_route_service.dart';
import 'package:car_soul_web/services/nearby_poi_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('3.24 nearest parking POI', () {
    test('NearbyPoiKind.parking + NearestParkingScreen', () {
      expect(NearbyPoiKind.values, contains(NearbyPoiKind.parking));
      final screen =
          File('lib/screens/nearest_parking_screen.dart').readAsStringSync();
      expect(screen, contains('NearbyPoiKind.parking'));
      expect(screen, contains('radiusKm: 5'));
      final map = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(map, contains('NearestParkingScreen'));
      expect(map, contains('onParking:'));
    });
  });

  group('3.25 garage route publish', () {
    test('GarageRouteService builds GPX and location payload', () {
      final track = [
        (lat: 55.75, lon: 37.61),
        (lat: 55.76, lon: 37.62),
        (lat: 55.77, lon: 37.63),
      ];
      final gpx = GarageRouteService.buildGpx(title: 'Тест', track: track);
      expect(gpx, contains('<gpx'));
      expect(gpx, contains('55.750000'));
      expect(GarageRouteService.distanceKm(track), greaterThan(0));
      final loc = GarageRouteService.buildLocationJson(
        title: 'Тест',
        gpxUrl: 'https://example.com/t.gpx',
        track: track,
      );
      expect(loc['type'], 'route');
      expect(loc['gpx_url'], contains('.gpx'));
      expect(loc['preview'], isA<List>());
      expect(
        GarageRouteService.hashtagContent('Тест'),
        contains('#маршрут'),
      );
      final trip =
          File('lib/screens/trip_history_screen.dart').readAsStringSync();
      expect(trip, contains('_publishToGarage'));
      expect(trip, contains('GarageRouteComposeFlow.composeAndPublish'));
      final compose =
          File('lib/services/garage_route_compose_flow.dart').readAsStringSync();
      expect(compose, contains('GarageRouteService.publishTrip'));
      final api = File('lib/api_client.dart').readAsStringSync();
      expect(api, contains('Map<String, dynamic>? location'));
    });
  });

  group('3.26 repairs share + STO', () {
    test('order copy and nearest STO entry on repairs screen', () {
      final src = File('lib/screens/repairs_screen.dart').readAsStringSync();
      expect(src, contains('_shareOrder'));
      expect(src, contains('_orderText'));
      expect(src, contains('Заказ-наряд'));
      expect(src, contains('_openNearestSto'));
      expect(src, contains('NearestServiceStationsScreen'));
    });
  });

  group('3.27 community map-move debounce', () {
    test('scheduleCommunityReload on gesture when community on', () {
      final src = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(src, contains('_scheduleCommunityReload'));
      expect(src, contains('_communityReloadDebounce'));
      expect(src, contains('Duration(milliseconds: 600)'));
      expect(src, contains('if (hasGesture && _communityOn)'));
    });
  });

  group('3.28 engine transition text', () {
    test('transitionText covers confirmedRunning', () {
      final e = EngineEvidence(
        voltageV: 14.0,
        ignitionOn: true,
        observedAt: DateTime(2026, 12, 4, 12),
      );
      final text = EngineRunLogic.transitionText(
        EngineRunTransition.confirmedRunning,
        e,
      );
      expect(text, isNotNull);
      expect(text!.toLowerCase(), contains('двигатель'));
      final web = File('lib/services/engine_run_web.dart').readAsStringSync();
      expect(web, contains('transitionText'));
      final sheet =
          File('lib/widgets/drive_controls_sheet.dart').readAsStringSync();
      expect(sheet, contains('.transition'));
      expect(sheet, contains('statusLine = transition'));
    });
  });
}
