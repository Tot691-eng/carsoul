import 'package:car_soul_flutter/navigation/destination_history_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('remember dedups by label and bumps to top', () async {
    final prefs = await SharedPreferences.getInstance();
    const email = 'owner@carsoul.test';

    await DestinationHistoryStore.remember(
      prefs: prefs,
      userEmail: email,
      label: 'Дом',
      lat: 55.75,
      lon: 37.62,
    );
    await DestinationHistoryStore.remember(
      prefs: prefs,
      userEmail: email,
      label: 'Работа',
      lat: 55.76,
      lon: 37.63,
    );
    await DestinationHistoryStore.remember(
      prefs: prefs,
      userEmail: email,
      label: 'Дом',
      lat: 55.75,
      lon: 37.62,
    );

    final list = await DestinationHistoryStore.load(
      prefs: prefs,
      userEmail: email,
    );
    expect(list.length, 2);
    expect(list.first.label, 'Дом');
    expect(list[1].label, 'Работа');
  });

  test('clear removes history for user', () async {
    final prefs = await SharedPreferences.getInstance();
    const email = 'owner@carsoul.test';
    await DestinationHistoryStore.remember(
      prefs: prefs,
      userEmail: email,
      label: 'АЗС',
      lat: 55.7,
      lon: 37.6,
    );
    await DestinationHistoryStore.clear(prefs: prefs, userEmail: email);
    final list = await DestinationHistoryStore.load(
      prefs: prefs,
      userEmail: email,
    );
    expect(list, isEmpty);
  });

  test('history is scoped per user email', () async {
    final prefs = await SharedPreferences.getInstance();
    await DestinationHistoryStore.remember(
      prefs: prefs,
      userEmail: 'a@test',
      label: 'A',
      lat: 1,
      lon: 1,
    );
    await DestinationHistoryStore.remember(
      prefs: prefs,
      userEmail: 'b@test',
      label: 'B',
      lat: 2,
      lon: 2,
    );
    final a = await DestinationHistoryStore.load(
      prefs: prefs,
      userEmail: 'a@test',
    );
    final b = await DestinationHistoryStore.load(
      prefs: prefs,
      userEmail: 'b@test',
    );
    expect(a.single.label, 'A');
    expect(b.single.label, 'B');
  });
}
