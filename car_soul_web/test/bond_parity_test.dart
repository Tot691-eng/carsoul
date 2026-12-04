import 'dart:io';

import 'package:car_soul_web/services/car_bond_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('empty car → Искра / score 0', () async {
    final snap = await CarBondService.load(carId: 0, car: null);
    expect(snap.score, 0);
    expect(snap.rank.title, 'Искра');
    expect(snap.label, 'Связь —');
  });

  test('pairing + chat raises score and unlocks chat badge', () async {
    const carId = 42;
    await CarBondService.touchOpened(carId);
    await CarBondService.recordUserChat(carId);
    final snap = await CarBondService.load(
      carId: carId,
      car: {
        'id': carId,
        'created_at': DateTime.now()
            .subtract(const Duration(days: 10))
            .toIso8601String(),
        'mileage': 1200,
        'initial_odometer': 1000,
      },
    );
    expect(snap.daysTogether, greaterThanOrEqualTo(10));
    expect(snap.kmTogether, greaterThanOrEqualTo(200));
    expect(snap.score, greaterThanOrEqualTo(40));
    expect(snap.userChats, 1);
    expect(
      snap.badges.any((b) => b.key == 'chat_1' && b.unlocked),
      isTrue,
    );
    expect(
      snap.badges.any((b) => b.key == 'days_7' && b.unlocked),
      isTrue,
    );
  });

  test('AchievementsScreen uses local bond, not server stub', () {
    final text = File('lib/screens/achievements_screen.dart').readAsStringSync();
    expect(text, contains('CarBondService'));
    expect(text, isNot(contains('подтянутся с сервера')));
    expect(text, contains('Server bond sync — LIMIT'));
  });
}
