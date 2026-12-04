import 'dart:io';

import 'package:car_soul_web/services/service_wear_calculator.dart';
import 'package:car_soul_web/services/tracker_trip_library_sync.dart';
import 'package:car_soul_web/utils/hub_expense_chat_intent.dart';
import 'package:car_soul_web/utils/saved_routes_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('3.41 service wear', () {
    test('wearProgress and recommend threshold', () {
      final dates = {'oil': '01.01.2024'};
      final wear = ServiceWearCalculator.wearProgress(
        componentId: 'oil',
        currentMileage: 25000,
        lastDates: dates,
        lastMileageAtReplace: 15000,
      );
      expect(wear, isNotNull);
      expect(wear!, greaterThan(0.7));
      expect(ServiceWearCalculator.shouldRecommend(wear), isTrue);
      expect(ServiceWearCalculator.shouldRecommend(0.5), isFalse);
      expect(ServiceWearCalculator.parseDdMmYyyy('15.03.2025')?.year, 2025);
      final svc = File('lib/screens/service_screen.dart').readAsStringSync();
      expect(svc, contains('ServiceWearCalculator'));
      expect(svc, contains('_wear'));
    });
  });

  group('3.42 phone route recorder', () {
    test('map and drive wire recorder', () {
      final map = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(map, contains('PhoneRouteRecorderWeb'));
      expect(map, contains('startRecording'));
      expect(map, contains('_beginRecording'));
      expect(map, contains('_stopRecordingAndSave'));
      final drive =
          File('lib/widgets/drive_controls_sheet.dart').readAsStringSync();
      expect(drive, contains('startRecording: true'));
      final rec =
          File('lib/services/phone_route_recorder_web.dart').readAsStringSync();
      expect(rec, contains('BROWSER_LIMIT'));
    });
  });

  group('3.43 home/work hub routing', () {
    test('hub opens MapScreen with place icons', () {
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('initialPlaceIcon: SavedPlaceIcons.home'));
      expect(hub, contains('initialPlaceIcon: SavedPlaceIcons.work'));
      final map = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(map, contains('_routeToPlaceIcon'));
    });
  });

  group('3.44 trip library sync', () {
    test('purge junk tracker routes', () {
      final good = SavedRoutesUtils.buildLibraryItem(
        title: 'Good',
        track: [
          for (var i = 0; i < 40; i++)
            (lat: 55.75 + i * 0.001, lon: 37.61 + i * 0.001),
        ],
      );
      good['notes'] = 'telemetry:2024-01-01T00:00:00.000Z';
      good['meta'] = good['notes'];
      final junk = SavedRoutesUtils.buildLibraryItem(
        title: 'Junk',
        track: [
          (lat: 55.75, lon: 37.61),
          (lat: 55.7501, lon: 37.6101),
        ],
      );
      junk['notes'] = 'telemetry:2024-01-02T00:00:00.000Z';
      junk['meta'] = junk['notes'];
      final local = SavedRoutesUtils.buildLibraryItem(
        title: 'Local',
        track: [
          (lat: 55.75, lon: 37.61),
          (lat: 55.76, lon: 37.62),
        ],
      );
      final purged = TrackerTripLibrarySync.purgeJunkTrackerRoutes([
        good,
        junk,
        local,
      ]);
      expect(purged.any((e) => e['title'] == 'Local'), isTrue);
      expect(purged.any((e) => e['title'] == 'Junk'), isFalse);
      final trips =
          File('lib/screens/trip_history_screen.dart').readAsStringSync();
      expect(trips, contains('TrackerTripLibrarySync'));
      final routes = File('lib/screens/routes_screen.dart').readAsStringSync();
      expect(routes, contains('TrackerTripLibrarySync'));
    });
  });

  group('3.45 fuel detail', () {
    test('economy opens FuelDetailScreen for fuel', () {
      final eco = File('lib/screens/economy_screen.dart').readAsStringSync();
      expect(eco, contains('FuelDetailScreen'));
      expect(eco, contains("c.id == 'топливо'"));
      final fuel =
          File('lib/screens/fuel_detail_screen.dart').readAsStringSync();
      expect(fuel, contains('loadRefuels'));
      expect(fuel, contains('saveRefuels'));
      final store = File('lib/local_store.dart').readAsStringSync();
      expect(store, contains('loadRefuels'));
      final path =
          File('lib/services/our_path_service.dart').readAsStringSync();
      expect(path, contains('loadRefuels'));
    });
  });

  group('3.46 hub document expiry', () {
    test('hub loads softHint banner', () {
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(
        hub.contains('CarDocumentsExpiry.softHint') ||
            hub.contains('CarDocumentsHintService'),
        isTrue,
      );
      expect(hub, contains('_docExpiryHint'));
      expect(hub, contains('_openDocuments'));
    });
  });

  group('3.47 hub expense chat write', () {
    test('parse fuel/parking amounts', () {
      final fuel = parseHubExpenseChat('заправил 2500 руб 40 л');
      expect(fuel, isNotNull);
      expect(fuel!.category, 'топливо');
      expect(fuel.amount, 2500);
      expect(fuel.liters, 40);
      final park = parseHubExpenseChat('запиши парковку 350 рублей');
      expect(park?.category, 'парковка');
      expect(park?.amount, 350);
      expect(parseHubExpenseChat('привет'), isNull);
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('parseHubExpenseChat'));
      expect(hub, contains('saveRefuels'));
    });
  });
}
