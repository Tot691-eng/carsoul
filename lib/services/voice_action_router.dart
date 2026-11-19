import '../navigation/navigation_voice.dart';
import '../services/carsoul_command_registry.dart';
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
  navigationAsk,
  navigationCancel,
  navigationRemaining,
  navigationAlt,
  sos,
  tripStart,
  tripStop,
  openScreen,
}

class VoiceAction {
  const VoiceAction(this.kind, {this.raw = ''});
  final VoiceActionKind kind;
  final String raw;

  bool get isMusic =>
      kind == VoiceActionKind.musicPlay ||
      kind == VoiceActionKind.musicPause ||
      kind == VoiceActionKind.musicPlayPause ||
      kind == VoiceActionKind.musicNext ||
      kind == VoiceActionKind.musicPrevious ||
      kind == VoiceActionKind.musicLouder ||
      kind == VoiceActionKind.musicQuieter ||
      kind == VoiceActionKind.musicOpen;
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

    // Музыка раньше openScreen: «открой музыку» не должна уходить в разделы.
    final music = _resolveMusic(t, raw: text);
    if (music != null) return music;

    if (CarsoulCommandRegistry.matchOpenOrAction(text) != null) {
      return VoiceAction(VoiceActionKind.openScreen, raw: text);
    }

    if (NavigationVoice.cancels(text)) {
      return VoiceAction(VoiceActionKind.navigationCancel, raw: text);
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

    return const VoiceAction(VoiceActionKind.none);
  }

  static VoiceAction? _resolveMusic(String t, {required String raw}) {
    if (_has(t, ['следующ', 'дальше', 'next']) &&
        _has(t, ['песн', 'трек', 'музык', 'композ'])) {
      return VoiceAction(VoiceActionKind.musicNext, raw: raw);
    }
    if (_has(t, ['предыдущ', 'назад', 'previous']) &&
        _has(t, ['песн', 'трек', 'музык', 'композ'])) {
      return VoiceAction(VoiceActionKind.musicPrevious, raw: raw);
    }
    if (_has(t, ['погромче', 'громче', 'прибавь звук'])) {
      return VoiceAction(VoiceActionKind.musicLouder, raw: raw);
    }
    if (_has(t, ['потише', 'тише', 'убавь звук'])) {
      return VoiceAction(VoiceActionKind.musicQuieter, raw: raw);
    }
    if (_has(t, [
      'пауза',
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
    if (t == 'пауза' || t == 'дальше' || t == 'следующая') {
      if (t == 'пауза') return VoiceAction(VoiceActionKind.musicPause, raw: raw);
      return VoiceAction(VoiceActionKind.musicNext, raw: raw);
    }

    // «включи мне музыку» / «музыку включи» / «давай музыку» —
    // не требуем сплошной подстроки «включи музык».
    final hasMusicStem =
        t.contains('музык') || t == 'музыка' || t == 'музыку';
    if (hasMusicStem &&
        _has(t, [
          'включи',
          'запусти',
          'открой',
          'поставь',
          'вруби',
          'давай',
          'можно',
          'хочу',
        ])) {
      return VoiceAction(VoiceActionKind.musicOpen, raw: raw);
    }
    if (t == 'музыка' || t == 'музыку') {
      return VoiceAction(VoiceActionKind.musicOpen, raw: raw);
    }
    if (_has(t, ['включи музык', 'запусти музык', 'открой музык'])) {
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
