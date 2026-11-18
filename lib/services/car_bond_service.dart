import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import '../utils/constants.dart';
import 'app_context_service.dart';
import 'car_milestone_engagement_service.dart';
import 'car_personality_mood_tips.dart';
import 'plausible_drive_forecast.dart';
import 'car_routine_engagement_service.dart';
import 'service_interval_store.dart';
import 'service_wear_calculator.dart';
import 'virtual_odometer_service.dart';
import 'car_background_alert_service.dart';
import 'car_telemetry_cache.dart';

class CarBondSnapshot {
  const CarBondSnapshot({
    required this.score,
    required this.label,
    required this.daysTogether,
    required this.kmTogether,
    required this.drivenToday,
    required this.badges,
    required this.neglectedDays,
    required this.overdueCount,
    required this.overdueKm,
    required this.moodKey,
    required this.moodLabel,
    required this.moodTip,
    required this.rank,
    this.towAlertActive = false,
    this.batteryAlertActive = false,
  });

  final int score;
  final String label;
  final int daysTogether;
  final int kmTogether;
  final bool drivenToday;
  final List<CarSoulBadge> badges;
  /// Дни без поездки и без чата.
  final int neglectedDays;
  /// Сколько узлов требуют замены (перепробег / срок).
  final int overdueCount;
  final int overdueKm;
  /// joyful | calm | tired | sleepy | alert
  final String moodKey;
  final String moodLabel;
  /// Что сейчас улучшит настроение.
  final String moodTip;
  final CarSoulRank rank;
  final bool towAlertActive;
  final bool batteryAlertActive;
}

/// Шкала «Связь» 0–100: история вместе минус забвение.
///
/// Растёт от поездок, чата, расходов и вечернего закрытия дня. Падает, если не писать,
/// не ездить, тянуть с заменой узлов или если есть тревожные алармы (АКБ / эвакуатор).
class CarBondService {
  CarBondService._();

  static String _kLastUserChat(int carId) => 'car_${carId}_last_user_chat_ts';
  static String lastOpenTsKey(int carId) => 'car_${carId}_last_open_ts';
  static String towAlertAtKey(int carId) => 'car_${carId}_bg_tow_alert_at';
  static String voltAlertAtKey(int carId) => 'car_${carId}_bg_volt_alert_at';
  static String voltAlertKeyKey(int carId) => 'car_${carId}_bg_volt_alert_key';

  static Future<void> touchOpened(SharedPreferences prefs, int carId) async {
    if (carId <= 0) return;
    await prefs.setString(lastOpenTsKey(carId), DateTime.now().toIso8601String());
  }

  /// Запомнить срабатывание аларма — влияет на настроение в шторке.
  static Future<void> markAlertFired(
    SharedPreferences prefs,
    int carId, {
    required String alertKey,
  }) async {
    if (carId <= 0) return;
    final now = DateTime.now().toIso8601String();
    final k = alertKey.trim().toLowerCase();
    if (k.contains('tow') || k.contains('evacuat')) {
      await prefs.setString(towAlertAtKey(carId), now);
      return;
    }
    if (k.contains('volt') ||
        k.contains('battery') ||
        k.contains('акб') ||
        k.contains('generator') ||
        k.contains('charge')) {
      await prefs.setString(voltAlertAtKey(carId), now);
      await prefs.setString(voltAlertKeyKey(carId), alertKey);
    }
  }

  static Future<CarBondSnapshot> load({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) {
      return const CarBondSnapshot(
        score: 0,
        label: 'Связь —',
        daysTogether: 0,
        kmTogether: 0,
        drivenToday: false,
        badges: [],
        neglectedDays: 0,
        overdueCount: 0,
        overdueKm: 0,
        moodKey: 'calm',
        moodLabel: 'Мне спокойно',
        moodTip: 'Выбери машину — и я подскажу, что улучшит настроение.',
        rank: CarSoulRank(
          title: 'Искра',
          blurb: 'Зажигание только что щёлкнуло.',
          nextHint: 'Первые километры или разговор откроют статус «Попутчик».',
          level: 0,
        ),
      );
    }
    await CarMilestoneEngagementService.ensurePairingBaseline(
      car: car,
      prefs: prefs,
    );
    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );
    await CarMilestoneEngagementService.backfillEarnedFlags(
      car: car,
      prefs: prefs,
      effectiveMileage: effective,
    );

