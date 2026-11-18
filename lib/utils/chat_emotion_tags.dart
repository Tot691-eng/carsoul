import '../models/chat_message.dart';

/// Парсинг и удаление тегов [emotion:care] из текста ответа.
class ChatEmotionTags {
  ChatEmotionTags._();

  static final RegExp _regex =
      RegExp(r'\[emotion:([a-zA-Z0-9_]+)\]', caseSensitive: false);

  static ({String text, ChatMessageEmotion emotion}) parse(
    String raw, {
    ChatMessageEmotion fallback = ChatMessageEmotion.neutral,
  }) {
    var text = raw.trim();
    var emotion = fallback;
    final match = _regex.firstMatch(text);
    if (match != null) {
      emotion = fromCode(match.group(1) ?? '') ?? fallback;
    }
    text = text.replaceAll(_regex, '').trim();
    return (text: text, emotion: emotion);
  }

  static ChatMessageEmotion? fromCode(String code) {
    switch (code.toLowerCase()) {
      case 'joy':
        return ChatMessageEmotion.joy;
      case 'care':
        return ChatMessageEmotion.care;
      case 'warning':
        return ChatMessageEmotion.warning;
      case 'alert':
        return ChatMessageEmotion.alert;
      case 'neutral':
        return ChatMessageEmotion.neutral;
      default:
        return null;
    }
  }

  /// Префикс-emoji для текста (как в /ai/command), без тегов в теле.
  static String withLeadingEmoji(String text, ChatMessageEmotion emotion) {
    final emoji = emojiFor(emotion);
    if (emoji == null || emoji.isEmpty || text.startsWith(emoji)) {
      return text;
    }
    return '$emoji $text';
  }

  static String? emojiFor(ChatMessageEmotion emotion) {
    switch (emotion) {
      case ChatMessageEmotion.joy:
        return '😊';
      case ChatMessageEmotion.care:
        return '🤝';
      case ChatMessageEmotion.warning:
        return '⚠️';
      case ChatMessageEmotion.alert:
        return '🚨';
      case ChatMessageEmotion.neutral:
        return null;
    }
  }
}
