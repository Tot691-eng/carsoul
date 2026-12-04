import 'package:flutter/material.dart';

import 'local_store.dart';
import 'services/web_theme_bridge_stub.dart'
    if (dart.library.html) 'services/web_theme_bridge_web.dart' as theme_bridge;

/// Тема приложения (как Android ThemeModeProvider).
/// Переключение должно менять весь UI + browser color-scheme.
class ThemeController extends ChangeNotifier {
  ThemeMode mode = ThemeMode.system;
  final _bridge = theme_bridge.WebThemeBridgeImpl();

  Future<void> load() async {
    final raw = await LocalStore.loadThemeMode();
    mode = switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _syncBrowser();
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
    _syncBrowser();
    notifyListeners();
  }

  void _syncBrowser() {
    final key = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    _bridge.apply(key);
  }
}
