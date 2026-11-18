import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import '../providers/auth_provider.dart';
import 'car_life_engagement_service.dart';
import 'mileage_sync_service.dart';
import 'virtual_odometer_service.dart';

/// Напоминание о пробеге для тарифа Free — ввод через чат.
class FreeTierMileageEngagementService {
  static const actionTypeDelta = 'free_mileage_delta';
  static const actionTypeFull = 'free_mileage_full';

  static String awaitingModeKey(int carId) => 'car_${carId}_free_mileage_awaiting';
  static String lastPromptMsKey(int carId) => 'car_${carId}_free_mileage_prompt_ms';

  static Future<CarEngagementMessage?> maybeBuildPrompt({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    if (prefs.getString(awaitingModeKey(car.id)) != null) return null;

    final lastMs = prefs.getInt(lastPromptMsKey(car.id)) ?? 0;
    final elapsed = DateTime.now().millisecondsSinceEpoch - lastMs;
    if (elapsed < const Duration(days: 1).inMilliseconds) return null;

    final name = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();

    await prefs.setInt(lastPromptMsKey(car.id), DateTime.now().millisecondsSinceEpoch);

    return CarEngagementMessage(
      text:
          'Привет! Для точных напоминаний по сервису нужен актуальный пробег $name.\n\n'
          'Как удобнее внести?',
      emotion: ChatMessageEmotion.care,
      actionLabel: 'Сколько проехал',
      actionType: actionTypeDelta,
      actionLabel2: 'Полный пробег',
      actionType2: actionTypeFull,
    );
  }

  /// Вечерний вопрос «сколько проехал сегодня» — не трогает одометр, только день.
  static Future<void> selectTodayMode({
    required SharedPreferences prefs,
    required int carId,
  }) async {
    await prefs.setString(awaitingModeKey(carId), 'today');
  }

  static Future<void> selectEntryMode({
    required SharedPreferences prefs,
    required int carId,
    required bool delta,
  }) async {
    await prefs.setString(
      awaitingModeKey(carId),
      delta ? 'delta' : 'full',
    );
  }

  static String? promptForMode(String? mode) {
    switch (mode) {
      case 'delta':
        return 'Напишите, сколько километров проехали с прошлого внесения пробега — одним числом.';
      case 'full':
        return 'Напишите текущий пробег с одометра — одним числом.';
      default:
        return null;
    }
  }

  static int? parseKmFromUserText(String text) {
    final t = text.toLowerCase().replaceAll(',', '.').trim();
    if (t.isEmpty) return null;

    final tys = RegExp(r'(\d[\d\s]*)\s*тыс').firstMatch(t);
    if (tys != null) {
      final n = int.tryParse(tys.group(1)!.replaceAll(RegExp(r'\s'), ''));
      if (n != null && n > 0 && n <= 9999) return n * 1000;
    }

    final digits = t.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return null;
    final v = int.tryParse(digits);
    if (v == null || v <= 0 || v > 9999999) return null;
    return v;
  }

  static Future<({String reply, int? newMileage})?> tryApplyUserReply({
    required SharedPreferences prefs,
    required Car car,
    required String text,
    required AuthProvider auth,
  }) async {
    final mode = prefs.getString(awaitingModeKey(car.id));
    if (mode == null) return null;

    final km = parseKmFromUserText(text);
    if (km == null) {
      if (looksLikeCasualOwnerChat(text)) {
        await prefs.remove(awaitingModeKey(car.id));
        return null;
      }
      return (
        reply: 'Не понял число. Напишите только километры, например: 120 или 84500.',
        newMileage: null,
      );
    }

    if (mode == 'today') {
      if (km > 800) {
        return (
          reply:
              'За один день это похоже на пробег с одометра. Напиши километры именно за сегодня, например 40.',
          newMileage: null,
        );
      }
      final now = DateTime.now();
      await VirtualOdometerService.mergeDailyKmLedger(car.id, {
        DateTime(now.year, now.month, now.day): km,
      });
      await prefs.remove(awaitingModeKey(car.id));
      return (
        reply: 'Записал сегодня $km км. Спасибо, день не потеряется.',
        newMileage: null,
      );
    }

    int newMileage;
    if (mode == 'delta') {
      final base = await VirtualOdometerService.getEffectiveMileage(
        carId: car.id,
        fallbackBaseMileage: car.currentMileage,
      );
      newMileage = base + km;
    } else {
      newMileage = km;
    }

    await VirtualOdometerService.setManualBaseMileage(
      carId: car.id,
      baseMileage: newMileage,
      lockAgainstUpwardSync: true,
      fromUserSave: true,
    );
    await prefs.remove(awaitingModeKey(car.id));
    await prefs.setInt(
      lastPromptMsKey(car.id),
      DateTime.now().millisecondsSinceEpoch,
    );

    try {
      final token = auth.apiService.token;
      if (token != null && token != 'demo_token' && token != 'test2_token') {
        await auth.apiService.updateCarProfile(
          car.id,
          currentMileage: newMileage,
        );
      }
      await prefs.setInt(
        MileageSyncService.serverMileageCacheKey(car.id),
        newMileage,
      );
    } catch (_) {}

    final reply = mode == 'delta'
        ? 'Записал: +$km км. Текущий пробег — $newMileage км. Спасибо!'
        : 'Записал пробег $newMileage км с одометра. Спасибо!';

    return (reply: reply, newMileage: newMileage);
  }

  /// Обычная реплика в чате — не путаем с ответом «сколько км».
  static bool looksLikeCasualOwnerChat(String text) {
    final t = text.trim().toLowerCase();
    if (t.isEmpty) return false;

    var letters = 0;
    for (final r in t.runes) {
      final c = String.fromCharCode(r);
      if (RegExp(r'[a-zа-яё]', caseSensitive: false).hasMatch(c)) {
        letters++;
      }
    }
    if (letters >= 4) return true;

    const cues = [
      'привет',
      'здравств',
      'как дела',
      'как ты',
      'что ',
      'почему',
      'расскаж',
      'помог',
      'спасибо',
      'добрый',
      'доброе',
      'утро',
      'вечер',
      'ночь',
      'погода',
    ];
    for (final cue in cues) {
      if (t.contains(cue)) return true;
    }

    final digits = t.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return true;

    return false;
  }
}
