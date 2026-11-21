import '../navigation/navigation_voice.dart';
import '../utils/chat_intent.dart';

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
    if (t.contains('включи') ||
        t.contains('поставь') ||
        t.contains('запусти') ||
        t.contains('вруби')) {
      return false;
    }
    return t.contains('нравится') ||
        t.contains('люблю') ||
        t.contains('слушаю обычно') ||
        (t.contains('фанат') && !t.contains('включи'));
  }

  /// Привет / small-talk — разговор, не Music Handler (даже в music follow-up).
  static bool looksLikeGeneralConversation(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
    if (t.contains('включи') ||
        t.contains('поставь') ||
        t.contains('запусти') ||
        t.contains('вруби') ||
        t.contains('послуша')) {
      return false;
    }
    if (RegExp(
      r'^(?:привет|здравств|доброе?\s+утро|добрый\s+(день|вечер)|'
      r'хай|хелло|hello|hi|йо)\b',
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
        !t.contains('включи') &&
        !t.contains('поставь')) {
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
        .replaceAll(RegExp(r'\bпожалуйста\b'), ' ')
        .replaceAll(RegExp(r'\bбудь\s+добра?\b'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return t;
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

  /// «открой / покажи …» / навигация / POI — не музыка.
  static bool looksLikeNonMusicCommand(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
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

  /// Follow-up в музыкальном контексте: «а теперь Metallica», «Metallica».
  static MusicVoiceQuery? parseFollowUp(String text) {
    final t = stripAddressAndPolite(text);
    if (t.isEmpty || t.length > 80) return null;
    if (looksLikeGeneralConversation(t) || looksLikeGeneralConversation(text)) {
      return null;
    }
    if (isOpinionNotPlay(t)) return null;
    if (preferredSourceHint(t) != null) return null;
    if (looksLikeNonMusicCommand(t)) return null;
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
    ]) {
      if (q.startsWith(p)) {
        q = q.substring(p.length).trim();
      }
    }
    q = q.replaceFirst(RegExp(r'^(что[- ]нибудь|что нибудь)\s+'), '').trim();
    if (q.isEmpty || q.length < 2) return null;
    // Не принимать чистые транспортные команды.
    if (_isTransportOnly(q)) return null;
    return _classifyQuery(q, raw: t);
  }

  static MusicVoiceQuery? parsePlayQuery(String text) {
    final t = stripAddressAndPolite(text);
    if (t.isEmpty) return null;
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

    final hasVerb = _has(t, [
      'включи',
      'поставь',
      'запусти',
      'вруби',
      'послушать',
      'послушаем',
      'хочу послушать',
      'давай послушаем',
    ]);
    if (!hasVerb) return null;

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
      'включи музыку',
      'поставь музыку',
      'запусти музыку',
      'включи',
      'поставь',
      'запусти',
      'вруби',
      'послушать',
    ]) {
      if (rest.startsWith(p)) {
        rest = rest.substring(p.length).trim();
        break;
      }
    }
    // «музыку включи» — глагол в конце.
    rest = rest
        .replaceFirst(RegExp(r'^(мне|пожалуйста|ка)\s+'), '')
        .replaceFirst(RegExp(r'\s+(пожалуйста|ка)$'), '')
        .replaceFirst(
          RegExp(r'\s+(включи|поставь|запусти|открой|вруби)$'),
          '',
        )
        .trim();
    if (rest.isEmpty) return null;
    if (rest == 'музыку' ||
        rest == 'музыка' ||
        rest == 'музыки' ||
        rest == 'песню' ||
        rest == 'песни') {
      return null;
    }

    return _classifyQuery(rest, raw: t);
  }

  static bool _isBareMusicOpen(String t) {
    // Только глагол + «музыка», без исполнителя (любой порядок).
    final stripped = t
        .replaceAll('пожалуйста', ' ')
        .replaceAll(RegExp(r'\bмне\b'), ' ')
        .replaceAll(
          RegExp(r'\b(включи|запусти|открой|поставь|вруби|давай)\b'),
          ' ',
        )
        .replaceAll(RegExp(r'\b(музыку|музыка|музыки)\b'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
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

  static MusicVoiceQuery _classifyQuery(String rest, {required String raw}) {
    // Альбом.
    final albumM = RegExp(r'^(альбом|пластинк[ауеи]?)\s+(.+)$').firstMatch(rest);
    if (albumM != null) {
      final album = albumM.group(2)!.trim();
      return MusicVoiceQuery(
        kind: MusicQueryKind.album,
        query: album,
        album: album,
      );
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
      return MusicVoiceQuery(
        kind: MusicQueryKind.artist,
        query: artist,
        artist: artist,
      );
    }

    // Track: «Rammstein Sonne», «Rammstein — Sonne», «песню X группы Y»
    final dash = RegExp(r'^(.+?)\s*[—–\-]\s*(.+)$').firstMatch(rest);
    if (dash != null) {
      final a = dash.group(1)!.trim();
      final b = dash.group(2)!.trim();
      return MusicVoiceQuery(
        kind: MusicQueryKind.track,
        query: '$a $b',
        artist: a,
        track: b,
      );
    }

    final ofGroup = RegExp(
      r'^(.+?)\s+(группы|исполнителя|от)\s+(.+)$',
    ).firstMatch(rest);
    if (ofGroup != null) {
      final track = ofGroup.group(1)!.trim();
      final artist = ofGroup.group(3)!.trim();
      return MusicVoiceQuery(
        kind: MusicQueryKind.track,
        query: '$artist $track',
        artist: artist,
        track: track,
      );
    }

    // Два+ токена латиницей/смешанно: часто artist + track.
    final tokens = rest.split(' ').where((e) => e.isNotEmpty).toList();
    if (tokens.length >= 2 && _looksLikeTrackPair(tokens)) {
      final artist = tokens.first;
      final track = tokens.sublist(1).join(' ');
      return MusicVoiceQuery(
        kind: MusicQueryKind.track,
        query: '$artist $track',
        artist: artist,
        track: track,
      );
    }

    return MusicVoiceQuery(
      kind: MusicQueryKind.artist,
      query: rest,
      artist: rest,
    );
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

  /// Не резать «Metallica» по подстроке «metal».
  static bool _hasGenreToken(String rest, String key) {
    if (key.contains(' ') || key.contains('-') || key.length > 5) {
      return rest.contains(key);
    }
    return RegExp(
      '(?:^|\\s)${RegExp.escape(key)}(?:\\s|\$)',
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
