import 'dart:io';

import 'package:car_soul_web/local_store.dart';
import 'package:car_soul_web/screens/app_intro_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('intro prefs key matches Android', () {
    expect(LocalStore.appIntroCompletedKey, 'app_intro_completed_v1');
  });

  testWidgets('AppIntroScreen shows three slide titles and Начать', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var finished = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AppIntroScreen(onFinished: () => finished = true),
      ),
    );
    expect(find.text('Диалог с машиной'), findsOneWidget);
    expect(find.text('Далее'), findsOneWidget);

    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();
    expect(find.text('Карта, трек, сервис'), findsOneWidget);

    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();
    expect(find.text('Связь, которая крепнет'), findsOneWidget);
    expect(find.text('Начать'), findsOneWidget);

    await tester.tap(find.text('Начать'));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
    expect(await LocalStore.loadAppIntroCompleted(), isTrue);
  });

  test('Splash gates intro via LocalStore', () {
    final splash = File('lib/screens/splash_screen.dart').readAsStringSync();
    expect(splash, contains('loadAppIntroCompleted'));
    expect(splash, contains('AppIntroScreen'));
  });
}
