/// Чистый разбор произнесённой фразы: части, отрицание, рассказ, адрес.
/// Без Flutter и без сети — таблица фраз проверяется обычными тестами.
library;

/// Что именно просят сделать с местом.
enum NavAskMode {
  /// «Поехали / построй маршрут».
  route,

  /// «Найди адрес / покажи на карте».
  find,
}

/// Место назначения без остальной фразы.
class NavDestination {
  const NavDestination({required this.destination, required this.mode});

  final String destination;
  final NavAskMode mode;

  @override
  String toString() => 'NavDestination($destination, ${mode.name})';
}

class VoiceText {
  VoiceText._();

  // В Dart `\b` и `\w` видят только латиницу, поэтому границы слова задаём сами.
  static const _letters = 'a-zа-я0-9';

  /// Слово или набор слов целиком, с кириллической границей.
  static RegExp word(String alternation) => RegExp(
        '(?:^|[^$_letters])(?:$alternation)(?=\$|[^$_letters])',
      );

  static bool hasWord(String normalized, String alternation) =>
      word(alternation).hasMatch(normalized);

  static final _ws = RegExp(r'\s+');

  static String norm(String text) =>
      text.toLowerCase().replaceAll('ё', 'е').replaceAll(_ws, ' ').trim();

  /// Нижний регистр без знаков препинания по краям слов.
  static String plain(String text) => norm(text)
      .replaceAll(RegExp(r'[.,!?;:…«»"()]+'), ' ')
      .replaceAll(_ws, ' ')
      .trim();

  static String _bare(String token) => norm(token)
      .replaceAll(RegExp('^[^$_letters]+|[^$_letters]+\$'), '');

  static List<String> _tokens(String text) =>
      text.split(' ').where((e) => e.trim().isNotEmpty).toList();

  // ---------------------------------------------------------------------
  // Словари
  // ---------------------------------------------------------------------

  /// Повелительные формы, с которых начинается просьба.
  static const _imperatives = <String>{
    'включи', 'включай', 'включите', 'выключи', 'выключай', 'выруби', 'вруби',
    'поставь', 'запусти', 'запускай', 'заведи', 'заводи', 'заглуши', 'глуши',
    'останови', 'открой', 'открывай', 'закрой', 'закрывай', 'покажи',
    'покажите', 'найди', 'поищи', 'ищи', 'построй', 'проложи', 'веди', 'вези',
    'отвези', 'довези', 'подвези', 'проведи', 'поехали', 'поедем', 'едем',
    'погнали', 'сделай', 'прогрей', 'грей', 'заблокируй', 'разблокируй',
    'запиши', 'запомни', 'внеси', 'добавь', 'напомни', 'расскажи', 'скажи',
    'подскажи', 'вызови', 'отправь', 'смени', 'поменяй', 'переключи',
    'переключись', 'перейди', 'зайди', 'вернись', 'начни', 'начинай',
    'заверши', 'закончи', 'отсканируй', 'сканируй', 'сфотографируй',
    'рассчитай', 'посчитай', 'оформи', 'подбери', 'проверь', 'обнови',
    'очисти', 'удали', 'поделись', 'выбери', 'убери', 'верни', 'отмени',
    'сбрось', 'пропусти', 'повтори', 'продолжи', 'продолжай', 'убавь',
    'прибавь', 'глянь', 'посмотри', 'узнай', 'дай', 'выведи', 'выйди',
    'сохрани', 'сверни', 'отметь', 'спрячь', 'скрой', 'активируй',
  };

  /// Глаголы, перед которыми фразу можно резать и без союза.
  static const _weakForSplit = <String>{
    'дай', 'скажи', 'посмотри', 'глянь', 'узнай', 'сделай', 'верни',
  };

  /// Команда из одного слова: дополнение ей не нужно.
  static const _standalone = <String>{
    'поехали', 'поедем', 'едем', 'погнали', 'продолжай', 'продолжи',
    'повтори', 'пропусти', 'отмени',
  };

  /// Формы после «не»: «не включай», «не надо ехать».
  static const _afterNot = <String>{
    'включай', 'выключай', 'заводи', 'запускай', 'глуши', 'открывай',
    'закрывай', 'строй', 'прокладывай', 'ставь', 'блокируй', 'записывай',
    'останавливай', 'показывай', 'вызывай', 'отправляй', 'прогревай',
    'меняй', 'переключай', 'трогай', 'удаляй', 'очищай', 'сбрасывай',
    'добавляй', 'ехать', 'включать', 'заводить', 'строить', 'вызывать',
    'открывать', 'закрывать', 'запускать', 'глушить', 'искать',
    'прогревать', 'блокировать', 'отправлять', 'начинать',
  };

  static const _conjunctions = <String>{
    'и', 'а', 'но', 'потом', 'затем', 'заодно', 'также', 'плюс',
  };

  /// Слова-связки в начале части: смысла команде не добавляют.
  static const _leadFillers = <String>{
    'и', 'а', 'но', 'ну', 'так', 'вот', 'эй', 'кстати', 'короче', 'значит',
    'еще', 'потом', 'затем', 'тогда', 'заодно', 'также', 'плюс',
    'пожалуйста', 'плиз',
  };

  /// Убираются только перед командой: «давай включи», «слушай, поехали».
  static const _softLead = <String>{
    'давай', 'слушай', 'теперь', 'сейчас', 'да', 'алло', 'быстро', 'срочно',
  };

  static const _tailFillers = <String>{
    'пожалуйста', 'плиз', 'спасибо', 'ладно', 'хорошо', 'ок', 'окей', 'ну',
    'а', 'и',
  };

  static const _courtesyWords = <String>{
    'привет', 'приветик', 'приветствую', 'здравствуй', 'здравствуйте',
    'здорово', 'хай', 'салют', 'доброе', 'добрый', 'доброй', 'утро', 'день',
    'вечер', 'ночи', 'спокойной', 'спасибо', 'большое', 'благодарю',
    'пожалуйста', 'плиз', 'ок', 'окей', 'ладно', 'хорошо', 'ага', 'угу',
    'слушай', 'эй', 'алло', 'ну', 'так', 'кстати', 'короче', 'давай', 'вот',
    'значит', 'а', 'и', 'машина', 'малыш', 'дорогая', 'дорогой', 'подруга',
    'друг', 'милая', 'родная',
  };

