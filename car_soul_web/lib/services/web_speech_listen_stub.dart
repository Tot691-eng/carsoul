/// Non-web / test stub — STT unavailable (BROWSER_LIMIT).
class WebSpeechListenImpl {
  bool get isSupported => false;

  Future<void> start({
    String lang = 'ru-RU',
    void Function(String text)? onPartial,
    void Function(String text)? onFinal,
    void Function(String message)? onError,
    void Function()? onEnd,
  }) async {
    onError?.call(
      'BROWSER_LIMIT: распознавание речи недоступно в этой среде.',
    );
  }

  void stop() {}

  void abort() {}
}
