/// Очистка текста диагностики от цитат Drive2/форума (fallback на клиенте).



class DiagnosticProseSanitize {

  DiagnosticProseSanitize._();



  static final _sourceParen = RegExp(r'\(Источник:[^)]+\)', caseSensitive: false);

  static final _url = RegExp(r'https?://\S+');

  static final _forumRef = RegExp(

    r'drive2|драйв2|драйве|drive\.2|на форуме|форум|коммент|'

    r'пост на|статья на|читать далее|источник:',

    caseSensitive: false,

  );

  static final _narrativeBody = RegExp(

    r'\bу меня\b|\bя (?:заменил|поменял|ездил|обратил|поставил|снял)\b|'

    r'\bмне помогло\b|в коммент|на форуме|пользовател|'

    r'владелец (?:написал|рассказал)|история такая|пост на',

    caseSensitive: false,

  );

  static final _narrativePrefix = RegExp(

    r'^(?:один|одна|одно|многие|некоторые|у некоторых)\s+(?:\w+\s+){0,3}'

    r'(?:владелец|пользователь|автор|читатель|форумчанин)\b[^.!?]*[.!?]?\s*'

    r'|^(?:на (?:drive2|драйв2|форуме)|в (?:статье|посте|блоге|комментариях))\b[^.!?]*[.!?]?\s*'

    r'|^(?:как (?:писали|пишут|рассказывают)|по (?:опыту|отзывам)|'

    r'автор (?:пишет|писал|рассказывает))\b[^.!?]?\s*',

    caseSensitive: false,

    multiLine: true,

  );

  static final _causeExtract = RegExp(

    r'(?:оказал(?:ось|ась)|выяснил(?:ось|ась)|'

    r'причин(?:а|ой)\s+(?:была\s+)?(?:в\s+(?:том\s*,?\s*)?)?(?:что\s+)?|'

    r'причиной\s+(?:был(?:а|о|и)\s+)?|'

    r'проблем(?:а|ой)\s+(?:была\s+)?(?:в\s+(?:том\s*,?\s*)?)?|'

    r'неисправн(?:ость|остью)\s+(?:оказал(?:ась|ись)\s+)?|'

    r'дело\s+было\s+в\s+'

    r')(.+)',

    caseSensitive: false,

  );

  static final _probableCauseBullet = RegExp(

    r'^(•\s*)?Вероятная причина:\s*(.+)$',

    caseSensitive: false,

  );

  static final _forumGreeting = RegExp(

    r'уважаемые|здравствуйте|приветствую|всем привет',

    caseSensitive: false,

  );

  static final _forumQuestion = RegExp(

    r'подскажите|помогите|вопрос|кто\s+сталкив|за советом|насколько вероятно',

    caseSensitive: false,

  );

  static final _forumStory = RegExp(

    r'появил(?:ся|ась|ись)\s+проблем|из\s+симптомов|с\s+недавних\s+пор|'

    r'при\s+трогании|часто\s+так|мелк(?:ая|ое)\s+(?:отдача|биение)|'

    r'всем\s+привет\)|привет\)|начал[аи]?\s+появляться|на\s+самом\s+деле\s+уже',

    caseSensitive: false,

  );

  static final _numberedForum = RegExp(r'^\s*\d+\.\s*\d+\.', multiLine: true);

  static final _techHints = RegExp(

    r'неисправн|износ|трещин|теч[ьеё]|подшипник|амортизатор|стойк|'

    r'опор[аы]|датчик|лямбда|ошибк|p\d{4}|реле|масс[аы]|контакт|'

    r'прокладк|сальник|шрус|рулев|тормоз|подвеск|катуш|свеч|форсунк|'

    r'насос|генератор|стартер|ремень|цеп|кислород|зажигани|'

    r'стук|скрип|люфт|чек\b|check\s*engine|фильтр|колодк|диск',

    caseSensitive: false,

  );

  static final _assistantLead = RegExp(

    r'^(чаще всего|по базе|обычно|вероятнее|скорее всего|часто виноват)',

    caseSensitive: false,

  );

  static final _storyVerb = RegExp(

    r'\b(?:появил|начал[аи]?|стал[аи]?|стала|стало)\b',

    caseSensitive: false,

  );



  static String field(String? raw, {int limit = 280}) {

    var t = (raw ?? '').trim();

    if (t.isEmpty) return '';



    t = t.replaceAll(_sourceParen, '');

    t = t.replaceAll(_url, '');

    t = t.replaceAll(_forumRef, '');

    t = t.replaceAll(RegExp(r'[«»„“"]'), '');

    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();



    t = t.replaceAllMapped(

      RegExp(r'^я\s+', caseSensitive: false),

      (_) => 'Часто ',

    );

    t = t.replaceAll(RegExp(r'\bу меня\b', caseSensitive: false), 'бывает');

    t = t.replaceAll(

      RegExp(r'\bмне помогло\b', caseSensitive: false),

      'обычно помогает',

    );

    t = t.replaceAll(

      RegExp(r'\bя (?:заменил|поменял|поставил|снял)\b', caseSensitive: false),

      'обычно меняют',

    );



    if (t.length > 160) {

      final dot = t.indexOf('. ');

      if (dot > 40 && dot < 200) {

        t = t.substring(0, dot + 1);

      }

    }



    if (t.length > limit) {

      final cut = t.substring(0, limit);

      final sp = cut.lastIndexOf(' ');

      t = sp > 40 ? '${cut.substring(0, sp)}…' : '$cut…';

    }



    if (t.isNotEmpty && t[0].toLowerCase() == t[0]) {

      t = t[0].toUpperCase() + t.substring(1);

    }

    return t.trim();

  }