  static const _questionWords = <String>{
    'сколько', 'когда', 'какая', 'какой', 'какое', 'какие', 'где', 'куда',
    'почему', 'зачем',
  };

  /// С этих слов начинается реплика «о себе», а не продолжение команды.
  static const _talkOpeners = <String>{
    'а', 'но', 'я', 'мне', 'меня', 'мы', 'нам', 'у', 'что-то', 'просто',
    'потому', 'так', 'очень', 'сегодня', 'вчера', 'ты', 'тебе', 'хочется',
    'надоело', 'устал', 'устала', 'вообще', 'честно', 'жаль', 'знаешь',
    'представляешь', 'сил', 'настроение', 'погода', 'день', 'жизнь',
  };

  /// После этих слов идёт чужая речь: «сказал: поехали домой».
  static const _speechVerbs = <String>{
    'сказал', 'сказала', 'сказали', 'говорит', 'говорю', 'говорил',
    'говорила', 'кричит', 'просил', 'просила', 'попросил', 'попросила',
    'слово', 'команду', 'команда', 'фразу', 'типа', 'мол',
  };

  // ---------------------------------------------------------------------
  // Сокращения в адресах
  // ---------------------------------------------------------------------

  /// «ул. Гагарина, д. 5» → «улица Гагарина, дом 5»: точка не рвёт фразу.
  static String expandAddressAbbreviations(String raw) {
    var s = raw;
    const rules = <(String, String)>[
      (r'ул\.\s*', 'улица '),
      (r'пр-кт\.?\s*', 'проспект '),
      (r'пр-т\.?\s*', 'проспект '),
      (r'просп\.\s*', 'проспект '),
      (r'пр\.\s*', 'проспект '),
      (r'пер\.\s*', 'переулок '),
      (r'ш\.\s*', 'шоссе '),
      (r'пл\.\s*', 'площадь '),
      (r'наб\.\s*', 'набережная '),
      (r'б-р\.?\s*', 'бульвар '),
      (r'бул\.\s*', 'бульвар '),
      (r'мкр\.\s*', 'микрорайон '),
      (r'корп\.\s*', 'корпус '),
      (r'стр\.\s*', 'строение '),
      (r'кв\.\s*', 'квартира '),
      (r'д\.\s*(?=\d)', 'дом '),
      (r'к\.\s*(?=\d)', 'корпус '),
      (r'г\.\s*(?=[А-ЯЁа-яё])', 'город '),
    ];
    for (final (pattern, replacement) in rules) {
      s = s.replaceAllMapped(
        RegExp('(^|[\\s,(])$pattern', caseSensitive: false),
        (m) => '${m.group(1)}$replacement',
      );
    }
    return s;
  }

  // ---------------------------------------------------------------------
  // Вежливость и обращение
  // ---------------------------------------------------------------------

  /// «Привет», «спасибо», «слушай» — отдельного смысла для команды нет.
  static bool isCourtesy(String clause, {String carName = ''}) {
    var p = plain(clause)
        .replaceAll(RegExp(r'если не (сложно|трудно)'), ' ')
        .replaceAll(RegExp(r'будь добра?'), ' ')
        .replaceAll('если можно', ' ')
        .replaceAll(_ws, ' ')
        .trim();
    if (p.isEmpty) return true;
    final nameTokens = plain(carName).split(' ').where((e) => e.isNotEmpty);
    final tokens = p.split(' ');
    if (tokens.length > 5) return false;
    for (final t in tokens) {
      if (_courtesyWords.contains(t)) continue;
      if (nameTokens.contains(t)) continue;
      return false;
    }
    return true;
  }

  // ---------------------------------------------------------------------
  // Признаки команды
  // ---------------------------------------------------------------------

  static bool _isImperative(String bare) => _imperatives.contains(bare);

  /// Индекс первого значимого слова после связок.
  static int _skipLead(List<String> bare, int from) {
    var i = from;
    while (i < bare.length) {
      final w = bare[i];
      if (_leadFillers.contains(w) || _softLead.contains(w)) {
        i++;
        continue;
      }
      if (w == 'после' && i + 1 < bare.length && bare[i + 1] == 'этого') {
        i += 2;
        continue;
      }
      break;
    }
    return i;
  }

  static bool _cueAt(
    List<String> bare,
    int from, {
    bool allowModal = false,
    bool allowQuestion = false,
  }) {
    final i = _skipLead(bare, from);
    if (i >= bare.length) return false;
    final w = bare[i];
    if (_isImperative(w)) return true;
    if (w == 'не' && i + 1 < bare.length) {
      final next = bare[i + 1];
      if (_isImperative(next) || _afterNot.contains(next)) return true;
      if (allowModal && (next == 'надо' || next == 'нужно' || next == 'хочу')) {
        return true;
      }
    }
    if (w == 'маршрут' || w == 'навигация' || w == 'домой') return true;
    if (allowModal) {
      if (w == 'хочу' || w == 'можешь' || w == 'можно' || w == 'сможешь') {
        return true;
      }
      if ((w == 'мне' || w == 'нам') &&
          i + 1 < bare.length &&
          (bare[i + 1] == 'нужно' || bare[i + 1] == 'надо')) {
        return true;
      }
    }
    if (allowQuestion &&
        _questionWords.contains(w) &&
        bare.length - i >= 2) {
      return true;
    }
    return false;
  }

  /// Фраза начинается с просьбы (после «ну», «слушай», «давай»).
  static bool startsWithCommand(String clause) {
    final bare = plain(clause).split(' ').where((e) => e.isNotEmpty).toList();
    if (bare.isEmpty) return false;
    var i = _skipLead(bare, 0);
    // «можешь включить», «хочу послушать» — тоже просьба сейчас, не рассказ.
    if (i < bare.length &&
        (bare[i] == 'хочу' ||
            bare[i] == 'можешь' ||
            bare[i] == 'можно' ||
            bare[i] == 'сможешь')) {
      return true;
    }
    if (i < bare.length && (bare[i] == 'мне' || bare[i] == 'нам')) i++;
    return i < bare.length && _isImperative(bare[i]);
  }

