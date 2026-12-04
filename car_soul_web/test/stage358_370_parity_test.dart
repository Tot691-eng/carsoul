import 'dart:io';

import 'package:car_soul_web/local_store.dart';
import 'package:car_soul_web/services/repair_component_update_service.dart';
import 'package:car_soul_web/services/service_due_notices.dart';
import 'package:car_soul_web/services/telemetry_poll_gate.dart';
import 'package:car_soul_web/utils/hub_chat_intent.dart';
import 'package:car_soul_web/utils/hub_wear_chat_reply.dart';
import 'package:car_soul_web/utils/parts_chat_intent.dart';
import 'package:car_soul_web/utils/parts_vocab.dart';
import 'package:car_soul_web/utils/telemetry_chat_reply.dart';
import 'package:car_soul_web/utils/time_aware_greeting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TelemetryPollGate.reset();
  });

  group('3.58 component mileages', () {
    test('LocalStore save/load comp_mileage', () async {
      await LocalStore.saveComponentMileages(7, {'oil': 12000});
      final m = await LocalStore.loadComponentMileages(7);
      expect(m['oil'], 12000);
      final store = File('lib/local_store.dart').readAsStringSync();
      expect(store, contains('comp_mileage'));
      final svc = File('lib/screens/service_screen.dart').readAsStringSync();
      expect(svc, contains('loadComponentMileages'));
      expect(svc, contains('repairMileage'));
      final repair =
          File('lib/services/repair_component_update_service.dart').readAsStringSync();
      expect(repair, contains('saveComponentMileages'));
    });

    test('ServiceDueNotices uses lastMileageById', () {
      final notices = ServiceDueNotices.collect(
        carId: 1,
        mileage: 25000,
        lastDates: const {},
        lastMileageById: const {'oil': 10000},
        oilIntervalKm: 10000,
      );
      expect(notices.any((n) => n.componentId == 'oil'), isTrue);
    });
  });

  group('3.59 manual mileage lock UI', () {
    test('car details and cars list wired', () {
      final details = File('lib/screens/car_details_screen.dart').readAsStringSync();
      expect(details, contains('isManualMileageLocked'));
      expect(details, contains('_manualMileageLocked'));
      final cars = File('lib/screens/cars_screen.dart').readAsStringSync();
      expect(cars, contains('getEffectiveMileage'));
    });
  });

  group('3.60 telemetry poll gate', () {
    test('min interval gate', () {
      expect(TelemetryPollGate.shouldFetch('hub_strip_1'), isTrue);
      TelemetryPollGate.markFetched('hub_strip_1');
      expect(TelemetryPollGate.shouldFetch('hub_strip_1'), isFalse);
      final strip = File('lib/widgets/telematics_strip.dart').readAsStringSync();
      expect(strip, contains('TelemetryPollGate'));
      final map = File('lib/widgets/map_telemetry_panel.dart').readAsStringSync();
      expect(map, contains('TelemetryPollGate'));
    });
  });

  group('3.61 chat persistence', () {
    test('hub loads and saves chat', () {
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('ChatPersistenceService'));
      expect(hub, contains('_restoreChat'));
      expect(hub, contains('_persistChat'));
    });
  });

  group('3.62 car soul profile', () {
    test('profile screen and hub entry', () {
      final profile =
          File('lib/screens/car_soul_profile_screen.dart').readAsStringSync();
      expect(profile, contains('CarBondService'));
      expect(profile, contains('AchievementsScreen'));
      expect(profile, contains('OurPathScreen'));
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('CarSoulProfileScreen'));
    });
  });

  group('3.63–3.64 hub intents wear telemetry drive', () {
    test('detect wear telemetry drive', () {
      expect(
        detectHubChatIntent('какой износ масла'),
        HubChatIntent.wearQuery,
      );
      expect(
        detectHubChatIntent('сколько вольт на борту'),
        HubChatIntent.telemetryQuery,
      );
      expect(detectHubChatIntent('заведи мотор'), HubChatIntent.driveControl);
      expect(HubWearChatReply.isWearOrMaintenanceQuery('когда менять колодки'), isTrue);
      expect(
        TelemetryChatReply.detectAspects('какое напряжение'),
        contains(TelemetryChatAspect.voltage),
      );
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('HubWearChatReply'));
      expect(hub, contains('_openDriveControls'));
    });
  });

  group('3.65 parts vocab', () {
    test('vehicle control excluded from parts', () {
      expect(PartsVocab.isVehicleControlContext('заведи двигатель'), isTrue);
      expect(isPartsChatIntent('заведи двигатель'), isFalse);
      expect(isPartsChatIntent('найди колодки передние'), isTrue);
    });
  });

  group('3.66 memory tell story', () {
    test('onTellStory prefills hub chat', () {
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('onTellStory'));
      expect(hub, contains('_prefillHubChat'));
    });
  });

  group('3.67 time aware greeting', () {
    test('greeting by hour', () {
      expect(
        TimeAwareGreeting.chatReply('Тест', now: DateTime(2026, 1, 1, 8)),
        contains('утро'),
      );
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('TimeAwareGreeting.chatReply'));
    });
  });

  group('3.68–3.70 repairs and service UI', () {
    test('add edit repair screen and service dialog', () {
      final add = File('lib/screens/add_edit_repair_screen.dart').readAsStringSync();
      expect(add, contains('AddEditRepairScreen'));
      final repairs = File('lib/screens/repairs_screen.dart').readAsStringSync();
      expect(repairs, contains('AddEditRepairScreen'));
      expect(repairs, contains('_shareOrder'));
      final svc = File('lib/screens/service_screen.dart').readAsStringSync();
      expect(svc, contains('Пробег на момент замены'));
      expect(svc, contains('_openPartsForComponent'));
    });

    test('repair apply saves mileage', () async {
      await RepairComponentUpdateService.applyRepairToComponents(
        carId: 3,
        repairDate: DateTime(2026, 1, 2),
        componentIds: ['oil'],
        repairMileage: 44000,
      );
      final m = await LocalStore.loadComponentMileages(3);
      expect(m['oil'], 44000);
    });
  });
}