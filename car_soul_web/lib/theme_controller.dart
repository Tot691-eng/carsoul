import 'package:flutter/material.dart';

import 'local_store.dart';

/// Тема приложения (как Android ThemeModeProvider).
class ThemeController extends ChangeNotifier {
  ThemeMode mode = ThemeMode.system;

  Future<void> load() async {
    final raw = await LocalStore.loadThemeMode();
    mode = switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    notifyListeners();
  }

  Future<void> setMode(ThemeMode next) async {
    mode = next;
    final key = switch (next) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await LocalStore.saveThemeMode(key);
    notifyListeners();
  }
}