  /// «Музыку включи» — глагол в конце, перед ним дополнение.
  static bool endsWithCommand(String clause) {
    final bare = plain(clause).split(' ').where((e) => e.isNotEmpty).toList();
    while (bare.isNotEmpty && _tailFillers.contains(bare.last)) {
      bare.removeLast();
    }
    return bare.length >= 2 && _isImperative(bare.last);
  }

  // ---------------------------------------------------------------------
  // Отрицание и рассказ
  // ---------------------------------------------------------------------

  static final _notModal = RegExp(
    r'(?:^|\s)не\s+(?:надо|нужно|нужна|нужен|нужны|стоит|хочу|хочется|хотим|'
    r'буду|будем|будешь|собираюсь|собираемся|планирую|вздумай|смей|могу|'
    r'можем|получается|сейчас|сегодня|время|пора)(?:\s|$)',
  );

  static final _nowhere = RegExp(
    r'(?:^|\s)(?:никуда|никаких|никакой|никакую)(?:\s|$)',
  );

  static final _trailingNo = RegExp(
    r'(?:^|\s)(?:не надо|не нужно|не нужна|не нужен|не стоит|не сейчас)$',
  );

  /// «Не надо никуда ехать», «не включай музыку» — команды нет.
  static bool isNegated(String clause) {
    final p = plain(clause);
    if (p.isEmpty) return false;
    if (_notModal.hasMatch(p)) return true;
    if (_nowhere.hasMatch(p)) return true;
    if (_trailingNo.hasMatch(p)) return true;
    final bare = p.split(' ');
    for (var i = 0; i + 1 < bare.length; i++) {
      if (bare[i] != 'не') continue;
      final next = bare[i + 1];
      if (_isImperative(next) || _afterNot.contains(next)) return true;
    }
    return false;
  }

  static final _pastMarker = word(
    r'вчера|позавчера|недавно|однажды|раньше|давно|помнишь|помню|'
    r'когда-то|как-то раз|на днях|на прошлой неделе|в прошлом году|'
    r'в прошлом месяце|в прошлый раз|прошлой ночью|прошлым летом|'
    r'прошлой зимой|в детстве',
  );

  // Прошедшее время перечислено явно: общий суффикс «-л» цепляет «вокзал» и «Урал».
  static final _pastVerb = word(
    r'включил[аио]?|включал[аио]?|выключил[аио]?|слушал[аи]?|послушал[аи]?|'
    r'играл[аио]?|ездил[аи]?|ехал[аи]?|поехал[ао]?|доехал[аи]?|'
    r'проехал[аи]?|'
    r'приехал[аи]?|уехал[аи]?|заехал[аи]?|заезжал[аи]?|съездил[аи]?|'
    r'построил[аи]?|проложил[аи]?|завел(?:ся|ась|ось|ись|а|и)?|'
    r'заводил(?:ся|ась|ось|ись|а|и)?|заглох(?:ла|ло|ли)?|заглушил[аи]?|'
    r'прогрел(?:ся|ась|ось|ись|а|и)?|прогревал[аи]?|'
    r'запустил(?:ся|ась|ось|ись|а|и)?|запускал[аи]?|'
    r'открыл(?:ся|ась|ось|ись|а|и)?|открывал[аи]?|'
    r'закрыл(?:ся|ась|ось|ись|а|и)?|закрывал[аи]?|'
    r'заблокировал(?:ся|ась|ось|ись|а|и)?|'
    r'разблокировал(?:ся|ась|ось|ись|а|и)?|'
    r'остановил(?:ся|ась|ось|ись|а|и)?|смотрел[аи]?|заходил[аи]?|'
    r'искал[аи]?|нашел|нашла|нашли|записал(?:ся|ась|ись|а|и)?|'
    r'сказал[аи]?|говорил[аи]?|думал[аи]?|хотел[аи]?|видел[аи]?|'
    r'слышал[аи]?|ставил[аи]?|поставил[аи]?|купил[аи]?|забыл[аи]?|'
    r'был[аио]?|были|стоял[аио]?|сломал(?:ся|ась|ось|ись|а|и)?|'
    r'работал[аио]?|вызвал[аи]?|вызывал[аи]?|отправил[аи]?|начал[аи]?|'
    r'закончил[аи]?|завершил[аи]?|отвез(?:ла|ли)?|довез(?:ла|ли)?|'
    r'возил[аи]?|гулял[аи]?|жил[аи]?|понравил(?:ся|ась|ось|ись)',
  );

  static final _stateVerb = word(
    r'живу|живем|живет|живут|работаю|работаем|учусь|учимся|родился|'
    r'родилась|вырос|выросла|люблю|нравится|обожаю|ненавижу|мечтаю|скучаю',
  );

  static final _theyWent = RegExp(
    r'(?:^|\s)(?:мы|они|когда|пока)\s+(?:[а-я]+\s+){0,2}(?:поехали|погнали)'
    r'(?:\s|$)|^(?:ну\s+)?(?:поехали|погнали)\s+(?:мы|они|я)(?:\s|$)|'
    // «Мы сегодня едем к бабушке» — сообщение о планах, а не «едем!».
    r'(?:^|\s)я\s+(?:[а-я]+\s+){0,2}(?:еду|поеду)(?:\s|$)|'
    r'(?:^|\s)мы\s+(?:[а-я]+\s+){0,2}(?:едем|поедем)(?:\s|$)|'
    r'(?:^|\s)они\s+(?:[а-я]+\s+){0,2}едут(?:\s|$)',
  );

  /// Формы, которые звучат и как призыв, и как рассказ: «поехали», «едем».
  static const _callOrStory = <String>{'поехали', 'погнали', 'едем', 'поедем'};

  /// «По дороге», «после работы» — обстоятельство при команде, не отдельная мысль.
  static const _adverbialPreps = <String>{
    'по', 'после', 'перед', 'через', 'на', 'в', 'во', 'до', 'при', 'для',
    'за', 'к', 'ко', 'с', 'со', 'из', 'от', 'около', 'возле',
  };

  /// В части есть слова о прошлом («вчера», «проехали»).
  static bool mentionsPast(String clause) {
    final p = plain(clause);
    return _pastMarker.hasMatch(p) || _pastVerb.hasMatch(p);
  }

