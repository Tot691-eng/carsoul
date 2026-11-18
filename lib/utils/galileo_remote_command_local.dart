import 'command_delivery.dart';

/// Локальное распознавание SMS/TCP-команд Galileosky (дублирует логику бэкенда для надёжности).
class GalileoRemoteCommandLocal {
  GalileoRemoteCommandLocal._();

  static String _norm(String text) =>
      text.toLowerCase().replaceAll('ё', 'е').trim();

  static bool _hasImperativeStart(String t) {
    final n = _norm(t);
    return n.startsWith('заведи') ||
        n.startsWith('запусти') ||
        n.contains(' заведи') ||
        n.contains(' запусти');
  }

  static bool _isRemoteImperative(String text) {
    final n = _norm(text);
    if (n.isEmpty) return false;
    if (_hasImperativeStart(n)) return true;
    const verbs = [
      'заглуши',
      'останови',
      'прогрей',
      'прогреть',
      'открой',
      'закрой',
      'разблокируй',
      'заблокируй',
    ];
    for (final v in verbs) {
      if (n.startsWith(v) || n.contains(' $v')) return true;
    }
    return false;
  }

  /// Прогрев / запуск / глушение — в т.ч. «ты можешь прогреть машину?».
  static bool isVehicleControlRequest(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
    if (RegExp(r'что\s+(ты\s+)?умеешь|что\s+умеет\s+(машина|авто)').hasMatch(t) &&
        !RegExp(r'прогр|завест|запуст|заглуш|открой|закрой').hasMatch(t)) {
      return false;
    }
    if (resolve(t) != null) return true;
    if (RegExp(
      r'(можешь|можно|сможешь|умеешь|ты\s+можешь).{0,28}'
      r'(прогр|завест|запуст|заглуш|останов|откр|закр|разблок|заблок)',
    ).hasMatch(t)) {
      return true;
    }
    if (RegExp(r'прогр(?:еть|евать)').hasMatch(t) &&
        RegExp(r'машин|авто|салон|мотор|двиг').hasMatch(t)) {
      return true;
    }
    if (RegExp(r'^(завест|запуст|заглуш|останов|прогр)').hasMatch(t)) {
      return true;
    }
    return false;
  }

  static const Set<String> codes = {
    'start',
    'stop',
    'stopkeep',
    'hot15',
    'hot20',
    'hotkeep15',
    'unlock',
    'lock',
  };

  /// Вопрос про авто — не команда «завести» (но не каждый «?» = поломка).
  static bool isInformationalVehicleQuestion(String text) {
    final t = text.toLowerCase().trim();
    if (t.isEmpty) return false;
    if (_isRemoteImperative(t)) {
      return false;
    }
    if (RegExp(
      r'когда\s+(?:менять|замен|менял|меняли)|'
      r'следующ(?:ее|ий)?\s+то|'
      r'интервал|техобслуж|'
      r'сколько\s+(?:потрат|проехал|трат)|'
      r'средн\w*\s+расход|'
      r'расход\s+топлив|'
      r'на\s+что\s+больше',
    ).hasMatch(t)) {
      return true;
    }
    if (RegExp(
      r'почему|зачем|не крут|не завод|не запуск|не завел|'
      r'расскаж|объясни|посовет|подскаж|что делать|как быть|'
      r'что может|диагност|поломк|неисправ|стартер|'
      r'стуч|скрип|вибра|биен|бьет|бьёт|не\s+работ',
    ).hasMatch(t)) {
      return true;
    }
    return false;
  }