  static bool _looksLikeForumNarrative(String t) {

    if (t.isEmpty) return false;

    if (_numberedForum.hasMatch(t) || _forumStory.hasMatch(t)) return true;

    if (_narrativeBody.hasMatch(t) || _forumRef.hasMatch(t)) return true;

    if (_forumGreeting.hasMatch(t) && t.length > 40) return true;

    if (_forumQuestion.hasMatch(t) && t.contains('?')) return true;

    if (t.length > 100 && _storyVerb.hasMatch(t)) return true;

    if (t.length > 120 && !_techHints.hasMatch(t)) return true;

    return false;

  }



  static bool _isAcceptableRootCause(String t) {

    if (t.isEmpty || t.length > 120) return false;

    return !_looksLikeForumNarrative(t);

  }



  static double _sentenceTechnicalScore(String s) {

    final t = s.trim();

    if (t.length < 10) return -10;

    var score = 0.0;

    if (_forumRef.hasMatch(t)) score -= 4;

    if (_forumGreeting.hasMatch(t)) score -= 8;

    if (_forumStory.hasMatch(t)) score -= 10;

    if (_numberedForum.hasMatch(t)) score -= 10;

    if (_forumQuestion.hasMatch(t)) score -= 6;

    if (t.contains('?')) score -= 2;

    if (t.length > 200) score -= 3;

    score += _techHints.allMatches(t).length * 3;

    if (RegExp(r'p\d{4}', caseSensitive: false).hasMatch(t)) score += 4;

    return score;

  }



  static String _pickBestTechnicalSentences(String text, {int maxSentences = 1}) {

    var t = field(text, limit: 900);

    if (t.isEmpty) return '';

    final parts = t.split(RegExp(r'(?<=[.!?])\s+'));

    final scored = <(double, String)>[];

    for (final p in parts) {

      final s = p.trim();

      if (s.isEmpty) continue;

      scored.add((_sentenceTechnicalScore(s), s));

    }

    if (scored.isEmpty) return '';

    scored.sort((a, b) => b.$1.compareTo(a.$1));

    final good = scored

        .where((e) => e.$1 >= 1.5 && !_looksLikeForumNarrative(e.$2))

        .map((e) => e.$2)

        .toList();

    return good.take(maxSentences).join(' ').trim();

  }



  static String _wrapAssistantRootCause(String gist, {int limit = 220}) {

    var t = field(gist, limit: limit + 80);

    if (t.isEmpty || _looksLikeForumNarrative(t)) return '';

    t = t.replaceAll(RegExp(r'[.;]+$'), '').trim();

    if (t.length > 100) {

      final parts = t.split(RegExp(r'(?<=[.!?])\s+'));

      t = (parts.isNotEmpty ? parts.first : t.substring(0, 100)).trim();

    }

    if (_assistantLead.hasMatch(t)) {

      return field(t, limit: limit);

    }

    if (_techHints.hasMatch(t) && t.length <= 100) {

      final lead = t.length > 1 ? t[0].toLowerCase() + t.substring(1) : t.toLowerCase();

      return field('Чаще всего при такой симптоматике — $lead', limit: limit);

    }

    final wrapped = field(t, limit: limit);

    if (!_isAcceptableRootCause(wrapped)) return '';

    return wrapped;

  }



  static String _inferCauseFromSymptoms(List<String> symptoms) {

    final blob = symptoms.join(' ').toLowerCase();

    const rules = <(String, String)>[

      (

        r'подвеск|стук',

        'износ элементов подвески — опоры, стойки, втулки или стабилизатор',

      ),

      (

        r'тормоз|педал|биен',

        'износ тормозных дисков, колодок или направляющих суппорта',

      ),

      (

        r'чек|esp|ошибк',

        'неисправность датчиков или блока ESP/ABS — нужна диагностика сканером',

      ),

      (

        r'спидометр|скорост',

        'обрыв или плохой контакт датчика скорости',

      ),

      (r'рул', 'износ рулевых наконечников, подвески или дисбаланс колёс'),

      (

        r'вариатор|cvt|рывк',

        'износ ремня/шкивов вариатора или масла CVT',

      ),

      (r'не\s+завод|стартер', 'разряд АКБ, неисправность стартера или реле'),

      (r'перегрев|кипит', 'утечка ОЖ, неисправность термостата или помпы'),

    ];

    for (final rule in rules) {

      if (RegExp(rule.$1, caseSensitive: false).hasMatch(blob)) {

        final wrapped = _wrapAssistantRootCause(rule.$2, limit: 220);

        if (wrapped.isNotEmpty) return wrapped;

      }

    }

    for (final raw in symptoms.take(3)) {

      final sym = field(raw, limit: 70);

      if (sym.isNotEmpty && !_looksLikeForumNarrative(sym)) {

        return 'По базе для «$sym» нужна очная проверка — точную причину подтвердит осмотр.';

      }

    }

    return 'По симптомам нужна очная диагностика — на подъёмнике или сканером.';

  }



