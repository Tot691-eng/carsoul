/// Когда считать фразу законченной. Модель распознавания не меняется.
class VoiceEndpoint {
  VoiceEndpoint._();

  /// Пауза после последнего изменения гипотезы.
  /// [segmentClosed] — Vosk уже закрыл кусок по своему молчанию.
  /// Короткое «да» тогда не ждёт ещё секунду. Начало фразы без final — ждёт.
  static Duration delayFor(String text, {bool segmentClosed = false}) {
    final words = _words(text);
    if (segmentClosed) {
      if (_completeShort(text)) return const Duration(milliseconds: 420);
      if (words <= 3 || _dangling(text)) return const Duration(milliseconds: 1000);
      if (words >= 8) return const Duration(milliseconds: 480);
      return const Duration(milliseconds: 700);
    }
    if (words <= 2) return const Duration(milliseconds: 1100);
    if (words >= 12) return const Duration(milliseconds: 720);
    return const Duration(milliseconds: 800);
  }

  static int _words(String text) => text
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .length;

  static String _norm(String text) => text
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[?!.,]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool _completeShort(String text) {
    final t = _norm(text);
    if (t.isEmpty || _words(t) > 3) return false;
    if (RegExp(r'\d').hasMatch(t)) return true;
    const done = {
      'да',
      'нет',
      'неа',
      'тоже',
      'ага',
      'угу',
      'ок',
      'окей',
      'хорошо',
      'ладно',
      'потом',
      'не знаю',
      'сорок',
      'пятьдесят',
      'тридцать',
      'двадцать',
    };
    return done.contains(t);
  }

  /// Первое слово команды: фраза ещё не закончена, даже если Vosk закрыл кусок.
  static bool _dangling(String text) {
    if (_words(text) > 3) return false;
    final t = _norm(text);
    return RegExp(
      r'^(запиши|добавь|внеси|расскажи|проверь|как|что|сколько|почему|слушай|кстати|а|ну)\b',
    ).hasMatch(t);
  }
}

/// Склеивает куски одной фразы, пока человек ещё говорит.
/// Vosk отдаёт final на короткой паузе. Этот кусок нельзя сразу считать репликой.
/// Частичная гипотеза — черновик текущего куска: следующая заменяет её.
/// Иначе «скажи» и «скажи пожалуйста» склеиваются в повтор одной фразы.
class EarPhraseHold {
  String _committed = '';
  String _hypothesis = '';

  String get pending {
    if (_hypothesis.isEmpty) return _committed;
    if (_committed.isEmpty) return _hypothesis;
    return merge(_committed, _hypothesis);
  }

  void clear() {
    _committed = '';
    _hypothesis = '';
  }

  /// Черновик Vosk. Новая гипотеза заменяет предыдущий черновик, не дописывает его.
  bool offerPartial(String incoming) {
    final b = incoming.trim();
    if (b.isEmpty || b == _hypothesis) return false;
    if (_containsPhrase(_committed, b)) {
      if (_hypothesis.isEmpty) return false;
      _hypothesis = '';
      return true;
    }
    final before = pending;
    _hypothesis = b;
    return pending != before;
  }

  /// Закрытый кусок. Повтор той же фразы не добавляет вторую копию.
  bool offer(String incoming) {
    final b = incoming.trim();
    if (b.isEmpty) return false;
    final next = merge(pending, b);
    if (next == _committed && _hypothesis.isEmpty) return false;
    _committed = next;
    _hypothesis = '';
    return true;
  }

  String take() {
    final phrase = pending.trim();
    clear();
    return phrase;
  }

  static bool _containsPhrase(String held, String phrase) {
    final words = phrase
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .length;
    if (words < 4) return false;
    return ' ${held.trim()} '.contains(' ${phrase.trim()} ');
  }

  static String merge(String held, String incoming) {
    final a = held.trim();
    final b = incoming.trim();
    if (a.isEmpty) return b;
    if (b.isEmpty) return a;
    if (b.startsWith(a)) return b;
    if (a.startsWith(b)) return a;
    if (_containsPhrase(a, b)) return a;
    final words = a.split(RegExp(r'\s+'));
    for (var n = words.length; n >= 1; n--) {
      final tail = words.sublist(words.length - n).join(' ');
      if (b.startsWith(tail) && b.length > tail.length) {
        final head = words.sublist(0, words.length - n).join(' ');
        return head.isEmpty ? b : '$head $b';
      }
    }
    return '$a $b';
  }
}
