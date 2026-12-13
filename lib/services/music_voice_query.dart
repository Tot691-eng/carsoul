import '../navigation/navigation_voice.dart';
import '../utils/chat_intent.dart';
import '../utils/voice_text.dart';
import 'carsoul_command_registry.dart';
import 'music_artist_corrector.dart';

/// Тип музыкального объекта в голосовой команде.
enum MusicQueryKind {
  artist,
  track,
  album,
  genre,
  playlist,
  mood,
  generic,
}

/// Разбор «включи Rammstein» / «Rammstein Sonne» / «альбом Mutter».
class MusicVoiceQuery {
  const MusicVoiceQuery({
    required this.kind,
    required this.query,
    this.artist,
    this.track,
    this.album,
  });

  final MusicQueryKind kind;
  final String query;
  final String? artist;
  final String? track;
  final String? album;

  /// Android MediaStore focus hint (optional).
  String get mediaFocus {
    switch (kind) {
      case MusicQueryKind.artist:
        return 'vnd.android.cursor.item/artist';
      case MusicQueryKind.track:
        return 'vnd.android.cursor.item/audio';
      case MusicQueryKind.album:
        return 'vnd.android.cursor.item/album';
      case MusicQueryKind.playlist:
        return 'vnd.android.cursor.item/playlist';
      case MusicQueryKind.genre:
      case MusicQueryKind.mood:
      case MusicQueryKind.generic:
        return 'vnd.android.cursor.item/audio';
    }
  }
}

/// Предпочтение сервиса из голоса.
enum MusicPreferredHint { yandex, vk, clear, ask }

class MusicVoiceParse {
  MusicVoiceParse._();

