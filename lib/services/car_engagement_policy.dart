import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';

/// Категории проактивных сообщений для анти-спам политики.
enum CasualEngagementKind {
  routineMorning,
  routineMidday,
  routineEvening,
  contentNews,
  contentTravel,
  contentDigest,
  contentHint,
  contentPersonality,
  contentWeather,
  /// Опасная погода — не сжигает daily-fact и проходит при medium.
  alertWeather,
}

/// Единая политика частоты проактивных реплик (алармы не затрагиваются).
///
/// Первая неделя: чуть чаще (знакомство с инструментами), без потока спама.
/// Далее плавно к «спокойному» режиму.
class CarEngagementPolicy {
  CarEngagementPolicy._();

  /// Базовый лимит «контентных» реплик в день (после первой недели).
  /// Умеренная проактивность: 2 полезных слота + dedicated news/travel отдельно.
  static const int maxContentPerDaySteady = 2;

  /// Минимальный интервал между любыми несрочными проактивными сообщениями.
  static const Duration casualMinGapSteady = Duration(minutes: 5);

  /// Автоновости — несколько раз в сутки, без спама.
  static const Duration newsIntervalSteady = Duration(hours: 8);
  /// Идеи поездок / места — чаще, чтобы лента «жила».
  static const Duration travelIntervalSteady = Duration(hours: 18);
  static const Duration digestInterval = Duration(days: 2);
  static const Duration capabilityHintIntervalSteady = Duration(days: 5);
  static const Duration personalityPingInterval = Duration(hours: 20);
  static const Duration weatherHintInterval = Duration(days: 1);

  /// Совместимость со старым кодом.
  static const int maxContentPerDay = maxContentPerDaySteady;
  static const Duration casualMinGap = casualMinGapSteady;
  static const Duration newsInterval = newsIntervalSteady;
  static const Duration travelInterval = travelIntervalSteady;
  static const Duration capabilityHintInterval = capabilityHintIntervalSteady;

  static String firstOpenKey(int carId) => 'car_${carId}_first_open_ts';

  static Future<void> ensureFirstOpen(SharedPreferences prefs, int carId) async {
    if (carId <= 0) return;
    final key = firstOpenKey(carId);
    if ((prefs.getString(key) ?? '').trim().isEmpty) {
      await prefs.setString(key, DateTime.now().toIso8601String());
    }
  }

  static int daysSinceFirstOpen(SharedPreferences prefs, int carId) {
    final raw = prefs.getString(firstOpenKey(carId));
    final first = raw != null ? DateTime.tryParse(raw) : null;
    if (first == null) return 999;
    final d = DateTime.now().difference(first).inDays;
    return d < 0 ? 0 : d;
  }

  /// Интервал с учётом «возраста» пользователя на машине.
  /// Дни 0–1: ~⅓, 2–3: ~½, 4–7: ~⅔, дальше — steady.
  static Duration scaledInterval(SharedPreferences prefs, int carId, Duration steady) {
    final days = daysSinceFirstOpen(prefs, carId);
    if (days <= 1) {
      final h = (steady.inHours / 3).round().clamp(8, steady.inHours);
      return Duration(hours: h);
    }
    if (days <= 3) {
      final h = (steady.inHours / 2).round().clamp(12, steady.inHours);
      return Duration(hours: h);
    }
    if (days <= 7) {
      final h = ((steady.inHours * 2) / 3).round().clamp(18, steady.inHours);
      return Duration(hours: h);
    }
    return steady;
  }

  static int maxContentPerDayFor(SharedPreferences prefs, int carId) {
    final days = daysSinceFirstOpen(prefs, carId);
    if (days <= 3) return 3;
    if (days <= 7) return 2;
    return maxContentPerDaySteady;
  }

  static String _dailyFactKey(int carId) {
    final l = DateTime.now().toLocal();
    final ymd =
        '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
    return 'car_${carId}_daily_fact_$ymd';
  }

  /// Один не-алармный проактив на календарный день.
  static bool canSendDailyFact(SharedPreferences prefs, int carId) {
    if (carId <= 0) return true;
    return prefs.getBool(_dailyFactKey(carId)) != true;
  }

