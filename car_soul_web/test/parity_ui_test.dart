import 'package:car_soul_web/main.dart';
import 'package:car_soul_web/screens/login_screen.dart';
import 'package:car_soul_web/session.dart';
import 'package:car_soul_web/ui/car_name_hint.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test('accusative hint for female nicknames', () {
    expect(carNameAccusativeHint('Ласточка'), 'Спроси Ласточку...');
    expect(carNameAccusativeHint('Малыш'), 'Спроси Малыш...');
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
    final session = Session()..ready = true;
    await tester.pumpWidget(CarSoulWebApp(session: session));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('Войти'), findsOneWidget);
  });
}
