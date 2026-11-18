import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/chat_message_router.dart';
import '../services/virtual_odometer_service.dart';
import '../utils/constants.dart';

/// Первичное знакомство в чате: машина задаёт вопросы, данные пишет в prefs.
class ChatOnboardingService {
  ChatOnboardingService._();

  static const fieldOrder = <String>[
    'brand',
    'model',
    'generation',
    'year',
    'nickname',
    'engine',
    'mileage',
    'vin',
    'owner_name',
    'personality_type',
  ];

  static String _collectedKey(int carId) => 'chat_onboarding_collected_$carId';
  static String _welcomeKey(int carId) => 'chat_onboarding_welcome_$carId';
  static String _resumeKey(int carId) => 'chat_onboarding_resume_$carId';
  static String _serverStepKey(int carId) => 'chat_onboarding_server_step_$carId';
  static String _skippedKey(int carId) => 'chat_onboarding_skipped_$carId';

  static Set<String> _loadSkipped(SharedPreferences prefs, int carId) {
    final raw = prefs.getString(_skippedKey(carId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => e.toString()).toSet();
    } catch (_) {
      return {};
    }
  }

  static Future<void> _markSkipped(
    SharedPreferences prefs,
    int carId,
    String key,
  ) async {
    final s = _loadSkipped(prefs, carId)..add(key);
    await prefs.setString(_skippedKey(carId), jsonEncode(s.toList()));
  }

  static bool _skipTopicChange(ChatMessageRoute route) {
    return route == ChatMessageRoute.aiAssistant ||
        route == ChatMessageRoute.casualGreeting ||
        route == ChatMessageRoute.appCapabilities;
  }

  static Future<bool> isActive({
    required Car car,
    required AuthProvider auth,
    required SharedPreferences prefs,
  }) async {
    if (auth.isOfflineStyleAccount) return false;
    if (car.isTestCar) return false;
    final first = prefs.getBool('is_first_launch_${car.id}') ?? true;
    if (!first) return false;
  if (_firstMissing(car, prefs) == null) return false;
    return true;
  }

  static String? _firstMissing(Car car, SharedPreferences prefs) {
    final collected = _loadCollected(prefs, car.id);
    final skipped = _loadSkipped(prefs, car.id);
    for (final k in fieldOrder) {
      if (skipped.contains(k)) continue;
      final fromCollected = collected[k]?.trim();
      if (fromCollected != null && fromCollected.isNotEmpty) continue;
      final fromCar = _valueFromCar(car, k)?.trim();
      if (fromCar != null && fromCar.isNotEmpty) continue;
      final fromPrefs = prefs.getString('car_${car.id}_$k')?.trim();
      if (fromPrefs != null && fromPrefs.isNotEmpty) continue;
      if (k == 'owner_name') {
        final owner =
            prefs.getString('car_${car.id}_${AppConstants.ownerNameSuffix}')?.trim();
        if (owner != null && owner.isNotEmpty) continue;
      }
      return k;
    }
    return null;
  }

  static String? _valueFromCar(Car car, String key) {
    switch (key) {
      case 'brand':
        return car.brand;
      case 'model':
        return car.model;
      case 'year':
        final y = car.year;
        return (y != null && y > 0) ? y.toString() : null;
      case 'nickname':
        return car.nickname;
      case 'engine':
        return null;
      case 'mileage':
        return car.currentMileage > 0 ? car.currentMileage.toString() : null;
      case 'vin':
        return car.vin;
      case 'personality_type':
        return car.personalityType;
      default:
        return null;
    }
  }

