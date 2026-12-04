import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Browser Web Speech API (SpeechRecognition / webkitSpeechRecognition).
class WebSpeechListenImpl {
  web.SpeechRecognition? _rec;
  bool _active = false;

  bool get isSupported {
    final g = globalContext;
    return g.has('SpeechRecognition') || g.has('webkitSpeechRecognition');
  }

  web.SpeechRecognition? _create() {
    final g = globalContext;
    JSAny? ctor = g.getProperty('SpeechRecognition'.toJS);
    ctor ??= g.getProperty('webkitSpeechRecognition'.toJS);
    if (ctor == null) return null;
    try {
      return (ctor as JSFunction).callAsConstructor<web.SpeechRecognition>();
    } catch (_) {
      return null;
    }
  }

  Future<void> start({
    String lang = 'ru-RU',
    void Function(String text)? onPartial,
    void Function(String text)? onFinal,
    void Function(String message)? onError,
    void Function()? onEnd,
  }) async {
    if (!isSupported) {
      onError?.call(
        'BROWSER_LIMIT: Web Speech API не поддерживается в этом браузере. '
        'Напишите сообщение текстом. Лучше всего Chrome по HTTPS.',
      );
      return;
    }
    stop();
    final rec = _create();
    if (rec == null) {
      onError?.call(
        'BROWSER_LIMIT: не удалось создать SpeechRecognition.',
      );
      return;
    }
    _rec = rec;
    _active = true;
    rec.lang = lang;
    rec.continuous = false;
    rec.interimResults = true;
    rec.maxAlternatives = 1;

    rec.onresult = ((web.Event e) {
      final ev = e as web.SpeechRecognitionEvent;
      final results = ev.results;
      final buf = StringBuffer();
      var anyFinal = false;
      for (var i = 0; i < results.length; i++) {
        final result = results.item(i);
        if (result.length == 0) continue;
        final alt = result.item(0);
        final t = alt.transcript.trim();
        if (t.isEmpty) continue;
        if (result.isFinal) {
          anyFinal = true;
          buf.write(t);
          buf.write(' ');
        } else {
          onPartial?.call(t);
        }
      }
      if (anyFinal) {
        final text = buf.toString().trim();
        if (text.isNotEmpty) onFinal?.call(text);
      }
    }).toJS;

    rec.onerror = ((web.Event e) {
      final ev = e as web.SpeechRecognitionErrorEvent;
      final code = ev.error;
      _active = false;
      if (code == 'aborted' || code == 'no-speech') {
        onEnd?.call();
        return;
      }
      if (code == 'not-allowed' || code == 'service-not-allowed') {
        onError?.call(
          'BROWSER_LIMIT: нет доступа к микрофону. Разрешите в браузере '
          'или пишите текстом.',
        );
      } else {
        onError?.call('Распознавание: $code');
      }
      onEnd?.call();
    }).toJS;

    rec.onend = ((web.Event _) {
      _active = false;
      onEnd?.call();
    }).toJS;

    try {
      rec.start();
    } catch (err) {
      _active = false;
      onError?.call(
        'BROWSER_LIMIT: не удалось запустить микрофон ($err). '
        'Нужен HTTPS и поддержка Web Speech.',
      );
      onEnd?.call();
    }
  }

  void stop() {
    final rec = _rec;
    _rec = null;
    if (rec == null) return;
    try {
      if (_active) rec.stop();
    } catch (_) {
      try {
        rec.abort();
      } catch (_) {}
    }
    _active = false;
  }

  void abort() {
    final rec = _rec;
    _rec = null;
    _active = false;
    if (rec == null) return;
    try {
      rec.abort();
    } catch (_) {}
  }
}
