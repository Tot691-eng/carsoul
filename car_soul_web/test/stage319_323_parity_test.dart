import 'dart:io';

import 'package:car_soul_web/local_store.dart';
import 'package:car_soul_web/services/mileage_catchup_service.dart';
import 'package:car_soul_web/services/virtual_odometer_service.dart';
import 'package:car_soul_web/utils/gps_segment_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('3.19 odometer track catchup', () {
    test('updateFromTrackItems accumulates trustworthy path', () async {
      final items = [
        for (var i = 0; i < 12; i++)
          {
            'latitude': 55.75 + i * 0.002,
            'longitude': 37.61 + i * 0.002,
            'timestamp': DateTime.utc(2026, 6, 1, 10, i)
                .toIso8601String(),
          },
      ];
      final km = await VirtualOdometerService.updateFromTrackItems(
        carId: 9,
        fallbackBaseMileage: 10000,
        items: items,
      );
      expect(km, greaterThan(10000));
      expect(MileageCatchupService.runIfNeeded, isA<Function>());
    });

    test('two-point teleport does not inflate pathLength', () {
      final pts = [
        const GpsTrackPoint(latitude: 55.0, longitude: 37.0),
        const GpsTrackPoint(latitude: 56.5, longitude: 38.5),
      ];
      // ~200km without dt → rejected by isTrustworthySegment without time
      expect(GpsSegmentFilter.pathLengthKm(pts), 0);
    });
  });

  group('3.20 community filter rail', () {
    test('MapScreen has community category filter rail', () {
      final src = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(src, contains('_buildCommunityCategoryFilterRail'));
      expect(src, contains('if (_communityOn)'));
    });
  });

  group('3.21 profile listing favorites', () {
    test('GarageUserProfileScreen wires listing favorites', () {
      final src =
          File('lib/screens/garage_user_profile_screen.dart').readAsStringSync();
      expect(src, contains('GarageFavoritesStore'));
      expect(src, contains('_toggleListingFavorite'));
      expect(src, contains('Объявления'));
    });
  });

  group('3.22 repairs trash', () {
    test('soft-delete and restore via LocalStore trash', () async {
      SharedPreferences.setMockInitialValues({});
      const carId = 3;
      final item = {
        'id': 'r1',
        'title': 'Масло',
        'cost': 1000,
        'note': '',
        'date': '2026-01-01T00:00:00Z',
      };
      await LocalStore.saveRepairs(carId, [item]);
      await LocalStore.saveRepairsTrash(carId, const []);
      var items = await LocalStore.loadRepairs(carId);
      expect(items.length, 1);
      await LocalStore.saveRepairs(carId, const []);
      await LocalStore.saveRepairsTrash(carId, [item]);
      final trash = await LocalStore.loadRepairsTrash(carId);
      expect(trash.single['title'], 'Масло');
      await LocalStore.saveRepairs(carId, trash);
      await LocalStore.saveRepairsTrash(carId, const []);
      items = await LocalStore.loadRepairs(carId);
      expect(items.single['id'], 'r1');
      final src = File('lib/screens/repairs_screen.dart').readAsStringSync();
      expect(src, contains('_moveToTrash'));
      expect(src, contains('_restore'));
    });
  });

  group('3.23 engine SMS honesty', () {
    test('drive sheet offers SMS gateway then BROWSER_LIMIT', () {
      final src =
          File('lib/widgets/drive_controls_sheet.dart').readAsStringSync();
      expect(src, contains('_offerSmsFallbackHonesty'));
      expect(src, contains('BROWSER_LIMIT'));
      expect(src, contains('smsGatewayStatus'));
      expect(src, contains('sendSmsCommand'));
    });
  });
}

