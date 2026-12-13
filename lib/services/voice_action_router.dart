import '../navigation/navigation_voice.dart';
import '../services/carsoul_command_registry.dart';
import '../services/music_voice_query.dart';
import '../utils/chat_intent.dart';

/// Универсальные голосовые действия поверх существующих сервисов.
enum VoiceActionKind {
  none,
  musicPlay,
  musicPause,
  musicPlayPause,
  musicNext,
  musicPrevious,
  musicLouder,
  musicQuieter,
  musicOpen,
  /// «Включи Rammstein» / альбом / трек — с query.
  musicPlayQuery,
  /// «Всегда через Яндекс» / «используй VK».
  musicPreferSource,
  navigationAsk,
  navigationCancel,
  /// Закрыть панель выбора найденных объектов (не стоп навигации).
  searchResultsDismiss,
  navigationRemaining,
  navigationAlt,
  sos,
  tripStart,
  tripStop,
  openScreen,
}

class VoiceAction {
  const VoiceAction(
    this.kind, {
    this.raw = '',
    this.musicQuery,
    this.preferredHint,
  });
  final VoiceActionKind kind;
  final String raw;
  final MusicVoiceQuery? musicQuery;
  final MusicPreferredHint? preferredHint;

  bool get isMusic =>
      kind == VoiceActionKind.musicPlay ||
      kind == VoiceActionKind.musicPause ||
      kind == VoiceActionKind.musicPlayPause ||
      kind == VoiceActionKind.musicNext ||
      kind == VoiceActionKind.musicPrevious ||
      kind == VoiceActionKind.musicLouder ||
      kind == VoiceActionKind.musicQuieter ||
      kind == VoiceActionKind.musicOpen ||
      kind == VoiceActionKind.musicPlayQuery ||
      kind == VoiceActionKind.musicPreferSource;
}

/// STT → intent (без второго голосового стека).
class VoiceActionRouter {
  VoiceActionRouter._();

  static VoiceAction resolve(String text) {
    final t = _normVoice(text);
    if (t.isEmpty) return const VoiceAction(VoiceActionKind.none);

    if (CarsoulCommandRegistry.isSos(text)) {
      return VoiceAction(VoiceActionKind.sos, raw: text);
    }
    if (CarsoulCommandRegistry.isTripStart(text)) {
      return VoiceAction(VoiceActionKind.tripStart, raw: text);
    }
    if (CarsoulCommandRegistry.isTripStop(text)) {
      return VoiceAction(VoiceActionKind.tripStop, raw: text);
    }

    // Навигация раньше музыки: «построй маршрут / до АЗС» ≠ трек.
    if (NavigationVoice.cancels(text)) {
      return VoiceAction(VoiceActionKind.navigationCancel, raw: text);
    }
    if (NavigationVoice.dismissesSearchResults(text)) {
      return VoiceAction(VoiceActionKind.searchResultsDismiss, raw: text);
    }
    if (NavigationVoice.asksRemaining(text)) {
      return VoiceAction(VoiceActionKind.navigationRemaining, raw: text);
    }
    if (_has(t, ['второй вариант', 'альтернатив', 'другой маршрут', 'другой вариант'])) {
      return VoiceAction(VoiceActionKind.navigationAlt, raw: text);
    }
    if (NavigationVoice.looksLikeRouteRequest(text)) {
      return VoiceAction(VoiceActionKind.navigationAsk, raw: text);
    }

    // Музыка раньше openScreen: «открой музыку» не должна уходить в разделы.
    final music = _resolveMusic(t, raw: text);
    if (music != null) return music;

    if (CarsoulCommandRegistry.matchOpenOrAction(text) != null) {
      return VoiceAction(VoiceActionKind.openScreen, raw: text);
    }

    return const VoiceAction(VoiceActionKind.none);
  }

  /// Follow-up в активном музыкальном контексте («а теперь Metallica»).
  static VoiceAction? resolveMusicFollowUp(String text) {
    // Погода / разговор / «сможем?» — никогда не уходят в музыкальный поиск.
    if (MusicVoiceParse.looksLikeChatNotMusic(text)) {
      return null;
    }
    // «Привет» / small-talk никогда не уходят в музыкальный поиск.
    if (MusicVoiceParse.looksLikeGeneralConversation(text)) {
      return null;
    }
    // «дом Бутова» / адрес — навигация, не артист.
    if (MusicVoiceParse.looksLikePlaceNotMusic(text)) {
      return null;
    }
    if (MusicVoiceParse.isOpinionNotPlay(text)) {
      return const VoiceAction(VoiceActionKind.none);
    }
    if (NavigationVoice.looksLikeRouteRequest(text) ||
        NavigationVoice.cancels(text) ||
        NavigationVoice.dismissesSearchResults(text)) {
      return null;
    }
    // Не перехватывать «открой ОСАГО» / разделы, пока играет музыка.
    if (CarsoulCommandRegistry.matchOpenOrAction(text) != null) {
      return null;
    }
    if (MusicVoiceParse.looksLikeNonMusicCommand(text)) {
      return null;
    }
    final pref = MusicVoiceParse.preferredSourceHint(text);
    if (pref != null) {
      return VoiceAction(
        VoiceActionKind.musicPreferSource,
        raw: text,
        preferredHint: pref,
      );
    }
    final q = MusicVoiceParse.parseFollowUp(text);
    if (q != null) {
      return VoiceAction(
        VoiceActionKind.musicPlayQuery,
        raw: text,
        musicQuery: q,
      );
    }
    // В активном music-контексте голые transport/volume работают.
    final ft = ChatIntent.norm(text);
    if (ft == 'пауза') {
      return VoiceAction(VoiceActionKind.musicPause, raw: text);
    }
    if (ft == 'дальше' || ft == 'следующая') {
      return VoiceAction(VoiceActionKind.musicNext, raw: text);
    }
    if (ft == 'громче' || ft == 'погромче') {
      return VoiceAction(VoiceActionKind.musicLouder, raw: text);
    }
    if (ft == 'тише' || ft == 'потише') {
      return VoiceAction(VoiceActionKind.musicQuieter, raw: text);
    }
    return null;
  }

