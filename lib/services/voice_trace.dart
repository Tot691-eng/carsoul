import 'package:flutter/foundation.dart';

import 'voice_turn_clock.dart';

/// Технические события голосового режима. Текст реплик сюда не передаётся.
class VoiceTrace {
  VoiceTrace._();

  static int session = 0;
  static void Function(String line)? sink;

  static void event(
    String name, {
    String? reason,
    int? chunk,
    String? engine,
    String? voice,
    bool? female,
    String? result,
    int? synthMs,
    int? playMs,
    String? deviceVoice,
    String? personality,
    String? mood,
    String? kind,
    String? rate,
    String? pitch,
    int? partials,
    int? finals,
    int? listenMs,
  }) {
    final parts = <String>[
      'voice_diag',
      't=${DateTime.now().millisecondsSinceEpoch}',
      'session=$session',
      'turn=${VoiceTurnClock.turn}',
      name,
    ];
    if (reason != null && reason.isNotEmpty) parts.add('reason=$reason');
    if (chunk != null) parts.add('chunk=$chunk');
    if (engine != null && engine.isNotEmpty) parts.add('engine=$engine');
    if (voice != null && voice.isNotEmpty) parts.add('voice=$voice');
    if (female != null) parts.add('female=$female');
    if (result != null && result.isNotEmpty) parts.add('result=$result');
    if (synthMs != null) parts.add('synth_ms=$synthMs');
    if (playMs != null) parts.add('play_ms=$playMs');
    if (deviceVoice != null && deviceVoice.isNotEmpty) {
      parts.add('device_voice=${deviceVoice.replaceAll(RegExp(r'\s+'), '_')}');
    }
    if (personality != null && personality.isNotEmpty) parts.add('persona=$personality');
    if (mood != null && mood.isNotEmpty) parts.add('mood=$mood');
    if (kind != null && kind.isNotEmpty) parts.add('kind=$kind');
    if (rate != null && rate.isNotEmpty) parts.add('rate=$rate');
    if (pitch != null && pitch.isNotEmpty) parts.add('pitch=$pitch');
    if (partials != null) parts.add('partials=$partials');
    if (finals != null) parts.add('finals=$finals');
    if (listenMs != null) parts.add('listen_ms=$listenMs');
    final line = parts.join(' ');
    sink?.call(line);
    if (kDebugMode) debugPrint(line);
  }
}
