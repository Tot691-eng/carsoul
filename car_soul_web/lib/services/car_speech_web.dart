import '../api_client.dart';
import 'web_audio_player.dart';

/// Slim Silero TTS для Web через `GET /ai/voices` + `POST /ai/speech`.
/// Без локального fake TTS: если сервер выключил NEURAL_TTS — тишина.
class CarSpeechWeb {
  CarSpeechWeb._();
  static final CarSpeechWeb instance = CarSpeechWeb._();

  bool? _serverReady;
  DateTime? _readyCheckedAt;
  int _generation = 0;
  bool _speaking = false;

  bool get isSpeaking => _speaking;

  /// Голоса Silero доступны на сервере (кэш ~2 мин).
  Future<bool> isServerReady(ApiClient api) async {
    final at = _readyCheckedAt;
    if (_serverReady != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 2)) {
      return _serverReady!;
    }
    try {
      final data = await api.listSpeechVoices();
      final voices = data['voices'];
      final ready = voices is List &&
          voices.any(
            (v) => v is Map && '${v['engine']}' == 'silero',
          );
      _serverReady = ready;
      _readyCheckedAt = DateTime.now();
      return ready;
    } catch (_) {
      _serverReady = false;
      _readyCheckedAt = DateTime.now();
      return false;
    }
  }

  void stop() {
    _generation++;
    _speaking = false;
    WebAudioPlayer.stop();
  }

  /// Озвучить ответ ассистента. Возвращает false если mute / нет TTS / ошибка.
  Future<bool> speak(
    ApiClient api,
    String text, {
    bool muted = false,
    bool female = true,
    String? voice,
  }) async {
    if (muted) return false;
    final plain = text.trim();
    if (plain.isEmpty) return false;
    if (!WebAudioPlayer.isSupported) return false;
    if (!await isServerReady(api)) return false;

    final gen = ++_generation;
    _speaking = true;
    try {
      // Режем на фразы ~600 символов, чтобы не упираться в latency.
      final chunks = _chunk(plain, maxChars: 600);
      for (final chunk in chunks) {
        if (gen != _generation) return false;
        final audio = await api.synthesizeSpeech(
          text: chunk,
          female: female,
          voice: voice,
        );
        if (gen != _generation) return false;
        if (audio == null || audio.bytes.isEmpty) {
          // 503 / пустой ответ — не имитируем речь.
          if (chunks.first == chunk) {
            _serverReady = false;
            _readyCheckedAt = DateTime.now();
          }
          return false;
        }
        await WebAudioPlayer.playBytes(
          audio.bytes,
          mime: audio.mime.contains('audio') ? audio.mime : 'audio/wav',
        );
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      if (gen == _generation) _speaking = false;
    }
  }

  /// Для тестов.
  static List<String> chunkForTest(String text, {required int maxChars}) =>
      _chunk(text, maxChars: maxChars);

  static List<String> _chunk(String text, {required int maxChars}) {
    final t = text.trim();
    if (t.length <= maxChars) return [t];
    final out = <String>[];
    var rest = t;
    while (rest.length > maxChars) {
      var cut = rest.lastIndexOf(RegExp(r'[.!?…]'), maxChars);
      if (cut < maxChars ~/ 3) {
        cut = rest.lastIndexOf(' ', maxChars);
      }
      if (cut < maxChars ~/ 3) cut = maxChars;
      out.add(rest.substring(0, cut).trim());
      rest = rest.substring(cut).trim();
    }
    if (rest.isNotEmpty) out.add(rest);
    return out.where((e) => e.isNotEmpty).toList();
  }
}
