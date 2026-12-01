import '../models/chat_message.dart';
import 'car_life_engagement_service.dart';

class _QueuedProactive {
  final ChatMessage message;
  final bool speak;

  _QueuedProactive(this.message, this.speak);
}

/// Очередь проактивных реплик: срочные (alert/warning) сразу, остальные — с паузой.
class ProactiveChatDelivery {
  ProactiveChatDelivery({
    required this.onDeliver,
    this.onSpeak,
    this.casualGap = const Duration(seconds: 15),
  });

  final void Function(ChatMessage message, {required bool speak}) onDeliver;
  final Future<void> Function(String text)? onSpeak;
  final Duration casualGap;

  final List<_QueuedProactive> _queue = [];
  bool _draining = false;
  DateTime? _pausedUntil;

  /// Временно не показывать проактивные реплики (например, во время подбора запчастей).
  void pause(Duration duration) {
    _pausedUntil = DateTime.now().add(duration);
  }

  void resume() {
    _pausedUntil = null;
  }

  static bool isUrgent(ChatMessageEmotion? emotion) =>
      emotion == ChatMessageEmotion.alert ||
      emotion == ChatMessageEmotion.warning;

  void enqueueMessage(ChatMessage message, {bool speak = false}) {
    _queue.add(_QueuedProactive(message, speak));
    _drain();
  }

  void enqueueEngagement(CarEngagementMessage msg, {bool speak = false}) {
    enqueueMessage(
      ChatMessage.ai(
        msg.text,
        emotion: msg.emotion,
        actionLabel: msg.actionLabel,
        actionType: msg.actionType,
        actionUrl: msg.actionUrl,
        actionLabel2: msg.actionLabel2,
        actionType2: msg.actionType2,
        actionUrl2: msg.actionUrl2,
        actionLabel3: msg.actionLabel3,
        actionType3: msg.actionType3,
        actionUrl3: msg.actionUrl3,
        topic: msg.topic,
        feedType: msg.feedType,
        priority: msg.priority,
        expiresAt: msg.ttl == null ? null : DateTime.now().add(msg.ttl!),
        source: msg.source,
        eventKey: msg.eventKey,
        deepLink: msg.deepLink,
      ),
      speak: speak,
    );
  }

  void clear() => _queue.clear();

  /// Минимальный зазор даже между срочными — иначе «пачка» с одним timestamp.
  static const Duration _urgentGap = Duration(seconds: 2);

  void _drain() {
    if (_pausedUntil != null && DateTime.now().isBefore(_pausedUntil!)) {
      final wait = _pausedUntil!.difference(DateTime.now());
      Future.delayed(wait, _drain);
      return;
    }
    if (_draining) return;
    _draining = true;
    Future.microtask(() async {
      try {
        while (_queue.isNotEmpty) {
          while (_queue.isNotEmpty && isUrgent(_queue.first.message.emotion)) {
            final item = _queue.removeAt(0);
            onDeliver(_withNow(item.message), speak: item.speak);
            if (item.speak && onSpeak != null) {
              await onSpeak!(_ttsClean(item.message.text));
            }
            if (_queue.isNotEmpty && isUrgent(_queue.first.message.emotion)) {
              await Future.delayed(_urgentGap);
            }
          }
          if (_queue.isEmpty) break;

          final item = _queue.removeAt(0);
          onDeliver(_withNow(item.message), speak: item.speak);
          if (item.speak && onSpeak != null) {
            await onSpeak!(_ttsClean(item.message.text));
          }

          if (_queue.isNotEmpty &&
              !isUrgent(_queue.first.message.emotion) &&
              !isUrgent(item.message.emotion)) {
            await Future.delayed(casualGap);
          } else if (_queue.isNotEmpty) {
            await Future.delayed(_urgentGap);
          }
        }
      } finally {
        _draining = false;
        if (_queue.isNotEmpty) _drain();
      }
    });
  }

  static ChatMessage _withNow(ChatMessage m) => m.copyWith(timestamp: DateTime.now());

  static String _ttsClean(String text) {
    return text
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
