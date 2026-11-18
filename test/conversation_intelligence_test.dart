import 'package:car_soul_flutter/services/car_auto_news_service.dart';
import 'package:car_soul_flutter/services/car_engagement_policy.dart';
import 'package:car_soul_flutter/services/car_travel_ideas_service.dart';
import 'package:car_soul_flutter/services/conversation_intelligence.dart';
import 'package:car_soul_flutter/utils/time_aware_greeting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('1. приветствие зависит от времени суток', () {
    expect(
      TimeAwareGreeting.shortGreeting(DateTime(2026, 11, 14, 9)),
      'Доброе утро.',
    );
    expect(
      TimeAwareGreeting.shortGreeting(DateTime(2026, 11, 14, 20)),
      'Добрый вечер.',
    );
  });

  test('2-3. план запоминается и вспоминается один раз', () async {
    const carId = 7;
    await ConversationIntelligence.observeUserText(
      carId: carId,
      text: 'В субботу собираемся в Питер',
    );
    final first = await ConversationIntelligence.greetingRecall(carId);
    expect(first, contains('Питер'));
    final second = await ConversationIntelligence.greetingRecall(carId);
    expect(second, isNull);
  });

  test('4-6. пробел в обслуживании и чек не называются поломкой', () {
    final text = ConversationIntelligence.formatPrompt(
      gender: 'male',
      moodPhrase: '',
      notes: [
        CarMemoryNote(
          kind: 'task',
          text: 'Надо записать чек из сервиса',
          savedAtMs: 1,
        ),
      ],
      oilMileageMissing: true,
    );
    expect(text, contains('пробег последней замены масла не записан'));
    expect(text, contains('Не называй это поломкой'));
    expect(text, contains('чек из сервиса'));
  });

  test('7-8. расходы берутся только из записей', () {
    final empty = ConversationIntelligence.fuelComparison(const [], DateTime(2026, 11, 14));
    expect(empty, isNull);
    final compared = ConversationIntelligence.fuelComparison(
      [
        {'date': '02.10.2026', 'costRub': 4000},
        {'date': '03.11.2026', 'costRub': 8400},
      ],
      DateTime(2026, 11, 14),
    );
    expect(compared?['fuel_rub_this_month'], 8400);
    expect(compared?['fuel_rub_prev_month'], 4000);
    expect(compared?['fuel_change'], 'higher_than_previous_month');
    final prompt = ConversationIntelligence.formatPrompt(
      gender: 'female',
      moodPhrase: '',
      notes: const [],
      fuel: compared,
    );
    expect(prompt, contains('8400'));
    expect(prompt, contains('не оценка'));
    expect(prompt, contains('Причину не утверждай'));
  });

  test('9. устаревшая погода не попадает в контекст', () {
    final now = DateTime(2026, 11, 14, 12);
    expect(
      ConversationIntelligence.weatherFresh(
        {'fetched_at': now.subtract(const Duration(hours: 2)).toIso8601String()},
        now: now,
      ),
      isTrue,
    );
    expect(
      ConversationIntelligence.weatherFresh(
        {'fetched_at': now.subtract(const Duration(hours: 8)).toIso8601String()},
        now: now,
      ),
      isFalse,
    );
    final prompt = ConversationIntelligence.formatPrompt(
      gender: 'female',
      moodPhrase: '',
      notes: const [],
      weatherFresh: false,
      weatherLine: 'завтра снег',
    );
    expect(prompt, isNot(contains('снег')));
  });

  test('10-12. маршрут, возможности и тариф не навязываются', () async {
    expect(CarTravelIdeasService.looksLikeTravelRequest('куда поехать'), isTrue);
    final prefs = await SharedPreferences.getInstance();
    await ConversationIntelligence.observeUserText(
      carId: 7,
      text: 'Что ты умеешь?',
    );
    expect(
      ConversationIntelligence.featureAlreadyKnown(prefs, 7, 'capabilities'),
      isTrue,
    );
    expect(
      ConversationIntelligence.tariffMentionAllowed(
        prefs: prefs,
        carId: 7,
        userAskedLocation: false,
        hasTracker: false,
      ),
      isFalse,
    );
    expect(
      ConversationIntelligence.tariffMentionAllowed(
        prefs: prefs,
        carId: 7,
        userAskedLocation: true,
        hasTracker: false,
      ),
      isTrue,
    );
    expect(
      ConversationIntelligence.tariffMentionAllowed(
        prefs: prefs,
        carId: 7,
        userAskedLocation: true,
        hasTracker: true,
      ),
      isFalse,
    );
  });

  test('13. обычная фраза не становится записью в память', () {
    expect(ConversationIntelligence.extractNote('Ну что, как дела?'), isNull);
    expect(
      ConversationIntelligence.extractNote('Мне нравится ездить по вечерам без пробок'),
      isNotNull,
    );
  });

  test('14. повтор той же заметки не копится', () async {
    await ConversationIntelligence.observeUserText(
      carId: 7,
      text: 'Завтра поедем на дачу и проверим шины',
    );
    await ConversationIntelligence.observeUserText(
      carId: 7,
      text: 'Завтра поедем на дачу и проверим шины',
    );
    final prefs = await SharedPreferences.getInstance();
    final stored = await ConversationIntelligence.notes(prefs, 7);
    expect(stored, hasLength(1));
  });

  test('15. без измерения напряжение не появляется', () async {
    final prefs = await SharedPreferences.getInstance();
    final map = await ConversationIntelligence.contextMap(
      prefs: prefs,
      carId: 7,
      mileage: 12000,
    );
    final technical = map['technical'] as Map;
    expect(technical.containsKey('voltage'), isFalse);
    expect(technical['mileage_km'], 12000);
  });

  test('16-17. мужской и женский род задаются явно', () {
    final male = ConversationIntelligence.formatPrompt(
      gender: 'male',
      moodPhrase: 'спокойное',
      notes: const [],
    );
    final female = ConversationIntelligence.formatPrompt(
      gender: 'female',
      moodPhrase: 'спокойное',
      notes: const [],
    );
    expect(male, contains('vehicle_persona_gender=male'));
    expect(male, contains('я готов'));
    expect(female, contains('vehicle_persona_gender=female'));
    expect(female, contains('я готова'));
    expect(male, contains('Настроение не меняет факты'));
  });

  test('18. лишнее сообщение не уходит в тихие часы и поверх разговора', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'car_7_night_quiet_until',
      DateTime.now().add(const Duration(hours: 4)).toIso8601String(),
    );
    final quiet = ConversationIntelligence.decide(
      prefs: prefs,
      carId: 7,
      priority: TalkPriority.playful,
      voiceModeOn: true,
      kind: CasualEngagementKind.contentPersonality,
    );
    expect(quiet.allow, isFalse);
    expect(quiet.speakAloud, isFalse);
    expect(quiet.reason, 'quiet_hours');

    await prefs.remove('car_7_night_quiet_until');
    await prefs.setString('car_7_last_user_turn_at', DateTime.now().toIso8601String());
    final busy = ConversationIntelligence.decide(
      prefs: prefs,
      carId: 7,
      priority: TalkPriority.useful,
      voiceModeOn: false,
    );
    expect(busy.allow, isFalse);
    expect(busy.reason, 'user_busy');

    final alarm = ConversationIntelligence.decide(
      prefs: prefs,
      carId: 7,
      priority: TalkPriority.critical,
      voiceModeOn: false,
    );
    expect(alarm.allow, isTrue);
    expect(alarm.speakAloud, isFalse);
  });

  test('19. сбой чтения памяти не роняет общение', () async {
    expect(await ConversationIntelligence.promptBlock(0), isEmpty);
    expect(await ConversationIntelligence.greetingRecall(-1), isNull);
    expect(ConversationIntelligence.extractNote('пароль 1234 от гаража'), isNull);
  });

  test('20. новости и поездки остаются прежними входами', () {
    expect(CarAutoNewsService.looksLikeNewsRequest('новости'), isTrue);
    expect(CarTravelIdeasService.looksLikeTravelRequest('интересные места'), isTrue);
  });

  test('владелец может стереть память и отменить план', () async {
    await ConversationIntelligence.observeUserText(
      carId: 7,
      text: 'В пятницу собираемся за город',
    );
    await ConversationIntelligence.observeUserText(
      carId: 7,
      text: 'Поездка отменена, мы не едем',
    );
    final prefs = await SharedPreferences.getInstance();
    final afterCancel = await ConversationIntelligence.notes(prefs, 7);
    expect(afterCancel.where((n) => n.kind == 'plan'), isEmpty);
    await ConversationIntelligence.observeUserText(
      carId: 7,
      text: 'Мне нравится тихая музыка в дороге',
    );
    await ConversationIntelligence.observeUserText(
      carId: 7,
      text: 'Забудь всё, сотри память',
    );
    expect(await ConversationIntelligence.notes(prefs, 7), isEmpty);
  });

  test('короткий ответ продолжает тему и не становится записью', () {
    expect(ConversationIntelligence.isConversationalFollowUp('Тоже'), isTrue);
    expect(ConversationIntelligence.isConversationalFollowUp('Почему?'), isTrue);
    expect(ConversationIntelligence.isConversationalFollowUp('А дальше'), isTrue);
    expect(ConversationIntelligence.isConversationalFollowUp('Кстати, ещё вопрос'), isTrue);
    expect(ConversationIntelligence.isBareAgreement('Да'), isTrue);
    expect(ConversationIntelligence.isDecline('Нет'), isTrue);
    expect(ConversationIntelligence.isDecline('Нет, давай потом'), isTrue);
    expect(ConversationIntelligence.isUnsure('Не знаю'), isTrue);
    expect(ConversationIntelligence.isConversationalFollowUp('Запиши заправку'), isFalse);
    expect(ConversationIntelligence.isConversationalFollowUp('Сорок'), isFalse);

    final same = ConversationIntelligence.readFlow(
      userText: 'Тоже',
      lastAssistant: 'А ты сегодня как?',
    );
    expect(same.state, 'continuation');
    expect(same.instruction, contains('не записывай'));
    expect(same.instruction, contains('Не используй как шаблон'));
    expect(same.instruction, contains('Хочешь прокатиться'));

    final why = ConversationIntelligence.readFlow(
      userText: 'А почему?',
      lastAssistant: 'Можно проверить тормозные колодки.',
    );
    expect(why.state, 'explain');
    expect(why.move, 'explain');
    expect(why.instruction, contains('Новый вопрос не добавляй'));

    final mood = ConversationIntelligence.readFlow(userText: 'Что-то настроение сегодня не очень');
    expect(mood.state, 'support');
    expect(mood.instruction, contains('Не будь психологом'));

    final free = ConversationIntelligence.readFlow(
      userText: 'Как работают гибридные автомобили?',
    );
    expect(free.move, 'explain');
    expect(free.instruction, contains('не возвращай разговор к сервису'));
  });
}
