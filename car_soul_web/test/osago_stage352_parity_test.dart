import 'dart:convert';

import 'package:car_soul_web/models/polis_osago_offer.dart';
import 'package:car_soul_web/screens/economy_insurance_deals_screen.dart';
import 'package:car_soul_web/screens/osago_offers_screen.dart';
import 'package:car_soul_web/services/osago_calculation_job_service.dart';
import 'package:car_soul_web/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await OsagoCalculationJobService.instance.clear();
  });

  tearDown(() async {
    await OsagoCalculationJobService.instance.clear();
  });

  test('selectable offer floor is 1200 rub', () {
    expect(PolisOsagoOffer.minOsagoPremiumRub, 1200);
    final low = PolisOsagoOffer(
      insuranceCode: 'ingos',
      name: 'Ингосстрах',
      price: 1199,
      isSuccess: true,
    );
    final ok = PolisOsagoOffer(
      insuranceCode: 'ingos',
      name: 'Ингосстрах',
      price: 1200,
      isSuccess: true,
    );
    expect(low.isSelectable, isFalse);
    expect(ok.isSelectable, isTrue);
  });

  testWidgets('OsagoOffersScreen lists insurer names for selectable offers',
      (tester) async {
  final car = {
      'id': 7,
      'brand': 'Kia',
      'model': 'Rio',
    };
    final offers = [
      PolisOsagoOffer(
        insuranceCode: 'ingos',
        name: 'Ингосстрах',
        price: 5500,
        isSuccess: true,
      ),
      PolisOsagoOffer(
        insuranceCode: 'vsk',
        name: 'ВСК',
        price: 4800,
        isSuccess: true,
      ),
      PolisOsagoOffer(
        insuranceCode: 'bad',
        name: 'Низкая',
        price: 500,
        isSuccess: true,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: OsagoOffersScreen(
          car: car,
          draftHash: 'draftHashABCDEF',
          offers: offers,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Предложения ОСАГО'), findsOneWidget);
    expect(find.text('Ингосстрах'), findsOneWidget);
    expect(find.text('ВСК'), findsOneWidget);
    // Below 1200 ₽ — only in «Без расчёта», not selectable via tap for pay bar.
    expect(find.text('Низкая'), findsOneWidget);
    await tester.tap(find.text('Ингосстрах'));
    await tester.pump();
    expect(find.text('Перейти к оплате'), findsOneWidget);
    await tester.tap(find.text('ВСК'));
    await tester.pump();
    expect(find.textContaining('ВСК'), findsWidgets);
  });

  testWidgets('deals hub banner navigates to OsagoOffersScreen', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'osago_bg_job_v1',
      jsonEncode({
        'phase': 'done',
        'draftHash': 'draftHashABCDEF',
        'carId': 7,
        'carLabel': 'Kia Rio',
        'completedAt': DateTime.now().toIso8601String(),
        'offers': [
          {
            'polis_online_code': 'ingos',
            'name': 'Ингосстрах',
            'price': 5500,
            'isSuccess': true,
          },
        ],
      }),
    );
    await OsagoCalculationJobService.instance.restore();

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
    expect(find.textContaining('Есть готовый расчёт ОСАГО'), findsOneWidget);
    expect(find.textContaining('открыть список'), findsOneWidget);
    await tester.tap(find.textContaining('Есть готовый расчёт ОСАГО'));
    await tester.pumpAndSettle();
    expect(find.text('Предложения ОСАГО'), findsOneWidget);
    expect(find.text('Ингосстрах'), findsOneWidget);
  });

  test('payment session survives prefs restore without new calculation', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'osago_bg_job_v1',
      jsonEncode({
        'phase': 'done',
        'draftHash': 'draftHashABCDEF',
        'carId': 7,
        'completedAt': DateTime.now().toIso8601String(),
        'selectedInsurance': 'ingos',
        'selectedName': 'Ингосстрах',
        'selectedPriceLabel': '5500 ₽',
        'boundInsurance': 'ingos',
        'lastPaymentLink': 'https://pay.example/osago',
        'paymentOpened': true,
        'offers': [
          {
            'polis_online_code': 'ingos',
            'name': 'Ингосстрах',
            'price': 5500,
            'isSuccess': true,
          },
        ],
      }),
    );
    await OsagoCalculationJobService.instance.restore();
    final job = OsagoCalculationJobService.instance;
    expect(job.phase, OsagoJobPhase.done);
    expect(job.selectedInsurance, 'ingos');
    expect(job.lastPaymentLink, 'https://pay.example/osago');
    expect(job.paymentOpened, isTrue);
    expect(job.hasReusableOffersForCar(7), isTrue);
  });

  testWidgets('offers screen hydrates selected insurer after restore',
      (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'osago_bg_job_v1',
      jsonEncode({
        'phase': 'done',
        'draftHash': 'draftHashABCDEF',
        'carId': 7,
        'completedAt': DateTime.now().toIso8601String(),
        'selectedInsurance': 'vsk',
        'selectedName': 'ВСК',
        'selectedPriceLabel': '4800 ₽',
        'paymentOpened': false,
        'offers': [
          {
            'polis_online_code': 'ingos',
            'name': 'Ингосстрах',
            'price': 5500,
            'isSuccess': true,
          },
          {
            'polis_online_code': 'vsk',
            'name': 'ВСК',
            'price': 4800,
            'isSuccess': true,
          },
        ],
      }),
    );
    await OsagoCalculationJobService.instance.restore();

    await tester.pumpWidget(
      MaterialApp(
        home: OsagoOffersScreen(
          car: {'id': 7, 'brand': 'Kia', 'model': 'Rio'},
          draftHash: 'draftHashABCDEF',
          offers: List<PolisOsagoOffer>.from(
            OsagoCalculationJobService.instance.offers,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Перейти к оплате'), findsOneWidget);
    expect(find.textContaining('ВСК'), findsWidgets);
    expect(find.text('4800 ₽'), findsWidgets);
  });
}