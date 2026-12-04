import 'package:car_soul_web/api_client.dart';
import 'package:car_soul_web/local_store.dart';
import 'package:car_soul_web/main.dart';
import 'package:car_soul_web/screens/login_screen.dart';
import 'package:car_soul_web/session.dart';
import 'package:car_soul_web/theme_controller.dart';
import 'package:car_soul_web/ui/car_name_hint.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('accusative hint for female nicknames', () {
    expect(carNameAccusativeHint('Ласточка'), 'Спроси Ласточку...');
    expect(carNameAccusativeHint('Малыш'), 'Спроси Малыш...');
  });

  test('parseTrackItems keeps order and drops bad points', () {
    final pts = ApiClient.parseTrackItems([
      {'latitude': 55.75, 'longitude': 37.61, 'timestamp': '2026-01-01T10:00:00Z'},
      {'latitude': null, 'longitude': 37.62},
      {'lat': 55.76, 'lon': 37.63, 'timestamp': '2026-01-01T10:05:00Z'},
      {'latitude': 200, 'longitude': 37.64},
    ]);
    expect(pts.length, 2);
    expect(pts.first.lat, 55.75);
    expect(pts.last.lon, 37.63);
  });

  testWidgets('login shows Android labels', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    expect(find.text('Войти'), findsOneWidget);
    expect(find.text('Забыли пароль?'), findsOneWidget);
    expect(find.text('Создать аккаунт Free'), findsOneWidget);
    expect(find.text('Цифровая личность твоего автомобиля'), findsOneWidget);
  });

  testWidgets('app boots to login when logged out', (tester) async {
    SharedPreferences.setMockInitialValues({
      LocalStore.appIntroCompletedKey: true,
    });
    final session = Session()..ready = true;
    await tester.pumpWidget(
      CarSoulWebApp(session: session, theme: ThemeController()),
    );
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('Войти'), findsOneWidget);
  });
}
