/// Slim Android `ServiceWearCalculator` без модели Car.
class ServiceWearCalculator {
  ServiceWearCalculator._();

  static const intervalKm = <String, int>{
    'oil': 10000,
    'water_pump': 100000,
    'brakes_front': 30000,
    'brakes_rear': 40000,
    'brake_fluid': 40000,
    'tires': 50000,
    'air_filter': 25000,
    'cabin_filter': 15000,
    'fuel_filter': 50000,
    'spark_plugs': 50000,
    'atf': 70000,
    'coolant': 60000,
    'battery': 80000,
    'wipers': 20000,
  };

  static bool _isTimeOnly(String id) =>
      id == 'brake_fluid' ||
      id == 'coolant' ||
      id == 'wipers' ||
      id == 'battery';

  static bool _isTimeScheduled(String id) =>
      _isTimeOnly(id) || id == 'cabin_filter';

  static int timeIntervalDays(String id) {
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

  /// 0..1; null если нет базы (даты/пробега/baseline).
  static double? wearProgress({
    required String componentId,
    required int currentMileage,
    required Map<String, String> lastDates,
    int? lastMileageAtReplace,
    int? baselineInstallKm,
    int? oilIntervalKm,
  }) {
    final lastDateStr = lastDates[componentId];
    final lastDate = parseDdMmYyyy(lastDateStr);
    var lastMileage = lastMileageAtReplace;
    final hasDate = lastDate != null;
    final cabinHybrid = componentId == 'cabin_filter';
    final hasExplicit =
        hasDate || lastMileage != null || (cabinHybrid && lastMileage != null);

    if (!hasExplicit) {
      final base = baselineInstallKm;
      if (base == null && !hasDate) return null;
      lastMileage ??= base;
    }

    final interval = componentId == 'oil' && oilIntervalKm != null && oilIntervalKm > 0
        ? oilIntervalKm
        : (intervalKm[componentId] ?? 30000);

    double wearKm = 0;
    if (interval > 0 && lastMileage != null) {
      final kmSince = (currentMileage - lastMileage).clamp(0, interval * 2);
      wearKm = kmSince / interval;
    }

    double wearTime = 0;
    if (lastDate != null) {
      final days = DateTime.now().difference(lastDate).inDays;
      final intervalDays = timeIntervalDays(componentId);
      if (intervalDays > 0 && days >= 0) {
        wearTime = days.clamp(0, intervalDays * 2) / intervalDays;
      }
    }

    double progress;
    if (cabinHybrid) {
      progress = [
        if (wearKm > 0) wearKm,
        if (wearTime > 0) wearTime,
      ].fold<double>(0, (a, b) => a > b ? a : b);
    } else if (_isTimeScheduled(componentId) && wearTime > 0) {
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

  /// Рекомендовать, если износ ≥ 0.72 или нет данных (мягкий nudge).
  static bool shouldRecommend(double? wear) {
    if (wear == null) return true;
    return wear >= 0.72;
  }
}