    final days = CarMilestoneEngagementService.daysTogether(prefs, car.id);
    final km = CarMilestoneEngagementService.kmTogether(prefs, car, effective);
    final drivenToday =
        CarRoutineEngagementService.hasDrivenToday(prefs, car.id);

    final now = DateTime.now();
    final chatAt = _parseTs(prefs.getString(_kLastUserChat(car.id)));
    final driveAt = CarRoutineEngagementService.lastDriveAt(prefs, car.id);
    final lastContact = _later(chatAt, driveAt);
    final neglectedDays = lastContact == null
        ? days.clamp(0, 60)
        : now.difference(lastContact).inDays.clamp(0, 60);

    final overdue = _overdueStats(
      car: car,
      prefs: prefs,
      effectiveMileage: effective,
    );
    final economyToday = _hasEconomyOnDate(prefs, car.id, now);
    final daysSinceEconomy = _daysSinceLastEconomy(prefs, car.id, now);
    final alarms = await _activeAlarms(prefs, car);

    var score = 18;
    score += (days * 1).clamp(0, 22);
    score += (km ~/ 100).clamp(0, 18);
    if (drivenToday) score += 14;
    if (chatAt != null && now.difference(chatAt) <= const Duration(hours: 24)) {
      score += 16;
    } else if (chatAt != null &&
        now.difference(chatAt) <= const Duration(days: 3)) {
      score += 8;
    }
    final ymd = '${now.year}-${now.month}-${now.day}';
    if (prefs.getString('car_${car.id}_evening_wish_ymd') == ymd) {
      score += 8;
    }
    if (economyToday) {
      score += 14;
    } else if (daysSinceEconomy <= 3) {
      score += 7;
    }
    final washDays = PlausibleForecast.daysSinceWash(prefs, car.id);
    if (washDays == 0) {
      score += 10;
    } else if (washDays != null) {
      score += 5;
    }
    // Забвение: каждый день без поездки и чата тянет шкалу вниз.
    score -= (neglectedDays * 6).clamp(0, 42);
    if (neglectedDays >= 3 && !drivenToday) score -= 6;
    // Перепробег не заменённых узлов — машине тяжелее, связь тускнеет.
    score -= (overdue.count * 8).clamp(0, 24);
    score -= (overdue.km ~/ 400).clamp(0, 16);
    // Тревожные алармы сильно бьют по настроению.
    if (alarms.tow) score -= 28;
    if (alarms.battery) score -= 18;
    score = score.clamp(5, 100);

