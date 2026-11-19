import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import '../utils/constants.dart';
import '../utils/time_aware_greeting.dart';
import 'car_personality_voice.dart';

enum EveningTripReply { homeForNight, stillDriving, unclear }

/// Утреннее приветствие и вечерний сценарий «закроем день вместе» при стоянке.
class CarRoutineEngagementService {
  CarRoutineEngagementService._();

  static String _ymd(DateTime d) {
    final l = d.toLocal();
    return '${l.year}-${l.month}-${l.day}';
  }

  static String _kMorning(int carId) => 'car_${carId}_morning_greet_ymd';
  static String _kEveningPrompt(int carId) => 'car_${carId}_evening_prompt_ymd';
  static String _kEveningWish(int carId) => 'car_${carId}_evening_wish_ymd';
  static String _kEveningAwaiting(int carId) =>
      'car_${carId}_evening_awaiting_trip_reply';
  static String _kEveningSnoozeUntil(int carId) =>
      'car_${carId}_evening_snooze_until';
  static String _kEveningReoffer(int carId) =>
      'car_${carId}_evening_reoffer_pending';
  static String _kEveningSawMotion(int carId) =>
      'car_${carId}_evening_saw_motion_after_snooze';
  static String _kEveningParkedSince(int carId) =>
      'car_${carId}_evening_parked_since_after_motion';
  static String _kQuietUntil(int carId) => 'car_${carId}_night_quiet_until';
  static String _kDrivenYmd(int carId) => 'car_${carId}_driven_ymd';
  static String _kMorningSlot(int carId, String ymd) =>
      'car_${carId}_morning_slot_$ymd';

  /// Пауза после «Пока рано», если машина не ездила.
  static const Duration eveningSnoozeIdle = Duration(hours: 1, minutes: 30);
  /// После остановки ждём ещё немного, прежде чем снова предложить закрыть день.
  static const Duration eveningParkedIdleBeforeReoffer = Duration(minutes: 25);

  static Future<void> clearStaleEveningAwaiting(
    SharedPreferences prefs,
    int carId,
  ) async {
    final ymd = _ymd(DateTime.now());
    final asked = prefs.getString(_kEveningPrompt(carId));
    if (asked != null && asked != ymd && prefs.getBool(_kEveningAwaiting(carId)) == true) {
      await prefs.setBool(_kEveningAwaiting(carId), false);
    }
  }

  static bool morningAlreadyDone(SharedPreferences prefs, int carId) {
    final ymd = _ymd(DateTime.now());
    return prefs.getString(_kMorning(carId)) == ymd;
  }

  /// Окно 08:30–10:00 (будни) / 09:30–11:00 (выходные) для отложенного «доброе утро».
  static bool inMorningWindow(DateTime now) =>
      TimeAwareGreeting.inScheduledMorningWindow(now);

  /// После «спокойной ночи» — без проактивных реплик до 07:00.
  static bool inNightQuietHours(SharedPreferences prefs, int carId) {
    final raw = prefs.getString(_kQuietUntil(carId));
    if (raw == null || raw.isEmpty) return false;
    final until = DateTime.tryParse(raw);
    if (until == null) return false;
    if (!DateTime.now().isBefore(until)) {
      return false;
    }
    return true;
  }

  /// Не-аларм проактивные сообщения (новости, smalltalk, дайджесты).
  static bool shouldAllowCasualProactive(SharedPreferences prefs, int carId) {
    return !inNightQuietHours(prefs, carId);
  }

  static bool hasDrivenToday(SharedPreferences prefs, int carId) {
    return prefs.getString(_kDrivenYmd(carId)) == _ymd(DateTime.now());
  }

  static String lastDriveTsKey(int carId) => 'car_${carId}_last_drive_ts';

