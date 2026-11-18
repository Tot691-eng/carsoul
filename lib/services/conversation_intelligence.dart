import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/car_gender_grammar.dart';
import 'car_engagement_policy.dart';
import 'car_routine_engagement_service.dart';

/// Зачем машина хочет заговорить. Критическое не глушится тихими часами.
enum TalkPriority { critical, important, useful, info, playful, tariff }

class TalkDecision {
  const TalkDecision({
    required this.allow,
    required this.speakAloud,
    required this.priority,
    required this.reason,
  });

  final bool allow;
  final bool speakAloud;
  final TalkPriority priority;
  final String reason;
}

class CarMemoryNote {
  const CarMemoryNote({
    required this.kind,
    required this.text,
    required this.savedAtMs,
  });

  final String kind;
  final String text;
  final int savedAtMs;

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'text': text,
        'at': savedAtMs,
      };

  static CarMemoryNote? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = '${raw['kind'] ?? ''}'.trim();
    final text = '${raw['text'] ?? ''}'.trim();
    final at = raw['at'];
    final ms = at is int ? at : int.tryParse('$at') ?? 0;
    if (kind.isEmpty || text.isEmpty) return null;
    return CarMemoryNote(kind: kind, text: text, savedAtMs: ms);
  }
}

/// Память, контекст и решение «говорить ли сейчас».
/// Не шлёт сообщения сам и не открывает микрофон.
class ConversationIntelligence {
  ConversationIntelligence._();

  static const int maxNotes = 8;
  static const Duration recallGap = Duration(hours: 20);
  static const Duration tariffGap = Duration(days: 30);
  static const Duration busyWindow = Duration(seconds: 90);

  static String _notesKey(int carId) => 'car_${carId}_life_notes';
  static String _featuresKey(int carId) => 'car_${carId}_features_known';
  static String _saidKey(int carId) => 'car_${carId}_said_hashes';
  static String _tariffKey(int carId) => 'car_${carId}_tariff_mention_at';
  static String _busyKey(int carId) => 'car_${carId}_last_user_turn_at';

  static final RegExp _sensitive = RegExp(
    r'(парол|пин-?код|cvv|паспорт|серия\s+и\s+номер|\b\d{13,19}\b)',
    caseSensitive: false,
  );
  static final RegExp _forgetAll = RegExp(
    r'(забудь\s+(вс[её]|это|память)|удали\s+память|сотри\s+память)',
    caseSensitive: false,
  );
  static final RegExp _cancelPlan = RegExp(
    r'(мы\s+не\s+едем|отмена\s+поездк|поездка\s+отмен)',
    caseSensitive: false,
  );
  static final RegExp _plan = RegExp(
    r'(завтра|послезавтра|в\s+(понедельник|вторник|среду|четверг|пятницу|субботу|воскресенье)|на\s+выходн|собира|поедем|поехать|планиру|съезд|едем\s+в)',
    caseSensitive: false,
  );
  static final RegExp _preference = RegExp(
    r'(люблю|нравится|не\s+люблю|удобнее|обычно\s+езж|предпочита)',
    caseSensitive: false,
  );
  static final RegExp _agreement = RegExp(
    r'(договорил|обещаю|давай\s+(проверим|съездим|заедем))',
    caseSensitive: false,
  );
  static final RegExp _task = RegExp(
    r'(не\s+забудь|напомни|надо\s+(проверить|заехать|записать|поменять))',
    caseSensitive: false,
  );
  static final RegExp _appCommand = RegExp(
    r'\b(запиши|внеси|заправка|заведи|заглуши|найди)\b',
    caseSensitive: false,
  );

