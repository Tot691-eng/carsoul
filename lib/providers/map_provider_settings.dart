import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';

/// Хранит выбранный провайдер карты и позволяет менять его в настройках.
class MapProviderSettings extends ChangeNotifier {
  String _mapProvider = AppConstants.mapProviderYandex;
  /// Кнопки «Авто» / «Я» у нижней панели карты: по умолчанию справа.
  bool _mapCarMeFabOnRight = true;
  bool _show3d = false;

  String get mapProvider => _mapProvider;

  bool get show3d => _show3d;

  bool get mapCarMeFabOnRight => _mapCarMeFabOnRight;

  MapProviderSettings() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(AppConstants.mapProviderKey);
    if (v != null &&
        (v == AppConstants.mapProviderYandex ||
            v == AppConstants.mapProviderTwoGis ||
            v == AppConstants.mapProviderOsm)) {
      _mapProvider = v;
    }
    _mapCarMeFabOnRight = prefs.getBool(AppConstants.mapCarMeFabRightKey) ?? true;
    _show3d = prefs.getBool(AppConstants.mapShow3dKey) ?? false;
    notifyListeners();
  }

  Future<void> setMapProvider(String provider) async {
    if (_mapProvider == provider) return;

    if (provider != AppConstants.mapProviderYandex &&
        provider != AppConstants.mapProviderTwoGis &&
        provider != AppConstants.mapProviderOsm) {
      return;
    }

    _mapProvider = provider;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.mapProviderKey, provider);
  }

  Future<void> setShow3d(bool show) async {
    if (_show3d == show) return;
    _show3d = show;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.mapShow3dKey, show);
  }

  Future<void> setMapCarMeFabOnRight(bool onRight) async {
    if (_mapCarMeFabOnRight == onRight) return;
    _mapCarMeFabOnRight = onRight;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.mapCarMeFabRightKey, onRight);
  }
}

