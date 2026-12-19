import '../models/chat_message.dart';

/// Какие посты главной больше не актуальны и должны сразу исчезнуть.
class HubFeedCleanup {
  HubFeedCleanup._();

  static String _low(String raw) => raw.toLowerCase().replaceAll('ё', 'е');

  static bool _enginePhrase(String low) {
    return low.contains('завожу') ||
        low.contains('запускаю') ||
        low.contains('ожидаем запуска') ||
        low.contains('запуск двигателя') ||
        low.contains('команды запуска') ||
        low.contains('команду запуска') ||
        low.contains('двигатель запущен') ||
        low.contains('двигатель завелся') ||
        low.contains('похоже, что двигатель') ||
        low.contains('глушу') ||
        low.contains('заглуш') ||
        low.contains('все еще работает') ||
        (low.contains('команда') &&
            (low.contains('запуск') ||
                low.contains('завож') ||
                low.contains('глуш') ||
                low.contains('двигател')));
  }

  /// Сбой запуска/остановки: на главной оставляем, пока не будет новой команды
  /// или фактического запуска.
  static bool isEngineFailureStatus(ChatMessage m) {
    if (m.isUserMessage) return false;
    final low = _low(m.text);
    return low.contains('не вижу') ||
        low.contains('не завел') ||
        low.contains('не удалось отправить команду запуска') ||
        low.contains('не удалось отправить команду остановки') ||
        low.contains('все еще работает') ||
        low.contains('попробуй еще раз');
  }

  /// Статус удалённой команды запуска/остановки.
  static bool isEngineControlStatus(ChatMessage m) {
    if (m.isUserMessage) return false;
    final key = m.eventKey ?? '';
    if (key.startsWith('engine:')) return true;
    return _enginePhrase(_low(m.text));
  }

  /// Тревога по напряжению АКБ — живёт, пока напряжение вне нормы.
  static bool isVoltageAlert(ChatMessage m) {
    if (m.isUserMessage) return false;
    if (m.emotion != ChatMessageEmotion.alert &&
        m.emotion != ChatMessageEmotion.warning) {
      return false;
    }
    if (isEngineControlStatus(m) && !isEngineFailureStatus(m)) return false;
    final key = (m.eventKey ?? '').toLowerCase();
    final action = (m.actionUrl ?? '').toLowerCase();
    if (key.contains('12_') ||
        key.contains('24_') ||
        key.contains('voltage') ||
        action.startsWith('12_') ||
        action.startsWith('24_')) {
      return true;
    }
    final low = _low(m.text);
    return low.contains('напряжен') ||
        low.contains('акб') ||
        low.contains('аккумулятор') ||
        low.contains('разряж') ||
        low.contains('перезаряд') ||
        (low.contains('зарядк') &&
            (low.contains('слаб') ||
                low.contains('нужна') ||
                low.contains('проблем') ||
                low.contains('генератор')));
  }

  /// Эвакуатор / нет зарядки в движении — снимаем, когда условия пропали.
  static bool isTowAlert(ChatMessage m) {
    if (m.isUserMessage) return false;
    if (m.emotion != ChatMessageEmotion.alert &&
        m.emotion != ChatMessageEmotion.warning) {
      return false;
    }
    final key = '${m.eventKey ?? ''} ${m.actionUrl ?? ''}'.toLowerCase();
    if (key.contains('tow_evacuation') ||
        key.contains('generator_not_charging')) {
      return true;
    }
    final low = _low(m.text);
    return low.contains('эвакуатор') ||
        low.contains('буксир') ||
        low.contains('везут') ||
        (low.contains('генератор') && low.contains('заряд'));
  }

  static bool isCachedVoltageAlarm(String? line) {
    final low = _low(line ?? '');
    if (low.isEmpty) return false;
    return low.contains('акб') ||
        low.contains('напряжен') ||
        low.contains('разряж') ||
        low.contains('зарядк') ||
        low.contains('аккумулятор');
  }

  /// Момент, после которого лента уже не показывает пост.
  static DateTime goneNow([DateTime? now]) =>
      (now ?? DateTime.now()).subtract(const Duration(milliseconds: 1));
}
