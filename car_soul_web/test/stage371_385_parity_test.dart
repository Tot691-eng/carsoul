import 'dart:io';

import 'package:car_soul_web/services/economy_mileage_cache.dart';
import 'package:car_soul_web/services/trip_history_dedupe.dart';
import 'package:car_soul_web/utils/feed_route_attachment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('3.71 social like API + feed', () {
    test('api_client like/unlike paths', () {
      final api = File('lib/api_client.dart').readAsStringSync();
      expect(api, contains('likeSocialPost'));
      expect(api, contains("'/social/posts/\$postId/like'"));
      expect(api, contains('unlikeSocialPost'));
      final garage = File('lib/screens/my_garage_screen.dart').readAsStringSync();
      expect(garage, contains('_togglePostLike'));
      expect(garage, contains('likeSocialPost'));
    });
  });

  group('3.72 comments sheet', () {
    test('comments endpoints and sheet', () {
      final api = File('lib/api_client.dart').readAsStringSync();
      expect(api, contains('listSocialComments'));
      expect(api, contains('addSocialComment'));
      final sheet =
          File('lib/widgets/social_comments_sheet.dart').readAsStringSync();
      expect(sheet, contains('socialPostComments'));
      final garage = File('lib/screens/my_garage_screen.dart').readAsStringSync();
      expect(garage, contains('showSocialCommentsSheet'));
    });
  });

  group('3.73 feed route cards', () {
    test('route location parse', () {
      final route = FeedRouteAttachment.parseFromLocation({
        'type': 'route',
        'title': 'Test',
        'distance_km': 12.5,
        'difficulty': 'hard',
        'preview': [
          [55.7, 37.6],
        ],
      });
      expect(route, isNotNull);
      expect(route!.distanceKm, 12.5);
      final garage = File('lib/screens/my_garage_screen.dart').readAsStringSync();
      expect(garage, contains('_FeedRouteCard'));
      expect(garage, contains('MapScreen'));
    });
  });

  group('3.74 content report', () {
    test('report sheet wired', () {
      final w =
          File('lib/widgets/content_report_sheet.dart').readAsStringSync();
      expect(w, contains('sendSupportMessage'));
      final garage = File('lib/screens/my_garage_screen.dart').readAsStringSync();
      expect(garage, contains('showContentReportSheet'));
    });
  });

  group('3.75 shop badges', () {
    test('listing detail sheet', () {
      final shop = File('lib/screens/my_garage_screen.dart').readAsStringSync();
      expect(shop, contains('showShopListingDetailSheet'));
      final sheet =
          File('lib/widgets/shop_listing_detail_sheet.dart').readAsStringSync();
      expect(sheet, contains('condition'));
    });
  });

  group('3.76 garage profile depth', () {
    test('posts fallback from socialPosts', () {
      final src =
          File('lib/screens/garage_user_profile_screen.dart').readAsStringSync();
      expect(src, contains('socialPosts'));
      expect(src, contains('GarageChatThreadScreen'));
    });
  });

  group('3.77 fuel detail odometer', () {
    test('fuel edit fields', () {
      final src = File('lib/screens/fuel_detail_screen.dart').readAsStringSync();
      expect(src, contains('odometer_km'));
      expect(src, contains('showDatePicker'));
      expect(src, contains("category': 'топливо'"));
    });
  });

  group('3.78 economy chart + actions', () {
    test('widgets wired', () {
      final eco = File('lib/screens/economy_screen.dart').readAsStringSync();
      expect(eco, contains('EconomyDailyChart'));
      expect(eco, contains('EconomyActionsBar'));
    });
  });

  group('3.79 insurance prefs', () {
    test('section in insurance deals', () {
      final src =
          File('lib/screens/economy_insurance_deals_screen.dart').readAsStringSync();
      expect(src, contains('InsurancePrefsSection'));
    });
  });

  group('3.80 mileage cache skip catchup', () {
    test('shouldSkipCatchup after mark', () async {
      await EconomyMileageCache.markCatchupDone(7);
      expect(await EconomyMileageCache.shouldSkipCatchup(7), isTrue);
      final svc =
          File('lib/services/mileage_catchup_service.dart').readAsStringSync();
      expect(svc, contains('EconomyMileageCache.shouldSkipCatchup'));
    });
  });

  group('3.81 telemetry sensors', () {
    test('more sensor rows', () {
      final p = File('lib/widgets/map_telemetry_panel.dart').readAsStringSync();
      expect(p, contains('added >= 20'));
    });
  });

  group('3.82 map weather chip', () {
    test('feature flag default off', () {
      final flags = File('lib/utils/feature_flags.dart').readAsStringSync();
      expect(flags, contains('showMapWeather'));
      final map = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(map, contains('MapWeatherChip'));
    });
  });

  group('3.83 routes edit', () {
    test('_editRoute', () {
      final r = File('lib/screens/routes_screen.dart').readAsStringSync();
      expect(r, contains('_editRoute'));
      expect(r, contains('notes'));
    });
  });

  group('3.84 trip GPX clipboard', () {
    test('copy gpx action', () {
      final t = File('lib/screens/trip_history_screen.dart').readAsStringSync();
      expect(t, contains('_copyGpx'));
      expect(t, contains('GpxService.buildXml'));
    });
  });

  group('3.85 trip hide duplicates', () {
    test('hidden ids prefs', () async {
      await TripHistoryDedupe.hideTripId(3, 'trip-99');
      final hidden = await TripHistoryDedupe.loadHiddenTripIds(3);
      expect(hidden, contains('trip-99'));
      final raw = [
        {'id': 'trip-99', 'started_at': '2025-01-01T10:00:00Z'},
        {'id': 'trip-1', 'started_at': '2025-01-02T10:00:00Z'},
      ];
      final filtered =
          TripHistoryDedupe.applyHidden(raw, hidden: hidden);
      expect(filtered.length, 1);
      expect(TripHistoryDedupe.tripIdOf(filtered.first), 'trip-1');
    });
  });
}