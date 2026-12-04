import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'service_wear_calculator.dart';

/// Пользовательские интервалы замены (slim Android ServiceIntervalStore).
class ServiceIntervalStore {
  ServiceIntervalStore._();

  static String _kmKey(Object? carId) => 'car_${carId ?? 0}_comp_interval_km';
  static String _daysKey(Object? carId) => 'car_${carId ?? 0}_comp_interval_days';

  static Map<String, int> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return {};
      final out = <String, int>{};
      for (final e in m.entries) {
        final v = e.value;
        final n = v is int
            ? v
            : v is num
                ? v.round()
                : int.tryParse('$v');
        if (n != null && n > 0) out['${e.key}'] = n;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<Map<String, int>> loadIntervalKm(Object? carId) async {
    final prefs = await SharedPreferences.getInstance();
    return _decode(prefs.getString(_kmKey(carId)));
  }

  static Future<Map<String, int>> loadIntervalDays(Object? carId) async {
    final prefs = await SharedPreferences.getInstance();
    return _decode(prefs.getString(_daysKey(carId)));
  }

  static Future<void> setIntervalKm(
    Object? carId,
    String componentId,
    int? km,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final map = _decode(prefs.getString(_kmKey(carId)));
    if (km == null || km <= 0) {
      map.remove(componentId);
    } else {
      map[componentId] = km;
    }
    await prefs.setString(_kmKey(carId), jsonEncode(map));
  }

  static int resolveIntervalKm(
    String componentId, {
    Map<String, int>? overrides,
    int? oilIntervalKm,
  }) {
    final custom = overrides?[componentId];
    if (custom != null && custom > 0) return custom;
    if (componentId == 'oil' && oilIntervalKm != null && oilIntervalKm > 0) {
      return oilIntervalKm;
    }
    return ServiceWearCalculator.intervalKm[componentId] ?? 30000;
  }

  static int resolveIntervalDays(
    String componentId, {
    Map<String, int>? overrides,
  }) {
    final custom = overrides?[componentId];
    if (custom != null && custom > 0) return custom;
    return ServiceWearCalculator.timeIntervalDays(componentId);
  }
}
