import 'dart:convert';

import 'package:car_soul_flutter/models/car.dart';
import 'package:car_soul_flutter/services/service_due_notices.dart';
import 'package:car_soul_flutter/utils/constants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Car _ptichka({int mileage = 15000, int initial = 1000}) {
  return Car(
    id: 7,
    nickname: 'Птичка',
    brand: 'Jeep',
    model: 'X',
    licensePlate: '',
    vin: '',
    color: '',
    currentMileage: mileage,
    initialOdometer: initial,
    oilChangeInterval: 10000,
    maintenanceInterval: 15000,
    deviceId: '',
    phoneNumber: '',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('oil overdue from tracker install is a visible warning', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final notices = ServiceDueNotices.collect(
      car: _ptichka(),
      prefs: prefs,
      mileage: 15000,
    );
    final oil = notices.where((n) => n.componentId == 'oil').toList();
    expect(oil, isNotEmpty);
    expect(oil.first.estimated, isTrue);
    expect(oil.first.overdueKm, 4000);
    expect(ServiceDueNotices.stripLine([oil.first]), contains('перепробег'));
    expect(oil.first.spoken, contains('установки трекера'));
  });

  test('recorded oil change is not treated as an estimate', () async {
    SharedPreferences.setMockInitialValues({
      'car_7_${AppConstants.componentMileageSuffix}':
          jsonEncode({'oil': 2000}),
    });
    final prefs = await SharedPreferences.getInstance();
    final notices = ServiceDueNotices.collect(
      car: _ptichka(mileage: 15000, initial: 1000),
      prefs: prefs,
      mileage: 15000,
    );
    final oil = notices.firstWhere((n) => n.componentId == 'oil');
    expect(oil.estimated, isFalse);
    expect(oil.overdueKm, 3000);
    expect(oil.spoken, contains('3000 километров'));
  });

  test('disabled component is not a warning', () async {
    SharedPreferences.setMockInitialValues({
      'car_7_${AppConstants.componentMileageSuffix}':
          jsonEncode({'oil': 0}),
      'car_7_${AppConstants.componentTrackingDisabledSuffix}':
          jsonEncode({'oil': true}),
    });
    final prefs = await SharedPreferences.getInstance();
    final notices = ServiceDueNotices.collect(
      car: _ptichka(mileage: 20000, initial: 0),
      prefs: prefs,
      mileage: 20000,
    );
    expect(notices.where((n) => n.componentId == 'oil'), isEmpty);
  });
}