  static DateTime? lastDriveAt(SharedPreferences prefs, int carId) {
    final ts = DateTime.tryParse(prefs.getString(lastDriveTsKey(carId)) ?? '');
    if (ts != null) return ts;
    final ymd = prefs.getString(_kDrivenYmd(carId));
    if (ymd == null || ymd.isEmpty) return null;
    final p = ymd.split('-');
    if (p.length != 3) return null;
    final y = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    final d = int.tryParse(p[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static Future<void> markDrivenToday(SharedPreferences prefs, int carId) async {
    await prefs.setString(_kDrivenYmd(carId), _ymd(DateTime.now()));
    await prefs.setString(lastDriveTsKey(carId), DateTime.now().toIso8601String());
  }

  /// Случайный слот внутри утреннего окна на сегодня (смещение от начала окна).
  static Future<int> ensureMorningSlotOffset(
    SharedPreferences prefs,
    int carId,
  ) async {
    final now = DateTime.now();
    final ymd = _ymd(now);
    final slotKey = _kMorningSlot(carId, ymd);
    var offset = prefs.getInt(slotKey);
    final span = TimeAwareGreeting.scheduledMorningSpanMinutes(now);
    offset ??= Random().nextInt(span.clamp(1, 24 * 60));
    if (offset < 0 || offset >= span) {
      offset = Random().nextInt(span.clamp(1, 24 * 60));
    }
    await prefs.setInt(slotKey, offset);
    return offset;
  }

  /// Конкретное локальное время слота на сегодня.
  static Future<DateTime> ensureMorningSlotWhen(
    SharedPreferences prefs,
    int carId,
  ) async {
    final now = DateTime.now();
    final offset = await ensureMorningSlotOffset(prefs, carId);
    final start = TimeAwareGreeting.scheduledMorningStartMinute(now);
    final total = start + offset;
    return DateTime(now.year, now.month, now.day, total ~/ 60, total % 60);
  }

  @Deprecated('Use ensureMorningSlotOffset / ensureMorningSlotWhen')
  static Future<int> ensureMorningSlotMinute(
    SharedPreferences prefs,
    int carId,
  ) =>
      ensureMorningSlotOffset(prefs, carId);

  /// Случайный момент в утреннем окне; один раз в день, если ещё не ездили.
  static Future<bool> shouldFireScheduledMorning(
    SharedPreferences prefs,
    int carId,
  ) async {
    final now = DateTime.now();
    if (!inMorningWindow(now)) return false;
    if (morningAlreadyDone(prefs, carId)) return false;
    if (hasDrivenToday(prefs, carId)) return false;

    final when = await ensureMorningSlotWhen(prefs, carId);
    return !now.isBefore(when);
  }

  static DateTime _nextMorningWindowStart(DateTime from) {
    var day = DateTime(from.year, from.month, from.day);
    for (var i = 0; i < 8; i++) {
      final startMin = TimeAwareGreeting.scheduledMorningStartMinute(day);
      final candidate = DateTime(
        day.year,
        day.month,
        day.day,
        startMin ~/ 60,
        startMin % 60,
      );
      if (candidate.isAfter(from)) return candidate;
      day = day.add(const Duration(days: 1));
    }
    return from.add(const Duration(days: 1));
  }

  static Future<void> markMorningShown(SharedPreferences prefs, int carId) async {
    await prefs.setString(_kMorning(carId), _ymd(DateTime.now()));
  }

  static String _displayName(Car car) =>
      car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();

  static String _carGender(SharedPreferences prefs, Car car) =>
      (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase();

  static bool _isFemale(SharedPreferences prefs, Car car) =>
      _carGender(prefs, car) == 'female';

  static String _ownerHey(SharedPreferences prefs, Car car) {
    final owner =
        (prefs.getString('car_${car.id}_${AppConstants.ownerNameSuffix}') ?? '')
            .trim();
    if (owner.isEmpty) return '';
    return '$owner, ';
  }

  /// Текст приветствия при первом открытии вкладки чата в утреннем окне.
  static String buildMorningGreetingText(Car car, SharedPreferences prefs) {
    return CarPersonalityVoice.morningGreeting(car, prefs);
  }

  /// Приветствие при старте движения до запланированного «доброго утра».
  static String buildInMotionMorningGreetingText(Car car, SharedPreferences prefs) {
    return CarPersonalityVoice.inMotionMorning(car, prefs);
  }

  /// Вечернее окно: с 20:00 до полуночи (не лезем в ночь после 00:00).
  static bool inEveningPromptWindow(DateTime now) =>
      now.hour >= 20 && now.hour <= 23;

  static bool _telemetryFreshEnough(SharedPreferences prefs, int carId) {
    final raw = prefs.getString('car_${carId}_last_telemetry_ts');
    final ts = raw != null ? DateTime.tryParse(raw) : null;
    // Нет трекера / free — не блокируем вечернее приветствие.
    if (ts == null) return true;
    // Вечером допускаем более старый снимок: машина могла давно стоять на парковке.
    return DateTime.now().difference(ts) <= const Duration(hours: 6);
  }

  @visibleForTesting
  static bool debugTelemetryFreshEnough(SharedPreferences prefs, int carId) =>
      _telemetryFreshEnough(prefs, carId);

  static bool looksParkedForEvening(SharedPreferences prefs, int carId) {
    final status = (prefs.getString('car_${carId}_movement_status') ?? '')
        .toLowerCase();
    final ignition = prefs.getBool('car_${carId}_last_ignition_on') ?? false;
    final speedStr = prefs.getString('car_${carId}_last_speed_kmh');
    final speed = double.tryParse(speedStr ?? '');
    final slow = speed == null || speed < 2.0;
    if (status.contains('припаркован')) return !ignition && slow;
    return !ignition && slow;
  }

  static bool looksMovingForEvening(SharedPreferences prefs, int carId) {
    final status = (prefs.getString('car_${carId}_movement_status') ?? '')
        .toLowerCase();
    final ignition = prefs.getBool('car_${carId}_last_ignition_on') ?? false;
    final speedStr = prefs.getString('car_${carId}_last_speed_kmh');
    final speed = double.tryParse(speedStr ?? '') ?? 0;
    if (prefs.getBool('car_${carId}_motion_confirmed') == true) return true;
    if (status.contains('едет')) return true;
    if (status.contains('холост') || ignition) return true;
    return speed >= 5.0;
  }

  /// Обновляет флаги после «Пока рано»: ехали / припарковались.
  static Future<void> noteMotionForEveningReoffer(
    SharedPreferences prefs,
    int carId,
  ) async {
    if (prefs.getBool(_kEveningReoffer(carId)) != true) return;
    final now = DateTime.now();
    if (looksMovingForEvening(prefs, carId)) {
      await prefs.setBool(_kEveningSawMotion(carId), true);
      await prefs.remove(_kEveningParkedSince(carId));
      return;
    }
    if (prefs.getBool(_kEveningSawMotion(carId)) != true) return;
    if (!looksParkedForEvening(prefs, carId)) return;
    final raw = prefs.getString(_kEveningParkedSince(carId));
    if (raw == null || raw.isEmpty) {
      await prefs.setString(_kEveningParkedSince(carId), now.toIso8601String());
    }
  }

  static bool _reofferReady(SharedPreferences prefs, int carId, DateTime now) {
    if (prefs.getBool(_kEveningReoffer(carId)) != true) return false;
    if (!looksParkedForEvening(prefs, carId)) return false;

    final sawMotion = prefs.getBool(_kEveningSawMotion(carId)) == true;
    if (sawMotion) {
      final raw = prefs.getString(_kEveningParkedSince(carId));
      final since = raw != null ? DateTime.tryParse(raw) : null;
      if (since == null) return false;
      return now.difference(since) >= eveningParkedIdleBeforeReoffer;
    }

    final snoozeRaw = prefs.getString(_kEveningSnoozeUntil(carId));
    final until = snoozeRaw != null ? DateTime.tryParse(snoozeRaw) : null;
    if (until == null) return true;
    return !now.isBefore(until);
  }

  /// Проверка без записи в prefs — запись сделать через [commitEveningPromptShown] после показа в чате.
  static Future<
      ({
        String text,
        String lead,
        String recap,
        String cta,
        String facts,
        ChatMessageEmotion emotion,
        String? actionLabel,
        String? actionType,
        String? actionLabel2,
        String? actionType2,
        String? actionLabel3,
        String? actionType3,
      })?> maybeBuildEveningPrompt({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    await clearStaleEveningAwaiting(prefs, car.id);
    await noteMotionForEveningReoffer(prefs, car.id);
    if (car.id <= 0) return null;
    final now = DateTime.now();
    if (!inEveningPromptWindow(now)) return null;
    final ymd = _ymd(now);
    if (prefs.getString(_kEveningWish(car.id)) == ymd) return null;
    if (!_telemetryFreshEnough(prefs, car.id)) return null;

    final reoffer = prefs.getBool(_kEveningReoffer(car.id)) == true;
    if (reoffer) {
      if (!_reofferReady(prefs, car.id, now)) return null;
    } else {
      if (prefs.getString(_kEveningPrompt(car.id)) == ymd) return null;
    if (!looksParkedForEvening(prefs, car.id)) return null;
    }

    final lead = CarPersonalityVoice.eveningPromptLead(car, prefs);
    const cta = CarPersonalityVoice.eveningPromptCta;
    return (
      text: CarPersonalityVoice.eveningPrompt(car, prefs),
      lead: lead,
      recap: '',
      cta: cta,
      facts: '',
      emotion: ChatMessageEmotion.care,
      actionLabel: 'Закрыть день',
      actionType: 'evening_confirm_home',
      actionLabel2: 'Внести расходы',
      actionType2: 'open_economy',
      actionLabel3: 'Пока рано',
      actionType3: 'evening_too_early',
    );
  }

  static String composeEveningPromptText({
    required String lead,
    required String recap,
    required String cta,
    required String displayName,
  }) {
    final cleanLead = lead.trim().replaceFirst(RegExp(r'\n*—\s*.+\s*$'), '').trim();
    final block = recap.trim();
    if (block.isEmpty) {
      return '$cleanLead\n\n$cta\n\n— $displayName';
    }
    return '$cleanLead\n\n$block\n\n$cta\n\n— $displayName';
  }

  static String composeSignedBody({
    required String body,
    String extra = '',
    required String displayName,
  }) {
    final clean = body.trim().replaceFirst(RegExp(r'\n*—\s*.+\s*$'), '').trim();
    final block = extra.trim();
    if (block.isEmpty) return '$clean\n\n— $displayName';
    return '$clean\n\n$block\n\n— $displayName';
  }

  static bool isEveningAwaiting(SharedPreferences prefs, int carId) {
    return prefs.getBool(_kEveningAwaiting(carId)) == true;
  }

  static Future<void> commitEveningPromptShown(
    SharedPreferences prefs,
    int carId,
  ) async {
    await prefs.setString(_kEveningPrompt(carId), _ymd(DateTime.now()));
    await prefs.setBool(_kEveningAwaiting(carId), true);
    await prefs.remove(_kEveningReoffer(carId));
    await prefs.remove(_kEveningSnoozeUntil(carId));
    await prefs.remove(_kEveningSawMotion(carId));
    await prefs.remove(_kEveningParkedSince(carId));
  }

  static String buildEveningGoodNightText(
    Car car,
    SharedPreferences prefs, {
    String recap = '',
  }) {
    return CarPersonalityVoice.goodNight(car, prefs, recap: recap);
  }

  static String buildEveningStillOutAck(Car car, SharedPreferences prefs) {
    final dn = _displayName(car);
    return 'Понял, я на связи. Береги себя на дороге.\n\n— $dn';
  }

  static String buildEveningTooEarlyAck(Car car, SharedPreferences prefs) {
    final dn = _displayName(car);
    return 'Ок, не тороплю. Если поедешь — напомню после остановки. '
        'Если останешься дома — через час–полтора спрошу снова.\n\n— $dn';
  }

  /// «Пока рано»: отложить финал дня и разрешить повторное предложение.
  static Future<void> snoozeEveningPrompt(
    SharedPreferences prefs,
    int carId, {
    Duration delay = eveningSnoozeIdle,
  }) async {
    final until = DateTime.now().add(delay);
    await prefs.setBool(_kEveningAwaiting(carId), false);
    await prefs.remove(_kEveningPrompt(carId));
    await prefs.setBool(_kEveningReoffer(carId), true);
    await prefs.setString(_kEveningSnoozeUntil(carId), until.toIso8601String());
    await prefs.setBool(_kEveningSawMotion(carId), false);
    await prefs.remove(_kEveningParkedSince(carId));
  }

  static Future<void> completeEveningGoodNight(
    SharedPreferences prefs,
    int carId,
  ) async {
    await prefs.setBool(_kEveningAwaiting(carId), false);
    await prefs.setString(_kEveningWish(carId), _ymd(DateTime.now()));
    await prefs.remove(_kEveningReoffer(carId));
    await prefs.remove(_kEveningSnoozeUntil(carId));
    await prefs.remove(_kEveningSawMotion(carId));
    await prefs.remove(_kEveningParkedSince(carId));
    final quietUntil = _nextMorningWindowStart(DateTime.now());
    await prefs.setString(_kQuietUntil(carId), quietUntil.toIso8601String());
  }

  static Future<void> dismissEveningTripAwaiting(
    SharedPreferences prefs,
    int carId,
  ) async {
    await prefs.setBool(_kEveningAwaiting(carId), false);
  }

  /// Ответ на вопрос «закроем день?»: дома / ещё в пути / неясно.
  static EveningTripReply interpretEveningReply(String raw) {
    final t = raw.toLowerCase().trim();
    if (t.isEmpty) return EveningTripReply.unclear;

    final still = RegExp(
      r'(поеду|поедем|выеду|выезжа|надо ехать|ещё уед|еще уед|да,|да\s|сейчас поед|позже поед|в магазин|за рул|ещё поеду|еще поеду)',
    ).hasMatch(t);
    final home = RegExp(
      r'^(нет|неа|не\s|никуда|ни куда|всё|все|хватит|на сегодня|домой|спать|отдых|больше не|не поеду|не поедем|закроем|закрыть день|закрываем)',
    ).hasMatch(t) ||
        t.contains('на сегодня всё') ||
        t.contains('на сегодня все') ||
        t.contains('закроем день') ||
        t.contains('закрыть день') ||
        t == 'нет';

    if (still && !RegExp(r'не поед').hasMatch(t)) {
      return EveningTripReply.stillDriving;
    }
    if (home) return EveningTripReply.homeForNight;
    return EveningTripReply.unclear;
  }
}
