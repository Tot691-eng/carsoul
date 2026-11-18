import 'package:flutter/foundation.dart';

/// Метки одного голосового хода. Текст реплики и личные данные сюда не пишутся.
class VoiceTurnClock {
  VoiceTurnClock._();

  static int Function() clock =
      () => DateTime.now().millisecondsSinceEpoch;

  @visibleForTesting
  static void resetForTest() {
    _turn = 0;
    _open = false;
    _marks.clear();
    _gaps.clear();
  }

  static int _turn = 0;

  static int get turn => _turn;
  static bool _open = false;
  static final Map<String, int> _marks = {};
  static final List<int> _gaps = [];

  /// Последнее изменение распознанного текста: с этого момента идёт тишина до конца фразы.
  static void touchSpeechEnd() {
    if (!_open) {
      _turn++;
      _marks.clear();
      _gaps.clear();
      _open = true;
    }
    _marks['speech_end'] = clock();
  }

  /// Фраза отдана в чат. Если слух не отмечал конец речи, обе метки совпадают.
  static void commitStt() {
    if (!_open) {
      _turn++;
      _marks.clear();
      _gaps.clear();
      _open = true;
      _marks['speech_end'] = clock();
    }
    _marks['stt_complete'] = clock();
  }

  static void mark(String name) {
    if (!_open) return;
    _marks[name] = clock();
  }

  static void noteChunkGap(int milliseconds) {
    if (!_open || milliseconds < 0 || milliseconds > 120000) return;
    _gaps.add(milliseconds);
  }

  static String? summary(String endName) {
    if (!_marks.containsKey('speech_end') && !_marks.containsKey(endName)) {
      return null;
    }
    final parts = <String>[];
    void delta(String from, String to) {
      final a = _marks[from];
      final b = _marks[to];
      if (a == null || b == null) return;
      parts.add('$from→$to ${b - a}ms');
    }

    delta('speech_end', 'stt_complete');
    delta('llm_request_start', 'llm_complete');
    delta('llm_complete', 'tts_request_start');
    delta('tts_request_start', 'tts_first_audio');
    delta('tts_first_audio', 'playback_start');
    delta('speech_end', 'playback_start');
    if (_gaps.isNotEmpty) {
      parts.add('chunk_gaps ${_gaps.join(",")}ms');
    }
    delta('speech_end', endName);
    if (parts.isEmpty) return null;
    return 'voice_turn#$_turn ${parts.join(' | ')}';
  }

  static void finish(String name) {
    if (!_open) return;
    _marks[name] = clock();
    final line = summary(name);
    _open = false;
    if (line != null && kDebugMode) debugPrint(line);
  }

  /// Сколько прошло от конца озвучки до реального открытия микрофона.
  static void noteMicResume() {
    if (!kDebugMode) return;
    final end = _marks['playback_complete'];
    if (end == null) return;
    debugPrint(
      'voice_turn#$_turn playback_complete→mic_resume ${clock() - end}ms',
    );
  }
}