  static Map<String, String> _loadCollected(SharedPreferences prefs, int carId) {
    final raw = prefs.getString(_collectedKey(carId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> _saveCollected(
    SharedPreferences prefs,
    int carId,
    Map<String, String> map,
  ) async {
    await prefs.setString(_collectedKey(carId), jsonEncode(map));
  }

  static bool welcomeDone(SharedPreferences prefs, int carId) =>
      prefs.getBool(_welcomeKey(carId)) ?? false;

  static Future<void> markWelcomeDone(SharedPreferences prefs, int carId) async {
    await prefs.setBool(_welcomeKey(carId), true);
  }

  static Future<void> markResumePending(SharedPreferences prefs, int carId) async {
    await prefs.setBool(_resumeKey(carId), true);
  }

  static bool resumePending(SharedPreferences prefs, int carId) =>
      prefs.getBool(_resumeKey(carId)) ?? false;

  static Future<void> clearResumePending(SharedPreferences prefs, int carId) async {
    await prefs.remove(_resumeKey(carId));
  }

  static String openingMessage(Car car) {
    final dn = car.getDisplayName();
    return 'Привет! Я $dn — только что «ожил» в Car Soul. '
        'Хочу пару минут познакомиться: запомню марку, пробег, как ты меня зовёшь — '
        'чтобы дальше помогать с сервисом и расходами по делу.\n\n'
        'Можешь ответить на вопросы по одному, а если нужно срочно другое — спрашивай: '
        'к теме знакомства вернусь сама, как только закончим дело.';
  }

  static String questionForField(String key, Car car) {
    switch (key) {
      case 'brand':
        return 'Начнём с марки: кто я по паспорту? Например Toyota, Kia, Lada.';
      case 'model':
        return 'А модель какая? Camry, Rio, Vesta…';
      case 'generation':
        return 'Поколение помнишь? Можно коротко — «Camry XV70» или «не знаю», тогда пропустим.';
      case 'year':
        return 'Год выпуска? Нужен, чтобы не путать типичные болячки разных лет.';
      case 'nickname':
        return 'Как меня звать в чате? Придумай кличку — или оставь как в гараже.';
      case 'engine':
        return 'Двигатель: объём и мотор, если знаешь. Например «1.6», «2.0 SkyActiv».';
      case 'mileage':
        return 'Какой сейчас пробег по одометру, в километрах?';
      case 'vin':
        return 'VIN на 17 знаков — если под рукой. Или напиши «позже», доберём в документах.';
      case 'owner_name':
        return 'Как мне к тебе обращаться? Имя или как привык.';
      case 'personality_type':
        return 'Какой у меня характер в чате: заботливый, шутник, спокойный, энергичный? '
            'Можно своими словами.';
      default:
        return 'Расскажи ещё немного о себе и обо мне — так мне проще быть полезной.';
    }
  }

  static Future<String?> nextQuestionOrComplete(
    Car car,
    SharedPreferences prefs,
  ) async {
    final key = _firstMissing(car, prefs);
    if (key == null) {
      await _finalizeOnboarding(car, prefs);
      return null;
    }
    return questionForField(key, car);
  }

  static String resumeNudge(Car car, SharedPreferences prefs) {
    final key = _firstMissing(car, prefs);
    if (key == null) return '';
    return 'Вернусь к знакомству — осталось чуть-чуть. ${questionForField(key, car)}';
  }

  static bool isTopicChange(ChatMessageRoute route) => !_skipTopicChange(route);

  /// null = не наше; handled=false — не распознали ответ; handled=true — ответ принят.
  static Future<({bool handled, String reply, bool completed})?> tryHandleMessage({
    required Car car,
    required AuthProvider auth,
    required SharedPreferences prefs,
    required String text,
    required ChatMessageRoute route,
  }) async {
    final active = await isActive(car: car, auth: auth, prefs: prefs);
    if (!active) return null;

    if (isTopicChange(route)) {
      await markResumePending(prefs, car.id);
      return null;
    }

    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    if (!welcomeDone(prefs, car.id)) {
      await markWelcomeDone(prefs, car.id);
      await _syncServerAck(auth, car);
      final q = await nextQuestionOrComplete(car, prefs);
      if (q == null) {
        return (
          handled: true,
          reply: completionText(car),
          completed: true,
        );
      }
      return (
        handled: true,
        reply: 'Отлично, поехали. $q',
        completed: false,
      );
    }

    final key = _firstMissing(car, prefs);
    if (key == null) {
      await _finalizeOnboarding(car, prefs);
      return (
        handled: true,
        reply: completionText(car),
        completed: true,
      );
    }

    final parsed = _parseField(key, trimmed);
    if (parsed == null) {
      return (
        handled: true,
        reply: 'Не уловила ответ для этого пункта. ${questionForField(key, car)}',
        completed: false,
      );
    }

    if (parsed == '__skip__') {
      await _markSkipped(prefs, car.id, key);
    } else {
      await _persistField(car, prefs, key, parsed);
      unawaited(_syncServerAnswer(auth, car, parsed, prefs));
    }

    await clearResumePending(prefs, car.id);

    final ack = _ackForField(key, parsed);
    final next = await nextQuestionOrComplete(car, prefs);
    if (next == null) {
      return (
        handled: true,
        reply: '$ack\n\n${completionText(car)}',
        completed: true,
      );
    }
    return (
      handled: true,
      reply: '$ack $next',
      completed: false,
    );
  }

  static String _ackForField(String key, String value) {
    if (value == '__skip__') {
      return 'Ладно, к этому вернёмся позже.';
    }
    switch (key) {
      case 'nickname':
        return 'Запомнила имя.';
      case 'mileage':
        return 'Пробег записала.';
      case 'owner_name':
        return 'Приятно познакомиться.';
      default:
        return 'Записала.';
    }
  }

  static String? _parseField(String key, String text) {
    final t = text.trim();
    final low = t.toLowerCase().replaceAll('ё', 'е');
    if (low == 'позже' ||
        low == 'пропусти' ||
        low == 'не знаю' ||
        low == 'не помню' ||
        low.contains('потом')) {
      return '__skip__';
    }

    switch (key) {
      case 'year':
        final m = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(t);
        if (m != null) return m.group(1);
        final n = int.tryParse(t.replaceAll(RegExp(r'[^\d]'), ''));
        if (n != null && n >= 1950 && n <= DateTime.now().year + 1) {
          return n.toString();
        }
        return null;
      case 'mileage':
        final digits = t.replaceAll(RegExp(r'[^\d]'), '');
        final n = int.tryParse(digits);
        if (n != null && n >= 0 && n < 5000000) return n.toString();
        return null;
      case 'vin':
        final compact = t.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
        if (compact.length == 17) return compact;
        if (low.contains('позже')) return '__skip__';
        return null;
      case 'personality_type':
        if (low.contains('шут') || low.contains('юмор')) return 'humor';
        if (low.contains('забот') || low.contains('добр')) return 'careful';
        if (low.contains('споко') || low.contains('ровн')) return 'calm';
        if (low.contains('энер') || low.contains('задор')) return 'energetic';
        if (low.contains('внимат')) return 'attentive';
        return t.length <= 40 ? 'careful' : null;
      default:
        if (t.length < 2 || t.length > 120) return null;
        return t;
    }
  }

  static Future<void> _persistField(
    Car car,
    SharedPreferences prefs,
    String key,
    String value,
  ) async {
    final collected = _loadCollected(prefs, car.id);
    if (value.isNotEmpty) {
      collected[key] = value;
    } else {
      collected.remove(key);
    }
    await _saveCollected(prefs, car.id, collected);

    final prefix = 'car_${car.id}_';
    if (value.isEmpty) return;

    switch (key) {
      case 'brand':
        await prefs.setString('${prefix}brand', value);
        break;
      case 'model':
        await prefs.setString('${prefix}model', value);
        break;
      case 'generation':
        await prefs.setString('${prefix}generation', value);
        break;
      case 'year':
        await prefs.setString('${prefix}year', value);
        break;
      case 'nickname':
        await prefs.setString('${prefix}nickname', value);
        break;
      case 'engine':
        await prefs.setString('${prefix}engine', value);
        break;
      case 'mileage':
        await prefs.setString('${prefix}mileage', value);
        final n = int.tryParse(value);
        if (n != null) {
          await VirtualOdometerService.setManualBaseMileage(
            carId: car.id,
            baseMileage: n,
          );
        }
        break;
      case 'vin':
        await prefs.setString('${prefix}vin', value);
        break;
      case 'owner_name':
        await prefs.setString(
          '$prefix${AppConstants.ownerNameSuffix}',
          value,
        );
        break;
      case 'personality_type':
        await prefs.setString('${prefix}personality_type', value);
        break;
    }
  }

  static String completionText(Car car) {
    final name = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();
    return 'Спасибо! Базовые данные о $name у меня есть — можно работать: '
        'сервис, расходы, напоминания. Если что-то забыл — напиши, допишем в «Данные автомобиля».';
  }

  static Future<void> _finalizeOnboarding(
    Car car,
    SharedPreferences prefs,
  ) async {
    await prefs.setBool('is_first_launch_${car.id}', false);
    await clearResumePending(prefs, car.id);
  }

  static Future<void> restartForCar(SharedPreferences prefs, int carId) async {
    await prefs.setBool('is_first_launch_$carId', true);
    await prefs.remove(_collectedKey(carId));
    await prefs.remove(_welcomeKey(carId));
    await prefs.remove(_resumeKey(carId));
    await prefs.remove(_serverStepKey(carId));
    await prefs.remove(_skippedKey(carId));
  }

  static Future<void> _syncServerAck(AuthProvider auth, Car car) async {
    final api = auth.apiService;
    if (isOfflineSessionToken(api.token)) return;
    try {
      await api.startOnboarding(carId: car.id, cargonomicaId: car.cargonomicaId);
      await api.answerOnboardingQuestion(
        carId: car.id,
        questionId: -1,
        answer: 'ok',
      );
    } catch (_) {}
  }

  static Future<void> _syncServerAnswer(
    AuthProvider auth,
    Car car,
    String answer,
    SharedPreferences prefs,
  ) async {
    final api = auth.apiService;
    if (isOfflineSessionToken(api.token)) return;
    try {
      var step = prefs.getInt(_serverStepKey(car.id));
      if (step == null) {
        await api.startOnboarding(carId: car.id, cargonomicaId: car.cargonomicaId);
        step = 0;
      }
      final resp = await api.answerOnboardingQuestion(
        carId: car.id,
        questionId: step ?? 0,
        answer: answer,
      );
      await prefs.setInt(_serverStepKey(car.id), resp['step'] as int? ?? step! + 1);
    } catch (_) {}
  }
}