  static String _clean(String text) {
    final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length <= 140) return t;
    return '${t.substring(0, 137)}…';
  }

  /// Выделяет одну значимую заметку. Случайную фразу и секреты не берёт.
  static CarMemoryNote? extractNote(String text, {DateTime? now}) {
    final clean = _clean(text);
    if (clean.length < 12 || clean.length > 180) return null;
    if (_sensitive.hasMatch(clean) || _appCommand.hasMatch(clean)) return null;
    if (_forgetAll.hasMatch(clean) || _cancelPlan.hasMatch(clean)) return null;
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    if (_plan.hasMatch(clean)) {
      return CarMemoryNote(kind: 'plan', text: clean, savedAtMs: at);
    }
    if (_agreement.hasMatch(clean)) {
      return CarMemoryNote(kind: 'agreement', text: clean, savedAtMs: at);
    }
    if (_task.hasMatch(clean)) {
      return CarMemoryNote(kind: 'task', text: clean, savedAtMs: at);
    }
    if (_preference.hasMatch(clean) && clean.length >= 16) {
      return CarMemoryNote(kind: 'preference', text: clean, savedAtMs: at);
    }
    return null;
  }

  static Future<List<CarMemoryNote>> notes(
    SharedPreferences prefs,
    int carId,
  ) async {
    final raw = prefs.getString(_notesKey(carId));
    if (raw == null || raw.isEmpty) return <CarMemoryNote>[];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return <CarMemoryNote>[];
      return [
        for (final item in list)
          if (CarMemoryNote.fromJson(item) != null) CarMemoryNote.fromJson(item)!,
      ];
    } catch (_) {
      return <CarMemoryNote>[];
    }
  }

  static Future<void> _saveNotes(
    SharedPreferences prefs,
    int carId,
    List<CarMemoryNote> list,
  ) async {
    final trimmed = list.length <= maxNotes
        ? list
        : list.sublist(list.length - maxNotes);
    await prefs.setString(
      _notesKey(carId),
      jsonEncode([for (final n in trimmed) n.toJson()]),
    );
  }

  /// Запоминает значимое, забывает по просьбе, отмечает занятость владельца.
  static Future<void> observeUserText({
    required int carId,
    required String text,
  }) async {
    if (carId <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_busyKey(carId), DateTime.now().toIso8601String());
      final lower = text.toLowerCase();
      if (lower.contains('что ты умеешь') || lower.contains('что умеешь')) {
        await _markFeature(prefs, carId, 'capabilities');
      }
      if (RegExp(r'заправк|расход|экономик', caseSensitive: false).hasMatch(text)) {
        await _markFeature(prefs, carId, 'economy');
      }
      if (_forgetAll.hasMatch(text)) {
        await prefs.remove(_notesKey(carId));
        return;
      }
      if (_cancelPlan.hasMatch(text)) {
        final left = (await notes(prefs, carId))
            .where((n) => n.kind != 'plan')
            .toList();
        await _saveNotes(prefs, carId, left);
        return;
      }
      final note = extractNote(text);
      if (note == null) return;
      final current = await notes(prefs, carId);
      final key = note.text.toLowerCase();
      if (current.any((n) => n.text.toLowerCase() == key)) return;
      current.add(note);
      await _saveNotes(prefs, carId, current);
    } catch (_) {}
  }

  static Future<void> _markFeature(
    SharedPreferences prefs,
    int carId,
    String feature,
  ) async {
    final known = prefs.getStringList(_featuresKey(carId)) ?? <String>[];
    if (known.contains(feature)) return;
    await prefs.setStringList(_featuresKey(carId), [...known, feature]);
  }

  static bool featureAlreadyKnown(SharedPreferences prefs, int carId, String feature) {
    return (prefs.getStringList(_featuresKey(carId)) ?? const <String>[])
        .contains(feature);
  }

  static bool userRecentlyBusy(SharedPreferences prefs, int carId, {DateTime? now}) {
    final raw = prefs.getString(_busyKey(carId));
    final at = raw == null ? null : DateTime.tryParse(raw);
    if (at == null) return false;
    return (now ?? DateTime.now()).difference(at) < busyWindow;
  }

  static String _hash(String text) {
    final norm = text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    return norm.hashCode.toUnsigned(32).toRadixString(16);
  }

  static bool wasSaidRecently(SharedPreferences prefs, int carId, String text) {
    final id = _hash(text);
    return (prefs.getStringList(_saidKey(carId)) ?? const <String>[]).contains(id);
  }

  static Future<void> rememberSaid(
    SharedPreferences prefs,
    int carId,
    String text,
  ) async {
    final id = _hash(text);
    final list = [...prefs.getStringList(_saidKey(carId)) ?? const <String>[]];
    list.remove(id);
    list.add(id);
    final kept = list.length <= 8 ? list : list.sublist(list.length - 8);
    await prefs.setStringList(_saidKey(carId), kept);
  }

  /// Одна фраза плана, если её давно не повторяли.
  static Future<String?> greetingRecall(int carId) async {
    if (carId <= 0) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final plans = (await notes(prefs, carId)).where((n) => n.kind == 'plan');
      if (plans.isEmpty) return null;
      final text = 'Помню наш план: ${plans.last.text}';
      final stamp = prefs.getString('car_${carId}_plan_recall_at');
      final at = stamp == null ? null : DateTime.tryParse(stamp);
      if (at != null && DateTime.now().difference(at) < recallGap) return null;
      if (wasSaidRecently(prefs, carId, text)) return null;
      await prefs.setString('car_${carId}_plan_recall_at', DateTime.now().toIso8601String());
      await rememberSaid(prefs, carId, text);
      return text;
    } catch (_) {
      return null;
    }
  }

  /// Тариф — только если человеку это реально нужно и мы давно не говорили.
  static bool tariffMentionAllowed({
    required SharedPreferences prefs,
    required int carId,
    required bool userAskedLocation,
    required bool hasTracker,
    DateTime? now,
  }) {
    if (!userAskedLocation || hasTracker) return false;
    final raw = prefs.getString(_tariffKey(carId));
    final at = raw == null ? null : DateTime.tryParse(raw);
    if (at == null) return true;
    return (now ?? DateTime.now()).difference(at) >= tariffGap;
  }

  static Future<void> markTariffMentioned(SharedPreferences prefs, int carId) async {
    await prefs.setString(_tariffKey(carId), DateTime.now().toIso8601String());
  }

  static TalkDecision decide({
    required SharedPreferences prefs,
    required int carId,
    required TalkPriority priority,
    required bool voiceModeOn,
    bool sameEventAlreadySent = false,
    bool tariffContext = false,
    CasualEngagementKind? kind,
    DateTime? now,
  }) {
    if (sameEventAlreadySent) {
      return TalkDecision(
        allow: false,
        speakAloud: false,
        priority: priority,
        reason: 'duplicate_event',
      );
    }
    if (priority == TalkPriority.tariff && !tariffContext) {
      return TalkDecision(
        allow: false,
        speakAloud: false,
        priority: priority,
        reason: 'tariff_without_context',
      );
    }
    final quiet = CarRoutineEngagementService.inNightQuietHours(prefs, carId);
    final busy = userRecentlyBusy(prefs, carId, now: now);
    if (priority != TalkPriority.critical && quiet) {
      return TalkDecision(
        allow: false,
        speakAloud: false,
        priority: priority,
        reason: 'quiet_hours',
      );
    }
    if (priority == TalkPriority.critical) {
      return TalkDecision(
        allow: true,
        speakAloud: voiceModeOn,
        priority: priority,
        reason: 'critical',
      );
    }
    if ((priority == TalkPriority.playful ||
            priority == TalkPriority.useful ||
            priority == TalkPriority.tariff) &&
        busy) {
      return TalkDecision(
        allow: false,
        speakAloud: false,
        priority: priority,
        reason: 'user_busy',
      );
    }
    if (kind != null && !CarEngagementPolicy.canSend(prefs, carId, kind)) {
      return TalkDecision(
        allow: false,
        speakAloud: false,
        priority: priority,
        reason: 'frequency_policy',
      );
    }
    return TalkDecision(
      allow: true,
      speakAloud: voiceModeOn,
      priority: priority,
      reason: 'allowed',
    );
  }

  /// Суммы только из переданных записей. Пустой список не становится цифрой.
  static Map<String, Object>? fuelComparison(List<Map<String, dynamic>> refuels, DateTime now) {
    int monthSum(DateTime month) {
      var sum = 0;
      var count = 0;
      for (final row in refuels) {
        final dt = _parseDate(row['date']);
        if (dt == null) continue;
        if (dt.year != month.year || dt.month != month.month) continue;
        final cost = row['costRub'];
        final rub = cost is num ? cost.round() : int.tryParse('$cost') ?? 0;
        if (rub <= 0) continue;
        sum += rub;
        count++;
      }
      return count == 0 ? -1 : sum;
    }

    final current = DateTime(now.year, now.month);
    final previous = DateTime(now.year, now.month - 1);
    final nowSum = monthSum(current);
    final prevSum = monthSum(previous);
    if (nowSum < 0 && prevSum < 0) return null;
    final out = <String, Object>{
      'basis': 'refuel_records',
    };
    if (nowSum >= 0) out['fuel_rub_this_month'] = nowSum;
    if (prevSum >= 0) out['fuel_rub_prev_month'] = prevSum;
    if (nowSum >= 0 && prevSum > 0 && nowSum > (prevSum * 1.15).round()) {
      out['fuel_change'] = 'higher_than_previous_month';
    }
    return out;
  }

  static DateTime? _parseDate(Object? raw) {
    final s = '$raw'.trim();
    final parts = s.split('.');
    if (parts.length != 3) return DateTime.tryParse(s);
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return null;
    return DateTime(y, m, d);
  }

  static bool weatherFresh(Map<String, dynamic>? weather, {DateTime? now}) {
    if (weather == null) return false;
    final at = DateTime.tryParse('${weather['fetched_at'] ?? ''}');
    if (at == null) return false;
    return (now ?? DateTime.now()).difference(at) <= const Duration(hours: 4);
  }

  static Future<String> promptBlock(int carId) async {
    if (carId <= 0) return '';
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = await notes(prefs, carId);
      final gender = (prefs.getString('car_${carId}_car_gender') ?? '').trim();
      final mood = (prefs.getString('car_${carId}_hub_mood_phrase') ?? '').trim();
      final voltage = (prefs.getString('car_${carId}_last_voltage_v') ?? '').trim();
      final mileage = prefs.getInt('car_${carId}_effective_mileage_hint');
      return formatPrompt(
        gender: gender,
        moodPhrase: mood,
        notes: stored,
        voltage: voltage,
        mileage: mileage,
        weatherFresh: false,
      );
    } catch (_) {
      return '';
    }
  }

  static String formatPrompt({
    required String gender,
    required String moodPhrase,
    required List<CarMemoryNote> notes,
    String voltage = '',
    int? mileage,
    bool weatherFresh = false,
    String? weatherLine,
    Map<String, Object>? fuel,
    bool oilMileageMissing = false,
    bool hasTracker = true,
    String tariffName = '',
    List<String> knownFeatures = const [],
  }) {
    final buf = StringBuffer()
      ..writeln(CarGenderGrammar.promptBlock(gender))
      ..writeln(
        'communication_policy: не выдумывай факты; не повторяй недавнюю реплику; '
        'не продавай тариф без запроса; измеренный факт, предположение и совет разделяй.',
      );
    if (mileage != null) buf.writeln('vehicle_technical_context: пробег $mileage км.');
    if (voltage.isNotEmpty) {
      buf.writeln('vehicle_technical_context: напряжение $voltage. Это измерение, не диагноз.');
    }
    if (oilMileageMissing) {
      buf.writeln(
        'vehicle_history: пробег последней замены масла не записан. Можно один раз попросить внести его. Не называй это поломкой.',
      );
    }
    if (fuel != null) {
      final nowRub = fuel['fuel_rub_this_month'];
      final prevRub = fuel['fuel_rub_prev_month'];
      if (nowRub is int) {
        buf.writeln('По записям заправок в этом месяце $nowRub ₽. Это сумма записей, не оценка.');
      }
      if (prevRub is int) {
        buf.writeln('По записям заправок в прошлом месяце $prevRub ₽.');
      }
      if (fuel['fuel_change'] == 'higher_than_previous_month') {
        buf.writeln(
          'Сумма записей выше прошлого месяца. Причину не утверждай, если её нет в данных.',
        );
      }
    }
    if (weatherFresh && (weatherLine ?? '').trim().isNotEmpty) {
      buf.writeln('external_context: ${weatherLine!.trim()} Прогноз свежий.');
    }
    if (moodPhrase.isNotEmpty) {
      buf.writeln('vehicle_mood: $moodPhrase. Настроение не меняет факты.');
    }
    if (notes.isNotEmpty) {
      buf.writeln('conversation_memory:');
      for (final note in notes.reversed.take(4)) {
        buf.writeln('- ${note.kind}: ${note.text}');
      }
    }
    if (knownFeatures.isNotEmpty) {
      buf.writeln(
        'available_features_known: ${knownFeatures.join(', ')}. Эти возможности не объясняй заново.',
      );
    }
    if (!hasTracker) {
      buf.writeln(
        'unavailable_features: отдельный GPS-трекер не подключён. Упоминай его только если спросили, где машина.',
      );
    }
    if (tariffName.isNotEmpty) {
      buf.writeln(
        'subscription_context: тариф «$tariffName». Не рекламируй другой тариф без конкретной задачи владельца.',
      );
    }
    return buf.toString().trim();
  }

  static Future<Map<String, dynamic>> contextMap({
    required SharedPreferences prefs,
    required int carId,
    required int mileage,
    String voltage = '',
    String movement = '',
    bool hasTracker = false,
    String tariffName = '',
    Map<String, dynamic>? weather,
    List<Map<String, dynamic>> refuels = const [],
    bool oilMileageMissing = false,
    DateTime? now,
  }) async {
    final stored = await notes(prefs, carId);
    final fresh = weatherFresh(weather, now: now);
    final fuel = fuelComparison(refuels, now ?? DateTime.now());
    final known = prefs.getStringList(_featuresKey(carId)) ?? const <String>[];
    final gender = CarGenderGrammar.persona(
      (prefs.getString('car_${carId}_car_gender') ?? '').trim(),
    );
    final technical = <String, Object>{
      'mileage_km': mileage,
      if (voltage.trim().isNotEmpty) 'voltage': voltage.trim(),
      if (movement.trim().isNotEmpty) 'movement': movement.trim(),
      if (oilMileageMissing) 'oil_mileage_recorded': false,
    };
    if (fuel != null) technical.addAll(fuel);
    return {
      'gender': gender,
      'notes': [
        for (final note in stored.reversed.take(4))
          {'kind': note.kind, 'text': note.text},
      ],
      'technical': technical,
      'known_features': known,
      'has_tracker': hasTracker,
      if (tariffName.trim().isNotEmpty) 'tariff_name': tariffName.trim(),
      'weather_fresh': fresh,
      if (fresh && weather != null && weather['temperature_c'] != null)
        'weather_c': weather['temperature_c'],
      'policy': 'no_invented_facts,no_repeat,no_unsolicited_tariff',
    };
  }

  static String _flowNorm(String text) => text
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[?!.,…]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// «Нет» на уточнение. Само по себе ничего не отменяет в базе.
  static bool isDecline(String text) {
    final t = _flowNorm(text);
    if (t.isEmpty || t.length > 48) return false;
    if (t == 'нет' ||
        t == 'неа' ||
        t == 'не хочу' ||
        t == 'не надо' ||
        t == 'не нужно' ||
        t == 'отмена') {
      return true;
    }
    if (t.startsWith('не надо') ||
        t.startsWith('не нужно') ||
        t.startsWith('не хочу') ||
        t.startsWith('отмена')) {
      return true;
    }
    return t.startsWith('нет') &&
        (t.contains('потом') || t.contains('отмен') || t.contains('не запис'));
  }

  /// «Не знаю» — не повод повторять тот же вопрос.
  static bool isUnsure(String text) {
    final t = _flowNorm(text);
    if (t.isEmpty || t.length > 36) return false;
    return t == 'не знаю' ||
        t == 'хз' ||
        t == 'без понятия' ||
        t == 'понятия не имею';
  }

  /// Короткое согласие без цифр и без новой команды.
  static bool isBareAgreement(String text) {
    final t = _flowNorm(text);
    if (t.isEmpty || t.length > 24) return false;
    return t == 'да' ||
        t == 'ага' ||
        t == 'угу' ||
        t == 'конечно' ||
        t == 'давай';
  }

  /// Короткий ответ имеет смысл только вместе с предыдущей репликой.
  static bool isConversationalFollowUp(String text) {
    final t = _flowNorm(text);
    if (t.isEmpty || t.length > 42) return false;
    if (RegExp(r'запиш|добав|внеси|завед|заглуш|открой|закрой').hasMatch(t)) {
      return false;
    }
    if (isDecline(text) || isUnsure(text) || isBareAgreement(text)) return true;
    return t == 'тоже' ||
        t == 'я тоже' ||
        t == 'и я' ||
        t == 'почему' ||
        t == 'а почему' ||
        t == 'и почему' ||
        t == 'а дальше' ||
        t == 'дальше' ||
        t == 'и что' ||
        t == 'продолжай' ||
        t == 'кстати' ||
        t == 'кстати еще вопрос' ||
        t == 'еще вопрос' ||
        t == 'а что еще' ||
        t == 'что еще';
  }

  /// Как продолжить реплику. Текст переписки в лог не пишется.
  static ConversationTurn readFlow({
    required String userText,
    String lastAssistant = '',
  }) {
    final t = _flowNorm(userText);
    final asks = userText.contains('?') || t.startsWith('как ') || t.startsWith('почему ');
    final previous = lastAssistant.toLowerCase().replaceAll('ё', 'е');
    final asked = previous.contains('?');
    final aboutCar = RegExp(
      r'масл|колодк|сервис|пробег|заправ|расход|тормоз|фильтр|акб|аккумул',
    ).hasMatch('$t $previous');
    var state = 'chat';
    var move = 'answer';
    if (RegExp(r'привет|здравств|добрый|как дела|как ты').hasMatch(t)) {
      state = 'greeting';
      move = 'interest';
    } else if (RegExp(r'устал|настроен|грустн|плохо|тяжело|не очень').hasMatch(t)) {
      state = 'support';
      move = 'support';
    } else if (t == 'почему' || t == 'а почему' || t == 'и почему') {
      state = 'explain';
      move = 'explain';
    } else if (t == 'а дальше' || t == 'дальше' || t == 'продолжай' || t == 'и что') {
      state = 'continuation';
      move = 'continue';
    } else if (t.startsWith('кстати') || t.contains('еще вопрос')) {
      state = 'topic_shift';
      move = 'close';
    } else if (isDecline(userText)) {
      state = 'closing';
      move = 'close';
    } else if (isUnsure(userText)) {
      state = 'clarify';
      move = 'close';
    } else if (isBareAgreement(userText) || t == 'тоже' || t == 'я тоже' || t == 'и я') {
      state = 'continuation';
      move = asked ? 'interest' : 'answer';
    } else if (aboutCar || asks) {
      state = 'discussion';
      move = 'explain';
    }
    return ConversationTurn(state: state, move: move, instruction: _flowInstruction(state, move));
  }

  static String _flowInstruction(String state, String move) {
    final step = switch (move) {
      'explain' => 'Объясни предыдущую мысль. Новый вопрос не добавляй.',
      'continue' => 'Продолжи предыдущую тему ещё одним шагом. Вопрос не обязателен.',
      'support' =>
        'Поддержи одним внимательным откликом. Не будь психологом и не делай выводов о состоянии человека. Если он не хочет рассказывать — остановись.',
      'interest' => 'Можно один вопрос, и только по текущей теме.',
      'close' => 'Коротко прими ответ и остановись. Тот же вопрос не повторяй.',
      _ => 'Дай прямой ответ. Вопрос добавляй только если без него просьбу не выполнить.',
    };
    return 'ХОД РАЗГОВОРА: состояние=$state, продолжение=$move. $step '
        'Короткие «тоже», «да», «нет», «почему», «не знаю», «а дальше» относятся к предыдущей реплике. '
        'Из короткого «да» или «нет» не записывай расход, заправку и обслуживание. '
        'Не заканчивай каждую реплику вопросом. Не используй как шаблон: '
        '«А ты как?», «Хочешь прокатиться?», «Может, что-нибудь проверим?», '
        '«Чем ещё могу помочь?», «Что тебя интересует?». '
        'Если тема не про машину — не возвращай разговор к сервису, пробегу и поездке. '
        'Не выдумывай пробег, поломки и расходы. '
        'Инициатива только по заметке из памяти и не в каждом ответе.';
  }
}

/// Состояние беседы и выбранный способ продолжения.
class ConversationTurn {
  const ConversationTurn({
    required this.state,
    required this.move,
    required this.instruction,
  });

  final String state;
  final String move;
  final String instruction;
}
