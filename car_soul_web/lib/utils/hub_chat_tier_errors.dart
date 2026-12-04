import '../api_client.dart';

/// Честные строки для лимитов тарифа / rate limit в Hub-чате (Stage 3.99).
class HubChatTierErrors {
  HubChatTierErrors._();

  static String messageFor(Object error) {
    if (error is ApiException) {
      final code = error.statusCode;
      if (code == 402) return freeTierMessage;
      if (code == 429) return rateLimitMessage;
    }
    final raw = '$error';
    final low = raw.toLowerCase();
    if (raw.contains('402') ||
        low.contains('payment required') ||
        low.contains('subscription') && low.contains('free')) {
      return freeTierMessage;
    }
    if (raw.contains('429') ||
        low.contains('rate limit') ||
        low.contains('слишком част')) {
      return rateLimitMessage;
    }
    return 'Не удалось ответить: $error';
  }

  static const freeTierMessage =
      'Лимит тарифа Free: расширенный облачный чат недоступен. '
      'Откройте «Преимущества трекера» или «Подписку» в настройках.';

  static const rateLimitMessage =
      'Слишком много запросов к ассистенту. Подождите 10–20 секунд и попробуйте снова.';
}