  static Future<void> markDailyFact(SharedPreferences prefs, int carId) async {
    if (carId <= 0) return;
    await prefs.setBool(_dailyFactKey(carId), true);
  }

  static Duration casualMinGapFor(SharedPreferences prefs, int carId) {
    final days = daysSinceFirstOpen(prefs, carId);
    if (days <= 3) return const Duration(minutes: 3);
    if (days <= 7) return const Duration(minutes: 4);
    return casualMinGapSteady;
  }

  static String _ymd(DateTime d) {
    final l = d.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  }

  static String _contentCountKey(int carId, String ymd) =>
      'car_${carId}_engagement_content_count_$ymd';

  static String _dedicatedContentKey(int carId, CasualEngagementKind kind, String ymd) =>
      'car_${carId}_engagement_${kind.name}_$ymd';

  static bool _isDedicatedContent(CasualEngagementKind kind) =>
      kind == CasualEngagementKind.contentNews ||
      kind == CasualEngagementKind.contentTravel;

  /// Критические алерты: не daily-fact, не общий content-слот.
  static bool isSafetyAlert(CasualEngagementKind kind) =>
      kind == CasualEngagementKind.alertWeather;

  static String _casualGapKey(int carId) => 'car_${carId}_last_casual_proactive_at';

  /// Диагностика: почему canSend=false (для логов / MASTER UPDATE).
  static String? skipReason(
    SharedPreferences prefs,
    int carId,
    CasualEngagementKind kind,
  ) {
    if (areNotificationsOff(prefs)) return 'notif_off';
    if (isSafetyAlert(kind)) {
      if (!allowRareMessage(prefs, kind)) return 'notif_level';
      return null;
    }
    if (!allowRareMessage(prefs, kind)) return 'notif_level';
    if (_isDedicatedContent(kind)) {
      if (!canSendContent(prefs, carId, kind)) return 'dedicated_cap';
      return null;
    }
    if (isWeatherContent(kind)) {
      if (!canSendCasualGap(prefs, carId)) return 'casual_gap';
      if (!canSendContent(prefs, carId, kind)) return 'content_cap';
      return null;
    }
    if (!canSendDailyFact(prefs, carId)) return 'daily_fact';
    if (!canSendCasualGap(prefs, carId)) return 'casual_gap';
    if (isRoutine(kind) && !allowRoutineMessages(prefs)) return 'routine_needs_all';
    if (!canSendContent(prefs, carId, kind)) return 'content_cap';
    return null;
  }

  static String notificationLevel(SharedPreferences prefs) =>
      prefs.getString(AppConstants.notificationLevelKey) ??
      AppConstants.notificationLevelAll;

  static bool areNotificationsOff(SharedPreferences prefs) =>
      notificationLevel(prefs) == AppConstants.notificationLevelOff;

  static bool allowRoutineMessages(SharedPreferences prefs) =>
      notificationLevel(prefs) == AppConstants.notificationLevelAll;

  static bool allowRareMessage(
    SharedPreferences prefs,
    CasualEngagementKind kind,
  ) {
    final level = notificationLevel(prefs);
    if (level == AppConstants.notificationLevelOff) return false;
    if (level == AppConstants.notificationLevelAll) return true;
    switch (kind) {
      case CasualEngagementKind.contentDigest:
      case CasualEngagementKind.contentHint:
      case CasualEngagementKind.contentWeather:
      case CasualEngagementKind.alertWeather:
      case CasualEngagementKind.contentNews:
      case CasualEngagementKind.contentTravel:
        return true;
      default:
        return false;
    }
  }

  static bool allowServiceWarnings(SharedPreferences prefs) =>
      notificationLevel(prefs) != AppConstants.notificationLevelOff;

  static bool isRoutine(CasualEngagementKind kind) {
    switch (kind) {
      case CasualEngagementKind.routineMorning:
      case CasualEngagementKind.routineMidday:
      case CasualEngagementKind.routineEvening:
        return true;
      default:
        return false;
    }
  }

