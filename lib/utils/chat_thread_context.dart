import '../models/chat_message.dart';

/// Контекст для AI: при ответе на старое сообщение — только «ветка» до него,
/// без сообщений после точки ветвления.
class ChatThreadContext {
  ChatThreadContext._();

  static List<ChatMessage> sliceForAi({
    required List<ChatMessage> all,
    ChatMessage? replyTo,
    int maxMessages = 10,
  }) {
    if (all.isEmpty) return const [];
    if (replyTo == null) {
      return all.length <= maxMessages
          ? List<ChatMessage>.from(all)
          : all.sublist(all.length - maxMessages);
    }
    final idx = all.indexWhere((m) => m.id == replyTo.id);
    if (idx < 0) {
      return all.length <= maxMessages
          ? List<ChatMessage>.from(all)
          : all.sublist(all.length - maxMessages);
    }
    final branch = all.sublist(0, idx + 1);
    return branch.length <= maxMessages
        ? branch
        : branch.sublist(branch.length - maxMessages);
  }

  static List<Map<String, dynamic>> toApiHistory(List<ChatMessage> messages) {
    return messages
        .map(
          (m) => {
            'role': m.isUserMessage ? 'user' : 'assistant',
            'text': m.text,
          },
        )
        .toList();
  }

  static String previewForReply(ChatMessage message, {int maxLen = 120}) {
    final t = message.text.trim().replaceAll('\n', ' ');
    if (t.length <= maxLen) return t;
    return '${t.substring(0, maxLen)}…';
  }
}
