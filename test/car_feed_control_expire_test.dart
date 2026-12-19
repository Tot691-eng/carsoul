import 'package:car_soul_flutter/models/chat_message.dart';
import 'package:car_soul_flutter/models/feed_meta.dart';
import 'package:car_soul_flutter/services/car_feed_service.dart';
import 'package:car_soul_flutter/utils/hub_feed_cleanup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('просроченный статус команды не остаётся в ленте даже как последнее', () {
    final now = DateTime(2026, 11, 28, 23, 30);
    final stale = ChatMessage.ai(
      'Команда «заглушить» отправлена, но двигатель всё ещё работает. Напряжение 14.3 В.',
      topic: FeedTopic.control,
      feedType: FeedType.event,
      source: 'telemetry',
      eventKey: 'engine:1:stopIgnored',
      expiresAt: now.subtract(const Duration(seconds: 1)),
    );
    final posts = CarFeedService.build(
      messages: [stale],
      now: now,
      feelingText: '',
    );
    expect(posts.any((p) => p.text.contains('заглушить')), isFalse);
  });

  test('актуальный статус команды виден в ленте', () {
    final now = DateTime(2026, 11, 28, 23, 30);
    final live = ChatMessage.ai(
      'Завожу двигатель. Ожидаем запуска — как только заведёмся, отпишусь в чат.',
      topic: FeedTopic.control,
      feedType: FeedType.event,
      source: 'command',
      expiresAt: now.add(const Duration(minutes: 8)),
    );
    final posts = CarFeedService.build(
      messages: [live],
      now: now,
      feelingText: '',
    );
    expect(posts.any((p) => p.text.contains('Завожу')), isTrue);
  });

  test('после запуска статус запуска сразу пропадает с главной', () {
    final now = DateTime(2026, 11, 28, 23, 30);
    final started = ChatMessage.ai(
      'Запускаю двигатель.\n\nКоманда дошла до блока.',
      topic: FeedTopic.control,
      feedType: FeedType.event,
      source: 'command',
      expiresAt: HubFeedCleanup.goneNow(now),
    );
    final posts = CarFeedService.build(
      messages: [started],
      now: now,
      feelingText: '',
    );
    expect(posts.any((p) => p.text.contains('Запускаю')), isFalse);
  });

  test('снятая тревога АКБ не остаётся последним сообщением ленты', () {
    final now = DateTime(2026, 11, 28, 23, 30);
    final alert = ChatMessage.ai(
      'Критично: при стоянке напряжение 10.2 В — АКБ сильно разряжен, нужна зарядка или проверка утечки.',
      emotion: ChatMessageEmotion.alert,
      topic: FeedTopic.state,
      feedType: FeedType.criticalWarning,
      source: 'telemetry',
      eventKey: 'alert:12_park_a',
      expiresAt: HubFeedCleanup.goneNow(now),
    );
    final posts = CarFeedService.build(
      messages: [alert],
      now: now,
      feelingText: '',
    );
    expect(posts.any((p) => p.text.contains('АКБ')), isFalse);
  });

  test('статус запуска узнаётся, чужая команда — нет', () {
    expect(
      HubFeedCleanup.isEngineControlStatus(
        ChatMessage.ai('Завожу двигатель. Ожидаем запуска.'),
      ),
      isTrue,
    );
    expect(
      HubFeedCleanup.isEngineControlStatus(
        ChatMessage.ai('Закрываю двери.\n\nКоманда дошла до блока.'),
      ),
      isFalse,
    );
    expect(
      HubFeedCleanup.isEngineFailureStatus(
        ChatMessage.ai(
          'Не вижу, что двигатель завёлся: напряжение осталось прежним.',
        ),
      ),
      isTrue,
    );
  });

  test('тревога АКБ узнаётся, сервисное масло — нет', () {
    expect(
      HubFeedCleanup.isVoltageAlert(
        ChatMessage.ai(
          'Предупреждение: при стоянке 10.8 В — аккумулятор разряжен.',
          emotion: ChatMessageEmotion.warning,
        ),
      ),
      isTrue,
    );
    expect(
      HubFeedCleanup.isVoltageAlert(
        ChatMessage.ai(
          'Пора менять масло: пробег уже больше интервала.',
          emotion: ChatMessageEmotion.warning,
        ),
      ),
      isFalse,
    );
  });
}
