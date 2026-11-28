/// Итог удалённой команды: очередь и шлюз — это ещё не ответ блока.
class CommandDelivery {
  const CommandDelivery({required this.text, required this.tone});

  final String text;

  /// joy — блок подтвердил, warning — не дошла, alert — отправить не удалось.
  final String tone;

  bool get reachedDevice => tone == 'joy';

  static CommandDelivery feedback({
    required bool transportOk,
    required bool reachedDevice,
    required String action,
    required String fail,
  }) {
    if (!transportOk) {
      return CommandDelivery(text: fail, tone: 'alert');
    }
    if (reachedDevice) {
      return CommandDelivery(
        text: '$action\n\nКоманда дошла до блока.',
        tone: 'joy',
      );
    }
    return CommandDelivery(
      text: _queuedCarReply(action),
      tone: 'warning',
    );
  }

  static bool isEngineStartAction(String action) {
    final a = action.toLowerCase();
    return a.contains('завож') ||
        (a.contains('запуск') && a.contains('двиг')) ||
        a.contains('прогрев');
  }

  /// Любая remote-команда трекеру: сразу live TCP или SMS, без паркового пинга.
  /// Не whitelist — новые коды Galileo (двери, прогрев, свои скрипты) тоже.
  static bool isUrgentRemoteCommand(String? command) =>
      (command ?? '').trim().isNotEmpty;

  static String urgentSmsPrompt({required String action}) {
    final a = action.trim();
    if (isEngineStartAction(a)) {
      return 'Сейчас нет живой сессии с блоком (стоянка / deep sleep). '
          'Отправляю команду запуска по SMS сразу — не жду пинг раз в полчаса.';
    }
    if (a.isEmpty) {
      return 'Сейчас нет живой сессии с блоком. Отправляю команду по SMS сразу.';
    }
    return 'Сейчас нет живой сессии с блоком. Отправляю «$a» по SMS сразу.';
  }

  static String needSimPhonePrompt() {
    return 'Экстренная команда не уйдёт по интернету: блок не на связи, '
        'а номер SIM трекера в карточке машины не указан. '
        'Добавьте номер SIM — тогда запуск и блокировка смогут идти по SMS сразу.';
  }

  /// Очередь на сервере — от лица машины, без «блок / трекер / очередь».
  static String _queuedCarReply(String action) {
    final a = action.trim();
    if (isEngineStartAction(a)) {
      return 'Завожу двигатель. Ожидаем запуска — как только заведёмся, отпишусь в чат.';
    }
    if (a.contains('Глушу двигатель') || a.toLowerCase().contains('глуш')) {
      return 'Глушу двигатель. Напишу, когда двигатель остановится.';
    }
    final base = a.endsWith('.') ? a.substring(0, a.length - 1) : a;
    return '$base. Как только выполню — отпишусь в чат.';
  }

  /// Байты ушли на прибор, ответ ещё не пришёл.
  static CommandDelivery awaitingDevice({required String action}) {
    if (isEngineStartAction(action)) {
      return CommandDelivery(
        text: '$action\n\nОжидаем запуска двигателя. Я напишу, когда заведёмся.',
        tone: 'warning',
      );
    }
    return CommandDelivery(
      text: '$action\n\nКоманда отправлена на прибор. Жду подтверждение.',
      tone: 'warning',
    );
  }

  static const Duration onlineWait = Duration(minutes: 5);

  static String smsOfferAfterWait({required String action}) {
    if (isEngineStartAction(action)) {
      return 'За 5 минут на связь не вышла. Отправить команду запуска по SMS?';
    }
    return 'За 5 минут на связь не вышла. Отправить эту команду по SMS?';
  }
}
