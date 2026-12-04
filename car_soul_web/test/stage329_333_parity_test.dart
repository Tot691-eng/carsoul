import 'dart:io';

import 'package:car_soul_web/services/trip_track_quality.dart';
import 'package:car_soul_web/utils/community_map_prefs.dart';
import 'package:car_soul_web/utils/saved_routes_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('3.29 saved routes library', () {
    test('thinTrack + buildLibraryItem + RoutesScreen map open', () {
      final track = [
        for (var i = 0; i < 100; i++)
          (lat: 55.75 + i * 0.001, lon: 37.61 + i * 0.001),
      ];
      final thin = SavedRoutesUtils.thinTrack(track);
      expect(thin.length, SavedRoutesUtils.maxSketchPoints);
      final item = SavedRoutesUtils.buildLibraryItem(
        title: 'Тест',
        track: track,
      );
      expect(item['track'], isA<List>());
      expect(item['is_library'], isTrue);
      expect(SavedRoutesUtils.distanceKm(track), greaterThan(0));
      final routes = File('lib/screens/routes_screen.dart').readAsStringSync();
      expect(routes, contains('initialTrack:'));
      expect(routes, isNot(contains('следующий шаг parity')));
      final map = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(map, contains('_saveCurrentRouteToLibrary'));
    });
  });

  group('3.30 community prefs', () {
    test('CommunityMapPrefs round-trip', () async {
      await CommunityMapPrefs.save(
        userEmail: 'a@b.ru',
        layerOn: true,
        categories: {'pothole', 'parking'},
      );
      final loaded = await CommunityMapPrefs.load('a@b.ru');
      expect(loaded.layerOn, isTrue);
      expect(loaded.categories, containsAll(['pothole', 'parking']));
      expect(loaded.categories.length, 2);
      final map = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(map, contains('_persistCommunityPrefs'));
      expect(map, contains('CommunityMapPrefs.load'));
    });
  });

  group('3.31 document scan OCR', () {
    test('ScanScreen wires recognize-document', () {
      final src = File('lib/screens/scan_screen.dart').readAsStringSync();
      expect(src, contains('recognizeDocumentFromPhoto'));
      expect(src, contains('work_order'));
      expect(src, contains('fuel_receipt'));
      final repairs =
          File('lib/screens/repairs_screen.dart').readAsStringSync();
      expect(repairs, contains('_scanWorkOrderInto'));
      expect(repairs, contains('Скан заказ-наряда'));
    });
  });

  group('3.32 TariffChangeSheet', () {
    test('sheet + tracker benefits CTA', () {
      final sheet =
          File('lib/widgets/tariff_change_sheet.dart').readAsStringSync();
      expect(sheet, contains('showTariffChangeSheet'));
      expect(sheet, contains('sendSupportMessage'));
      expect(sheet, contains('billingTariffs'));
      final benefits =
          File('lib/screens/tracker_benefits_screen.dart').readAsStringSync();
      expect(benefits, contains('showTariffChangeSheet'));
      expect(benefits, contains('Сменить тариф'));
      expect(benefits, isNot(contains('TariffChangeSheet на Web не порт')));
    });
  });

  group('3.33 trip lazy track enrich', () {
    test('needsLazyTrack + enrichTripWithTrack', () {
      final sparse = {
        'started_at': '2026-06-01T10:00:00Z',
        'ended_at': '2026-06-01T10:30:00Z',
        'start_lat': 55.75,
        'start_lon': 37.61,
        'end_lat': 55.76,
        'end_lon': 37.62,
      };
      expect(TripTrackQuality.needsLazyTrack(sparse), isTrue);
      final dense = {
        'started_at': '2026-06-01T10:00:00Z',
        'ended_at': '2026-06-01T10:30:00Z',
        'track': [
          for (var i = 0; i < 8; i++) [55.75 + i * 0.001, 37.61 + i * 0.001],
        ],
      };
      expect(TripTrackQuality.needsLazyTrack(dense), isFalse);
      final enriched = TripTrackQuality.enrichTripWithTrack(sparse, [
        (lat: 55.75, lon: 37.61),
        (lat: 55.751, lon: 37.611),
        (lat: 55.752, lon: 37.612),
      ]);
      expect(enriched['track'], isA<List>());
      expect(
        TripTrackQuality.trackFromTripItem(enriched).length,
        greaterThanOrEqualTo(3),
      );
      final trip =
          File('lib/screens/trip_history_screen.dart').readAsStringSync();
      expect(trip, contains('_enrichSparseTracks'));
    });
  });
}
