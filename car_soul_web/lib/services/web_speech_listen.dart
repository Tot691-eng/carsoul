import 'web_speech_listen_stub.dart'
    if (dart.library.html) 'web_speech_listen_web.dart' as impl;

/// Тонкая обёртка Web Speech STT для Hub mic.
/// Без поддержки браузера — честный BROWSER_LIMIT, без fake listening.
class WebSpeechListen {
  WebSpeechListen._();

  static final impl.WebSpeechListenImpl _impl = impl.WebSpeechListenImpl();

  static bool get isSupported => _impl.isSupported;

  static const limitHint =
      'BROWSER_LIMIT: голосовой ввод работает в Chrome/Edge по HTTPS. '
      'Иначе пишите в чат. Озвучка — Silero /ai/speech (если включена на сервере).';

  static Future<void> start({
    String lang = 'ru-RU',
    void Function(String text)? onPartial,
    void Function(String text)? onFinal,
    void Function(String message)? onError,
    void Function()? onEnd,
  }) {
    return _impl.start(
      lang: lang,
      onPartial: onPartial,
      onFinal: onFinal,
      onError: onError,
      onEnd: onEnd,
    );
  }

  static void stop() => _impl.stop();

  static void abort() => _impl.abort();
}
