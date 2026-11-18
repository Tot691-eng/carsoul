import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../utils/constants.dart';
import 'service_interval_store.dart';
import 'virtual_odometer_service.dart';

/// «Как себя чувствует» машина — возраст с поправкой на уход, ремонты и пробег.
class CarFeltAgeSnapshot {
  const CarFeltAgeSnapshot({
    required this.realAgeYears,
    required this.feltAgeYears,
    required this.label,
    required this.tip,
  });

  final int realAgeYears;
  final double feltAgeYears;
  final String label;
  final String tip;

  String get feltAgeLabel {
    final v = feltAgeYears;
    if (v <= 0) return '—';
    if (v < 1.5) return 'как новенькая';
    final whole = v.round();
    final mod10 = whole % 10;
    final mod100 = whole % 100;
    String suffix;
    if (mod100 >= 11 && mod100 <= 14) {
      suffix = 'лет';
    } else if (mod10 == 1) {
      suffix = 'год';
    } else if (mod10 >= 2 && mod10 <= 4) {
      suffix = 'года';
    } else {
      suffix = 'лет';
    }
    return 'как $whole $suffix';
  }
}

class CarFeltAgeService {
  CarFeltAgeService._();

  static int _realAgeYears(Car car, SharedPreferences prefs) {
    var year = car.year;
    if (year == null || year <= 0) {
      year = int.tryParse(
        (prefs.getString('car_${car.id}_year') ?? '').trim(),
      );
    }
    if (year == null || year <= 1900 || year > DateTime.now().year + 1) {
      return 0;
    }
    return (DateTime.now().year - year).clamp(0, 80);
  }

  static Future<CarFeltAgeSnapshot> load({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    final real = _realAgeYears(car, prefs);
    if (car.id <= 0 || real <= 0) {
      return CarFeltAgeSnapshot(
        realAgeYears: real,
        feltAgeYears: real.toDouble(),
        label: real > 0 ? '$real ${_yearsRu(real)}' : 'не указан',
        tip: 'Укажите год выпуска — покажем реальный и «ощущаемый» возраст.',
      );
    }

    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );
    final expectedKm = real * 12000;
    final kmDelta = effective - expectedKm;

    var overdueCount = 0;
    var overdueKm = 0;
    final mileageJson =
        prefs.getString('car_${car.id}_${AppConstants.componentMileageSuffix}');
    final lastMileageByComponent = mileageJson != null
        ? Map<String, dynamic>.from(jsonDecode(mileageJson) as Map)
        : <String, dynamic>{};
    final intervalKmOverrides = ServiceIntervalStore.readIntervalKm(prefs, car.id);

    for (final id in AppConstants.serviceComponentIds) {
      final lastKmAny = lastMileageByComponent[id];
      final lastKm =
          lastKmAny is int ? lastKmAny : int.tryParse(lastKmAny?.toString() ?? '');
      if (lastKm == null) continue;
      final intervalKm = ServiceIntervalStore.resolveIntervalKm(
        car,
        id,
        intervalKmOverrides,
      );
      if (intervalKm <= 0) continue;
      final remaining = (lastKm + intervalKm) - effective;
      if (remaining < 0) {
        overdueCount += 1;
        overdueKm += -remaining;
      }
    }

    var serviceEntries = 0;
    for (final cat in AppConstants.expenseCategoryIds) {
      if (cat == 'fuel') continue;
      final k = '${AppConstants.expensesPrefix}${car.id}_$cat';
      serviceEntries += (prefs.getStringList(k) ?? const []).length;
    }

    var felt = real.toDouble();
    // Перепробег без ухода «старит».
    if (kmDelta > 20000) felt += (kmDelta / 40000).clamp(0, 6);
    felt += overdueCount * 0.9;
    felt += (overdueKm / 60000).clamp(0, 4);

    // Записи о ремонте и своевременный сервис «омолаживают».
    felt -= (serviceEntries / 8).clamp(0, 3);
    if (overdueCount == 0 && kmDelta < 15000) felt -= 0.8;

    felt = felt.clamp(real * 0.65, real + 12.0);

    String tip;
    if (overdueCount > 0) {
      tip =
          'Есть просроченный сервис — я чувствую себя старше. Внесите замену или отметьте ремонт.';
    } else if (kmDelta > 30000) {
      tip =
          'Пробег выше нормы для моего года — добавьте записи о ТО, и «ощущаемый» возраст снизится.';
    } else if (serviceEntries < 2) {
      tip =
          'Мало данных об уходе — возраст «на ощущение» завышен. Записывайте сервис и расходы.';
    } else {
      tip = 'Уход в порядке — я чувствую себя моложе паспортного возраста.';
    }

    return CarFeltAgeSnapshot(
      realAgeYears: real,
      feltAgeYears: felt,
      label: '$real ${_yearsRu(real)}',
      tip: tip,
    );
  }

  static String _yearsRu(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod100 >= 11 && mod100 <= 14) return 'лет';
    if (mod10 == 1) return 'год';
    if (mod10 >= 2 && mod10 <= 4) return 'года';
    return 'лет';
  }
}
