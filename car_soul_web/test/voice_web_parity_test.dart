import 'dart:io';

import 'package:car_soul_web/services/web_speech_listen.dart';
import 'package:car_soul_web/utils/feature_flags.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('VM/stub: Web Speech is unsupported (honest LIMIT)', () {
    expect(WebSpeechListen.isSupported, isFalse);
    expect(FeatureFlags.webSpeechSttAvailable, isFalse);
    expect(WebSpeechListen.limitHint, contains('BROWSER_LIMIT'));
  });

  test('Hub mic uses WebSpeechListen, not fake-only listening', () {
    final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
    expect(hub, contains('WebSpeechListen'));
    expect(hub, contains('WebSpeechListen.start'));
    expect(hub, isNot(contains(
      'Микрофон: визуал волны как Android; Web Speech STT — ограничение браузера, пиши текст',
    )));
    expect(hub, contains('listening(force: true)'));
    // listening only after supported start path
    expect(hub, contains('isSupported'));
  });

  test('Settings documents STT vs BROWSER_LIMIT', () {
    final src = File('lib/screens/app_settings_screen.dart').readAsStringSync();
    expect(src, contains('webSpeechSttAvailable'));
    expect(src, contains('BROWSER_LIMIT'));
    expect(src, contains('Web Speech'));
  });

  test('Conditional import for html vs stub', () {
    final facade =
        File('lib/services/web_speech_listen.dart').readAsStringSync();
    expect(facade, contains('dart.library.html'));
    expect(facade, contains('web_speech_listen_web.dart'));
    expect(
      File('lib/services/web_speech_listen_web.dart').readAsStringSync(),
      contains('SpeechRecognition'),
    );
  });
}
