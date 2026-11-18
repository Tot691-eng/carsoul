import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';

/// Единицы пробега привязаны к машине, не к приложению целиком.
class DistanceUnitProvider extends ChangeNotifier {
  int? _carId;
  bool _useMiles = false;
  final Map<int, bool> _byCar = {};

  bool get useMiles => _useMiles;
  int? get carId => _carId;

  static String keyFor(int carId) => 'car_${carId}_distance_use_miles';

  DistanceUnitProvider() {
    _loadSelected();
  }

  Future<void> _loadSelected() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys()) {
      const suffix = '_distance_use_miles';
      if (!k.startsWith('car_') || !k.endsWith(suffix)) continue;
      final mid = k.substring(4, k.length - suffix.length);
      final id = int.tryParse(mid);
      if (id == null) continue;
      _byCar[id] = prefs.getBool(k) ?? false;
    }
    final id = prefs.getInt(AppConstants.selectedCarIdKey);
    if (id != null && id > 0) {
      await bindCar(id);
    } else {
      _useMiles = prefs.getBool(AppConstants.distanceUseMilesKey) ?? false;
      notifyListeners();
    }
  }

  bool useMilesFor(int carId) {
    if (_byCar.containsKey(carId)) return _byCar[carId]!;
    if (_carId == carId) return _useMiles;
    return false;
  }

  Future<void> bindCar(int carId, {bool? fromServer}) async {
    if (carId <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    final key = keyFor(carId);
    bool value;
    final localExists = prefs.containsKey(key);
    final global = prefs.getBool(AppConstants.distanceUseMilesKey) ?? false;
    if (localExists) {
      value = prefs.getBool(key) ?? false;
    } else if (fromServer != null) {
      value = fromServer;
    } else {
      value = fromServer ?? global;
    }
    await prefs.setBool(key, value);
    _carId = carId;
    _useMiles = value;
    _byCar[carId] = value;
    notifyListeners();
  }

  Future<void> setUseMiles(bool value) async {
    if (_useMiles == value && _carId != null) return;
    _useMiles = value;
    final prefs = await SharedPreferences.getInstance();
    final id = _carId ?? prefs.getInt(AppConstants.selectedCarIdKey);
    if (id != null && id > 0) {
      _carId = id;
      _byCar[id] = value;
      await prefs.setBool(keyFor(id), value);
    }
    notifyListeners();
  }

  Future<void> setUseMilesFor(int carId, bool value) async {
    if (carId <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    _byCar[carId] = value;
    await prefs.setBool(keyFor(carId), value);
    if (_carId == carId) {
      _useMiles = value;
      notifyListeners();
    } else {
      notifyListeners();
    }
  }
}
