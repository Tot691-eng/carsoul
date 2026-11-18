import 'package:car_soul_flutter/models/chat_message.dart';
import 'package:car_soul_flutter/services/api_service.dart';
import 'package:car_soul_flutter/services/car_personality_voice.dart';
import 'package:car_soul_flutter/services/car_speech_service.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:car_soul_flutter/utils/chat_intent.dart';
import 'package:car_soul_flutter/utils/chat_thread_context.dart';
import 'package:car_soul_flutter/utils/service_component_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

ChatRouteContext _ctx(String text) => ChatRouteContext(
      text: text,
      eveningAwaitingTripReply: false,
      hasPendingNewsArticle: false,
      inDiagnosticSession: false,
    );

void main() {
  test('nginx 504 is never shown as the car reply', () {
    const html = '<html><head><title>504 Gateway Time-out</title></head>'
        '<body><center><h1>504 Gateway Time-out</h1></center>'
        '<center>nginx/1.24.0 (Ubuntu)</center></body></html>';
    expect(ApiService.looksLikeUpstreamTimeout(html), isTrue);
    final shown = ApiService.userMessage(Exception(html));
    expect(shown.toLowerCase(), isNot(contains('nginx')));
    expect(shown.toLowerCase(), isNot(contains('gateway')));
    expect(shown, isNot(contains('504')));
    expect(shown.toLowerCase(), isNot(contains('exception')));
    expect(shown.toLowerCase(), isNot(contains('traceback')));
    final spoken = CarSpeechService.cleanForSpeech(html);
    expect(spoken.toLowerCase(), isNot(contains('nginx')));
    expect(spoken.toLowerCase(), isNot(contains('gateway')));
  });

  test('slow reply stays in character and does not claim a save', () {
    final line = CarPersonalityVoice.serverSlowReply(
      'careful',
      female: true,
      mentionUnsaved: true,
    );
    expect(line, contains('задумалась'));
    expect(line, contains('не сохранила'));
    expect(line.toLowerCase(), isNot(contains('504')));
    expect(line.toLowerCase(), isNot(contains('nginx')));
    expect(line.toLowerCase(), isNot(contains('exception')));
    final male = CarPersonalityVoice.serverSlowReply('humor', female: false);
    expect(male, contains('задумался'));
    expect(male, isNot(contains('не сохранил')));
  });

  test('chat history sent to the model stays bounded', () {
    final all = List<ChatMessage>.generate(
      40,
      (i) => ChatMessage.user('сообщение $i'),
    );
    final slice = ChatThreadContext.sliceForAi(all: all, maxMessages: 10);
    expect(slice, hasLength(10));
    expect(slice.first.text, 'сообщение 30');
    expect(slice.last.text, 'сообщение 39');
  });

  test('fuel, service, expense and reminder do not swap roles', () {
    expect(ChatIntent.isFuelEntryContext('Запиши заправку'), isTrue);
    expect(ChatIntent.isServiceMaintenanceEntry('Запиши заправку'), isFalse);
    expect(ChatIntent.isEconomyEntryRequest('Запиши заправку'), isTrue);
    expect(
      ChatMessageRouter.resolve(_ctx('Запиши заправку')),
      ChatMessageRoute.localServiceExpense,
    );

    expect(ChatIntent.isFuelEntryContext('Я заправился'), isTrue);
    expect(ChatIntent.isFuelEntryContext('Залил 40 литров'), isTrue);
    expect(ChatIntent.isFuelEntryContext('Потратил на бензин 2500 рублей'), isTrue);
    expect(ChatIntent.isServiceMaintenanceEntry('Потратил на бензин 2500 рублей'), isFalse);

    expect(ChatIntent.isServiceMaintenanceEntry('Запиши замену масла'), isTrue);
    expect(ChatIntent.isFuelEntryContext('Запиши замену масла'), isFalse);
    expect(ChatIntent.isServiceMaintenanceEntry('Запиши ремонт'), isTrue);
    expect(ChatIntent.isFuelEntryContext('Запиши ремонт'), isFalse);
    expect(ChatIntent.isServiceMaintenanceEntry('Добавь замену тормозных колодок'), isTrue);
    expect(ChatIntent.isServiceMaintenanceEntry('Запиши замену аккумулятора'), isTrue);

    expect(ChatIntent.economyCategoryFromText('Запиши расход на мойку'), 'wash');
    expect(ChatIntent.isServiceMaintenanceEntry('Запиши расход на мойку'), isFalse);
    expect(ChatIntent.economyCategoryFromText('Запиши оплату парковки'), 'parking');

    expect(ChatIntent.isPlanOrReminder('Напомни поменять масло'), isTrue);
    expect(ChatIntent.isServiceMaintenanceEntry('Напомни поменять масло'), isFalse);
    expect(ChatIntent.isEconomyEntryRequest('Напомни поменять масло'), isFalse);
    expect(ChatIntent.needsFullAiCommand('Напомни поменять масло'), isFalse);
    expect(
      ChatMessageRouter.resolve(_ctx('Напомни поменять масло')),
      ChatMessageRoute.planReminder,
    );
    expect(
      ChatMessageRouter.resolve(_ctx('Запланируй замену колодок')),
      ChatMessageRoute.planReminder,
    );

    expect(
      ChatMessageRouter.resolve(_ctx('Когда я заправлялся?')),
      ChatMessageRoute.localReports,
    );
    expect(
      ChatMessageRouter.resolve(_ctx('Покажи последние заправки')),
      ChatMessageRoute.localReports,
    );
    expect(ChatIntent.isPastHistoryQuery('Когда меняли масло?'), isTrue);
    expect(ChatIntent.isEconomyEntryRequest('Когда меняли масло?'), isFalse);
  });

  test('short answer continues the pending entry and a new command does not', () {
    expect(ChatIntent.parseQuantity('Сорок').bare, 40);
    expect(ChatIntent.parseQuantity('40 литров').liters, 40);
    expect(ChatIntent.parseQuantity('на 3000 рублей').rubles, 3000);
    expect(ChatIntent.parseQuantity('две тысячи').bare, 2000);
    expect(ChatIntent.parseQuantity('тысячу рублей').rubles, 1000);
    expect(ChatIntent.parseQuantity('пятьсот рублей').rubles, 500);
    expect(ChatIntent.parseQuantity('две с половиной тысячи рублей').rubles, 2500);
    expect(
      ChatIntent.parseQuantity('Запиши заправку на две с половиной тысячи рублей').rubles,
      2500,
    );
    expect(ChatIntent.parseQuantity('две тысячи пятьсот рублей').rubles, 2500);
    expect(ChatIntent.parseQuantity('полторы тысячи').bare, 1500);
    expect(ChatIntent.parseQuantity('сорок литров').liters, 40);
    expect(ChatIntent.parseQuantity('сорок рублей').rubles, 40);
    expect(
      ChatIntent.parseQuantity('запиши заправку сорок литров девяносто пятого').liters,
      40,
    );
    expect(ChatIntent.parseQuantity('Привет, Птичка').isEmpty, isTrue);
    expect(ChatIntent.isNewTopic('Сорок'), isFalse);
    expect(ChatIntent.isNewTopic('40'), isFalse);
    expect(ChatIntent.isNewTopic('Запиши замену масла'), isTrue);
    expect(ChatIntent.isNewTopic('Напомни поменять масло'), isTrue);
    expect(ChatIntent.isShortServiceFollowUp('А что ещё нужно проверить?'), isTrue);
  });

  test('component phrases use the right case', () {
    final samples = ServiceComponentMatcher.grammarSamples();
    expect(samples.length, greaterThanOrEqualTo(30));
    expect(
      samples,
      contains('Когда пора менять тормозные колодки?'),
    );
    expect(
      samples,
      contains('По замене тормозных колодок у нас пока нет записи.'),
    );
    expect(
      samples,
      contains('Я рекомендую проверить состояние моторного масла.'),
    );
    expect(
      samples,
      contains('Когда пора менять свечи зажигания?'),
    );
    expect(
      samples,
      contains('По замене воздушного фильтра у нас пока нет записи.'),
    );
    expect(
      samples,
      contains('По замене топливного фильтра у нас пока нет записи.'),
    );
    expect(
      samples,
      contains('Когда пора менять тормозную жидкость?'),
    );
    expect(
      samples,
      contains('Я рекомендую проверить состояние аккумулятора.'),
    );
    expect(
      samples,
      contains('По замене ремня ГРМ у нас пока нет записи.'),
    );
    for (final line in samples) {
      expect(line.contains('по замене тормозные колодки'), isFalse);
      expect(line.contains('по замене моторное масло'), isFalse);
      expect(line.contains('по замене воздушный фильтр'), isFalse);
      expect(line.contains('менять тормозная жидкость'), isFalse);
    }

    final missing = ServiceComponentMatcher.formatComponentLine(
      {'id': 'brakes', 'interval_km': 30000},
      120000,
    );
    expect(missing, isNotNull);
    expect(missing!, contains('По замене тормозных колодок'));
    expect(missing.contains('По тормозные колодки'), isFalse);
    expect(missing.contains('по замене тормозные колодки'), isFalse);

    final soon = ServiceComponentMatcher.formatComponentLine(
      {
        'id': 'oil',
        'interval_km': 10000,
        'last_replaced_km': 100000,
      },
      105000,
    );
    expect(soon, contains('замена моторного масла'));
    expect(soon, isNot(contains('замена: масло')));
  });

  test('speech drops emoji and markdown but keeps numbers, dates and codes', () {
    final hello = CarSpeechService.cleanForSpeech('Отлично, хозяин! 🤝');
    expect(hello.toLowerCase(), contains('отлично'));
    expect(hello.toLowerCase(), contains('хозяин'));
    expect(hello, isNot(contains('🤝')));

    final marked = CarSpeechService.cleanForSpeech('**Отлично**\n- пункт');
    expect(marked, isNot(contains('*')));
    expect(marked.toLowerCase(), contains('отлично'));
    expect(marked.toLowerCase(), contains('пункт'));

    final units = CarSpeechService.cleanForSpeech('Расход составил 8,4 л на 100 км.');
    expect(units, contains('литр'));
    expect(units, contains('километр'));
    expect(units, isNot(contains('🤝')));

    final dated = CarSpeechService.cleanForSpeech('Замена 12.11.2026, ошибка P0301.');
    expect(dated.toLowerCase(), contains('ноябр'));
    expect(dated.toLowerCase(), contains('ноль'));
    expect(dated.toLowerCase(), isNot(contains('триста')));
  });

  test('tts keeps terms and drops decoration', () {
    final cases = <String, List<String>>{
      'Я рада, что мы разобрались. 🤝': ['рада', 'разобрались'],
      'Отлично, хозяин! 🤝🔥': ['отлично'],
      '**жирный** и _курсив_': ['жирный', 'курсив'],
      'Смотри [экономику](https://example.com/a)': ['экономику'],
      '12,5 литра': ['литр'],
      '95-й бензин': ['бензин'],
      '12.11.2026': ['ноябр'],
      'Ошибка ABS и ESP': ['а бэ эс', 'е эс пэ'],
      'GPS и GLONASS': ['джи пи эс', 'глонасс'],
      'Citroën C4': ['ситроен'],
      '<b>Привет</b>': ['привет'],
      'P0301 на холостых': ['ноль'],
      '8,4 л на 100 км': ['литр', 'километр'],
      'ОСАГО до мая': ['о са го'],
      'АКБ села': ['аккумулятор'],
      'ремень ГРМ': ['газораспределительный'],
      '★★★ готово': ['готово'],
      'Первая мысль.\n\nВторая мысль.': ['первая', 'вторая'],
      'минус 5 градусов': ['минус'],
      'VIN XTA211440C1234567 остаётся': ['xta211440c1234567'],
    };
    expect(cases.length, greaterThanOrEqualTo(20));
    for (final entry in cases.entries) {
      final spoken = CarSpeechService.cleanForSpeech(entry.key).toLowerCase();
      expect(spoken, isNot(contains('🤝')));
      expect(spoken, isNot(contains('*')));
      expect(spoken, isNot(contains('<b>')));
      expect(spoken, isNot(contains('http')));
      for (final piece in entry.value) {
        expect(spoken, contains(piece), reason: entry.key);
      }
    }
  });

  test('вопрос о цене бензина не открывает запись заправки', () {
    const price = 'Кстати, как думаешь, сколько сейчас стоит бензин?';
    expect(ChatIntent.isEconomyEntryRequest(price), isFalse);
    expect(ChatIntent.needsFullAiCommand(price), isFalse);
    expect(ChatIntent.isNewTopic(price), isTrue);
    expect(ChatIntent.wantsDraftResume('А теперь вернёмся к заправке'), isTrue);
    expect(ChatIntent.wantsDraftResume('Сорок'), isFalse);
    expect(
      ChatMessageRouter.resolve(_ctx('Запиши заправку')),
      ChatMessageRoute.localServiceExpense,
    );
    expect(
      ChatMessageRouter.resolve(_ctx('Запиши ремонт')),
      ChatMessageRoute.localServiceExpense,
    );
    expect(
      ChatMessageRouter.resolve(_ctx('Напомни поменять масло')),
      isNot(ChatMessageRoute.localServiceExpense),
    );
  });
}
