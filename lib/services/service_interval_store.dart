import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../utils/constants.dart';
import 'service_wear_calculator.dart';

/// Пользовательские интервалы замены компонентов (км / дни).
/// По умолчанию — средние значения из [AppConstants] / [ServiceWearCalculator].
class ServiceIntervalStore {
  ServiceIntervalStore._();

  static String _kmKey(int carId) =>
      'car_${carId}_${AppConstants.componentIntervalKmSuffix}';

  static String _daysKey(int carId) =>
      'car_${carId}_${AppConstants.componentIntervalDaysSuffix}';

  static Future<Map<String, int>> loadIntervalKm(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    return readIntervalKm(prefs, carId);
  }

  static Future<Map<String, int>> loadIntervalDays(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    return readIntervalDays(prefs, carId);
  }

  static Map<String, int> readIntervalKm(SharedPreferences prefs, int carId) =>
      _decodeIntMap(prefs.getString(_kmKey(carId)));

  static Map<String, int> readIntervalDays(SharedPreferences prefs, int carId) =>
      _decodeIntMap(prefs.getString(_daysKey(carId)));

  static Future<void> setIntervalKm(int carId, String componentId, int? km) async {
    final prefs = await SharedPreferences.getInstance();
    final map = _decodeIntMap(prefs.getString(_kmKey(carId)));
    if (km == null || km <= 0) {
      map.remove(componentId);
    } else {
      map[componentId] = km;
    }
    await prefs.setString(_kmKey(carId), jsonEncode(map));
  }

  static Future<void> setIntervalDays(
    int carId,
    String componentId,
    int? days,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final map = _decodeIntMap(prefs.getString(_daysKey(carId)));
    if (days == null || days <= 0) {
      map.remove(componentId);
    } else {
      map[componentId] = days;
    }
    await prefs.setString(_daysKey(carId), jsonEncode(map));
  }

  static Future<void> clearForCar(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kmKey(carId));
    await prefs.remove(_daysKey(carId));
  }

  /// Приоритет: пользовательский override → масло из карточки авто → константа.
  static int resolveIntervalKm(
    Car car,
    String componentId, [
    Map<String, int>? overrides,
  ]) {
    final custom = overrides?[componentId];
    if (custom != null && custom > 0) return custom;
    if (componentId == 'oil' && car.oilChangeInterval > 0) {
      return car.oilChangeInterval;
    }
    return AppConstants.serviceComponentIntervalKm[componentId] ?? 30000;
  }

  static int resolveIntervalDays(
    String componentId, [
    Map<String, int>? overrides,
  ]) {
    final custom = overrides?[componentId];
    if (custom != null && custom > 0) return custom;
    return ServiceWearCalculator.timeIntervalDays(componentId);
  }

  static int defaultIntervalKm(Car car, String componentId) {
    if (componentId == 'oil' && car.oilChangeInterval > 0) {
      return car.oilChangeInterval;
    }
    return AppConstants.serviceComponentIntervalKm[componentId] ?? 30000;
  }

  static Map<String, int> _decodeIntMap(String? json) {
    if (json == null || json.isEmpty) return {};
    try {
      final raw = jsonDecode(json) as Map<String, dynamic>;
      final out = <String, int>{};
      for (final e in raw.entries) {
        final v = e.value is int ? e.value as int : int.tryParse('${e.value}');
        if (v != null && v > 0) out[e.key] = v;
      }
      return out;
    } catch (_) {
      return {};
    }
  }
}
