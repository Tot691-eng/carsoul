import 'package:car_soul_flutter/services/car_speech_service.dart';
import 'package:car_soul_flutter/services/voice_endpoint.dart';
import 'package:car_soul_flutter/services/voice_listen_policy.dart';
import 'package:car_soul_flutter/services/voice_playback_watch.dart';
import 'package:car_soul_flutter/services/voice_turn_clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(VoiceTurnClock.resetForTest);

  tearDown(() {
    VoiceTurnClock.resetForTest();
    VoiceTurnClock.clock = () => DateTime.now().millisecondsSinceEpoch;
  });

  test('конец фразы зависит от длины и не меняется на пустой строке', () {
    expect(VoiceEndpoint.delayFor('да'), const Duration(milliseconds: 480));
    expect(VoiceEndpoint.delayFor('да нет'), const Duration(milliseconds: 480));
    expect(VoiceEndpoint.delayFor('как там масло'), const Duration(milliseconds: 750));
    expect(
      VoiceEndpoint.delayFor('один два три четыре пять шесть семь восемь девять десять одиннадцать'),
      const Duration(milliseconds: 750),
    );
    expect(
      VoiceEndpoint.delayFor(
        'один два три четыре пять шесть семь восемь девять десять одиннадцать двенадцать',
      ),
      const Duration(milliseconds: 900),
    );
    expect(VoiceEndpoint.delayFor('   '), const Duration(milliseconds: 480));
  });

  test('метки хода разделяют речь, модель и звук и не хранят текст', () {
    var now = 1000;
    VoiceTurnClock.clock = () => now;
    VoiceTurnClock.touchSpeechEnd();
    now = 1480;
    VoiceTurnClock.commitStt();
    now = 1500;
    VoiceTurnClock.mark('llm_request_start');
    now = 3200;
    VoiceTurnClock.mark('llm_complete');
    now = 3250;
    VoiceTurnClock.mark('tts_request_start');
    now = 4100;
    VoiceTurnClock.mark('tts_first_audio');
    now = 4180;
    VoiceTurnClock.mark('playback_start');
    VoiceTurnClock.noteChunkGap(70);
    now = 9000;
    final line = VoiceTurnClock.summary('playback_complete');

    expect(line, isNotNull);
    expect(line, contains('speech_end→stt_complete 480ms'));
    expect(line, contains('llm_request_start→llm_complete 1700ms'));
    expect(line, contains('llm_complete→tts_request_start 50ms'));
    expect(line, contains('tts_request_start→tts_first_audio 850ms'));
    expect(line, contains('tts_first_audio→playback_start 80ms'));
    expect(line, contains('speech_end→playback_start 3180ms'));
    expect(line, contains('chunk_gaps 70ms'));
    expect(line, isNot(contains('масло')));
    expect(line, isNot(contains('привет')));
  });

  test('повторный ход не смешивает старые метки', () {
    var now = 0;
    VoiceTurnClock.clock = () => now;
    VoiceTurnClock.touchSpeechEnd();
    now = 10;
    VoiceTurnClock.commitStt();
    VoiceTurnClock.finish('playback_complete');
    now = 5000;
    VoiceTurnClock.touchSpeechEnd();
    now = 5480;
    VoiceTurnClock.commitStt();
    final line = VoiceTurnClock.summary('stt_complete');
    expect(line, contains('speech_end→stt_complete 480ms'));
    expect(line, isNot(contains('llm_')));
  });

  test('сторож сдвигается живым фрагментом и отменяется', () {
    fakeAsync((async) {
      final watch = VoicePlaybackWatch(limit: const Duration(minutes: 3));
      var stuck = 0;
      watch.arm(() => stuck++);
      async.elapse(const Duration(minutes: 2));
      watch.arm(() => stuck++);
      async.elapse(const Duration(minutes: 2));
      expect(stuck, 0);
      async.elapse(const Duration(minutes: 1));
      expect(stuck, 1);

      watch.arm(() => stuck++);
      watch.cancel();
      async.elapse(const Duration(minutes: 4));
      expect(stuck, 1);
    });
  });

  test('после ошибки озвучки и пустой фразы слух можно вернуть без второго микрофона', () {
    expect(
      VoiceListenPolicy.scheduleBlocked(
        loading: false,
        hardMute: false,
        ttsActive: false,
        turnScheduled: false,
      ),
      isFalse,
    );
    expect(
      VoiceListenPolicy.scheduleBlocked(
        loading: false,
        hardMute: true,
        ttsActive: false,
        turnScheduled: false,
      ),
      isTrue,
    );
    expect(
      VoiceListenPolicy.discardUtterance(empty: true, loading: false, echo: false),
      isTrue,
    );
    expect(
      VoiceListenPolicy.discardUtterance(empty: false, loading: true, echo: false),
      isTrue,
    );
    expect(
      VoiceListenPolicy.discardUtterance(empty: false, loading: false, echo: true),
      isTrue,
    );
    expect(
      VoiceListenPolicy.earBlocked(loading: false, handoff: false, mutedNow: false),
      isFalse,
    );
    expect(
      VoiceListenPolicy.earBlocked(loading: false, handoff: true, mutedNow: false),
      isTrue,
    );
    expect(VoiceListenPolicy.preferOpenEar(earRunning: true), isTrue);
    expect(VoiceListenPolicy.allowSystemListen(systemListening: true), isFalse);
    expect(VoiceListenPolicy.allowSystemListen(systemListening: false), isTrue);
    expect(
      VoiceListenPolicy.startBlocked(
        ttsActive: false,
        turnScheduled: false,
        handoff: false,
        systemListening: true,
      ),
      isTrue,
    );
  });

  test('фразы озвучки идут по порядку, пустой wav не принимается', () {
    final chunks = CarSpeechService.phraseChunks(
      'Пробег 120000. Масло в порядке. Давление в норме.',
    );
    expect(chunks, [
      'Пробег 120000.',
      'Масло в порядке.',
      'Давление в норме.',
    ]);
    expect(chunks.join(' '), 'Пробег 120000. Масло в порядке. Давление в норме.');
    expect(CarSpeechService.wavPayloadUsable(null), isFalse);
    expect(CarSpeechService.wavPayloadUsable(List<int>.filled(63, 1)), isFalse);
    expect(CarSpeechService.wavPayloadUsable(List<int>.filled(64, 1)), isTrue);
  });
}