  static String _norm(String text) => ChatIntent.norm(text)
      .replaceAll(RegExp(r'[.,!?;:…«»\"\"]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// «мне нравится X» — не запуск.
  static bool isOpinionNotPlay(String text) {
    final t = _norm(text);
    // «Вчера включил музыку», «не включай музыку» — рассказ и отказ, не запуск.
    if (VoiceText.isStoryOrRefusal(text)) return true;
    if (_hasPlayImperative(t)) return false;
    return t.contains('нравится') ||
        t.contains('люблю') ||
        t.contains('слушаю обычно') ||
        (t.contains('фанат') && !_hasPlayImperative(t));
  }

  /// Погода / разговор / «сможем включить?» — не поиск в Я.Музыке.
  /// Не трогаем команды экранов («где дешевле заправиться»).
  static bool looksLikeChatNotMusic(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
    if (ChatIntent.isWeatherQuery(text) || ChatIntent.isWeatherQuery(t)) {
      return true;
    }
    // Вопрос о возможности, а не команда: «считаешь, мы сможем включить музыку».
    if (RegExp(
      r'считаешь|думаешь|сможем|сможешь|получится\s+ли|можно\s+ли|'
      r'а\s+мы\s+можем|удастся\s+ли|получится\s+ли\s+нам',
    ).hasMatch(t)) {
      return true;
    }
    // Small-talk без команды экрану/плееру.
    if (!_hasPlayImperative(t) &&
        RegExp(
          r'^(?:как\s+(?:дела|жизнь|настроен|ты|у\s+тебя)|'
          r'что\s+нового|что\s+слышно)',
        ).hasMatch(t)) {
      return true;
    }
    return false;
  }

  /// Повелительное «включи / поставь / …» как команда (не подстрока «включить»).
  static bool _hasPlayImperative(String t) {
    return VoiceText.hasWord(
      t,
      r'включи|включай|включите|поставь|поставьте|запусти|запускай|'
      r'вруби|врубите|послушать|послушаем|послушай|'
      r'переключи|смени|поменяй',
    );
  }

  /// Публичная проверка для хаба: «включи / смени» даже при уже играющей музыке.
  static bool hasPlayImperativePublic(String text) {
    final t = _norm(stripAddressAndPolite(VoiceText.coreText(text)));
    return _hasPlayImperative(t) || _startsWithPlayImperative(t);
  }

  /// Императив / инфинитив в начале фразы — реальная команда плееру.
  static bool _startsWithPlayImperative(String t) {
    // `\b` в Dart не видит кириллицу — якорь + граница через lookahead.
    return RegExp(
      r'^(?:хочу\s+послушать|давай\s+послушаем|хочу\s+слушать|'
      r'включи|включай|включите|включить|'
      r'поставь|поставьте|поставить|'
      r'запусти|запускай|запустить|'
      r'вруби|врубите|врубить|'
      r'переключи|переключись|смени|поменяй|'
      r'послушать|послушаем|послушай)'
      r'(?=$|[^a-zа-я0-9])',
    ).hasMatch(t);
  }

  /// Привет / small-talk — разговор, не Music Handler (даже в music follow-up).
  static bool looksLikeGeneralConversation(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
    if (looksLikeChatNotMusic(text)) return true;
    // «Включи X» / «поставь Y» — всегда плеер, даже если STT добавил мусор.
    if (_startsWithPlayImperative(t) || _hasPlayImperative(t)) return false;
    // Дело и разговор в одной фразе разбирает общий разбор, а не плеер:
    // иначе «я устал, включи музыку» уходит в поиск трека целиком.
    // (Императив плеера выше уже отсёк чистые команды.)
    if (VoiceText.isMixed(text)) return true;
    // `\b` в Dart не видит кириллицу — граница слова задана явно.
    if (RegExp(
      r'^(?:привет[а-я]*|здравств[а-я]*|доброе?\s+утро|'
      r'добрый\s+(?:день|вечер)|хай|хелло|hello|hi|йо)(?:\s|$)',
    ).hasMatch(t)) {
      return true;
    }
    if (t == 'привет' ||
        t == 'здравствуй' ||
        t == 'здравствуйте' ||
        t.startsWith('привет ') ||
        t.startsWith('привет,')) {
      return true;
    }
    if (RegExp(
      r'как\s+(?:у\s+тебя\s+)?дела|что\s+нового|ты\s+как|'
      r'как\s+жизнь|как\s+настроен|давай\s+поговорим|'
      r'мне\s+сегодня\s+(?:тяжело|грустно|весело)|'
      r'сегодня\s+хорошая\s+погода|я\s+сегодня\s+устал',
    ).hasMatch(t)) {
      return true;
    }
    // «я вчера слушал Rammstein» — мнение/рассказ, не команда.
    if ((t.contains('слушал') || t.contains('слушала')) &&
        !_hasPlayImperative(t)) {
      return true;
    }
    if (t.contains('какую музыку ты') ||
        t.contains('какую музыку любишь') ||
        (t.contains('любишь') && t.contains('музык'))) {
      return true;
    }
    return false;
  }

  /// Убрать обращение к машине и вежливость из поисковой фразы.
  static String stripAddressAndPolite(String text) {
    var t = _norm(text);
    // «Птичка, …» / «слушай, …» в начале.
    t = t.replaceFirst(
      RegExp(
        r'^(?:птичка|малыш|беляш|машина|слушай|эй|алло)[,!]?\s+',
      ),
      '',
    );
    t = t
        .replaceAll(VoiceText.word('пожалуйста'), ' ')
        .replaceAll(VoiceText.word(r'будь\s+добра?'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return t;
  }

  /// Команда машине или приложению, а не плееру: «включи прогрев», «включи тёмную тему».
  static bool _isCarOrAppCommand(String t) {
    if (t.contains('музык') || t.contains('песн') || t.contains('трек')) {
      return false;
    }
    if (RegExp(
      r'двигател|мотор|прогрев|зажиган|сигнализац|обогрев|печк|'
      r'кондиционер|климат|двер|багажник|блокиров|аварийк',
    ).hasMatch(t)) {
      return true;
    }
    return CarsoulCommandRegistry.matchOpenOrAction(t) != null;
  }

  static MusicPreferredHint? preferredSourceHint(String text) {
    final t = _norm(text);
    if (t.contains('смени музыкальн') ||
        t.contains('сменить источник') ||
        t.contains('выбери сервис') ||
        t.contains('какой сервис')) {
      return MusicPreferredHint.ask;
    }
    final wantsYandex = t.contains('яндекс') || t.contains('yandex');
    final wantsVk = t.contains(' vk') ||
        t.startsWith('vk') ||
        t.contains('вк ') ||
        t.contains('вконтакте') ||
        t.endsWith(' вк') ||
        t.contains('через vk') ||
        t.contains('через вк');
    final sticky = t.contains('всегда') ||
        t.contains('используй') ||
        t.contains('по умолчанию') ||
        t.contains('в следующий раз') ||
        t.contains('через');
    if (!sticky && !t.contains('музыкальн')) return null;
    if (wantsYandex && !wantsVk) return MusicPreferredHint.yandex;
    if (wantsVk && !wantsYandex) return MusicPreferredHint.vk;
    if (t.contains('сброс') && t.contains('музык')) {
      return MusicPreferredHint.clear;
    }
    return null;
  }

  /// Ярлык места / адрес — никогда не follow-up артиста («дом Бутова»).
  static bool looksLikePlaceNotMusic(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
    if (NavigationVoice.looksLikePersonalPlaceQuery(text) ||
        NavigationVoice.looksLikePersonalPlaceQuery(t)) {
      return true;
    }
    if (NavigationVoice.looksLikeBarePlaceQuery(text) ||
        NavigationVoice.looksLikeBarePlaceQuery(t)) {
      return true;
    }
    if (NavigationVoice.looksLikeRouteRequest(text)) return true;
    // «дом …» даже если NavigationVoice ещё не знает ярлык.
    if (RegExp(r'^(?:домой|дом|дома|дому|работа|работу|офис)\s+\S')
        .hasMatch(t)) {
      return true;
    }
    return false;
  }

  /// «а теперь X» / «другую группу» — смена трека; голое «Metallica» — нет.
  /// Без вызова parseFollowUp / isMusicSwitchWithoutQuery (иначе цикл).
  static bool hasMusicContinuationMarker(String text) {
    final t = _norm(stripAddressAndPolite(VoiceText.coreText(text)));
    if (t.isEmpty) return false;
    if (hasPlayImperativePublic(text)) return true;
    return RegExp(
      r'^(?:а\s+теперь|а\s+ещё|теперь|тогда|лучше|вместо\s+этого|'
      r'другую|другой)',
    ).hasMatch(t);
  }

  /// «открой / покажи …» / навигация / POI — не музыка.
  static bool looksLikeNonMusicCommand(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
    if (looksLikePlaceNotMusic(text)) return true;
    if (NavigationVoice.looksLikeRouteRequest(text)) return true;
    if (t.contains('осаго') ||
        t.contains('каско') ||
        t.contains('полис') ||
        t.contains('страхов') ||
        t.contains('права') ||
        t.contains('документ') ||
        t.contains('под рукой') ||
        t.contains('маршрут') ||
        t.contains('навигац') ||
        t.contains('гараж') ||
        t.contains('экономик') ||
        t.contains('поездк') ||
        t.contains('азс') ||
        t.contains('заправ') ||
        t.contains('автосервис') ||
        t.contains('шиномонтаж') ||
        t.contains('парковк') ||
        t.contains('улиц') ||
        t.contains('просп') ||
        t.contains('адрес') ||
        RegExp(r'(^|\s)сто(\s|$)').hasMatch(t)) {
      return true;
    }
    // «сервис» без «музык» — вкладка или СТО, не трек.
    if (t.contains('сервис') && !t.contains('музык')) return true;
    final openish = t.contains('открой') ||
        t.contains('покажи') ||
        t.contains('выведи') ||
        t.contains('дай ');
    final musicVerb = t.contains('включи') ||
        t.contains('поставь') ||
        t.contains('запусти') ||
        t.contains('вруби') ||
        t.contains('послуша');
    return openish && !musicVerb;
  }

  /// Follow-up в музыкальном контексте: «а теперь Metallica».
  /// Голое имя без маркера смены — не музыка (иначе «дом Бутова» → трек).
  static MusicVoiceQuery? parseFollowUp(String text) {
    // «привет, а теперь Metallica» — обращение в запрос не попадает.
    final t = stripAddressAndPolite(VoiceText.coreText(text));
    if (t.isEmpty || t.length > 80) return null;
    if (looksLikePlaceNotMusic(t) || looksLikePlaceNotMusic(text)) {
      return null;
    }
    if (_isCarOrAppCommand(t)) return null;
    if (looksLikeChatNotMusic(t) || looksLikeChatNotMusic(text)) return null;
    if (looksLikeGeneralConversation(t) || looksLikeGeneralConversation(text)) {
      return null;
    }
    if (isOpinionNotPlay(t)) return null;
    if (preferredSourceHint(t) != null) return null;
    if (looksLikeNonMusicCommand(t)) return null;
    // Без «включи / а теперь / другую» не ищем артиста по голому слову.
    if (!hasMusicContinuationMarker(text) && !hasMusicContinuationMarker(t)) {
      return null;
    }
    // Разговорные предложения не ищем как артиста.
    if (_looksLikeSentenceNotQuery(t)) return null;
    // Убрать связки продолжения.
    var q = t;
    for (final p in [
      'а теперь',
      'а ещё',
      'теперь',
      'тогда',
      'лучше',
      'вместо этого',
      'поставь',
      'включи',
      'запусти',
      'переключи на группу',
      'переключи группу на',
      'переключи группу',
      'переключи на',
      'переключи',
      'смени группу на',
      'смени на группу',
      'смени группу',
      'смени на',
      'смени',
      'поменяй группу на',
      'поменяй на',
      'поменяй',
      'другую группу',
      'другую музыку',
      'другую песню',
      'другую',
    ]) {
      if (q.startsWith(p)) {
        q = q.substring(p.length).trim();
      }
    }
    q = _stripSwitchFiller(q);
    q = q.replaceFirst(RegExp(r'^(что[- ]нибудь|что нибудь)\s+'), '').trim();
    if (q.isEmpty || q.length < 2) return null;
    // Не принимать чистые транспортные команды.
    if (_isTransportOnly(q)) return null;
    return _classifyQuery(q, raw: t);
  }

  /// Длинная разговорная фраза — не имя исполнителя для поиска.
  static bool _looksLikeSentenceNotQuery(String t) {
    final words = t.split(' ').where((e) => e.isNotEmpty).toList();
    if (words.length > 6) return true;
    return VoiceText.hasWord(
      t,
      r'мы|вы|они|сможем|считаешь|думаешь|сегодня|вчера|погод[аеуы]?',
    );
  }

  static MusicVoiceQuery? parsePlayQuery(String text) {
    // «привет, включи Кино» — ищем «Кино», а не всю фразу.
    final t = stripAddressAndPolite(VoiceText.coreText(text));
    if (t.isEmpty) return null;
    if (_isCarOrAppCommand(t)) return null;
    if (looksLikeChatNotMusic(t) || looksLikeChatNotMusic(text)) return null;
    if (looksLikeGeneralConversation(t) || looksLikeGeneralConversation(text)) {
      return null;
    }
    if (isOpinionNotPlay(t)) return null;
    if (preferredSourceHint(t) != null) return null;
    if (looksLikeNonMusicCommand(t)) return null;
    // Не перехватывать сервисные интервалы («поставь масло на 7000»).
    if (t.contains('интервал') ||
        (t.contains('масл') && (t.contains('километр') || RegExp(r'\d').hasMatch(t))) ||
        t.contains('замен')) {
      return null;
    }
    // «поставь маршрут» / «построй» — не музыкальный глагол.
    if (t.contains('маршрут') ||
        t.contains('навигац') ||
        t.contains('построй') ||
        t.contains('пролож')) {
      return null;
    }

    // Только команда в начале: иначе «…сможем включить музыку» → поиск целиком.
    final verbAtStart = _startsWithPlayImperative(t);
    final verbAtEnd = RegExp(
      r'\s+(?:включи|поставь|запусти|открой|вруби)$',
    ).hasMatch(t);
    if (!verbAtStart && !verbAtEnd) return null;

    // «включи музыку» без объекта — обычный musicOpen.
    if (_isBareMusicOpen(t)) return null;

    var rest = t;
    for (final p in [
      'хочу послушать',
      'давай послушаем',
      'хочу слушать',
      'включи песни',
      'включи песню',
      'поставь песню',
      'включи трек',
      'поставь трек',
      'включи другую музыку',
      'включи другую группу',
      'включи другую песню',
      'включи другую',
      'включи музыку',
      'включить музыку',
      'поставь музыку',
      'поставить музыку',
      'запусти музыку',
      'запустить музыку',
      'переключи на группу',
      'переключи группу на',
      'переключи группу',
      'переключи на',
      'переключи',
      'смени группу на',
      'смени на группу',
      'смени группу',
      'смени на',
      'смени',
      'поменяй группу на',
      'поменяй на',
      'поменяй',
      'включи',
      'включить',
      'поставь',
      'поставить',
      'запусти',
      'запустить',
      'вруби',
      'послушать',
    ]) {
      if (rest.startsWith(p)) {
        rest = rest.substring(p.length).trim();
        break;
      }
    }
    // «другую группу Metallica» после снятия глагола.
    rest = _stripSwitchFiller(rest);
    // «музыку включи» — глагол в конце.
    rest = rest
        .replaceFirst(RegExp(r'^(мне|пожалуйста|ка)\s+'), '')
        .replaceFirst(RegExp(r'\s+(пожалуйста|ка)$'), '')
        .replaceFirst(
          RegExp(
            r'\s+(включи|включить|поставь|поставить|запусти|запустить|открой|вруби)$',
          ),
          '',
        )
        .trim();
    if (rest.isEmpty) return null;
    if (rest == 'музыку' ||
        rest == 'музыка' ||
        rest == 'музыки' ||
        rest == 'песню' ||
        rest == 'песни' ||
        rest == 'группу' ||
        rest == 'трек') {
      return null;
    }
    if (_looksLikeSentenceNotQuery(rest)) return null;

    return _classifyQuery(rest, raw: t);
  }

  /// «другую группу / другую музыку / на» — не часть имени исполнителя.
  static String _stripSwitchFiller(String q) {
    var s = q;
    for (final p in [
      'другую группу',
      'другую музыку',
      'другую песню',
      'другой трек',
      'другой альбом',
      'другую',
      'группу на',
    ]) {
      if (s == p.trim() || s.startsWith(p)) {
        s = s.substring(p.length).trim();
      }
    }
    // «на Metallica» после «смени группу» — не путать с группой «На-На».
    if (RegExp(r'^на\s+\S').hasMatch(s)) {
      s = s.replaceFirst(RegExp(r'^на\s+'), '').trim();
    }
    return s;
  }

  /// «Включи другую группу» без имени — музыкальная просьба, не чат с GPT.
  static bool isMusicSwitchWithoutQuery(String text) {
    final t = _norm(stripAddressAndPolite(VoiceText.coreText(text)));
    if (t.isEmpty) return false;
    if (!hasPlayImperativePublic(t) &&
        !RegExp(r'^(?:другую|другой|а\s+теперь\s+друг)').hasMatch(t)) {
      return false;
    }
    if (!RegExp(
      r'друг(?:ую|ой)\s+(?:групп|музык|песн|трек|альбом|исполнител)|'
      r'переключ|смени\s+групп|поменяй\s+групп|'
      r'другую\s*$|другой\s+трек',
    ).hasMatch(t)) {
      return false;
    }
    // Уже есть кого искать — это не «пустая» смена.
    return parsePlayQuery(text) == null && parseFollowUp(text) == null;
  }

  static bool _isBareMusicOpen(String t) {
    // Только глагол + «музыка», без исполнителя (любой порядок).
    // Слова убираются целиком: `\b` в Dart кириллицу не видит. Два прохода —
    // соседние слова делят один пробел.
    var stripped = ' ${t.replaceAll('пожалуйста', ' ')} ';
    final extra = VoiceText.word(
      'мне|включи|включить|запусти|запустить|открой|поставь|поставить|'
      'вруби|давай|музыку|музыка|музыки',
    );
    for (var i = 0; i < 2; i++) {
      stripped = stripped.replaceAll(extra, ' ');
    }
    stripped = stripped.replaceAll(RegExp(r'\s+'), ' ').trim();
    return stripped.isEmpty;
  }

  static bool _isTransportOnly(String q) {
    return q == 'пауза' ||
        q == 'дальше' ||
        q == 'следующая' ||
        q == 'громче' ||
        q == 'тише' ||
        q.contains('на паузу') ||
        q.contains('следующ') ||
        q.contains('предыдущ');
  }

  static MusicVoiceQuery _withArtistFix(MusicVoiceQuery q) {
    // Жанр/настроение не трогаем — это не имена.
    if (q.kind == MusicQueryKind.genre || q.kind == MusicQueryKind.mood) {
      return q;
    }
    final fix = MusicArtistCorrector.applyToQuery(
      query: q.query,
      artist: q.artist,
      track: q.track,
    );
    if (!fix.changed) return q;
    return MusicVoiceQuery(
      kind: q.kind,
      query: fix.query,
      artist: fix.artist ?? q.artist,
      track: q.track,
      album: q.album,
    );
  }

  static MusicVoiceQuery _classifyQuery(String rest, {required String raw}) {
    // Альбом.
    final albumM = RegExp(r'^(альбом|пластинк[ауеи]?)\s+(.+)$').firstMatch(rest);
    if (albumM != null) {
      final album = albumM.group(2)!.trim();
      return _withArtistFix(MusicVoiceQuery(
        kind: MusicQueryKind.album,
        query: album,
        album: album,
      ));
    }

    // Плейлист.
    if (rest.contains('плейлист') ||
        rest.contains('playlist') ||
        rest == 'избранное' ||
        rest.contains('избранн') ||
        rest.contains('мой плейлист') ||
        rest.contains('последний плейлист')) {
      var q = rest
          .replaceAll('плейлист', '')
          .replaceAll('playlist', '')
          .replaceAll('мой', '')
          .replaceAll('последний', '')
          .replaceAll('избранное', 'liked')
          .replaceAll('избранное', 'liked')
          .trim();
      if (q.isEmpty) q = 'плейлист';
      if (rest.contains('избран')) q = 'избранное';
      return MusicVoiceQuery(kind: MusicQueryKind.playlist, query: q);
    }

    // Жанр / настроение.
    final genre = _matchGenreOrMood(rest);
    if (genre != null) return genre;

    // «группы X» / «исполнителя X» / «песни X».
    final artistPrefix = RegExp(
      r'^(группы|группу|исполнителя|артиста|песни|треки)\s+(.+)$',
    ).firstMatch(rest);
    if (artistPrefix != null) {
      final artist = artistPrefix.group(2)!.trim();
      return _withArtistFix(MusicVoiceQuery(
        kind: MusicQueryKind.artist,
        query: artist,
        artist: artist,
      ));
    }

    // Track: «Rammstein Sonne», «Rammstein — Sonne», «песню X группы Y»
    final dash = RegExp(r'^(.+?)\s*[—–\-]\s*(.+)$').firstMatch(rest);
    if (dash != null) {
      final a = dash.group(1)!.trim();
      final b = dash.group(2)!.trim();
      return _withArtistFix(MusicVoiceQuery(
        kind: MusicQueryKind.track,
        query: '$a $b',
        artist: a,
        track: b,
      ));
    }

    final ofGroup = RegExp(
      r'^(.+?)\s+(группы|исполнителя|от)\s+(.+)$',
    ).firstMatch(rest);
    if (ofGroup != null) {
      final track = ofGroup.group(1)!.trim();
      final artist = ofGroup.group(3)!.trim();
      return _withArtistFix(MusicVoiceQuery(
        kind: MusicQueryKind.track,
        query: '$artist $track',
        artist: artist,
        track: track,
      ));
    }

    // Два+ токена латиницей/смешанно: часто artist + track.
    final tokens = rest.split(' ').where((e) => e.isNotEmpty).toList();
    if (tokens.length >= 2 && _looksLikeTrackPair(tokens)) {
      final artist = tokens.first;
      final track = tokens.sublist(1).join(' ');
      return _withArtistFix(MusicVoiceQuery(
        kind: MusicQueryKind.track,
        query: '$artist $track',
        artist: artist,
        track: track,
      ));
    }

    return _withArtistFix(MusicVoiceQuery(
      kind: MusicQueryKind.artist,
      query: rest,
      artist: rest,
    ));
  }

  static bool _looksLikeTrackPair(List<String> tokens) {
    // «nothing else matters» — скорее трек целиком, не artist+track.
    final joined = tokens.join(' ').toLowerCase();
    if (joined.contains('else') || tokens.length >= 4) return false;
    // Первый токен похож на имя (латиница/заглавная стилистика в STT часто lower).
    final first = tokens.first;
    if (first.length < 2) return false;
    // «рок музыка» уже жанр.
    if (_matchGenreOrMood(joined) != null) return false;
    return tokens.length == 2 || tokens.length == 3;
  }

  static MusicVoiceQuery? _matchGenreOrMood(String rest) {
    const map = <String, String>{
      'рок': 'рок',
      'rock': 'rock',
      'металл': 'металл',
      'metal': 'metal',
      'класси': 'classical',
      'classical': 'classical',
      'джаз': 'jazz',
      'jazz': 'jazz',
      'поп': 'pop',
      'pop': 'pop',
      'хип-хоп': 'hip-hop',
      'хип хоп': 'hip-hop',
      'рэп': 'rap',
      'электрон': 'electronic',
      'спокойн': 'calm',
      'энергичн': 'energetic',
      'для дороги': 'driving',
      'в дорогу': 'driving',
      'потяжелее': 'heavier metal rock',
      'полегче': 'lighter calm',
      'что-нибудь потяжелее': 'heavier metal rock',
      'что нибудь потяжелее': 'heavier metal rock',
    };
    for (final e in map.entries) {
      if (!_hasGenreToken(rest, e.key)) continue;
      final mood = e.key.contains('спокой') ||
          e.key.contains('энерг') ||
          e.key.contains('дорог') ||
          e.key.contains('потяж') ||
          e.key.contains('поле');
      return MusicVoiceQuery(
        kind: mood ? MusicQueryKind.mood : MusicQueryKind.genre,
        query: e.value,
      );
    }
    return null;
  }

  /// Не резать «Metallica» / «металлика» по подстроке «metal» / «металл».
  static bool _hasGenreToken(String rest, String key) {
    if (key.contains(' ') || key.contains('-')) {
      return rest.contains(key);
    }
    // Граница и для кириллицы: иначе «металл» матчит «металлика».
    return RegExp(
      '(?:^|[^a-zа-я0-9])${RegExp.escape(key)}(?=\$|[^a-zа-я0-9])',
      caseSensitive: false,
    ).hasMatch(rest);
  }

  static bool _has(String text, List<String> parts) {
    for (final p in parts) {
      if (text.contains(p)) return true;
    }
    return false;
  }
}
