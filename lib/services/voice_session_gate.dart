/// Одно состояние голосового режима. Выключение делает старые заявки недействительными.
enum VoiceRecognizer { none, vosk, system }

class VoiceListenPermit {
  const VoiceListenPermit(this.granted, this.reason);

  final bool granted;
  final String reason;
}

class VoiceSessionGate {
  int generation = 0;
  bool active = false;
  bool playing = false;
  VoiceRecognizer recognizer = VoiceRecognizer.none;

  int start() {
    generation++;
    active = true;
    playing = false;
    recognizer = VoiceRecognizer.none;
    return generation;
  }

  int stop() {
    generation++;
    active = false;
    playing = false;
    recognizer = VoiceRecognizer.none;
    return generation;
  }

  void beginPlayback() => playing = true;

  void endPlayback() => playing = false;

  bool mayTouchMic({
    required int epoch,
    required bool screenAlive,
  }) {
    return screenAlive && active && epoch == generation && !playing;
  }

  String denyReason({
    required int epoch,
    required bool screenAlive,
  }) {
    if (!screenAlive) return 'screen';
    if (!active) return 'stopped';
    if (epoch != generation) return 'stale';
    if (playing) return 'playing';
    return 'ok';
  }

  /// Второй распознаватель не открывается. Повтор того же тоже не создаёт новый.
  VoiceListenPermit claim({
    required int epoch,
    required bool screenAlive,
    required VoiceRecognizer want,
  }) {
    final why = denyReason(epoch: epoch, screenAlive: screenAlive);
    if (why != 'ok') return VoiceListenPermit(false, why);
    if (want == VoiceRecognizer.none) return const VoiceListenPermit(false, 'none');
    if (recognizer == want) return const VoiceListenPermit(false, 'already');
    if (recognizer != VoiceRecognizer.none) {
      return const VoiceListenPermit(false, 'other_recognizer');
    }
    recognizer = want;
    return const VoiceListenPermit(true, 'ok');
  }

  /// Пока микрофон у Vosk, статусы системного распознавателя игнорируются.
  bool ignoreSystemStatus() =>
      active && recognizer == VoiceRecognizer.vosk;
}
