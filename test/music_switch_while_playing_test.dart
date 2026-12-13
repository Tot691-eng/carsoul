import 'package:car_soul_flutter/services/music_voice_query.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:car_soul_flutter/services/voice_intent_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('switch music while playing', () {
    test('включи artist is never general conversation', () {
      expect(
        MusicVoiceParse.looksLikeGeneralConversation('включи металлика'),
        isFalse,
      );
      expect(
        MusicVoiceParse.looksLikeGeneralConversation('переключи на найтвиш'),
        isFalse,
      );
      expect(
        MusicVoiceParse.hasPlayImperativePublic('включи другую группу'),
        isTrue,
      );
    });

    test('parse play / follow-up for switch phrases', () {
      expect(
        MusicVoiceParse.parsePlayQuery('включи металлика')?.query,
        'Metallica',
      );
      expect(
        MusicVoiceParse.parsePlayQuery('переключи на рамштайн')?.query,
        'Rammstein',
      );
      expect(
        MusicVoiceParse.parsePlayQuery('включи другую группу найтвиш')?.query,
        'Nightwish',
      );
      expect(
        MusicVoiceParse.parsePlayQuery('включи другую музыку металлика')?.query,
        'Metallica',
      );
      expect(
        MusicVoiceParse.parsePlayQuery('смени группу на лакримоза')?.query,
        'Lacrimosa',
      );
      expect(
        MusicVoiceParse.parseFollowUp('а теперь найтвиш')?.query,
        'Nightwish',
      );
      expect(
        MusicVoiceParse.parseFollowUp('другую группу металлика')?.query,
        'Metallica',
      );
      expect(
        VoiceActionRouter.resolve('включи лакримоза').kind,
        VoiceActionKind.musicPlayQuery,
      );
      // Голое имя без «включи / а теперь» — не музыка (иначе «дом Бутова» → трек).
      expect(
        VoiceActionRouter.resolveMusicFollowUp('металлика'),
        isNull,
      );
      expect(
        VoiceActionRouter.resolveMusicFollowUp('а теперь металлика')?.kind,
        VoiceActionKind.musicPlayQuery,
      );
    });

    test('bare switch without artist stays music, not chat', () {
      expect(
        MusicVoiceParse.isMusicSwitchWithoutQuery('включи другую группу'),
        isTrue,
      );
      expect(
        MusicVoiceParse.isMusicSwitchWithoutQuery('включи другую музыку'),
        isTrue,
      );
      expect(
        MusicVoiceParse.isMusicSwitchWithoutQuery(
          'включи другую группу металлика',
        ),
        isFalse,
      );
      final bare = VoiceActionRouter.resolve('включи другую группу');
      expect(bare.isMusic, isTrue);
      expect(
        bare.kind == VoiceActionKind.musicOpen ||
            bare.kind == VoiceActionKind.musicPlayQuery,
        isTrue,
      );

      final intent = VoiceIntentResolver.resolve(
        'включи другую группу',
        carName: 'Птичка',
      );
      expect(
        intent.kind == VoiceIntentKind.needsClarification ||
            (intent.kind == VoiceIntentKind.action && intent.isMusicAction),
        isTrue,
      );
    });
  });
}