  /// Короткая техническая формулировка причины своими словами ассистента.

  static String rootCause(

    String? raw, {

    int limit = 220,

    String? solution,

    List<String> symptoms = const [],

  }) {

    final rawText = (raw ?? '').trim();

    final solText = (solution ?? '').trim();

    if (rawText.isEmpty && solText.isEmpty) {

      return _inferCauseFromSymptoms(symptoms);

    }



    if (rawText.isNotEmpty && _looksLikeForumNarrative(rawText)) {

      return _inferCauseFromSymptoms(symptoms);

    }



    var t = rawText.isNotEmpty ? field(rawText, limit: limit + 200) : '';

    for (var i = 0; i < 3; i++) {

      final stripped = t.replaceAll(_narrativePrefix, '').trim();

      if (stripped == t) break;

      t = stripped;

    }



    final match = _causeExtract.firstMatch(t);

    if (match != null) {

      var extracted = match.group(1)!.trim().replaceAll(RegExp(r'^[ .,—-]+'), '');

      extracted = extracted.replaceAll(

        RegExp(

          r'^(?:,\s*)?(?:что\s+)?(?:причин(?:а|ой)\s+(?:была\s+)?(?:в\s+)?(?:том\s*,?\s*)?)?',

          caseSensitive: false,

        ),

        '',

      );

      extracted = extracted.replaceAll(

        RegExp(r'^(?:причиной\s+(?:был(?:а|о|и)\s+)?|стало\s+)', caseSensitive: false),

        '',

      );

      if (extracted.isNotEmpty && !_looksLikeForumNarrative(extracted)) {

        t = extracted.trim();

      }

    }



    var gist = t.isNotEmpty ? _pickBestTechnicalSentences(t) : '';

    if (solText.isNotEmpty) {

      final solGist = _pickBestTechnicalSentences(solText);

      if (_sentenceTechnicalScore(solGist) > _sentenceTechnicalScore(gist) + 1) {

        gist = solGist;

      }

    }



    if (gist.isEmpty || _looksLikeForumNarrative(gist)) {

      if (solText.isNotEmpty) {

        final fallback = _pickBestTechnicalSentences(solText);

        if (_sentenceTechnicalScore(fallback) > _sentenceTechnicalScore(gist)) {

          gist = fallback;

        }

      }

    }



    final result = gist.isNotEmpty ? _wrapAssistantRootCause(gist, limit: limit) : '';

    if (result.isNotEmpty && _isAcceptableRootCause(result)) {

      return result;

    }

    return _inferCauseFromSymptoms(symptoms);

  }



  /// Санитизация готового текста диагностики перед показом в UI.

  static String reply(String text) {

    if (text.trim().isEmpty) return text;



    final lines = text.split('\n');

    final out = <String>[];

    var inRootSection = false;

    var currentSymptoms = <String>[];



    for (final rawLine in lines) {

      var line = rawLine;

      final plain = line.replaceAll('**', '').trim();



      if (plain.startsWith('На что похоже:')) {

        final idx = plain.indexOf(':');

        if (idx > 0) {

          final sym = plain.substring(idx + 1).trim();

          if (sym.isNotEmpty) currentSymptoms = [sym];

        }

      }



      if (plain == 'Вероятная причина') {

        inRootSection = true;

        out.add(line);

        continue;

      }



      if (inRootSection && plain.isNotEmpty) {

        if (plain.startsWith('•') ||

            plain.startsWith('**') ||

            RegExp(r'^\d+\.').hasMatch(plain)) {

          inRootSection = false;

        } else {

          out.add(rootCause(plain, symptoms: currentSymptoms));

          inRootSection = false;

          continue;

        }

      }



      final bullet = _probableCauseBullet.firstMatch(plain);

      if (bullet != null) {

        final prefix = bullet.group(1) ?? '• ';

        final cleaned = rootCause(bullet.group(2), symptoms: currentSymptoms);

        if (cleaned.isEmpty) continue;

        final marker = line.contains('**') ? '**' : '';

        if (marker.isNotEmpty) {

          out.add('$prefix${marker}Вероятная причина:$marker $cleaned');

        } else {

          out.add('$prefixВероятная причина: $cleaned');

        }

        continue;

      }



      if (plain.startsWith('На что похоже:')) {

        final idx = plain.indexOf(':');

        if (idx > 0) {

          final cleaned = field(plain.substring(idx + 1).trim(), limit: 120);

          out.add('• На что похоже: $cleaned');

          continue;

        }

      }



      out.add(line);

    }



    return out.join('\n');

  }

}


