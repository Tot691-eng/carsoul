import 'web_audio_player_stub.dart'
    if (dart.library.html) 'web_audio_player_web.dart' as impl;

/// Тонкая обёртка HTML Audio для Silero WAV с бэкенда.
class WebAudioPlayer {
  WebAudioPlayer._();

  static final impl.WebAudioPlayerImpl _impl = impl.WebAudioPlayerImpl();

  static bool get isSupported => _impl.isSupported;

  static Future<void> playBytes(List<int> bytes, {String mime = 'audio/wav'}) {
    return _impl.playBytes(bytes, mime: mime);
  }

  static void stop() => _impl.stop();
}
