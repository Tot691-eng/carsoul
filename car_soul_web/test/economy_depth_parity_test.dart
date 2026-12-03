import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('NearbyPoiService prefers HTTPS maps on Web', () {
    final src =
        File('lib/services/nearby_poi_service.dart').readAsStringSync();
    expect(src, contains('NearbyPoiService'));
    expect(src, contains('https://yandex.ru/maps'));
    expect(src, isNot(contains('yandexnavi://')));
  });

  test('Economy save sheet opens fuel and savings screens', () {
    final src = File('lib/screens/economy_save_sheet.dart').readAsStringSync();
    expect(src, contains('EconomyFuelDealsScreen'));
    expect(src, contains('EconomySavingsScreen'));
    expect(src, contains('showEconomyFuelDeals'));
    expect(src, contains('showEconomySavings'));
    expect(src, isNot(contains('Открой Карту и найди АЗС рядом')));
  });

  test('Parking and toll stub screens exist', () {
    expect(
      File('lib/screens/parking_screen.dart').readAsStringSync(),
      contains('Оплата парковки'),
    );
    expect(
      File('lib/screens/toll_roads_screen.dart').readAsStringSync(),
      contains('Платные дороги'),
    );
    final economy =
        File('lib/screens/economy_screen.dart').readAsStringSync();
    expect(economy, contains('ParkingScreen'));
    expect(economy, contains('TollRoadsScreen'));
  });

  test('Feature flags for economy satellites', () {
    final src = File('lib/utils/feature_flags.dart').readAsStringSync();
    expect(src, contains('showEconomyFuelDeals'));
    expect(src, contains('showEconomySavings'));
  });
}
