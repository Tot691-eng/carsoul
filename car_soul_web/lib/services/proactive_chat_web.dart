import 'package:shared_preferences/shared_preferences.dart';

import 'hub_daily_insights_service.dart';
import 'service_due_notices.dart';

/// Локальные proactive-подсказки без push (Stage 3.87).
class ProactiveChatWeb {
  ProactiveChatWeb._();

  static String _dayKey(int carId) =>
      'web_proactive_day_${carId}_${DateTime.now().toIso8601String().substring(0, 10)}';

  static Future<String?> maybeTip({
    required int carId,
    required int mileage,
    required Map<String, String> lastDates,
    int? baselineInstallKm,
    int? oilIntervalKm,
    String? docHint,
  }) async {
    if (carId <= 0) return null;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_dayKey(carId)) == true) return null;

    final notices = ServiceDueNotices.collect(
      carId: carId,
      mileage: mileage,
      lastDates: lastDates,
      baselineInstallKm: baselineInstallKm,
      oilIntervalKm: oilIntervalKm,
    );
    final service = ServiceDueNotices.stripLine(notices);
    String? tip = service;
    if ((tip ?? '').isEmpty) tip = docHint;
    if ((tip ?? '').isEmpty) {
      final insights = await HubDailyInsightsService.load(
        carId: carId,
        mileage: mileage,
        lastDates: lastDates,
        baselineInstallKm: baselineInstallKm,
        oilIntervalKm: oilIntervalKm,
        existingDocHint: docHint,
      );
      final extras = insights.extraTexts;
      if (extras.isNotEmpty) tip = extras.first;
    }
    if ((tip ?? '').trim().isEmpty) return null;
    await prefs.setBool(_dayKey(carId), true);
    return tip!.trim();
  }

  static String _moodDayKey(int carId) =>
      'web_proactive_mood_${carId}_${DateTime.now().toIso8601String().substring(0, 10)}';

  /// Отдельная «настроение»-подсказка, если service/docs tip уже был сегодня.
  static Future<String?> maybeMoodTip({
    required int carId,
    required String moodKey,
  }) async {
    if (carId <= 0) return null;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_dayKey(carId)) == true) return null;
    if (prefs.getBool(_moodDayKey(carId)) == true) return null;
    final tip = switch (moodKey) {
      'tired' => 'Я немного устала — может, запланируем ТО или день без рывков?',
      'alert' => 'Чувствую тревогу по телематике — загляни на вкладку «Управлять».',
      'joyful' => 'Настроение отличное — куда поедем сегодня?',
      _ => 'Если будет минутка — загляни в «Всё под рукой» или сервисные сроки.',
    };
    await prefs.setBool(_moodDayKey(carId), true);
    await prefs.setBool(_dayKey(carId), true);
    return tip;
  }
}
