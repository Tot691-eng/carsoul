import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../utils/constants.dart';
import 'virtual_odometer_service.dart';

/// Какие факты можно вставить в короткую приписку [compactLine].
///
/// Сценарий сам выбирает allow-list: погода — пустой набор (без приписок),
/// дневной статус — только сервисный км, экономика — расходы и т.д.
enum LivingContextHint {
  /// «до ориентира по ТО ~N км»
  serviceKm,

  /// «за неделю расходов ~N ₽»
  spend7d,
}

/// Компактный «живой» контекст машины для проактивных builders (без новой БД).
class CarLivingContextService {
  CarLivingContextService._();

  static String _cacheKey(int carId) => 'car_${carId}_living_context_json';
  static String _cacheAtKey(int carId) => 'car_${carId}_living_context_at';

  static Future<Map<String, dynamic>> buildLivingContext({
    required Car car,
    required SharedPreferences prefs,
    bool force = false,
  }) async {
    if (car.id <= 0) return const {};

    if (!force) {
      final atRaw = prefs.getString(_cacheAtKey(car.id));
      final at = atRaw != null ? DateTime.tryParse(atRaw) : null;
      final cached = prefs.getString(_cacheKey(car.id));
      if (at != null &&
          cached != null &&
          cached.isNotEmpty &&
          DateTime.now().difference(at) < const Duration(minutes: 20)) {
        try {
          return Map<String, dynamic>.from(jsonDecode(cached) as Map);
        } catch (_) {}
      }
    }

    final mileage = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );

    final lastAddr = (prefs.getString('car_${car.id}_last_address') ?? '').trim();
    final movement = (prefs.getString('car_${car.id}_movement_status') ?? '').trim();
    final kmToRaw = prefs.getString('car_${car.id}_widget_km_to_service');
    final kmToService = int.tryParse(kmToRaw ?? '');

    int spend7d = 0;
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    for (final cat in AppConstants.expenseCategoryIds) {
      final k = '${AppConstants.expensesPrefix}${car.id}_$cat';
      final raw = prefs.getStringList(k) ?? const <String>[];
      for (final s in raw) {
        try {
          final m = jsonDecode(s);
          if (m is! Map) continue;
          final ds = (m['date'] ?? '').toString();
          final parts = ds.split('.');
          if (parts.length != 3) continue;
          final d = int.tryParse(parts[0]);
          final mo = int.tryParse(parts[1]);
          final y = int.tryParse(parts[2]);
          if (d == null || mo == null || y == null) continue;
          final dt = DateTime(y, mo, d);
          if (dt.isBefore(cutoff)) continue;
          final amountAny = m['amountRub'];
          final amount =
              amountAny is int ? amountAny : int.tryParse(amountAny?.toString() ?? '') ?? 0;
          if (amount > 0) spend7d += amount;
        } catch (_) {}
      }
    }

    Map<String, dynamic>? wx;
    final wxRaw = prefs.getString('car_${car.id}_weather_snapshot');
    if (wxRaw != null && wxRaw.isNotEmpty) {
      try {
        final m = Map<String, dynamic>.from(jsonDecode(wxRaw) as Map);
        final at = DateTime.tryParse(m['fetched_at']?.toString() ?? '');
        if (at != null && DateTime.now().difference(at) < const Duration(hours: 4)) {
          wx = {
            'temperature_c': m['temperature_c'],
            'icon_key': m['icon_key'],
            'weather_code': m['weather_code'],
          };
        }
      } catch (_) {}
    }

    double? lastTripKm;
    final tripRaw = prefs.getString('car_${car.id}_last_trip_km');
    if (tripRaw != null) lastTripKm = double.tryParse(tripRaw);

    final blob = <String, dynamic>{
      'mileage_km': mileage,
      if (lastTripKm != null) 'last_trip_km': lastTripKm,
      if (spend7d > 0) 'spend_7d_rub': spend7d,
      if (kmToService != null) 'km_to_service': kmToService,
      if (lastAddr.isNotEmpty) 'last_address': lastAddr,
      if (movement.isNotEmpty) 'movement': movement,
      if (wx != null) 'weather': wx,
      'built_at': DateTime.now().toIso8601String(),
    };

    await prefs.setString(_cacheKey(car.id), jsonEncode(blob));
    await prefs.setString(_cacheAtKey(car.id), DateTime.now().toIso8601String());
    return blob;
  }

  /// Короткая приписка для проактивных текстов (1 фраза или null).
  ///
  /// [allow] — какие факты уместны в ЭТОМ сценарии. Пустой набор → всегда null
  /// (погода/алерты безопасности не должны тащить экономику или ТО).
  static Future<String?> compactLine({
    required Car car,
    required SharedPreferences prefs,
    /// Opt-in only: empty default so weather/alerts never inherit spend/ТО.
    Set<LivingContextHint> allow = const {},
  }) async {
    if (allow.isEmpty) return null;
    final c = await buildLivingContext(car: car, prefs: prefs);
    if (c.isEmpty) return null;
    final parts = <String>[];
    if (allow.contains(LivingContextHint.serviceKm)) {
      final kmTo = c['km_to_service'];
      if (kmTo is int && kmTo > 0 && kmTo < 3000) {
        parts.add('до ориентира по ТО ~$kmTo км');
      }
    }
    if (allow.contains(LivingContextHint.spend7d)) {
      final spend = c['spend_7d_rub'];
      if (spend is int && spend >= 1500) {
        parts.add('за неделю расходов ~$spend ₽');
      }
    }
    if (parts.isEmpty) return null;
    return '(${parts.join(', ')}.)';
  }
}
