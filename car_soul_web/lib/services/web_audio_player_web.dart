import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Воспроизведение WAV/audio через HTMLAudioElement (Blob URL).
class WebAudioPlayerImpl {
  web.HTMLAudioElement? _audio;
  String? _objectUrl;

  bool get isSupported => true;

  Future<void> playBytes(List<int> bytes, {String mime = 'audio/wav'}) async {
    stop();
    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final parts = <JSAny>[data.toJS].toJS;
    final blob = web.Blob(
      parts,
      web.BlobPropertyBag(type: mime.split(';').first.trim()),
    );
    _objectUrl = web.URL.createObjectURL(blob);
    final audio = web.HTMLAudioElement()
      ..src = _objectUrl!
      ..preload = 'auto';
    _audio = audio;
    final done = Completer<void>();
    void finish(web.Event _) {
      if (!done.isCompleted) done.complete();
    }

    audio.addEventListener('ended', finish.toJS);
    audio.addEventListener('error', finish.toJS);
    try {
      await audio.play().toDart;
    } catch (_) {
      if (!done.isCompleted) done.complete();
      stop();
      return;
    }
    await done.future.timeout(
      const Duration(minutes: 2),
      onTimeout: () {},
    );
    stop();
  }

  void stop() {
    final a = _audio;
    _audio = null;
    if (a != null) {
      try {
        a.pause();
        a.removeAttribute('src');
        a.load();
      } catch (_) {}
    }
    final url = _objectUrl;
    _objectUrl = null;
    if (url != null) {
      try {
        web.URL.revokeObjectURL(url);
      } catch (_) {}
    }
  }
}
