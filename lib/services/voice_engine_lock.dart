/// Каким движком говорит текущий голосовой режим.
/// Смена движка посередине сессии без нового выбора пользователя запрещена.
enum TtsEnginePlan { unset, serverOnly, deviceOnly }

class TtsEngineLock {
  String? engine;

  void release() => engine = null;

  TtsEnginePlan plan() {
    if (engine == 'flutter_tts') return TtsEnginePlan.deviceOnly;
    if (engine == 'silero') return TtsEnginePlan.serverOnly;
    return TtsEnginePlan.unset;
  }

  void commitSilero() => engine ??= 'silero';

  void commitDevice() => engine ??= 'flutter_tts';
}
