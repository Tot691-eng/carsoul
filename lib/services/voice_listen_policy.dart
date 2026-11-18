/// Решения голосовой сессии, которыми пользуется экран.
/// Здесь нет микрофона и плеера: только флаги, чтобы их можно было проверить.
class VoiceListenPolicy {
  VoiceListenPolicy._();

  static bool scheduleBlocked({
    required bool loading,
    required bool hardMute,
    required bool ttsActive,
    required bool turnScheduled,
  }) {
    return loading || hardMute || ttsActive || turnScheduled;
  }

  static bool earBlocked({
    required bool loading,
    required bool handoff,
    required bool mutedNow,
  }) {
    return loading || handoff || mutedNow;
  }

  static bool relistenBlocked({
    required bool loading,
    required bool handoff,
    required bool mutedNow,
    required bool gotWords,
    required bool systemListening,
    required bool partialPending,
  }) {
    return loading ||
        handoff ||
        mutedNow ||
        gotWords ||
        systemListening ||
        partialPending;
  }

  static bool startBlocked({
    required bool ttsActive,
    required bool turnScheduled,
    required bool handoff,
    required bool systemListening,
  }) {
    return ttsActive || turnScheduled || handoff || systemListening;
  }

  static bool discardUtterance({
    required bool empty,
    required bool loading,
    required bool echo,
  }) {
    return empty || loading || echo;
  }

  /// Уже открытый Vosk не дополняется вторым системным распознавателем.
  static bool preferOpenEar({required bool earRunning}) => earRunning;

  static bool allowSystemListen({required bool systemListening}) =>
      !systemListening;
}