    final badges = CarMilestoneEngagementService.unlockedBadges(
      prefs,
      car,
      effectiveMileage: effective,
    );
    final chats = prefs.getInt('car_${car.id}_user_chat_count') ?? 0;
    final rank = CarMilestoneEngagementService.rankFor(
      badgeCount: badges.length,
      daysTogether: days,
      kmTogether: km,
      userChats: chats,
    );
    final female =
        (prefs.getString('car_${car.id}_car_gender') ?? '')
            .trim()
            .toLowerCase() !=
        'male';
    var mood = _moodFromScore(
      score,
      neglectedDays: neglectedDays,
      overdueCount: overdue.count,
      overdueKm: overdue.km,
      economyToday: economyToday,
      towAlert: alarms.tow,
      batteryAlert: alarms.battery,
      batteryCritical: alarms.batteryCritical,
      female: female,
      drivenToday: drivenToday,
    );
    final heavyOverdue = overdue.count >= 2 || overdue.km >= 2500;
    if (washDays == 0 &&
        !alarms.tow &&
        !alarms.battery &&
        !heavyOverdue &&
        mood.$1 != 'alert') {
      if (mood.$1 == 'sleepy' || mood.$1 == 'tired') {
        mood = ('calm', 'Мне приятно, что меня помыли');
      } else {
        mood = (
          mood.$1,
          female ? 'Я довольна после мойки' : 'Я доволен после мойки',
        );
      }
    }
    final tip = CarPersonalityMoodTips.tip(
      prefs: prefs,
      car: car,
      moodKey: mood.$1,
      towAlert: alarms.tow,
      batteryAlert: alarms.battery,
      overdueCount: overdue.count,
      neglectedDays: neglectedDays,
      drivenToday: drivenToday,
      economyToday: economyToday,
      washDays: washDays,
    );
    return CarBondSnapshot(
      score: score,
      label: _labelFor(score),
      daysTogether: days,
      kmTogether: km,
      drivenToday: drivenToday,
      badges: badges,
      neglectedDays: neglectedDays,
      overdueCount: overdue.count,
      overdueKm: overdue.km,
      moodKey: mood.$1,
      moodLabel: mood.$2,
      moodTip: tip,
      rank: rank,
      towAlertActive: alarms.tow,
      batteryAlertActive: alarms.battery,
    );
  }

  static Future<({bool tow, bool battery, bool batteryCritical})> _activeAlarms(
    SharedPreferences prefs,
    Car car,
  ) async {
    final now = DateTime.now();
    final towAt = _parseTs(prefs.getString(towAlertAtKey(car.id)));
    final tow = towAt != null && now.difference(towAt) <= const Duration(hours: 2);

    var battery = false;
    var batteryCritical = false;

    final rawV = (prefs.getString('car_${car.id}_last_voltage_v') ?? '').trim();
    final vMatch = RegExp(r'(\d+[.,]\d+|\d+)').firstMatch(rawV);
    final v = vMatch == null
        ? null
        : double.tryParse((vMatch.group(1) ?? '').replaceAll(',', '.'));
    final supply = car.supplyVoltageV >= 24 ? 24 : 12;
    if (v != null) {
      final ignition = prefs.getBool('car_${car.id}_last_ignition_on') ?? false;
      final speed = double.tryParse(
        (prefs.getString('car_${car.id}_last_speed_kmh') ?? '').trim(),
      );
      final running = CarTelemetryCache.isRunningConfirmed(
        ignitionOn: ignition,
        prefs: prefs,
        carId: car.id,
        fallbackSpeedKmh: speed,
        voltage: v,
        supplyVoltageV: supply,
      );
      final triple = CarBackgroundAlertService.voltageCriticalTriple(
        v: v,
        supplyV: supply,
        running: running,
      );
      if (triple != null) {
        final (_, _, vEmo) = triple;
        battery = true;
        batteryCritical = vEmo == ChatMessageEmotion.alert;
      }
    }
    return (tow: tow, battery: battery, batteryCritical: batteryCritical);
  }

  static ({int count, int km}) _overdueStats({
    required Car car,
    required SharedPreferences prefs,
    required int effectiveMileage,
  }) {
    var count = 0;
    var km = 0;
    try {
      final mileageKey = 'car_${car.id}_${AppConstants.componentMileageSuffix}';
      final mileageJson = prefs.getString(mileageKey);
      final lastMap = mileageJson != null
          ? Map<String, dynamic>.from(jsonDecode(mileageJson) as Map)
          : <String, dynamic>{};
      final dateKey = 'car_${car.id}_${AppConstants.componentDateSuffix}';
      final dateJson = prefs.getString(dateKey);
      final lastDateMap = dateJson != null
          ? Map<String, dynamic>.from(jsonDecode(dateJson) as Map)
          : <String, dynamic>{};
      final kmOverrides = ServiceIntervalStore.readIntervalKm(prefs, car.id);
      final dayOverrides = ServiceIntervalStore.readIntervalDays(prefs, car.id);

      for (final id in AppConstants.serviceComponentIds) {
        if (!AppContextService.isComponentTrackingEnabled(prefs, car.id, id)) {
          continue;
        }
        if (AppContextService.isComponentEstimated(prefs, car.id, id)) continue;
        var hit = false;
        final last = lastMap[id];
        final lastKm = last is int ? last : int.tryParse(last?.toString() ?? '');
        final intervalKm =
            ServiceIntervalStore.resolveIntervalKm(car, id, kmOverrides);
        if (lastKm != null && intervalKm > 0) {
          final diff = effectiveMileage - lastKm;
          if (diff >= intervalKm) {
            count++;
            km += diff - intervalKm;
            hit = true;
          }
        }
        if (hit) continue;
        final lastDate =
            ServiceWearCalculator.parseDdMmYyyy(lastDateMap[id]?.toString());
        if (lastDate != null) {
          final days = DateTime.now().difference(lastDate).inDays;
          final idays =
              ServiceIntervalStore.resolveIntervalDays(id, dayOverrides);
          if (idays > 0 && days >= idays) {
            count++;
          }
        }
      }
    } catch (_) {}
    return (count: count, km: km);
  }

  static bool _hasEconomyOnDate(
    SharedPreferences prefs,
    int carId,
    DateTime day,
  ) {
    final dmy =
        '${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}.${day.year}';
    for (final cat in AppConstants.expenseCategoryIds) {
      final list =
          prefs.getStringList('${AppConstants.expensesPrefix}${carId}_$cat') ??
              const [];
      for (final s in list) {
        try {
          final m = jsonDecode(s) as Map<String, dynamic>;
          if ((m['date'] ?? '').toString().trim() == dmy) return true;
        } catch (_) {}
      }
    }
    return false;
  }

  static int _daysSinceLastEconomy(
    SharedPreferences prefs,
    int carId,
    DateTime now,
  ) {
    DateTime? latest;
    for (final cat in AppConstants.expenseCategoryIds) {
      final list =
          prefs.getStringList('${AppConstants.expensesPrefix}${carId}_$cat') ??
              const [];
      for (final s in list) {
        try {
          final m = jsonDecode(s) as Map<String, dynamic>;
          final d = ServiceWearCalculator.parseDdMmYyyy(m['date']?.toString());
          if (d == null) continue;
          if (latest == null || d.isAfter(latest)) latest = d;
        } catch (_) {}
      }
    }
    if (latest == null) return 999;
    return now.difference(latest).inDays.clamp(0, 999);
  }

  static DateTime? _parseTs(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static DateTime? _later(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  static String _labelFor(int score) {
    if (score >= 80) return 'Мы на одной волне';
    if (score >= 58) return 'Связь живая';
    if (score >= 40) return 'Я рядом';
    if (score >= 22) return 'Я скучаю';
    return 'Давно не виделись';
  }

  static (String key, String label) _moodFromScore(
    int score, {
    required int neglectedDays,
    required int overdueCount,
    required int overdueKm,
    required bool economyToday,
    required bool towAlert,
    required bool batteryAlert,
    required bool batteryCritical,
    required bool female,
    required bool drivenToday,
  }) {
    // Ключи moodKey сохраняем — от них зависит визуал MoodCarIllustration.
    if (towAlert) {
      return ('alert', 'Мне нужна помощь');
    }
    if (batteryAlert) {
      if (batteryCritical) {
        return ('alert', 'Я переживаю за АКБ');
      }
      return ('tired', 'Я переживаю');
    }

    var key = 'sleepy';
    var label = 'Я рядом';
    if (score >= 75) {
      key = 'joyful';
      label = drivenToday
          ? (female ? 'Я рада нашей поездке' : 'Я рад нашей поездке')
          : (female ? 'Я довольна' : 'Я доволен');
    } else if (score >= 55) {
      key = 'calm';
      label = 'Мне спокойно';
    } else if (score >= 40) {
      key = 'tired';
      label = 'Я скучаю';
    } else if (neglectedDays >= 5 || score < 22) {
      key = 'tired';
      label = 'Я скучаю';
    }

    // Обычный перепробег не делает машину «недовольной» на главной.
    // Тревога остаётся только у эвакуации и севшего аккумулятора.
    if ((overdueCount >= 2 || overdueKm >= 2500) && key == 'joyful') {
      key = 'calm';
      label = 'Мне спокойно';
    }

    if (economyToday &&
        overdueCount == 0 &&
        (key == 'tired' || key == 'sleepy')) {
      key = 'calm';
      label = 'Мне спокойно';
    }
    return (key, label);
  }
}
