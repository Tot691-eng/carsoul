import '../models/car.dart';
import '../utils/constants.dart';

/// Единая формула износа компонента (0..1), совпадающая с [ServiceScreen].
class ServiceWearCalculator {
  ServiceWearCalculator._();

  static bool _isTimeOnly(String id) {
    return id == 'brake_fluid' || id == 'coolant' || id == 'wipers' || id == 'battery';
  }

  static bool _isTimeScheduled(String id) {
    return _isTimeOnly(id) || id == 'cabin_filter';
  }

  static int effectiveIntervalKm(
    Car car,
    String componentId, {
    Map<String, int>? intervalKmOverrides,
  }) {
    final custom = intervalKmOverrides?[componentId];
    if (custom != null && custom > 0) return custom;
    if (componentId == 'oil' && car.oilChangeInterval > 0) {
      return car.oilChangeInterval;
    }
    return AppConstants.serviceComponentIntervalKm[componentId] ?? 30000;
  }

  static int timeIntervalDays(String id, {Map<String, int>? intervalDaysOverrides}) {
    final custom = intervalDaysOverrides?[id];
    if (custom != null && custom > 0) return custom;
    switch (id) {
      case 'brake_fluid':
        return 365 * 2;
      case 'coolant':
        return 365 * 4;
      case 'wipers':
        return 365;
      case 'battery':
        return 365 * 5;
      case 'cabin_filter':
        return 365;
      default:
        return 365 * 3;
    }
  }

  static DateTime? parseDdMmYyyy(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    final parts = s.trim().split('.');
    if (parts.length != 3) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return null;
    return DateTime(y, m, d);
  }

  static bool _hasData({
    required String id,
    required int? lastMileage,
    required String? lastDateStr,
  }) {
    final hasDate = lastDateStr != null && lastDateStr.isNotEmpty;
    final cabinHybrid = id == 'cabin_filter';
    final timeOnly = _isTimeOnly(id);
    if (cabinHybrid || timeOnly) {
      return hasDate || lastMileage != null;
    }
    return lastMileage != null;
  }

  /// `null` только если нет ни замены, ни базового пробега установки.
  /// Без даты/пробега замены считаем износ от [baselineInstallKm] (пробег при установке трекера).
  static double? wearProgress({
    required Car car,
    required String componentId,
    required int currentMileage,
    required Map<String, dynamic> lastMileageMap,
    required Map<String, dynamic> lastDateMap,
    int? baselineInstallKm,
    Map<String, int>? intervalKmOverrides,
    Map<String, int>? intervalDaysOverrides,
  }) {
    final rawM = lastMileageMap[componentId];
    var lastMileage = rawM is int ? rawM : int.tryParse(rawM?.toString() ?? '');
    final lastDateStr = lastDateMap[componentId]?.toString();
    final hasExplicit = _hasData(
      id: componentId,
      lastMileage: lastMileage,
      lastDateStr: lastDateStr,
    );

    // Нет записи о замене — мерим от пробега на момент установки устройства.
    if (!hasExplicit) {
      final base = baselineInstallKm ??
          (car.initialOdometer > 0 ? car.initialOdometer : null);
      if (base == null) return null;
      lastMileage = base;
    }

    final intervalKm = effectiveIntervalKm(
      car,
      componentId,
      intervalKmOverrides: intervalKmOverrides,
    );
    double wearKm = 0;
    if (intervalKm > 0 && lastMileage != null) {
      final kmSince = (currentMileage - lastMileage).clamp(0, intervalKm * 2);
      wearKm = kmSince / intervalKm;
    }

    final lastDate = parseDdMmYyyy(lastDateStr);
    double wearTime = 0;
    if (lastDate != null) {
      final days = DateTime.now().difference(lastDate).inDays;
      final intervalDays = timeIntervalDays(
        componentId,
        intervalDaysOverrides: intervalDaysOverrides,
      );
      if (intervalDays > 0 && days >= 0) {
        final d = days.clamp(0, intervalDays * 2);
        wearTime = d / intervalDays;
      }
    }

    final cabinHybrid = componentId == 'cabin_filter';
    final timeScheduled = _isTimeScheduled(componentId);
    double progress;
    if (cabinHybrid) {
      if (wearKm > 0 && wearTime > 0) {
        progress = wearKm > wearTime ? wearKm : wearTime;
      } else if (wearKm > 0) {
        progress = wearKm;
      } else if (wearTime > 0) {
        progress = wearTime;
      } else {
        progress = 0;
      }
    } else if (timeScheduled && wearTime > 0) {
      progress = wearTime;
    } else if (wearKm > 0) {
      progress = wearKm;
    } else if (wearTime > 0) {
      progress = wearTime;
    } else {
      progress = 0;
    }
    return progress.clamp(0.0, 1.0);
  }
}