  /// Разбор уже нормализованной строки (lower, без лишних запятых).
  static String? resolve(String lower) {
    final t = lower.trim();
    if (t.isEmpty) return null;
    if (isInformationalVehicleQuestion(t)) return null;

    // Явные коды в сообщении
    for (final c in ['hotkeep15', 'stopkeep', 'hot20', 'hot15', 'unlock', 'lock', 'start', 'stop']) {
      if (RegExp(r'\b' + RegExp.escape(c) + r'\b').hasMatch(t)) {
        if (c == 'stop' && RegExp(r'stopkeep').hasMatch(t)) continue;
        return c;
      }
    }

    if (RegExp(r'(заверш|отмен|выключ|прекрати|закончи).{0,16}(прогрев|поддержан|режим\s+прогрева)')
        .hasMatch(t)) {
      return 'stopkeep';
    }

    if (RegExp(
      r'(заглуш|глуш\s|глуши|останови|выключи|заглушить|остановить).{0,12}(двиг|мотор|машин|авто)',
    ).hasMatch(t) &&
        !RegExp(r'прогрев').hasMatch(t)) {
      return 'stop';
    }

    if (RegExp(
      r'(можно|можешь|сможешь).{0,20}(завест|запуст).{0,12}(машин|авто|мотор|двиг)|'
      r'(завест|запуст)(?:и|ить).{0,12}(машин|авто|мотор|двиг)',
    ).hasMatch(t)) {
      return 'start';
    }

    if (RegExp(r'поддерж(ивай|ивать|ивание).{0,14}(15|пятнадцат)').hasMatch(t) ||
        RegExp(r'держи.{0,10}(15|пятнадцат).{0,8}(град|°|тепл)').hasMatch(t)) {
      return 'hotkeep15';
    }

    if (RegExp(r'прогр(ей|ев|евай).{0,18}(20|двадцат)').hasMatch(t) ||
        RegExp(r'до\s*20').hasMatch(t) ||
        RegExp(r'20\s*°?\s*c').hasMatch(t)) {
      return 'hot20';
    }

    if (RegExp(r'прогр(ей|ев|евай).{0,18}(15|пятнадцат)').hasMatch(t) ||
        RegExp(r'до\s*15').hasMatch(t) ||
        RegExp(r'15\s*°?\s*c').hasMatch(t)) {
      return 'hot15';
    }

    if (RegExp(
      r'прогр(?:еть|евать).{0,20}(машин|авто|салон|мотор|двиг)|'
      r'(машин|авто|салон).{0,16}прогр(?:еть|евать)|'
      r'(можешь|можно|сможешь).{0,24}прогр(?:еть|евать)',
    ).hasMatch(t)) {
      return 'hot15';
    }

    if (RegExp(r'(запусти|включи|заведи).{0,12}прогрев|включить\s+прогрев|нужен\s+прогрев').hasMatch(t)) {
      return 'start';
    }

    if (RegExp(
      r'удаленн(ый|ая)\s+старт|удалённ(ый|ая)\s+старт|'
      r'удаленн(ый|ая)\s+запуск|удалённ(ый|ая)\s+запуск|автозапуск',
    ).hasMatch(t)) {
      return 'start';
    }
    if (_hasImperativeStart(t) &&
        RegExp(r'двиг|мотор|машин|авто|прогрев').hasMatch(t)) {
      return 'start';
    }
    if (RegExp(r'\bстарт\b').hasMatch(t) && !t.contains('стартер')) {
      return 'start';
    }
    if (RegExp(r'\bзапуск\b').hasMatch(t) && !RegExp(r'не\s+запуск').hasMatch(t)) {
      return 'start';
    }

    if (RegExp(r'открой.{0,10}(двер|центральн)|разблокируй.{0,12}(двер|авто|машин)|открыть\s+авто')
        .hasMatch(t)) {
      return 'unlock';
    }
    if (RegExp(r'закрой.{0,10}(двер|авто|машин)|поставь\s+на\s+охран|закрыть\s+авто').hasMatch(t) &&
        !RegExp(r'прогрев').hasMatch(t)) {
      return 'lock';
    }

    return null;
  }

  static String titleRu(String command) {
    switch (command) {
      case 'start':
        return 'Запуск прогрева (start)';
      case 'stop':
        return 'Глушение двигателя (stop)';
      case 'stopkeep':
        return 'Завершение прогрева (stopkeep)';
      case 'hot15':
        return 'Прогрев салона до ~15°C (hot15)';
      case 'hot20':
        return 'Прогрев салона до ~20°C (hot20)';
      case 'hotkeep15':
        return 'Прогрев и поддержание ~15°C (hotkeep15)';
      case 'unlock':
        return 'Открыть замки (unlock)';
      case 'lock':
        return 'Закрыть замки (lock)';
      default:
        return command;
    }
  }

  static String describeForUser(String command) {
    switch (command) {
      case 'start':
        return 'Завожу двигатель.';
      case 'stop':
        return 'Отправляю команду глушения двигателя.';
      case 'stopkeep':
        return 'Завершаю режим прогрева / поддержания температуры в салоне.';
      case 'hot15':
        return 'Запускаю прогрев: цель — около 15°C в салоне.';
      case 'hot20':
        return 'Запускаю прогрев: цель — около 20°C в салоне.';
      case 'hotkeep15':
        return 'Включаю прогрев с поддержанием около 15°C в салоне.';
      case 'unlock':
        return 'Отправляю команду открытия центрального замка.';
      case 'lock':
        return 'Отправляю команду закрытия / постановки на охрану.';
      default:
        return 'Отправляю команду на блок.';
    }
  }

  /// Сообщение в чат после отправки.
  /// [queued] и отсутствие [reachedDevice] — блок команду ещё не подтвердил.
  static String feedbackMessage(
    String command, {
    bool queued = false,
    bool reachedDevice = false,
  }) {
    return CommandDelivery.feedback(
      transportOk: true,
      reachedDevice: reachedDevice && !queued,
      action: describeForUser(command),
      fail: 'Не удалось отправить команду на блок.',
    ).text;
  }
}
