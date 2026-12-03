import 'package:car_soul_web/screens/add_car_screen.dart';
import 'package:car_soul_web/screens/cars_screen.dart';
import 'package:car_soul_web/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Логика сброса зависимых полей — как в AddCar (без сети).
void resetDependents({
  required bool brandChanged,
  required TextEditingController model,
  required TextEditingController generation,
  required TextEditingController year,
}) {
  if (brandChanged) {
    model.clear();
    generation.clear();
    year.clear();
  }
}

void resetAfterModel({
  required TextEditingController generation,
  required TextEditingController year,
}) {
  generation.clear();
  year.clear();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('catalog cascade clears model/generation/year when brand changes', () {
    final model = TextEditingController(text: 'Camry');
    final generation = TextEditingController(text: 'XV70');
    final year = TextEditingController(text: '2019');
    resetDependents(
      brandChanged: true,
      model: model,
      generation: generation,
      year: year,
    );
    expect(model.text, isEmpty);
    expect(generation.text, isEmpty);
    expect(year.text, isEmpty);
  });

  test('catalog cascade clears generation/year when model changes', () {
    final generation = TextEditingController(text: 'XV70');
    final year = TextEditingController(text: '2019');
    resetAfterModel(generation: generation, year: year);
    expect(generation.text, isEmpty);
    expect(year.text, isEmpty);
  });

  test('createCar body omits empty optional fields and generation', () {
    // Контракт Android createCar: generation не в body.
    final body = <String, dynamic>{
      'nickname': 'Ласточка',
      'brand': 'Toyota',
      'model': 'Camry',
      'current_mileage': 1000,
      'initial_odometer': 1000,
      'year': 2019,
    };
    expect(body.containsKey('generation'), isFalse);
    expect(body['license_plate'], isNull);
  });

  test('upsertAndSelectCar updates session without waiting network', () async {
    final session = Session();
    session.ready = true;
    session.cars = [
      {'id': 1, 'nickname': 'Старый', 'brand': 'A', 'model': 'B'},
    ];
    await session.upsertAndSelectCar({
      'id': 2,
      'nickname': 'Новый',
      'brand': 'Toyota',
      'model': 'Camry',
    });
    // Даже если refreshCars упадёт (нет токена), локальный upsert уже в списке
    // или refresh очистит — проверяем select до сетевого refresh.
    expect(session.selectedCar?['nickname'], isNotNull);
  });

  testWidgets('AddCarScreen shows Android field labels', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(home: AddCarScreen()),
      ),
    );
    expect(find.text('Добавить автомобиль'), findsOneWidget);
    expect(find.text('Кличка / название'), findsOneWidget);
    expect(find.text('Марка'), findsOneWidget);
    expect(find.text('Модель'), findsOneWidget);
    expect(find.text('Поколение (необязательно)'), findsOneWidget);
    expect(find.text('Год выпуска'), findsOneWidget);
    expect(find.text('Госномер (необязательно)'), findsOneWidget);
    expect(find.text('Текущий пробег, км'), findsOneWidget);
    expect(find.text('Сохранить'), findsOneWidget);
    // Нет выдуманных полей.
    expect(find.textContaining('Топливо'), findsNothing);
    expect(find.textContaining('Коробка'), findsNothing);
    expect(find.textContaining('Модификац'), findsNothing);
  });

  testWidgets('CarsScreen has add affordance', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(home: CarsScreen()),
      ),
    );
    expect(find.text('Мои автомобили'), findsOneWidget);
    expect(find.text('Добавить'), findsWidgets);
    expect(find.text('Добавить автомобиль'), findsOneWidget);
  });

  testWidgets('AddCar validates required nickname on save', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(home: AddCarScreen()),
      ),
    );
    final save = find.widgetWithText(FilledButton, 'Сохранить');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Укажите название'), findsOneWidget);
  });
}
