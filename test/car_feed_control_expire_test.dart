import 'package:car_soul_flutter/models/chat_message.dart';
import 'package:car_soul_flutter/models/feed_meta.dart';
import 'package:car_soul_flutter/services/car_feed_service.dart';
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
      'Двигатель заглушен. Напряжение 12.8 В.',
      topic: FeedTopic.control,
      feedType: FeedType.event,
      source: 'telemetry',
      eventKey: 'engine:1:stopped',
      expiresAt: now.add(const Duration(seconds: 30)),
    );
    final posts = CarFeedService.build(
      messages: [live],
      now: now,
      feelingText: '',
    );
    expect(posts.any((p) => p.text.contains('заглушен')), isTrue);
  });
}
