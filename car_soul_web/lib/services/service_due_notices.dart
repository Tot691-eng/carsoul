import 'package:shared_preferences/shared_preferences.dart';

import 'service_wear_calculator.dart';

/// Просроченное обслуживание (slim Android ServiceDueNotices).
class ServiceDueNotice {
  const ServiceDueNotice({
    required this.componentId,
    required this.title,
    required this.overdueKm,
    required this.overdueDays,
    this.estimated = false,
  });

  final String componentId;
  final String title;
  final int overdueKm;
  final int overdueDays;
  final bool estimated;

  String get strip {
    final mark = estimated ? '~' : '';
    if (overdueKm > 0) return '$title: перепробег $mark$overdueKm км';
    if (overdueDays > 0) return '$title: срок вышел';
    return 'Пора менять $title';
  }
}

class ServiceDueNotices {
  ServiceDueNotices._();

  static String lineKey(int carId) => 'car_${carId}_service_alert_line';

  static const _titles = <String, String>{
    'oil': 'масло',
    'water_pump': 'помпу',
    'brakes_front': 'передние колодки',
    'brakes_rear': 'задние колодки',
    'brake_fluid': 'тормозную жидкость',
    'tires': 'шины',
    'air_filter': 'воздушный фильтр',
    'cabin_filter': 'салонный фильтр',
    'fuel_filter': 'топливный фильтр',
    'spark_plugs': 'свечи',
    'atf': 'масло КПП',
    'coolant': 'антифриз',
    'battery': 'АКБ',
    'wipers': 'щетки',
  };

  static bool _timeBased(String id) =>
      id == 'brake_fluid' ||
      id == 'coolant' ||
      id == 'wipers' ||
      id == 'battery' ||
      id == 'cabin_filter';

  static List<ServiceDueNotice> collect({
    required int carId,
    required int mileage,
    required Map<String, String> lastDates,
    Map<String, int>? lastMileageById,
    int? baselineInstallKm,
    int? oilIntervalKm,
  }) {
    if (carId <= 0 || mileage < 0) return const [];
    final notices = <ServiceDueNotice>[];
    for (final id in ServiceWearCalculator.intervalKm.keys) {
      final interval =
          id == 'oil' && oilIntervalKm != null && oilIntervalKm > 0
              ? oilIntervalKm
              : (ServiceWearCalculator.intervalKm[id] ?? 30000);
      final lastKm = lastMileageById?[id] ?? baselineInstallKm;
      final estimated =
          lastMileageById?[id] == null && baselineInstallKm != null;
      var overdueKm = 0;
      if (lastKm != null && interval > 0) {
        final diff = mileage - lastKm;
        if (diff >= interval) overdueKm = diff - interval;
      }
      var overdueDays = 0;
      if (_timeBased(id)) {
        final lastDate = ServiceWearCalculator.parseDdMmYyyy(lastDates[id]);
        if (lastDate != null) {
          final days = DateTime.now().difference(lastDate).inDays;
          final idays = ServiceWearCalculator.timeIntervalDays(id);
          if (idays > 0 && days >= idays) overdueDays = days - idays;
        }
      }
      if (overdueKm <= 0 && overdueDays <= 0) continue;
      notices.add(
        ServiceDueNotice(
          componentId: id,
          title: _titles[id] ?? id,
          overdueKm: overdueKm,
          overdueDays: overdueDays,
          estimated: estimated,
        ),
      );
    }
    notices.sort((a, b) {
      final km = b.overdueKm.compareTo(a.overdueKm);
      if (km != 0) return km;
      return b.overdueDays.compareTo(a.overdueDays);
    });
    return notices;
  }

  static String? stripLine(List<ServiceDueNotice> notices) {
    if (notices.isEmpty) return null;
    final top = notices.first.strip;
    if (notices.length == 1) return top;
    return '$top · ещё ${notices.length - 1}';
  }

  static Future<void> saveLine(int carId, String? line) async {
    final prefs = await SharedPreferences.getInstance();
    final key = lineKey(carId);
    final text = (line ?? '').trim();
    if (text.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, text);
    }
  }

  static Future<String?> loadLine(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(lineKey(carId));
  }
}
