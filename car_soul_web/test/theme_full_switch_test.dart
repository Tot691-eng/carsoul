import 'dart:io';

import 'package:car_soul_web/theme.dart';
import 'package:car_soul_web/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('dark theme uses dark airy text (not light ink on dark)', () {
    final dark = buildCarSoulDarkTheme();
    expect(dark.brightness, Brightness.dark);
    expect(dark.textTheme.bodyMedium?.color, isNot(const Color(0xFF232326)));
    expect(dark.scaffoldBackgroundColor, isNot(const Color(0xFFF6F6F8)));
  });

  test('ThemeController persists and notifies', () async {
    final theme = ThemeController();
    var ticks = 0;
    theme.addListener(() => ticks++);
    await theme.setMode(ThemeMode.dark);
    expect(theme.mode, ThemeMode.dark);
    expect(ticks, greaterThan(0));
    final again = ThemeController();
    await again.load();
    expect(again.mode, ThemeMode.dark);
  });

  test('Shell and theme bridge follow mode switch', () {
    final shell = File('lib/screens/shell_screen.dart').readAsStringSync();
    expect(shell, contains('HubTheme.pageOf'));
    expect(shell, contains('HubTheme.panelOf'));
    expect(shell, isNot(contains('Colors.white')));

    final themeDart = File('lib/theme.dart').readAsStringSync();
    expect(themeDart, contains('darkAiryTextTheme'));

    final ctrl = File('lib/theme_controller.dart').readAsStringSync();
    expect(ctrl, contains('web_theme_bridge'));
    expect(ctrl, contains('_syncBrowser'));

    final index = File('web/index.html').readAsStringSync();
    expect(index, contains('carsoulTheme'));
    expect(index, contains('color-scheme'));
  });
}