  static final _asksFact = RegExp(
    r'^(?:(?:а|и|ну|так)\s+)?(?:сколько|где|куда|какой|какая|какое|какие|кто|'
    r'есть ли)(?:\s|$)',
  );

  /// «Вчера музыка была классная», «я живу на Ленина» — рассказ, не просьба.
  static bool isNarrative(String clause) {
    final p = plain(clause);
    if (p.isEmpty) return false;
    if (_theyWent.hasMatch(p)) return true;
    // «Покажи, где я вчера ездил» — просьба, хотя внутри прошедшее время.
    if (startsWithCommand(p) || endsWithCommand(p)) return false;
    // «Где я сегодня ездил», «сколько я проехал» — вопрос, а не рассказ.
    if (_asksFact.hasMatch(p)) return false;
    return _pastMarker.hasMatch(p) ||
        _pastVerb.hasMatch(p) ||
        _stateVerb.hasMatch(p);
  }

  /// Часть фразы, которую можно исполнять.
  static bool isLive(String clause) => !isNegated(clause) && !isNarrative(clause);

  /// Во всей фразе нет ни одной живой части: только рассказ или отказ.
  static bool isStoryOrRefusal(String text) {
    final parts = meaningfulClauses(text);
    if (parts.isEmpty) return false;
    return parts.every((c) => !isLive(c));
  }

  // ---------------------------------------------------------------------
  // Деление на части
  // ---------------------------------------------------------------------

  static bool _isDigit(String ch) =>
      ch.isNotEmpty && ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39;