  static VoiceAction? _resolveMusic(String t, {required String raw}) {
    if (MusicVoiceParse.looksLikeChatNotMusic(raw) ||
        MusicVoiceParse.looksLikeChatNotMusic(t)) {
      return null;
    }
    if (MusicVoiceParse.looksLikeGeneralConversation(raw)) {
      return null;
    }
    if (MusicVoiceParse.isOpinionNotPlay(raw)) {
      return null;
    }

    final pref = MusicVoiceParse.preferredSourceHint(raw);
    if (pref != null) {
      return VoiceAction(
        VoiceActionKind.musicPreferSource,
        raw: raw,
        preferredHint: pref,
      );
    }

    if (_has(t, ['следующ', 'дальше', 'next']) &&
        _has(t, ['песн', 'трек', 'музык', 'композ'])) {
      return VoiceAction(VoiceActionKind.musicNext, raw: raw);
    }
    if (_has(t, ['предыдущ', 'назад', 'previous']) &&
        _has(t, ['песн', 'трек', 'музык', 'композ'])) {
      return VoiceAction(VoiceActionKind.musicPrevious, raw: raw);
    }
    // «погромче/потише» — однозначные; голые «громче/тише/дальше» — через follow-up.
    if (_has(t, ['погромче', 'прибавь звук', 'сделай погромче'])) {
      return VoiceAction(VoiceActionKind.musicLouder, raw: raw);
    }
    if (_has(t, ['потише', 'убавь звук', 'сделай потише'])) {
      return VoiceAction(VoiceActionKind.musicQuieter, raw: raw);
    }
    if (_has(t, ['громче']) && _has(t, ['музык', 'песн', 'трек', 'звук'])) {
      return VoiceAction(VoiceActionKind.musicLouder, raw: raw);
    }
    if (_has(t, ['тише']) && _has(t, ['музык', 'песн', 'трек', 'звук'])) {
      return VoiceAction(VoiceActionKind.musicQuieter, raw: raw);
    }
    if (_has(t, [
      'поставь на паузу',
      'останови музык',
      'выключи музык',
      'выруби музык',
    ])) {
      return VoiceAction(VoiceActionKind.musicPause, raw: raw);
    }
    if (_has(t, ['продолжи музык', 'сними с паузы', 'resume'])) {
      return VoiceAction(VoiceActionKind.musicPlay, raw: raw);
    }
    if (_has(t, ['переключи песн', 'другую песн', 'следующую песн'])) {
      return VoiceAction(VoiceActionKind.musicNext, raw: raw);
    }
    // «пауза» однозначно; «дальше/следующая» — только с music stem
    // (иначе во время навигации листают трек).
    if (t == 'пауза') {
      return VoiceAction(VoiceActionKind.musicPause, raw: raw);
    }
    if ((t == 'дальше' || t == 'следующая') &&
        _has(t, ['музык', 'песн', 'трек'])) {
      return VoiceAction(VoiceActionKind.musicNext, raw: raw);
    }

    // Конкретный запрос раньше общего «включи музыку».
    final playQ = MusicVoiceParse.parsePlayQuery(raw);
    if (playQ != null) {
      return VoiceAction(
        VoiceActionKind.musicPlayQuery,
        raw: raw,
        musicQuery: playQ,
      );
    }

    // «Включи другую группу» без имени — не в GPT; откроем плеер / уточним.
    if (MusicVoiceParse.isMusicSwitchWithoutQuery(raw)) {
      return VoiceAction(VoiceActionKind.musicOpen, raw: raw);
    }

    // «включи мне музыку» / «музыку включи» / «давай музыку».
    // Не цеплять разговорные «сможем включить музыку» — только короткие команды.
    final hasMusicStem =
        t.contains('музык') || t == 'музыка' || t == 'музыку';
    final words = t.split(' ').where((e) => e.isNotEmpty).length;
    final shortWish = hasMusicStem &&
        words <= 5 &&
        _has(t, ['давай', 'можно', 'хочу']) &&
        !_has(t, ['считаешь', 'сможем', 'думаешь', 'погод']);
    final imperativeOpen = hasMusicStem &&
        _has(t, ['включи', 'запусти', 'открой', 'поставь', 'вруби']) &&
        words <= 6;
    if (shortWish || imperativeOpen) {
      return VoiceAction(VoiceActionKind.musicOpen, raw: raw);
    }
    if (t == 'музыка' || t == 'музыку') {
      return VoiceAction(VoiceActionKind.musicOpen, raw: raw);
    }
    if (_has(t, ['включи музык', 'запусти музык', 'открой музык']) &&
        words <= 6) {
      return VoiceAction(VoiceActionKind.musicOpen, raw: raw);
    }
    return null;
  }

  static String _normVoice(String text) {
    return ChatIntent.norm(text)
        .replaceAll(RegExp(r'[.,!?;:…]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static bool _has(String text, List<String> parts) {
    for (final p in parts) {
      if (text.contains(p)) return true;
    }
    return false;
  }
}
