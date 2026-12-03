import 'dart:io';

import 'package:car_soul_web/api_client.dart';
import 'package:car_soul_web/screens/economy_insurance_deals_screen.dart';
import 'package:car_soul_web/screens/kasko_request_screen.dart';
import 'package:car_soul_web/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const androidKaskoBodyKeys = <String>[
    'full_name',
    'phone',
    'email',
    'city',
    'owner_region',
    'plate',
    'brand',
    'model',
    'year',
    'vin',
    'mileage_km',
    'horsepower',
    'vehicle_value_rub',
    'client_type',
    'org_inn',
    'policyholder_name',
    'drivers_info',
    'previous_kasko_insurer',
    'credit_info',
    'purpose',
    'coverage',
    'franchise',
    'comment',
    'car_id',
    'app_version',
  ];

  test('ApiClient.sendKaskoRequest mirrors Android POST and body keys', () {
    expect(ApiClient().sendKaskoRequest, isA<Function>());
    final src = File('lib/api_client.dart').readAsStringSync();
    expect(src, contains("post('/support/kasko-request'"));
    for (final key in androidKaskoBodyKeys) {
      expect(src, contains("'$key'"), reason: 'body key $key');
    }
  });

  test('success UI strings in kasko_request_screen (Android parity)', () {
    final src =
        File('lib/screens/kasko_request_screen.dart').readAsStringSync();
    expect(src, contains('Заявка отправлена'));
    expect(src, contains('CS-KASKO-'));
    expect(src, contains('Расчёт придёт на:'));
    expect(src, contains('Готово'));
    expect(src, contains('Polis Online'));
    expect(src.contains('Оплатить'), isFalse);
  });

  testWidgets('KaskoRequestScreen shows Android labels (not Polis calc)',
      (tester) async {
    final session = Session()
      ..ready = true
      ..me = {
        'email': 'user@carsoul.ru',
        'full_name': 'Иван Иванов',
        'phone': '+79001112233',
      }
      ..selectedCar = {
        'id': 7,
        'brand': 'Kia',
        'model': 'Rio',
        'year': 2018,
        'license_plate': 'А123АА777',
      };
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: MaterialApp(
          home: KaskoRequestScreen(
            car: Map<String, dynamic>.from(session.selectedCar!),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Заявка на КАСКО'), findsOneWidget);
    expect(find.text('Персональный расчёт КАСКО'), findsOneWidget);
    expect(find.text('ФИО контакта'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Email для расчёта'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Email для расчёта'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Отправить заявку на расчёт'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Отправить заявку на расчёт'), findsOneWidget);
  });

  testWidgets('deals hub opens KaskoRequestScreen', (tester) async {
    final session = Session()
      ..ready = true
      ..selectedCar = {
        'id': 7,
        'brand': 'Kia',
        'model': 'Rio',
        'license_plate': 'А123АА777',
      };
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: MaterialApp(
          home: EconomyInsuranceDealsScreen(
            car: Map<String, dynamic>.from(session.selectedCar!),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('КАСКО'), findsOneWidget);
    await tester.tap(find.text('КАСКО'));
    await tester.pumpAndSettle();
    expect(find.text('Заявка на КАСКО'), findsOneWidget);
  });

  test('form validators mirror Android required messages', () {
    final src =
        File('lib/screens/kasko_request_screen.dart').readAsStringSync();
    expect(src, contains("'Укажите ФИО'"));
    expect(src, contains("'Укажите страхователя'"));
    expect(src, contains("'Укажите телефон'"));
    expect(src, contains("'Укажите корректный email'"));
    expect(src, contains("'Укажите регион'"));
    expect(src, contains("'Укажите ИНН'"));
  });
}