  static bool canSendContent(SharedPreferences prefs, int carId, [CasualEngagementKind? kind]) {
    final ymd = _ymd(DateTime.now());
    if (kind != null && _isDedicatedContent(kind)) {
      // Больше слотов: новости и идеи поездок заметны в ленте.
      final days = daysSinceFirstOpen(prefs, carId);
      final cap = days <= 3 ? 4 : (days <= 7 ? 3 : 2);
      return (prefs.getInt(_dedicatedContentKey(carId, kind, ymd)) ?? 0) < cap;
    }
    final count = prefs.getInt(_contentCountKey(carId, ymd)) ?? 0;
    return count < maxContentPerDayFor(prefs, carId);
  }

  static Future<void> markContentSent(SharedPreferences prefs, int carId) async {
    final ymd = _ymd(DateTime.now());
    final key = _contentCountKey(carId, ymd);
    final count = prefs.getInt(key) ?? 0;
    await prefs.setInt(key, count + 1);
  }

  static bool canSendCasualGap(SharedPreferences prefs, int carId) {
    if (carId <= 0) return true;
    final raw = prefs.getString(_casualGapKey(carId));
    final last = raw != null ? DateTime.tryParse(raw) : null;
    if (last == null) return true;
    return DateTime.now().difference(last) >= casualMinGapFor(prefs, carId);
  }

  static Future<void> markCasualGap(SharedPreferences prefs, int carId) async {
    if (carId <= 0) return;
    await prefs.setString(_casualGapKey(carId), DateTime.now().toIso8601String());
  }

  /// Погодные советы/прогноз на завтра — не сжигают daily-fact (в отличие от digest).
  static bool isWeatherContent(CasualEngagementKind kind) =>
      kind == CasualEngagementKind.contentWeather;

  static bool canSend(SharedPreferences prefs, int carId, CasualEngagementKind kind) {
    if (!allowRareMessage(prefs, kind)) return false;
    // Опасная погода — не ждём free daily-fact и не упираемся в content cap.
    if (isSafetyAlert(kind)) return true;
    // Новости и места идут по своему интервалу и не занимают дневной слот статуса.
    if (_isDedicatedContent(kind)) {
      return canSendContent(prefs, carId, kind);
    }
    // Utility/tomorrow weather: только gap + дневной content-cap.
    if (isWeatherContent(kind)) {
      if (!canSendCasualGap(prefs, carId)) return false;
      return canSendContent(prefs, carId, kind);
    }
    if (!canSendDailyFact(prefs, carId)) return false;
    if (!canSendCasualGap(prefs, carId)) return false;
    if (isRoutine(kind)) return allowRoutineMessages(prefs);
    return canSendContent(prefs, carId, kind);
  }

  static Future<void> markSent(
    SharedPreferences prefs,
    int carId,
    CasualEngagementKind kind,
  ) async {
    if (isSafetyAlert(kind)) {
      // Не сжигаем daily-fact: утро/дайджест остаются возможны.
      await markCasualGap(prefs, carId);
      return;
    }
    if (isWeatherContent(kind)) {
      await markCasualGap(prefs, carId);
      await markContentSent(prefs, carId);
      return;
    }
    // Новости/поездки — свой интервал; не жгут casual gap для hints/digest.
    if (_isDedicatedContent(kind)) {
      final ymd = _ymd(DateTime.now());
      final key = _dedicatedContentKey(carId, kind, ymd);
      final n = prefs.getInt(key) ?? 0;
      await prefs.setInt(key, n + 1);
      return;
    }
    await markCasualGap(prefs, carId);
    // Утро/вечер НЕ сжигают daily-fact — иначе после «доброе утро» машина молчит сутки.
    if (isRoutine(kind)) return;
    await markDailyFact(prefs, carId);
    await markContentSent(prefs, carId);
  }

  static bool intervalElapsed({
    required SharedPreferences prefs,
    required int carId,
    required String prefKey,
    required Duration minInterval,
  }) {
    final raw = prefs.getString(prefKey);
    final last = raw != null ? DateTime.tryParse(raw) : null;
    if (last == null) return true;
    final effective = scaledInterval(prefs, carId, minInterval);
    return DateTime.now().difference(last) >= effective;
  }

  static Future<void> markIntervalNow(
    SharedPreferences prefs,
    String prefKey,
  ) async {
    await prefs.setString(prefKey, DateTime.now().toIso8601String());
  }
}
