import 'dart:convert';

import 'package:car_soul_flutter/models/car.dart';
import 'package:car_soul_flutter/models/chat_message.dart';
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

  test('overdue notice is not re-sent every day with a new km figure', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(
      ServiceDueNotices.shouldNotifyOverdue(
        prefs,
        carId: 7,
        componentId: 'oil',
        overdueKm: 3000,
      ),
      isTrue,
    );
    await ServiceDueNotices.markNotifiedOverdue(
      prefs,
      carId: 7,
      componentId: 'oil',
      overdueKm: 3000,
    );
    expect(
      ServiceDueNotices.shouldNotifyOverdue(
        prefs,
        carId: 7,
        componentId: 'oil',
        overdueKm: 3100,
      ),
      isFalse,
      reason: 'small km bump must not create another chat bubble',
    );
    expect(
      ServiceDueNotices.shouldNotifyOverdue(
        prefs,
        carId: 7,
        componentId: 'oil',
        overdueKm: 3000 + ServiceDueNotices.escalateEveryOverdueKm,
      ),
      isTrue,
      reason: 'large escalation is allowed',
    );
  });

  test('legacy daily date key does not re-open the oil spam', () async {
    SharedPreferences.setMockInitialValues({
      'car_7_proactive_service_notice_oil_date': '2026-12-12',
    });
    final prefs = await SharedPreferences.getInstance();
    expect(
      ServiceDueNotices.shouldNotifyOverdue(
        prefs,
        carId: 7,
        componentId: 'oil',
        overdueKm: 4200,
      ),
      isFalse,
    );
  });

  test('collapseOverdueReminders keeps only the latest oil warning', () {
    final older = ChatMessage.ai(
      'Нам пора менять масло двигателя, перепробег уже составляет 3000 километров.',
      emotion: ChatMessageEmotion.warning,
      actionType: 'open_service',
    );
    final newer = ChatMessage.ai(
      'Нам пора менять масло двигателя, перепробег уже составляет 4500 километров.',
      emotion: ChatMessageEmotion.warning,
      actionType: 'open_service',
      eventKey: ServiceDueNotices.eventKeyFor('oil'),
    );
    final other = ChatMessage.ai('Сегодня спокойный день.');
    final out = ServiceDueNotices.collapseOverdueReminders([
      older,
      other,
      newer,
    ]);
    expect(out.length, 2);
    expect(out.any((m) => m.text.contains('3000')), isFalse);
    expect(out.any((m) => m.text.contains('4500')), isTrue);
    expect(out.any((m) => m.text.contains('спокойный')), isTrue);
  });
}
