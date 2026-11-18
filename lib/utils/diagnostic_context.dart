import 'chat_intent.dart';

/// Контекст текущей диагностической ветки в истории чата.
class DiagnosticContext {
  DiagnosticContext._();

  static bool isDiagnosticAssistantText(String text) {
    // Только явная ветка failure-DB. Фраза «как проверить» в совете про АКБ
    // НЕ должна открывать сессию диагностики.
    return text.contains('🔧 Диагностика') ||
        text.contains('**Вариант 1**') ||
        text.contains('**Варианты') ||
        text.contains('Уточни:') ||
        text.contains('Уточни, пожалуйста') ||
        text.contains('Уточни ') ||
        text.contains('Разбираем **Вариант') ||
        RegExp(r'поняла:\s*', caseSensitive: false).hasMatch(text) ||
        (text.contains('🔧') && text.contains('Диагностика'));
  }

  static bool _isUserSymptomCandidate(String text, {String currentMessage = ''}) {
    final t = text.trim();
    if (t.length < 4) return false;
    if (ChatIntent.isCasualAcknowledgement(t)) return false;
    if (ChatIntent.isDiagnosticFollowUp(t)) return false;
    if (currentMessage.isNotEmpty &&
        t == currentMessage.trim() &&
        ChatIntent.isDiagnosticFollowUp(t)) {
      return false;
    }
    return true;
  }

  /// Симптом, с которого началась текущая диагностика (не первое сообщение в истории).
  static String? activeSymptomFromHistory(
    List<Map<String, dynamic>> history, {
    String currentMessage = '',
  }) {
    final current = currentMessage.trim();
    for (var i = history.length - 1; i >= 0; i--) {
      final role = (history[i]['role'] ?? '').toString().toLowerCase();
      if (role != 'assistant' && role != 'ai' && role != 'model') continue;
      final assistantText = (history[i]['text'] ?? '').toString();
      if (!isDiagnosticAssistantText(assistantText)) continue;
      for (var j = i - 1; j >= 0; j--) {
        final userRole = (history[j]['role'] ?? '').toString().toLowerCase();
        if (userRole != 'user' && userRole != 'human') continue;
        final userText = (history[j]['text'] ?? '').toString().trim();
        if (_isUserSymptomCandidate(userText, currentMessage: current)) {
          return userText;
        }
      }
      break;
    }

    for (final msg in history.reversed) {
      final role = (msg['role'] ?? '').toString().toLowerCase();
      if (role != 'user' && role != 'human') continue;
      final userText = (msg['text'] ?? '').toString().trim();
      if (_isUserSymptomCandidate(userText, currentMessage: current)) {
        return userText;
      }
    }
    return null;
  }

  /// Текст для поиска в базе: исходный симптом + уточнение.
  static String searchText(
    String text,
    List<Map<String, dynamic>> history, {
    required bool inDiagnosticSession,
  }) {
    if (!inDiagnosticSession) return text;
    final current = text.trim();
    final primary = activeSymptomFromHistory(history, currentMessage: current);
    if (primary == null || primary.isEmpty) return text;
    if (ChatIntent.isDiagnosticFollowUp(current)) {
      return '$primary — $current';
    }
    return primary;
  }
}
