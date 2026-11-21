import 'package:car_soul_flutter/services/music_voice_query.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('conversation-first voice', () {
    test('greetings are general conversation, not music', () {
      for (final p in [
        'Привет',
        'Привет, Птичка',
        'Здравствуй',
        'Как дела?',
        'Как у тебя дела?',
        'Что нового?',
        'Давай поговорим',
      ]) {
        expect(
          MusicVoiceParse.looksLikeGeneralConversation(p),
          isTrue,
          reason: p,
        );
        expect(
          VoiceActionRouter.resolve(p).isMusic,
          isFalse,
          reason: p,
        );
        expect(
          VoiceActionRouter.resolveMusicFollowUp(p),
          isNull,
          reason: 'follow-up $p',
        );
      }
    });

    test('mention music without command stays conversation', () {
      expect(
        MusicVoiceParse.looksLikeGeneralConversation(
          'Я вчера слушал Rammstein',
        ),
        isTrue,
      );
      expect(
        VoiceActionRouter.resolve('Я вчера слушал Rammstein').isMusic,
        isFalse,
      );
      expect(
        MusicVoiceParse.parsePlayQuery('Какую музыку ты любишь?'),
        isNull,
      );
    });

    test('play command still works and strips address', () {
      final a = VoiceActionRouter.resolve('Птичка, включи Rammstein');
      expect(a.kind, VoiceActionKind.musicPlayQuery);
      expect(a.musicQuery?.query.toLowerCase(), 'rammstein');
    });

    test('bare music open still works', () {
      expect(
        VoiceActionRouter.resolve('включи музыку').kind,
        VoiceActionKind.musicOpen,
      );
    });
  });
}
