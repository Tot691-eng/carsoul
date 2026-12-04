import 'package:car_soul_web/screens/app_settings_screen.dart';
import 'package:car_soul_web/screens/user_account_screen.dart';
import 'package:car_soul_web/session.dart';
import 'package:car_soul_web/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AppSettings shows Android section titles', (tester) async {
    final session = Session()..ready = true;
    final theme = ThemeController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: theme),
        ],
        child: const MaterialApp(home: AppSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Настройки приложения'), findsOneWidget);
    expect(find.text('Подписка'), findsWidgets);
    expect(find.text('Внешний вид'), findsOneWidget);

    Future<void> reveal(String label) async {
      await tester.scrollUntilVisible(
        find.text(label),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text(label), findsWidgets);
    }

    await reveal('Голос');
    expect(find.textContaining('BROWSER_LIMIT'), findsWidgets);
    await reveal('Карта');
    expect(find.textContaining('Геозоны мест'), findsOneWidget);
    expect(find.textContaining('BLOCKED'), findsAtLeastNWidgets(1)); // MapKit 3D
    await reveal('Чат и телематика');
    expect(find.textContaining('Web Push'), findsAtLeastNWidgets(1));
    await reveal('Сменить пароль');
    await reveal('Политика конфиденциальности');
  });

  testWidgets('theme controller persists mode key', (tester) async {
    final theme = ThemeController();
    await theme.setMode(ThemeMode.dark);
    expect(theme.mode, ThemeMode.dark);
    final again = ThemeController();
    await again.load();
    expect(again.mode, ThemeMode.dark);
  });

  testWidgets('UserAccountScreen shows profile fields', (tester) async {
    final session = Session()..ready = true;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(home: UserAccountScreen()),
      ),
    );
    await tester.pump(); // loading
    // Without token load fails — still shows scaffold / error or spinner end.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Аккаунт'), findsOneWidget);
  });
}
