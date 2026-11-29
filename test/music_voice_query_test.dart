import 'package:car_soul_flutter/services/music_voice_query.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MusicVoiceParse', () {
    test('artist Rammstein', () {
      final q = MusicVoiceParse.parsePlayQuery('включи Rammstein');
      expect(q, isNotNull);
      expect(q!.kind, MusicQueryKind.artist);
      expect(q.query.toLowerCase(), 'rammstein');
    });

    test('track with dash', () {
      final q = MusicVoiceParse.parsePlayQuery('включи Rammstein — Sonne');
      expect(q?.kind, MusicQueryKind.track);
      expect(q?.artist?.toLowerCase(), 'rammstein');
      expect(q?.track?.toLowerCase(), 'sonne');
    });

    test('album', () {
      final q = MusicVoiceParse.parsePlayQuery('включи альбом Mutter');
      expect(q?.kind, MusicQueryKind.album);
      expect(q?.query.toLowerCase(), 'mutter');
    });

    test('opinion is not play', () {
      expect(MusicVoiceParse.isOpinionNotPlay('мне нравится Rammstein'), isTrue);
      expect(MusicVoiceParse.parsePlayQuery('мне нравится Rammstein'), isNull);
      expect(
        VoiceActionRouter.resolve('мне нравится Rammstein').kind,
        VoiceActionKind.none,
      );
    });

    test('bare music open still open', () {
      expect(
        VoiceActionRouter.resolve('включи музыку').kind,
        VoiceActionKind.musicOpen,
      );
    });

    test('router play query', () {
      expect(
        VoiceActionRouter.resolve('включи Metallica').kind,
        VoiceActionKind.musicPlayQuery,
      );
      expect(
        VoiceActionRouter.resolve('включи Metallica').musicQuery?.query
            .toLowerCase(),
        'metallica',
      );
    });

    test('prefer yandex', () {
      final a = VoiceActionRouter.resolve('всегда включай через Яндекс');
      expect(a.kind, VoiceActionKind.musicPreferSource);
      expect(a.preferredHint, MusicPreferredHint.yandex);
    });

    test('follow-up', () {
      final a = VoiceActionRouter.resolveMusicFollowUp('а теперь Metallica');
      expect(a?.kind, VoiceActionKind.musicPlayQuery);
      expect(a?.musicQuery?.query.toLowerCase(), 'metallica');
    });

    test('follow-up does not steal OSAGO / open commands', () {
      expect(
        VoiceActionRouter.resolveMusicFollowUp('покажи полис ОСАГО'),
        isNull,
      );
      expect(
        VoiceActionRouter.resolveMusicFollowUp('открой страховку'),
        isNull,
      );
      expect(
        VoiceActionRouter.resolveMusicFollowUp('покажи права'),
        isNull,
      );
      expect(
        MusicVoiceParse.looksLikeNonMusicCommand('покажи осаго'),
        isTrue,
      );
    });

    test('follow-up does not steal route / AZS', () {
      expect(
        VoiceActionRouter.resolveMusicFollowUp('построй маршрут до АЗС'),
        isNull,
      );
      expect(
        VoiceActionRouter.resolveMusicFollowUp('ближайшая заправка'),
        isNull,
      );
      expect(
        MusicVoiceParse.parsePlayQuery('поставь маршрут до работы'),
        isNull,
      );
    });

    test('genre rock', () {
      final q = MusicVoiceParse.parsePlayQuery('включи рок');
      expect(q?.kind, MusicQueryKind.genre);
    });

    test('conversational music capability is not Ya.Music search', () {
      expect(
        MusicVoiceParse.looksLikeChatNotMusic(
          'считаешь мы сможем включить музыку',
        ),
        isTrue,
      );
      expect(
        MusicVoiceParse.parsePlayQuery(
          'считаешь мы сможем включить музыку',
        ),
        isNull,
      );
      expect(
        VoiceActionRouter.resolve(
          'считаешь мы сможем включить музыку',
        ).isMusic,
        isFalse,
      );
      expect(
        VoiceActionRouter.resolveMusicFollowUp('как погода'),
        isNull,
      );
      expect(MusicVoiceParse.looksLikeChatNotMusic('как погода'), isTrue);
    });

    test('bare music open still works for short commands', () {
      expect(
        VoiceActionRouter.resolve('включи музыку').kind,
        VoiceActionKind.musicOpen,
      );
      expect(
        VoiceActionRouter.resolve('включить музыку').kind,
        VoiceActionKind.musicOpen,
      );
    });
  });
}
