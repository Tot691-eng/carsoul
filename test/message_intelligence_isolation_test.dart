import 'dart:convert';

import 'package:car_soul_flutter/models/car.dart';
import 'package:car_soul_flutter/services/car_living_context_service.dart';
import 'package:car_soul_flutter/services/car_weather_engagement_service.dart';
import 'package:car_soul_flutter/utils/constants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Car _car() {
  return Car(
    id: 42,
    nickname: 'Птичка',
    brand: 'Jeep',
    model: 'X',
    licensePlate: '',
    vin: '',
    color: '',
    currentMileage: 12000,
    initialOdometer: 1000,
    oilChangeInterval: 10000,
    maintenanceInterval: 15000,
    deviceId: '',
    phoneNumber: '',
  );
}

Map<String, Object> _prefsWithSpendAndIce() {
  final now = DateTime.now();
  final ds =
      '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
  final cat = AppConstants.expenseCategoryIds.first;
  return {
    'car_42_weather_snapshot': jsonEncode({
      'fetched_at': now.toIso8601String(),
      'weather_code': 67,
      'icon_key': 'ice_rain',
      'temperature_c': -1,
      'wind_kmh': 10,
      'snowfall_cm': 0,
    }),
    'car_42_widget_km_to_service': '800',
    '${AppConstants.expensesPrefix}42_$cat': [
      jsonEncode({'date': ds, 'amountRub': 7500, 'note': 'тест'}),
    ],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('compactLine empty allow never mentions spend or service', () async {
    SharedPreferences.setMockInitialValues(_prefsWithSpendAndIce());
    final prefs = await SharedPreferences.getInstance();
    final line = await CarLivingContextService.compactLine(
      car: _car(),
      prefs: prefs,
      allow: const {},
    );
    expect(line, isNull);
  });

  test('compactLine spend allow includes weekly expenses', () async {
    SharedPreferences.setMockInitialValues(_prefsWithSpendAndIce());
    final prefs = await SharedPreferences.getInstance();
    final line = await CarLivingContextService.compactLine(
      car: _car(),
      prefs: prefs,
      allow: const {LivingContextHint.spend7d},
    );
    expect(line, isNotNull);
    expect(line!, contains('расход'));
    expect(line, contains('7500'));
    expect(line, isNot(contains('ТО')));
  });

  test('weather ice alert has no expense or service appendix', () async {
    SharedPreferences.setMockInitialValues(_prefsWithSpendAndIce());
    final prefs = await SharedPreferences.getInstance();
    final peek = await CarWeatherEngagementService.peekWeatherAlert(
      car: _car(),
      prefs: prefs,
    );
    expect(peek, isNotNull);
    final text = peek!.message.text;
    expect(text.toLowerCase(), anyOf(contains('голол'), contains('ледян')));
    expect(text, isNot(contains('расход')));
    expect(text, isNot(contains('7500')));
    expect(text, isNot(contains('ТО')));
  });
}
