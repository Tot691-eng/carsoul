import 'dart:convert';

import 'package:car_soul_web/models/polis_osago_offer.dart';
import 'package:car_soul_web/screens/economy_insurance_deals_screen.dart';
import 'package:car_soul_web/screens/osago_calculator_screen.dart';
import 'package:car_soul_web/services/osago_calculation_job_service.dart';
import 'package:car_soul_web/services/osago_form_draft_store.dart';
import 'package:car_soul_web/session.dart';
import 'package:car_soul_web/utils/feature_flags.dart';
import 'package:car_soul_web/utils/polis_plate.dart';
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

  test('draft key is osago_form_draft_v1_\$carId', () async {
    const carId = 42;
    await OsagoFormDraftStore.save(
      carId,
      OsagoFormDraft(
        email: 'a@b.c',
        phone: '+79001112233',
        markName: 'Kia',
        modelName: 'Rio',
        vin: 'XWE12345678901234',
        carYear: '2018',
        horsePower: '123',
        policyDate: '05.12.2026',
        lastName: 'Иванов',
        firstName: 'Иван',
        middleName: 'Иванович',
        birthday: '01.01.1990',
        address: 'Москва',
        passportSerial: '1234',
        passportNumber: '567890',
        passportDate: '01.01.2015',
        licenseSerial: '',
        licenseNumber: '',
        experienceDate: '',
        licenseDate: '',
        drivers: const [],
        savedAt: DateTime.utc(2026, 12, 3),
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('osago_form_draft_v1_42'), isTrue);
    final loaded = await OsagoFormDraftStore.load(42);
    expect(loaded, isNotNull);
    expect(loaded!.email, 'a@b.c');
    expect(loaded.markName, 'Kia');
    await OsagoFormDraftStore.clear(42);
    expect(prefs.containsKey('osago_form_draft_v1_42'), isFalse);
  });

  test('drafts for different cars stay isolated', () async {
    Future<void> save(int id, String email) {
      return OsagoFormDraftStore.save(
        id,
        OsagoFormDraft(
          email: email,
          phone: '',
          markName: '',
          modelName: '',
          vin: '',
          carYear: '',
          horsePower: '',
          policyDate: '',
          lastName: '',
          firstName: '',
          middleName: '',
          birthday: '',
          address: '',
          passportSerial: '',
          passportNumber: '',
          passportDate: '',
          licenseSerial: '',
          licenseNumber: '',
          experienceDate: '',
          licenseDate: '',
          drivers: const [],
          savedAt: DateTime.utc(2026, 12, 3),
        ),
      );
    }

    await save(1, 'one@car.ru');
    await save(2, 'two@car.ru');
    expect((await OsagoFormDraftStore.load(1))!.email, 'one@car.ru');
    expect((await OsagoFormDraftStore.load(2))!.email, 'two@car.ru');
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

  test('polis plate normalize keeps Russian letters set', () {
    expect(PolisPlate.normalize('а123вс777'), 'А123ВС777');
  });

  testWidgets('KBM card hidden without preview_whitelist', (tester) async {
    final session = Session()
      ..ready = true
      ..me = {'preview_whitelist': false}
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
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Text(
                  FeatureFlags.showKbmCheck(context) ? 'kbm-on' : 'kbm-off',
                ),
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('kbm-off'), findsOneWidget);
  });

  testWidgets('EconomyInsuranceDealsScreen opens with car map', (tester) async {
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
    expect(find.text('Выгодные страховки'), findsOneWidget);
    expect(find.text('ОСАГО'), findsOneWidget);
    expect(find.text('КАСКО'), findsOneWidget);
  });

  testWidgets('done job on deals hub shows entry — offers on separate screen',
      (tester) async {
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
    // Offers list is on OsagoOffersScreen (3.5.2), not on deals hub itself:
    expect(find.text('Ингосстрах'), findsNothing);
    expect(find.text('ВСК'), findsNothing);
    expect(find.text('Предложения ОСАГО'), findsNothing);
  });

  testWidgets('OsagoCalculatorScreen title and consent present', (tester) async {
    final session = Session()
      ..ready = true
      ..me = {'email': 'user@carsoul.ru'}
      ..cars = [
        {
          'id': 7,
          'brand': 'Kia',
          'model': 'Rio',
          'year': 2018,
          'license_plate': 'А123АА777',
        },
      ]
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
          home: OsagoCalculatorScreen(
            car: Map<String, dynamic>.from(session.selectedCar!),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Расчёт ОСАГО'), findsOneWidget);
    expect(find.text('Рассчитать ОСАГО'), findsOneWidget);
  });

  test('restore done job from osago_bg_job_v1 after restart', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'osago_bg_job_v1',
      jsonEncode({
        'phase': 'done',
        'draftHash': 'draftHashABCDEF',
        'carId': 7,
        'carLabel': 'Kia Rio',
        'notice': '',
        'progress': 'Готово: 1 ответов',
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
    final job = OsagoCalculationJobService.instance;
    expect(job.phase, OsagoJobPhase.done);
    expect(job.hasReusableOffersForCar(7), isTrue);
    expect(job.offers.single.isSelectable, isTrue);
  });

  test('restore running without draftHash marks interrupted (no fake worker)',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'osago_bg_job_v1',
      jsonEncode({
        'phase': 'running',
        'draftHash': '',
        'carId': 7,
        'carLabel': 'Kia Rio',
        'progress': 'Создаём черновик…',
        'formData': {'email': 'a@b.c'},
      }),
    );

    await OsagoCalculationJobService.instance.restore();
    final job = OsagoCalculationJobService.instance;
    expect(job.phase, OsagoJobPhase.error);
    expect(job.error, contains('прерван'));
    expect(job.formData?['email'], 'a@b.c');
  });

  test('restore running with draftHash resumes poll phase', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'osago_bg_job_v1',
      jsonEncode({
        'phase': 'running',
        'draftHash': 'draftHashABCDEF',
        'carId': 7,
        'carLabel': 'Kia Rio',
        'progress': 'ждём',
      }),
    );

    // Без живого Polis poll уйдёт в error — важно, что hash принят и API bind возможен.
    await OsagoCalculationJobService.instance.restore(api: Session().api);
    final job = OsagoCalculationJobService.instance;
    expect(job.draftHash, 'draftHashABCDEF');
    expect(
      job.phase == OsagoJobPhase.running || job.phase == OsagoJobPhase.error,
      isTrue,
    );
  });
}
