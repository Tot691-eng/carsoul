import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/refuel_entry.dart';
import '../utils/constants.dart';
import 'service_interval_store.dart';
import 'virtual_odometer_service.dart';
import '../utils/service_component_matcher.dart';

/// Прогноз только из согласованных фактов.
/// Если выборка тонкая или цифры спорят друг с другом — строка не строится.
class PlausibleForecast {
  const PlausibleForecast({this.line, this.sceneKm});

  /// Одна фраза для карточки / проактива.
  final String? line;

  /// Километры за сегодня, если ledger их уже знает.
  final int? sceneKm;

  static Future<PlausibleForecast> load({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return const PlausibleForecast();
    final ledger = await VirtualOdometerService.readDailyKmLedger(car.id);
    final today = _day(DateTime.now());
    final todayKm = ledger[today] ?? 0;
    final pace = _pace(ledger);
    final fuel = _fuelLine(prefs, car.id, ledger, pace);
    final service = await _serviceLine(car, prefs, pace);
    final line = _pick(fuel, service);
    return PlausibleForecast(
      line: line,
      sceneKm: todayKm >= 1 ? todayKm : null,
    );
  }

  /// Одна живая фраза о недавнем поступке. Без поступка — null.
  static String? deedLine({
    required SharedPreferences prefs,
    required int carId,
    required int todayKm,
  }) {
    final today = _day(DateTime.now());
    final washDays = daysSinceWash(prefs, carId);
    if (washDays == 0) {
      return 'Сегодня меня помыли. От этого настроение лучше — спасибо.';
    }
    if (washDays == 1) {
      return 'Вчера была мойка. Мне всё ещё приятно.';
    }
    final service = _recentService(prefs, carId, today);
    if (service != null) {
      return 'После сервиса ($service) мне спокойнее. Я это помню.';
    }
    final ymd = prefs.getString('car_${carId}_evening_wish_ymd') ?? '';
    final y = today.subtract(const Duration(days: 1));
    if (ymd == '${y.year}-${y.month}-${y.day}') {
      return 'Вчера мы закрыли день вместе. Спасибо.';
    }
    if (_refueledOn(prefs, carId, today)) {
      return 'Сегодня была заправка — я это запомнил.';
    }
    if (todayKm >= 80) {
      return 'Сегодня длинная дорога: $todayKm км. Береги меня на обратном пути.';
    }
    return null;
  }

  static String? _pick(String? fuel, String? service) {
    if (fuel != null && service != null) {
      // Топливо ближе по времени, сервис — если он уже просрочен.
      if (service.contains('просроч')) return service;
      return fuel;
    }
    return fuel ?? service;
  }

  /// Средний км/день: не меньше 5 дней с пробегом за 14 суток, темп 8–250 км.
  static ({double avg, int days})? _pace(Map<DateTime, int> ledger) {
    final today = _day(DateTime.now());
    final from = today.subtract(const Duration(days: 13));
    var km = 0;
    var days = 0;
    var maxDay = 0;
    for (final e in ledger.entries) {
      if (e.key.isBefore(from) || e.key.isAfter(today)) continue;
      if (e.value < 1) continue;
      km += e.value;
      days += 1;
      if (e.value > maxDay) maxDay = e.value;
    }
    if (days < 5 || km < 40) return null;
    final avg = km / days;
    if (avg < 8 || avg > 250) return null;
    // Один аномальный день не должен рисовать «хватит до завтра».
    if (maxDay > avg * 3.2 && days < 8) return null;
    return (avg: avg, days: days);
  }

  static String? _fuelLine(
    SharedPreferences prefs,
    int carId,
    Map<DateTime, int> ledger,
    ({double avg, int days})? pace,
  ) {
    if (pace == null) return null;
    final refuels = _readRefuels(prefs, carId);
    RefuelEntry? last;
    DateTime? lastDay;
    for (final r in refuels) {
      final d = _parse(r.date);
      if (d == null || r.volumeLiters < 8) continue;
      if (lastDay == null || d.isAfter(lastDay)) {
        last = r;
        lastDay = d;
      }
    }
    if (last == null || lastDay == null) return null;
    final age = _day(DateTime.now()).difference(lastDay).inDays;
    if (age < 0 || age > 21) return null;

    final lPer100 = _litersPer100(refuels);
    if (lPer100 == null) return null;

    var kmSince = 0;
    final today = _day(DateTime.now());
    for (final e in ledger.entries) {
      if (!e.key.isBefore(lastDay) && !e.key.isAfter(today)) {
        kmSince += e.value;
      }
    }
    // Мало проехали после заправки — остаток ещё нечем подтвердить.
    if (kmSince < 20) return null;

    final used = lPer100 * kmSince / 100.0;
    final remain = last.volumeLiters - used;
    // Заправка не была «до полного»: остаток не может быть больше залитого объёма.
    if (remain > last.volumeLiters) return null;
    // Цифры разошлись сильнее, чем на четверть бака — молчим.
    if (used > last.volumeLiters * 1.25) return null;

    if (remain < 4) {
      return 'После заправки ${last.date} проехали $kmSince км. '
          'По расходу ${lPer100.toStringAsFixed(1)} л/100 бак уже почти пуст.';
    }
    final dailyL = lPer100 / 100.0 * pace.avg;
    if (dailyL < 0.8) return null;
    final daysLeft = (remain / dailyL).floor();
    if (daysLeft < 1 || daysLeft > 10) return null;
    final when = daysLeft == 1 ? 'примерно на день' : 'примерно на $daysLeft дн.';
    return 'После заправки ${last.date} осталось около ${remain.round()} л '
        '(${lPer100.toStringAsFixed(1)} л/100, $kmSince км). Хватит $when.';
  }

  /// Расход только по парам заправок с одометром: ≥80 км и 4–22 л/100.
  static double? _litersPer100(List<RefuelEntry> refuels) {
    final sorted = List<RefuelEntry>.from(refuels)
      ..sort((a, b) {
        final da = _parse(a.date);
        final db = _parse(b.date);
        if (da == null || db == null) return 0;
        return da.compareTo(db);
      });
    var liters = 0.0;
    var km = 0.0;
    var pairs = 0;
    for (var i = 1; i < sorted.length; i++) {
      final prev = sorted[i - 1].mileageKm;
      final cur = sorted[i].mileageKm;
      if (prev == null || cur == null || cur <= prev) continue;
      final seg = cur - prev;
      if (seg < 15 || seg > 1200) continue;
      liters += sorted[i].volumeLiters;
      km += seg;
      pairs++;
    }
    if (pairs < 2 || km < 80 || liters <= 0) return null;
    final v = liters * 100 / km;
    if (v < 4 || v > 22) return null;
    return v;
  }

  static Future<String?> _serviceLine(
    Car car,
    SharedPreferences prefs,
    ({double avg, int days})? pace,
  ) async {
    if (pace == null) return null;
    final raw =
        prefs.getString('car_${car.id}_${AppConstants.componentMileageSuffix}');
    if (raw == null || raw.isEmpty) return null;
    Map<String, dynamic> lastBy;
    try {
      lastBy = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
    final current = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );
    final overrides = ServiceIntervalStore.readIntervalKm(prefs, car.id);
    int? bestRemain;
    String? bestId;
    for (final id in AppConstants.serviceComponentIds) {
      final v = lastBy[id];
      final last = v is int ? v : int.tryParse(v?.toString() ?? '');
      if (last == null) continue;
      final iv = ServiceIntervalStore.resolveIntervalKm(car, id, overrides);
      if (iv < 1000) continue;
      final remain = (last + iv) - current;
      if (bestRemain == null || remain < bestRemain) {
        bestRemain = remain;
        bestId = id;
      }
    }
    if (bestRemain == null || bestId == null) return null;
    final name = ServiceComponentMatcher.displayName(bestId).toLowerCase();
    if (bestRemain < 0) {
      final over = -bestRemain;
      if (over > 20000) return null;
      return 'По сервису просрочка: $name на ~$over км. Лучше не откладывать.';
    }
    if (bestRemain < 80 || bestRemain > 2500) return null;
    final days = (bestRemain / pace.avg).round();
    if (days < 2 || days > 21) {
      return 'До замены ($name) ещё около $bestRemain км.';
    }
    return 'До замены ($name) около $bestRemain км — '
        'при текущих ${pace.avg.round()} км/день это ~$days дн.';
  }

  /// 0 — мойка сегодня, 1 — вчера, 2 — позавчера. Иначе null.
  /// Категория «Мойка» или слова в заметке: мойка, химчистка, детейлинг.
  static int? daysSinceWash(SharedPreferences prefs, int carId) {
    final today = _day(DateTime.now());
    int? best;
    for (final cat in AppConstants.expenseCategoryIds) {
      final list = prefs.getStringList('${AppConstants.expensesPrefix}${carId}_$cat') ??
          const <String>[];
      for (final s in list) {
        try {
          final m = Map<String, dynamic>.from(jsonDecode(s) as Map);
          final note = (m['note'] ?? '').toString();
          if (cat != 'wash' && !_looksLikeWash(note)) continue;
          final d = _parse(m['date']?.toString());
          if (d == null) continue;
          final age = today.difference(_day(d)).inDays;
          if (age < 0 || age > 2) continue;
          if (best == null || age < best) best = age;
        } catch (_) {}
      }
    }
    return best;
  }

  static bool _looksLikeWash(String raw) {
    final s = raw.toLowerCase().replaceAll('ё', 'е');
    return s.contains('мойк') ||
        s.contains('химчист') ||
        s.contains('детейл') ||
        s.contains('detail');
  }

  static String? _recentService(
    SharedPreferences prefs,
    int carId,
    DateTime today,
  ) {
    final raw = prefs.getString('car_${carId}_${AppConstants.componentDateSuffix}');
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      String? bestName;
      var bestAge = 99;
      for (final e in map.entries) {
        final d = _parse(e.value?.toString());
        if (d == null) continue;
        final age = today.difference(d).inDays;
        if (age < 0 || age > 2) continue;
        if (age < bestAge) {
          bestAge = age;
          bestName = ServiceComponentMatcher.displayName(e.key).toLowerCase();
        }
      }
      return bestName;
    } catch (_) {
      return null;
    }
  }

  static bool _refueledOn(SharedPreferences prefs, int carId, DateTime day) {
    for (final r in _readRefuels(prefs, carId)) {
      final d = _parse(r.date);
      if (d != null && _day(d) == day && r.volumeLiters >= 5) return true;
    }
    return false;
  }

  static List<RefuelEntry> _readRefuels(SharedPreferences prefs, int carId) {
    final out = <RefuelEntry>[];
    final key = '${AppConstants.refuelsPrefix}$carId';
    for (final s in prefs.getStringList(key) ?? const <String>[]) {
      try {
        out.add(RefuelEntry.fromJson(
          Map<String, dynamic>.from(jsonDecode(s) as Map),
        ));
      } catch (_) {}
    }
    return out;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime? _parse(String? s) {
    if (s == null) return null;
    final p = s.trim().split('.');
    if (p.length != 3) return null;
    final d = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    final y = int.tryParse(p[2]);
    if (d == null || m == null || y == null) return null;
    return DateTime(y, m, d);
  }
}