  static List<String> _splitSentences(String s) {
    final out = <String>[];
    final buf = StringBuffer();
    void flush({bool question = false}) {
      var part = buf.toString().trim();
      buf.clear();
      if (part.isEmpty) return;
      // Вопросительный знак несёт смысл для старых правил — оставляем.
      if (question) part = '$part?';
      // «Заправился на 2000. 40 литров» — продолжение той же записи.
      if (out.isNotEmpty && _isDigit(part[0])) {
        out[out.length - 1] = '${out.last}. $part';
      } else {
        out.add(part);
      }
    }

    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == '.' || ch == '!' || ch == '?' || ch == ';' || ch == '…' || ch == '\n') {
        final prevDigit = i > 0 && _isDigit(s[i - 1]);
        final nextDigit = i + 1 < s.length && _isDigit(s[i + 1]);
        if (ch == '.' && prevDigit && nextDigit) {
          buf.write(ch);
          continue;
        }
        flush(question: ch == '?');
        continue;
      }
      buf.write(ch);
    }
    flush();
    return out;
  }

  static final _addressTail = RegExp(
    r'^(?:дом|корпус|строение|квартира|подъезд|этаж|литера?)\s',
  );

  /// После этих слов идёт придаточное: «скажи, когда менять масло».
  static const _leadsSubordinate = <String>{
    'знаю', 'знаешь', 'помню', 'помнишь', 'понимаю', 'скажи', 'подскажи',
    'напомни', 'расскажи', 'покажи', 'интересно', 'вопрос', 'спросить',
    'узнать', 'узнай', 'посмотри', 'проверь', 'глянь', 'уточни', 'объясни',
    'посчитай', 'то', 'том', 'тем',
  };

  static bool _leftLeadsSubordinate(String left) {
    final bare = plain(left).split(' ').where((e) => e.isNotEmpty).toList();
    while (bare.isNotEmpty && _tailFillers.contains(bare.last)) {
      bare.removeLast();
    }
    if (bare.isEmpty) return false;
    return _leadsSubordinate.contains(bare.last) ||
        _questionWords.contains(bare.last);
  }

  static bool _commaStartsClause(String left, String right, String carName) {
    final r = plain(right);
    if (r.isEmpty) return false;
    // «проспект Мира, 10а», «Гагарина 12, корпус 2» — один адрес.
    if (_isDigit(r[0]) || _addressTail.hasMatch(r)) return false;
    // «скажи, сколько стоит ТО» — одна просьба.
    if (_leftLeadsSubordinate(left)) return false;
    if (isCourtesy(left, carName: carName) ||
        isCourtesy(right, carName: carName)) {
      return true;
    }
    final bare = r.split(' ');
    if (_cueAt(bare, 0, allowModal: true, allowQuestion: true)) return true;
    // «я устал, музыку включи».
    if (bare.length >= 2 && _isImperative(bare.last)) return true;
    for (var i = 1; i < bare.length; i++) {
      if (_isImperative(bare[i]) && !_weakForSplit.contains(bare[i])) {
        return true;
      }
    }
    // «включи музыку, а то скучно».
    return _talkOpeners.contains(bare.first);
  }

  static List<String> _splitCommas(String sentence, String carName) {
    final raw = <String>[];
    final buf = StringBuffer();
    for (var i = 0; i < sentence.length; i++) {
      final ch = sentence[i];
      if (ch == ',') {
        final prevDigit = i > 0 && _isDigit(sentence[i - 1]);
        final nextDigit = i + 1 < sentence.length && _isDigit(sentence[i + 1]);
        if (prevDigit && nextDigit) {
          buf.write(ch);
          continue;
        }
        raw.add(buf.toString().trim());
        buf.clear();
        continue;
      }
      buf.write(ch);
    }
    raw.add(buf.toString().trim());
    final parts = raw.where((e) => e.isNotEmpty).toList();
    if (parts.length <= 1) return parts;
    final out = <String>[parts.first];
    for (var i = 1; i < parts.length; i++) {
      if (_commaStartsClause(out.last, parts[i], carName)) {
        out.add(parts[i]);
      } else {
        out[out.length - 1] = '${out.last}, ${parts[i]}';
      }
    }
    return out;
  }

  /// Левая часть самодостаточна: её можно отделить от следующего глагола.
  static bool _standsAlone(List<String> tokens, String carName) {
    final text = tokens.join(' ');
    if (isCourtesy(text, carName: carName)) return true;
    final bare = tokens.map(_bare).where((e) => e.isNotEmpty).toList();
    if (bare.isEmpty) return false;
    if (_speechVerbs.contains(bare.last) || bare.last == 'не') return false;
    return bare.length >= 2;
  }

  /// Союзы и новые глаголы внутри одной части без запятых.
  static List<String> _splitInner(String part, String carName) {
    final tokens = _tokens(part);
    if (tokens.length < 3) return [part];
    final bare = tokens.map(_bare).toList();

    // 1) По союзу: «…и включи музыку», «…а сколько бензина».
    final byConj = <List<int>>[]; // [start, end)
    var start = 0;
    for (var i = 1; i < tokens.length - 1; i++) {
      if (!_conjunctions.contains(bare[i])) continue;
      if (i <= start) continue;
      final rightStartsCue =
          _cueAt(bare, i + 1, allowModal: true, allowQuestion: true);
      final rest = bare.sublist(i + 1);
      final rightEndsCue = rest.length >= 2 &&
          _isImperative(rest.last) &&
          !rest.sublist(0, rest.length - 1).any(_conjunctions.contains);
      if (!rightStartsCue && !rightEndsCue) continue;
      final left = tokens.sublist(start, i);
      // «Король и Шут включи» — название, а не две команды.
      if (!rightStartsCue && !_standsAlone(left, carName)) continue;
      if (_speechVerbs.contains(_bare(left.last))) continue;
      // «скажи когда и где менять масло» — один вопрос.
      if (_leftLeadsSubordinate(left.join(' '))) continue;
      byConj.add([start, i]);
      start = i + 1;
    }
    byConj.add([start, tokens.length]);

    // 2) По новому глаголу без союза: «я устал поехали домой включи музыку».
    final out = <String>[];
    for (final range in byConj) {
      var s = range[0];
      final e = range[1];
      for (var i = s + 1; i < e; i++) {
        var at = i;
        var verb = bare[i];
        if (verb == 'не' && i + 1 < e) {
          final next = bare[i + 1];
          if (!_isImperative(next) && !_afterNot.contains(next)) continue;
          verb = next;
        } else if (!_isImperative(verb) || _weakForSplit.contains(verb)) {
          continue;
        } else if (bare[i - 1] == 'не') {
          continue;
        }
        // Глагол в самом конце — это «музыку включи», дополнение стоит перед ним.
        final afterVerb = e - (bare[at] == 'не' ? at + 2 : at + 1);
        if (afterVerb <= 0 && !_standalone.contains(verb)) continue;
        // Связки перед глаголом уходят вправо: «… давай включи».
        var leftEnd = at;
        while (leftEnd > s &&
            (_softLead.contains(bare[leftEnd - 1]) ||
                _leadFillers.contains(bare[leftEnd - 1]))) {
          leftEnd--;
        }
        if (leftEnd <= s) continue;
        final left = tokens.sublist(s, leftEnd);
        if (!_standsAlone(left, carName)) continue;
        // «Мы вчера поехали домой» — одна мысль: подлежащее резать нельзя.
        if (_callOrStory.contains(verb) &&
            _theyWent.hasMatch(bare.sublist(s, at + 1).join(' '))) {
          continue;
        }
        // «По дороге включи музыку» — обстоятельство остаётся при команде.
        var leftFrom = s;
        while (leftFrom < leftEnd && _leadFillers.contains(bare[leftFrom])) {
          leftFrom++;
        }
        if (leftEnd - leftFrom <= 3 &&
            leftFrom < leftEnd &&
            _adverbialPreps.contains(bare[leftFrom])) {
          continue;
        }
        out.add(left.join(' '));
        s = leftEnd;
        i = at;
      }
      out.add(tokens.sublist(s, e).join(' '));
    }
    return out;
  }

  /// Убрать связки по краям: «ну давай включи музыку пожалуйста» → «включи музыку».
  static String _cleanClause(String clause, String carName) {
    final tokens = _tokens(clause);
    if (tokens.isEmpty) return '';
    final nameTokens =
        plain(carName).split(' ').where((e) => e.isNotEmpty).toSet();
    var from = 0;
    var to = tokens.length;
    while (from < to - 1) {
      final w = _bare(tokens[from]);
      if (_leadFillers.contains(w)) {
        from++;
        continue;
      }
      if (w == 'после' && from + 1 < to && _bare(tokens[from + 1]) == 'этого') {
        from += 2;
        continue;
      }
      final next = from + 1 < to ? _bare(tokens[from + 1]) : '';
      final beforeCommand = _isImperative(next) ||
          next == 'не' ||
          _softLead.contains(next) ||
          _leadFillers.contains(next);
      if (_softLead.contains(w) &&
          (beforeCommand || (w == 'слушай' && _talkOpeners.contains(next)))) {
        from++;
        continue;
      }
      if (nameTokens.contains(w) && w.isNotEmpty) {
        from++;
        continue;
      }
      break;
    }
    while (to - 1 > from && _tailFillers.contains(_bare(tokens[to - 1]))) {
      to--;
    }
    var out = tokens.sublist(from, to).join(' ').trim();
    out = out.replaceAll(RegExp(r'^[,\s]+|[,\s]+$'), '');
    return out;
  }

  /// Разбить фразу на смысловые части с сохранением регистра и адресов.
  static List<String> splitClauses(String raw, {String carName = ''}) {
    final src = expandAddressAbbreviations(raw).replaceAll(_ws, ' ').trim();
    if (src.isEmpty) return const [];
    final rough = <String>[];
    for (final sentence in _splitSentences(src)) {
      final question = sentence.endsWith('?');
      final body =
          question ? sentence.substring(0, sentence.length - 1) : sentence;
      final commaParts = _splitCommas(body, carName);
      for (var i = 0; i < commaParts.length; i++) {
        final inner = _splitInner(commaParts[i], carName);
        for (var j = 0; j < inner.length; j++) {
          final last = i == commaParts.length - 1 && j == inner.length - 1;
          rough.add(last && question ? '${inner[j]}?' : inner[j]);
        }
      }
    }
    final out = <String>[];
    for (final r in rough) {
      final cleaned = _cleanClause(r, carName);
      if (cleaned.isEmpty) continue;
      final bare = plain(cleaned).split(' ');
      // Одинокий глагол без дополнения — хвост предыдущей части.
      if (out.isNotEmpty &&
          bare.length == 1 &&
          _isImperative(bare.first) &&
          !_standalone.contains(bare.first)) {
        out[out.length - 1] = '${out.last} $cleaned';
        continue;
      }
      out.add(cleaned);
    }
    return out;
  }

  /// Части без приветствий, «спасибо» и обращений.
  static List<String> meaningfulClauses(String text, {String carName = ''}) =>
      splitClauses(text, carName: carName)
          .where((c) => !isCourtesy(c, carName: carName))
          .toList();

  /// Часть с собственным смыслом. Одно слово без глагола — чаще обращение
  /// по кличке («Птичка, включи музыку»), чем отдельная мысль.
  static bool _isWeighty(String clause) {
    final bare = plain(clause).split(' ').where((e) => e.isNotEmpty).toList();
    if (bare.length >= 2) return true;
    if (bare.isEmpty) return false;
    return _isImperative(bare.first) || _oneWordAsks.contains(bare.first);
  }

  static const _oneWordAsks = <String>{
    'домой', 'маршрут', 'навигация', 'музыка', 'музыку', 'пауза', 'стоп',
    'дальше', 'следующая', 'громче', 'тише', 'погромче', 'потише', 'sos',
    'заправка', 'азс', 'погода',
  };

  static List<String> _weightyClauses(String text, String carName) =>
      meaningfulClauses(text, carName: carName).where(_isWeighty).toList();

  /// В одной фразе несколько самостоятельных частей (дело и разговор).
  static bool isMixed(String text, {String carName = ''}) =>
      _weightyClauses(text, carName).length >= 2;

  /// Фраза без обращения и вежливости, если по смыслу в ней одна часть.
  static String coreText(String text, {String carName = ''}) {
    final all = splitClauses(text, carName: carName);
    if (all.length <= 1) return text.trim();
    final live = _weightyClauses(text, carName);
    if (live.length == 1) return live.first;
    return text.trim();
  }

  // ---------------------------------------------------------------------
  // Адрес и место назначения
  // ---------------------------------------------------------------------

  static const _prep = r'(?:в|во|на|до|к|ко)';

  static const _street =
      r'(?:улиц[ауые]|проспект[а-я]*|переул[а-я]*|шоссе|бульвар[а-я]*|'
      r'площад[ьи]|набережн[а-я]*|проезд[а-я]*|тракт[а-я]*|'
      r'микрорайон[а-я]*|тупик[а-я]*|алле[яюи])';

  // Без предложного падежа: «на улице 5 градусов» — погода, не адрес.
  static const _streetStart =
      r'(?:улица|улицу|проспект|переулок|шоссе|бульвар|площадь|набережная|'
      r'набережную|проезд|тракт|микрорайон|аллея|аллею)';

  static const _house =
      r'\d{1,4}[а-я]?(?:\s*/\s*\d{1,4})?'
      r'(?:[,\s]+(?:корпус|строение|литера?|дом)\s*\d{0,4}[а-я]?)*';

  // Неопределённая форма — только как просьба: «как проехать», «хочу поехать».
  // Иначе «устал ехать в пробке» превращается в маршрут.
  static const _routeVerb =
      r'(?:поехали|поедем|едем|погнали|двигаем|двинули|рванули|рванем|'
      r'отвези|довези|подвези|вези|веди|проведи|съездим|сгоняем|заедем|'
      r'заскочим|доберемся|доедем|'
      r'(?:как|хочу|надо|нужно|можно|давай|пора|можем|можешь|хотим)\s+'
      r'(?:(?:мне|нам|бы)\s+)?'
      r'(?:поехать|ехать|добраться|доехать|попасть|проехать|съездить))';

  static const _routeAdverbs =
      r'(?:\s+(?:меня|нас|мне|нам|давай|тогда|теперь|сейчас|сразу|быстро|'
      r'быстрее|скорее|уже|пожалуйста|срочно|ка|тут|туда|прямо))*';

  static const _findVerb =
      r'(?:найди|найти|поищи|ищи|покажи|показать|открой|отметь|подскажи)';

  static const _toDest = '(?:$_prep\\s+|(?=домой(?:\\s|\$)))';

  static final _navFuture = word(
    r'завтра|послезавтра|на следующей неделе|в выходные|на выходных|'
    r'когда-нибудь|как-нибудь|летом|зимой|в отпуск[еу]?',
  );

  // Число в конце — не дом: «на громкость 5», «найди колодки на 5 тысяч».
  static final _notAddressWords = RegExp(
    r'трек|песн|альбом|сезон|сери[яюи]|канал|глав[ау]|уровень|уровн|размер|'
    r'колодк|масл|фильтр|шин[ыау]|диск|ламп|аккумулятор|литр|тысяч|рубл|'
    r'километр|процент|градус|громкост|скорост|минут|секунд|час[аов]?$|'
    r'станци|радио|частот|страниц|номер|интервал|пробег|заправк[уи]\s+\d|'
    r'расход|трат|поездк|отчет|год|месяц|недел|чек|заказ|наряд|истори|'
    r'осаго|каско|штраф|минус|плюс|погод|(?:^|\s)(?:за|по|от|с|из|про|для)\s',
  );

  static final _tailCut = RegExp(
    r'\s+(?:пожалуйста|плиз|спасибо|если можно|если не сложно|'
    r'если не трудно|а то|потому что|так как|чтобы|я|мне|меня|мы|нам|'
    r'у меня|там|быстрее|побыстрее|скорее|поскорее|срочно|прямо сейчас|'
    r'сейчас|сегодня|через|без пробок|без платных|по платной|в объезд|'
    r'объезжая|и побыстрее)(?:\s|$)',
  );

  static const _savedPlaces = <String, String>{
    'домой': 'домой',
    'дом': 'домой',
    'дома': 'домой',
    'дому': 'домой',
    'работа': 'работа',
    'работу': 'работа',
    'работы': 'работа',
    'работе': 'работа',
    'дача': 'дача',
    'дачу': 'дача',
    'дачи': 'дача',
    'даче': 'дача',
    'родители': 'родители',
    'родителям': 'родители',
    'родителей': 'родители',
    'мама': 'мама',
    'маме': 'мама',
    'мамы': 'мама',
    'папа': 'папа',
    'папе': 'папа',
    'папы': 'папа',
    'бабушка': 'бабушка',
    'бабушке': 'бабушка',
    'бабушки': 'бабушка',
    'офис': 'офис',
    'офиса': 'офис',
    'гараж': 'гараж',
    'гаража': 'гараж',
    'школа': 'школа',
    'школу': 'школа',
    'школы': 'школа',
    'садик': 'садик',
    'садика': 'садик',
    'спортзал': 'спортзал',
    'спортзала': 'спортзал',
    'тренировка': 'тренировка',
    'тренировку': 'тренировка',
  };

  static String? _cleanDestination(String raw) {
    var d = raw.replaceAll(_ws, ' ').trim();
    d = d.replaceAll(RegExp(r'^[\s,:«"(]+|[\s,:.!?»")]+$'), '');
    if (d.isEmpty) return null;
    var low = d.toLowerCase().replaceAll('ё', 'е');
    final cut = _tailCut.firstMatch(low);
    if (cut != null) {
      d = d.substring(0, cut.start).trim();
      low = low.substring(0, cut.start).trim();
    }
    // Хвостовые команды: «… построй», «… маршрут».
    final tail = RegExp(
      r'\s+(?:построй(?:\s+маршрут)?|проложи(?:\s+маршрут)?|маршрут|'
      r'поехали|едем|давай|ладно|хорошо|ок|окей|а|и|на карте)$',
    );
    for (var i = 0; i < 3; i++) {
      final m = tail.firstMatch(low);
      if (m == null) break;
      d = d.substring(0, m.start).trim();
      low = low.substring(0, m.start).trim();
    }
    final lead = RegExp(
      r'^(?:по адресу|адресу|адрес|точку|место|мне|нам|пожалуйста)[:\s]+',
    );
    for (var i = 0; i < 3; i++) {
      final m = lead.firstMatch(low);
      if (m == null) break;
      d = d.substring(m.end).trim();
      low = low.substring(m.end).trim();
    }
    d = d.replaceAll(RegExp(r'^[\s,:«"(]+|[\s,:.!?»")]+$'), '');
    low = d.toLowerCase().replaceAll('ё', 'е');
    if (d.isEmpty) return null;
    // Именительный падеж для геокодера: «улицу Гагарина» → «улица Гагарина».
    const cases = <String, String>{
      'улицу ': 'улица ',
      'улице ': 'улица ',
      'улицы ': 'улица ',
      'набережную ': 'набережная ',
      'аллею ': 'аллея ',
    };
    for (final e in cases.entries) {
      if (low.startsWith(e.key)) {
        d = '${e.value}${d.substring(e.key.length)}';
        low = d.toLowerCase().replaceAll('ё', 'е');
        break;
      }
    }
    // «Казань на улицу Баумана 20» → «Казань, улица Баумана 20».
    d = d.replaceAllMapped(
      RegExp(r'\s+(?:на|по)\s+улиц[уе]\s+', caseSensitive: false),
      (_) => ', улица ',
    );
    low = d.toLowerCase().replaceAll('ё', 'е');
    // Сохранённые места — в том виде, в каком их ищет карта.
    final own = low.replaceFirst(
      RegExp(r'^(?:мою|мой|моей|моему|моим|нашу|наш|нашей|нашим|своим|свою)\s+'),
      '',
    );
    final saved = _savedPlaces[own];
    if (saved != null) return saved;
    return d;
  }

  static NavDestination? _dest(String source, int from, NavAskMode mode) {
    if (from < 0 || from > source.length) return null;
    final d = _cleanDestination(source.substring(from));
    if (d == null || d.length < 2) return null;
    return NavDestination(destination: d, mode: mode);
  }

  /// Просьба ехать или найти место в одной части фразы; только место назначения.
  static NavDestination? extractNavigation(String clause) {
    final c = expandAddressAbbreviations(clause)
        .replaceAll(_ws, ' ')
        .trim()
        .replaceAll(RegExp(r'[?!.…]+$'), '')
        .trim();
    if (c.isEmpty) return null;
    // Длина строки не меняется — индексы совпадают с исходной.
    final l = c.toLowerCase().replaceAll('ё', 'е');
    if (!isLive(c)) return null;
    if (_navFuture.hasMatch(l)) return null;

    // «найди адрес Ленина 5», «покажи на карте адрес …».
    var m = RegExp(
      '(?:^|\\s)(?:$_findVerb|скажи|где)\\s+(?:мне\\s+)?(?:пожалуйста\\s+)?'
      '(?:на\\s+карте\\s+)?(?:этот\\s+)?адрес[:\\s]+',
    ).firstMatch(l);
    if (m != null) return _dest(c, m.end, NavAskMode.find);

    // «поехали на Ленина 5», «отвези меня в аэропорт», «как проехать к вокзалу».
    m = RegExp('(?:^|\\s)$_routeVerb$_routeAdverbs\\s+$_toDest').firstMatch(l);
    if (m != null) return _dest(c, m.end, NavAskMode.route);

    // «построй маршрут до …», «маршрут домой», «покажи дорогу до …».
    m = RegExp(
      '(?:^|\\s)(?:маршрут|дорогу|путь|навигаци[юя]|навигатор)'
      '(?:\\s+(?:мне|нам|пожалуйста|давай))*\\s+$_toDest',
    ).firstMatch(l);
    if (m != null) return _dest(c, m.end, NavAskMode.route);
    m = RegExp(
      '(?:^|\\s)(?:построй|проложи|построить|проложить)'
      '(?:\\s+(?:мне|нам|пожалуйста))*\\s+$_toDest',
    ).firstMatch(l);
    if (m != null) return _dest(c, m.end, NavAskMode.route);

    // «мне нужно в аэропорт», «нам надо на Ленина 5».
    m = RegExp(
      '(?:^|\\s)(?:мне|нам)\\s+(?:нужно|надо)\\s+'
      '(?:(?:срочно|быстро)\\s+)?$_toDest',
    ).firstMatch(l);
    if (m != null) return _dest(c, m.end, NavAskMode.route);

    // Место впереди: «до Ленина 5 маршрут построй», «домой отвези».
    // Без предлога нельзя: «альтернативный маршрут» — не адрес.
    m = RegExp(
      '^(?:($_prep\\s+)(.+?)|(домой))\\s+(?:(?:мне|пожалуйста|давай)\\s+)*'
      '(?:построй\\s+маршрут|проложи\\s+маршрут|маршрут\\s+построй|'
      'маршрут\\s+проложи|маршрут|отвези|довези)'
      '(?:\\s+(?:меня|нас|пожалуйста))*\$',
    ).firstMatch(l);
    if (m != null) {
      // Позицию группы Dart не отдаёт — считаем её от начала совпадения.
      final from = m.start + (m.group(1)?.length ?? 0);
      final len = (m.group(2) ?? m.group(3))!.length;
      final d = _cleanDestination(c.substring(from, from + len));
      if (d != null && d.length >= 2) {
        return NavDestination(destination: d, mode: NavAskMode.route);
      }
    }

    // «покажи на карте улицу Гагарина 12» / «найди Ленина 5 на карте».
    m = RegExp(
      '(?:^|\\s)$_findVerb\\s+(?:мне\\s+)?(?:пожалуйста\\s+)?на\\s+карте\\s+',
    ).firstMatch(l);
    if (m != null && !_isOwnThing(l.substring(m.end))) {
      return _dest(c, m.end, NavAskMode.find);
    }
    m = RegExp(
      '((?:^|\\s)$_findVerb\\s+(?:мне\\s+)?)(.+?)\\s+на\\s+карте\$',
    ).firstMatch(l);
    if (m != null && !_isOwnThing(m.group(2)!)) {
      final from = m.start + m.group(1)!.length;
      final d = _cleanDestination(
        c.substring(from, from + m.group(2)!.length),
      );
      if (d != null && d.length >= 2) {
        return NavDestination(destination: d, mode: NavAskMode.find);
      }
    }

    // «найди улицу Гагарина 12», «где находится проспект Мира 10».
    m = RegExp(
      '(?:^|\\s)(?:$_findVerb|где\\s+находится|где\\s+расположен[ао]?|где)'
      '\\s+(?:мне\\s+)?(?=$_street\\s)',
    ).firstMatch(l);
    if (m != null) return _dest(c, m.end, NavAskMode.find);

    // «найди Ленина 5», «где находится Садовая 12».
    m = RegExp(
      '(?:^|\\s)(?:найди|найти|поищи|где\\s+находится)\\s+(?:мне\\s+)?'
      '((?:[а-я\\-]+\\s+){1,3}$_house)\$',
    ).firstMatch(l);
    if (m != null && !_notAddressWords.hasMatch(m.group(1)!)) {
      return _dest(c, m.end - m.group(1)!.length, NavAskMode.find);
    }

    // Адрес без глагола: «улица Гагарина 12 корпус 2», «проспект Мира, 10а».
    m = RegExp('^(?:$_prep\\s+)?(?=$_streetStart\\s)').firstMatch(l);
    if (m != null &&
        RegExp(r'\d').hasMatch(l) &&
        !_notAddressWords.hasMatch(l.substring(m.end))) {
      return _dest(c, m.end, NavAskMode.find);
    }

    // «на Ленина 5», «давай на Садовую 12».
    m = RegExp(
      '^(?:(?:давай|теперь|тогда|ну)\\s+)*$_prep\\s+'
      '((?:[а-я\\-]+\\s+){1,3}$_house)\$',
    ).firstMatch(l);
    if (m != null && !_notAddressWords.hasMatch(m.group(1)!)) {
      return _dest(c, m.end - m.group(1)!.length, NavAskMode.route);
    }

    // «давай домой», «теперь на работу».
    m = RegExp(
      '^(?:давай|теперь|тогда)\\s+(?:$_prep\\s+)?([а-я]+)\$',
    ).firstMatch(l);
    if (m != null && _savedPlaces.containsKey(m.group(1))) {
      return NavDestination(
        destination: _savedPlaces[m.group(1)]!,
        mode: NavAskMode.route,
      );
    }
    // Голое «домой» / «на работу» / «Каскады» из ярлыков.
    final bare = l.replaceFirst(
      RegExp(r'^(?:пожалуйста|мне|нам|ну)\s+'),
      '',
    );
    final savedBare = _savedPlaces[bare];
    if (savedBare != null) {
      return NavDestination(destination: savedBare, mode: NavAskMode.route);
    }
    m = RegExp(r'^(?:на\s+)?работу$').firstMatch(bare);
    if (m != null) {
      return const NavDestination(destination: 'работа', mode: NavAskMode.route);
    }
    return null;
  }

  /// «Покажи на карте, где машина» — это не адрес.
  static bool _isOwnThing(String rest) => RegExp(
        r'(?:^|\s)(?:машин|авто|где\s|я\s|меня|мое|мою|мои|трек|поездк|друз|'
        r'себя|тебя|пробк)',
      ).hasMatch(' $rest');

  /// Первое место назначения во фразе, где бы оно ни стояло.
  static NavDestination? firstNavigation(String text, {String carName = ''}) {
    for (final c in meaningfulClauses(text, carName: carName)) {
      final d = extractNavigation(c);
      if (d != null) return d;
    }
    return null;
  }

  /// Запасной разбор для коротких запросов мест: «найди ближайшую заправку».
  static String stripNavLeadIn(String clause) {
    var d = expandAddressAbbreviations(clause).replaceAll(_ws, ' ').trim();
    final lead = RegExp(
      '^(?:(?:ну|а|и|слушай|давай|пожалуйста|мне|нам)\\s+)*'
      '(?:(?:построй|построить|проложи|проложить|сделай|покажи|нужен)\\s+)?'
      '(?:(?:мне|нам)\\s+)?'
      '(?:(?:маршрут|дорогу|путь|навигаци[юя])\\s+)?'
      '(?:$_findVerb\\s+|где\\s+(?:находится\\s+)?|$_routeVerb\\s+)?'
      '(?:(?:мне|нам|меня|нас|пожалуйста)\\s+)*'
      '(?:$_prep\\s+)?',
      caseSensitive: false,
    );
    final low = d.toLowerCase().replaceAll('ё', 'е');
    final m = lead.firstMatch(low);
    if (m != null && m.end > 0 && m.end < d.length) {
      d = d.substring(m.end);
    }
    return _cleanDestination(d) ?? clause.trim();
  }
}
