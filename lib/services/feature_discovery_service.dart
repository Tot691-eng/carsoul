import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import 'car_engagement_policy.dart';
import 'car_life_engagement_service.dart';
import 'car_personality_voice.dart';
import 'carsoul_command_registry.dart';

/// Постепенное знакомство с функциями: одно сообщение на функцию, навсегда.
/// Интегрируется с существующим engagement (не второй спам-канал).
class FeatureDiscoveryService {
  FeatureDiscoveryService._();

  static String _shownKey(int carId, CarsoulFeatureId id) =>
      'car_${carId}_feat_discover_${id.name}_v1';

  static String _lastAnyKey(int carId) => 'car_${carId}_feat_discover_last_v1';

  static String _askCapabilitiesKey(int carId) =>
      'car_${carId}_feat_ask_caps_last_v1';

  static Future<bool> wasShown({
    required SharedPreferences prefs,
    required int carId,
    required CarsoulFeatureId id,
  }) async {
    return prefs.getBool(_shownKey(carId, id)) == true;
  }

  static Future<void> markShown({
    required SharedPreferences prefs,
    required int carId,
    required CarsoulFeatureId id,
  }) async {
    await prefs.setBool(_shownKey(carId, id), true);
    await CarEngagementPolicy.markIntervalNow(prefs, _lastAnyKey(carId));
  }

  /// Одна нерассказанная функция, не чаще чем capability hint interval.
  static Future<CarEngagementMessage?> maybeBuildNext({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    if (!CarEngagementPolicy.intervalElapsed(
      prefs: prefs,
      carId: car.id,
      prefKey: _lastAnyKey(car.id),
      minInterval: CarEngagementPolicy.capabilityHintInterval,
    )) {
      return null;
    }

    for (final e in CarsoulCommandRegistry.entries) {
      final text = e.discoveryText;
      if (text == null || text.isEmpty) continue;
      if (await wasShown(prefs: prefs, carId: car.id, id: e.id)) continue;

      await markShown(prefs: prefs, carId: car.id, id: e.id);
      final dn = car.nickname.trim().isNotEmpty
          ? car.nickname.trim()
          : car.getDisplayName();
      final type = CarPersonalityVoice.resolveType(prefs, car);
      final intro = switch (type) {
        'humor' => 'Кстати, хозяин,',
        'energetic' => 'Хозяин,',
        'calm' => 'Хозяин,',
        _ => 'Хозяин,',
      };
      return CarEngagementMessage(
        text: '$intro $text\n\n— $dn',
        emotion: ChatMessageEmotion.joy,
        actionLabel: e.tabIndex != null ? 'Открыть «${e.title}»' : null,
        actionType: e.tabIndex != null ? 'open_${e.id.name}' : null,
      );
    }
    return null;
  }

  /// Редкая фраза «спроси, что я умею» — не чаще 14 дней.
  static Future<CarEngagementMessage?> maybeBuildAskCapabilitiesNudge({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    if (!CarEngagementPolicy.intervalElapsed(
      prefs: prefs,
      carId: car.id,
      prefKey: _askCapabilitiesKey(car.id),
      minInterval: const Duration(days: 14),
    )) {
      return null;
    }
    // Только если ещё есть нерассказанные функции.
    var pending = false;
    for (final e in CarsoulCommandRegistry.entries) {
      if (e.discoveryText == null) continue;
      if (!await wasShown(prefs: prefs, carId: car.id, id: e.id)) {
        pending = true;
        break;
      }
    }
    if (!pending) return null;
    await CarEngagementPolicy.markIntervalNow(
      prefs,
      _askCapabilitiesKey(car.id),
    );
    final dn = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();
    return CarEngagementMessage(
      text:
          'Хозяин, если захочешь узнать, что ещё я умею, просто спроси меня. '
          'Я расскажу о своих возможностях и помогу разобраться с любой функцией.\n\n— $dn',
      emotion: ChatMessageEmotion.care,
    );
  }
}
