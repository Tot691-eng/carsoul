import 'dart:convert';
import 'dart:io';

import 'package:car_soul_web/services/gpx_service.dart';
import 'package:car_soul_web/services/tow_charge_alerts.dart';
import 'package:car_soul_web/utils/hub_chat_intent.dart';
import 'package:car_soul_web/utils/service_component_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('3.34 tow/charge alerts', () {
    test('rawTow + streak confirms alert', () async {
      expect(
        TowChargeAlerts.rawTowConditions(
          speedKmh: 12,
          ignitionOn: false,
          voltageV: 11.8,
        ),
        isTrue,
      );
      expect(
        TowChargeAlerts.rawTowConditions(
          speedKmh: 12,
          ignitionOn: true,
          voltageV: 11.8,
        ),
        isFalse,
      );
      expect(
        await TowChargeAlerts.updateTowCandidate(
          carId: 1,
          rawTowConditions: true,
        ),
        isFalse,
      );
      // Сбросить debounce тика (как разные опросы >15с).
      final sp = await SharedPreferences.getInstance();
      await sp.remove(TowChargeAlerts.towTickKey(1));
      expect(
        await TowChargeAlerts.updateTowCandidate(
          carId: 1,
          rawTowConditions: true,
        ),
        isTrue,
      );
      expect(await TowChargeAlerts.isTowAlertFresh(1), isTrue);
      final msg = TowChargeAlerts.ambiguousMotionLowVoltageMessage(voltage: 11.9);
      expect(msg.toLowerCase(), contains('напряжение'));
      final motion = File('lib/services/car_telemetry_motion.dart').readAsStringSync();
      expect(motion, contains('TowChargeAlerts.evaluateAfterIngest'));
    });
  });

  group('3.35 hub chat intents', () {
    test('detects economy/parking/sto/map', () {
      expect(detectHubChatIntent('запиши расход'), HubChatIntent.economy);
      expect(detectHubChatIntent('парковка рядом'), HubChatIntent.parking);
      expect(detectHubChatIntent('ближайшее сто'), HubChatIntent.sto);
      expect(detectHubChatIntent('поеду домой'), HubChatIntent.mapHome);
      expect(detectHubChatIntent('на работу'), HubChatIntent.mapWork);
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('detectHubChatIntent'));
      expect(hub, contains('_openHubIntent'));
    });
  });

  group('3.36 GPX import/export', () {
    test('parse and build round-trip', () {
      final xml = GpxService.buildXml(
        title: 'Тест',
        points: [
          (lat: 55.75, lon: 37.61),
          (lat: 55.76, lon: 37.62),
          (lat: 55.77, lon: 37.63),
        ],
      );
      final parsed = GpxService.parseBytes(utf8.encode(xml));
      expect(parsed, isNotNull);
      expect(parsed!.points.length, 3);
      expect(parsed.title, 'Тест');
      final routes = File('lib/screens/routes_screen.dart').readAsStringSync();
      expect(routes, contains('_importGpx'));
      expect(routes, contains('_exportGpx'));
    });
  });

  group('3.37 service component map', () {
    test('guessId from repair titles', () {
      expect(ServiceComponentMap.guessId('Замена масла двигателя'), 'oil');
      expect(ServiceComponentMap.guessId('Колодки передние'), 'brakes_front');
      expect(ServiceComponentMap.guessId('Свечи NGK'), 'spark_plugs');
      final repairs = File('lib/screens/repairs_screen.dart').readAsStringSync();
      expect(repairs, contains('ServiceComponentMap'));
      expect(repairs, contains('RepairComponentUpdateService'));
      final upd =
          File('lib/services/repair_component_update_service.dart').readAsStringSync();
      expect(upd, contains('saveComponentDates'));
    });
  });

  group('3.38 parking/toll actionable', () {
    test('screens wire CTAs', () {
      final parking = File('lib/screens/parking_screen.dart').readAsStringSync();
      expect(parking, contains('NearestParkingScreen'));
      expect(parking, contains('EconomyScreen'));
      final toll = File('lib/screens/toll_roads_screen.dart').readAsStringSync();
      expect(toll, contains('EconomyScreen'));
      expect(toll, contains('Открыть в картах'));
    });
  });

  group('3.39 economy ₽/km', () {
    test('economy header uses VirtualOdometer', () {
      final src = File('lib/screens/economy_screen.dart').readAsStringSync();
      expect(src, contains('VirtualOdometerService'));
      expect(src, contains('_mileageLine'));
      expect(src, isNot(contains('Пробег: — · стоимость км: —')));
    });
  });

  group('3.40 bond tow/battery mood', () {
    test('bond service wires TowChargeAlerts', () {
      final src = File('lib/services/car_bond_service.dart').readAsStringSync();
      expect(src, contains('TowChargeAlerts.isTowAlertFresh'));
      expect(src, contains('towAlertActive'));
      expect(src, contains('Мне нужна помощь'));
    });
  });
}
