import 'dart:io';

import 'package:car_soul_web/models/route_difficulty.dart';
import 'package:car_soul_web/services/feature_tour_service.dart';
import 'package:car_soul_web/services/garage_route_compose_flow.dart';
import 'package:car_soul_web/services/garage_route_service.dart';
import 'package:car_soul_web/services/hub_daily_insights_service.dart';
import 'package:car_soul_web/services/repair_component_update_service.dart';
import 'package:car_soul_web/services/service_due_notices.dart';
import 'package:car_soul_web/services/trip_map_thumb_cache.dart';
import 'package:car_soul_web/services/voltage_hub_alert.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TripMapThumbCache.clear();
  });

  group('3.48 service due notices', () {
    test('collect overdue oil and stripLine', () {
      final notices = ServiceDueNotices.collect(
        carId: 1,
        mileage: 25000,
        lastDates: const {},
        baselineInstallKm: 10000,
        oilIntervalKm: 10000,
      );
      expect(notices.any((n) => n.componentId == 'oil'), isTrue);
      final line = ServiceDueNotices.stripLine(notices);
      expect(line, isNotNull);
      expect(line!, contains('перепробег'));
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('ServiceDueNotices'));
      final svc = File('lib/screens/service_screen.dart').readAsStringSync();
      expect(svc, contains('ServiceDueNotices'));
    });
  });

  group('3.49 voltage hub alerts', () {
    test('critical park and running thresholds', () {
      final park = VoltageHubAlertLogic.fromTelemetry(
        voltageV: 10.2,
        supplyVoltageV: 12,
        engineRunning: false,
      );
      expect(park?.critical, isTrue);
      final warn = VoltageHubAlertLogic.fromTelemetry(
        voltageV: 10.8,
        supplyVoltageV: 12,
        engineRunning: false,
      );
      expect(warn?.critical, isFalse);
      expect(
        VoltageHubAlertLogic.resolveEngineRunning(
          prefs: null,
          carId: 0,
          ignitionOn: false,
          speedKmh: 0,
          voltageV: 12.4,
          supplyVoltageV: 12,
          movementLabel: 'Припаркован',
        ),
        isFalse,
      );
      final strip = File('lib/widgets/telematics_strip.dart').readAsStringSync();
      expect(strip, contains('VoltageHubAlert'));
    });
  });

  group('3.50 hub daily insights', () {
    test('EconomyQuickStats and HubInsights extras', () async {
      final stats = await EconomyQuickStats.compute(1);
      expect(stats.totalRub, isNull);
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('HubDailyInsightsService.load'));
    });
  });

  group('3.51 maintenance expenses', () {
    test('screen wired from economy', () {
      final eco = File('lib/screens/economy_screen.dart').readAsStringSync();
      expect(eco, contains('MaintenanceExpensesScreen'));
      final maint =
          File('lib/screens/maintenance_expenses_screen.dart').readAsStringSync();
      expect(maint, contains("category': 'обслуживание'"));
      final repairs = File('lib/screens/repairs_screen.dart').readAsStringSync();
      expect(repairs, contains("'обслуживание'"));
    });
  });

  group('3.52 economy savings depth', () {
    test('period filter and no silent demo', () {
      final src =
          File('lib/screens/economy_savings_screen.dart').readAsStringSync();
      expect(src, contains("_period = 'month'"));
      expect(src, contains('showIncompleteFeatures'));
      expect(src, contains('_rubPerKm'));
      expect(src, contains('без демо'));
    });
  });

  group('3.53 repair component update', () {
    test('synonyms and newer-date guard', () {
      final ids = RepairComponentUpdateService.matchComponentsFromWorkNames([
        'Замена масла двигателя',
        'Колодки передние',
      ]);
      expect(ids.contains('oil'), isTrue);
      expect(ids.contains('brakes_front'), isTrue);
      expect(
        RepairComponentUpdateService.shouldApplyRepairToComponent(
          repairDate: DateTime(2024, 1, 1),
          lastDateStr: '15.06.2025',
        ),
        isFalse,
      );
      expect(
        RepairComponentUpdateService.shouldApplyRepairToComponent(
          repairDate: DateTime(2025, 7, 1),
          lastDateStr: '15.06.2025',
        ),
        isTrue,
      );
      final repairs = File('lib/screens/repairs_screen.dart').readAsStringSync();
      expect(repairs, contains('RepairComponentUpdateService'));
    });
  });

  group('3.54 route difficulty', () {
    test('fromString and location json', () {
      expect(RouteDifficulty.fromString('лёгкий'), RouteDifficulty.easy);
      expect(RouteDifficulty.fromString('hard').label, 'Сложный');
      final loc = GarageRouteService.buildLocationJson(
        title: 'T',
        gpxUrl: 'https://example.com/a.gpx',
        track: [
          (lat: 55.75, lon: 37.61),
          (lat: 55.76, lon: 37.62),
        ],
        difficulty: RouteDifficulty.hard,
      );
      expect(loc['difficulty'], 'hard');
      final routes = File('lib/screens/routes_screen.dart').readAsStringSync();
      expect(routes, contains('RouteDifficulty'));
    });
  });

  group('3.55 garage route compose', () {
    test('friendly title strips telemetry', () {
      expect(
        GarageRouteComposeFlow.friendlyTitle(
          title: 'telemetry:xyz',
          notes: 'telemetry:2024-01-01',
          createdMs: DateTime(2024, 2, 3).millisecondsSinceEpoch,
        ),
        contains('Наша поездка'),
      );
      final add =
          File('lib/screens/add_garage_post_screen.dart').readAsStringSync();
      expect(add, contains('composeTrack'));
      expect(add, contains('GarageRouteComposeResult'));
    });
  });

  group('3.56 trip map thumbs', () {
    test('cache put/get and painter', () {
      const key = 't1';
      final track = [
        (lat: 55.75, lon: 37.61),
        (lat: 55.76, lon: 37.62),
        (lat: 55.77, lon: 37.63),
      ];
      TripMapThumbCache.put(key, track);
      expect(TripMapThumbCache.get(key), isNotNull);
      expect(TripMapThumbCache.get(key)!.length, 3);
      final trips =
          File('lib/screens/trip_history_screen.dart').readAsStringSync();
      expect(trips, contains('TripMapThumbCache'));
    });
  });

  group('3.57 feature discovery tour', () {
    test('shouldShow then markCompleted', () async {
      expect(FeatureTourService.steps(), isNotEmpty);
      expect(await FeatureTourService.shouldShow(userId: 7), isTrue);
      await FeatureTourService.markCompleted(userId: 7);
      expect(await FeatureTourService.shouldShow(userId: 7), isFalse);
      expect(await FeatureTourService.shouldShow(userId: 8), isTrue);
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('FeatureTourOverlay'));
      final settings =
          File('lib/screens/app_settings_screen.dart').readAsStringSync();
      expect(settings, contains('FeatureTourService.reset'));
    });
  });
}
