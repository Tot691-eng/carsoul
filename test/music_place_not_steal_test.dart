import 'package:car_soul_flutter/navigation/navigation_voice.dart';
import 'package:car_soul_flutter/services/music_voice_query.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('saved place must not open music', () {
    test('дом Бутова is place, not Ya.Music search', () {
      expect(MusicVoiceParse.looksLikePlaceNotMusic('дом Бутова'), isTrue);
      expect(MusicVoiceParse.parseFollowUp('дом Бутова'), isNull);
      expect(MusicVoiceParse.parsePlayQuery('дом Бутова'), isNull);
      expect(VoiceActionRouter.resolve('дом Бутова').isMusic, isFalse);
      expect(VoiceActionRouter.resolveMusicFollowUp('дом Бутова'), isNull);
      expect(NavigationVoice.looksLikeRouteRequest('дом Бутова'), isTrue);
    });

    test('explicit music commands still work', () {
      expect(
        VoiceActionRouter.resolve('включи музыку').kind,
        VoiceActionKind.musicOpen,
      );
      expect(
        VoiceActionRouter.resolve('включи Metallica').kind,
        VoiceActionKind.musicPlayQuery,
      );
    });

    test('continuation follow-up still works, bare name does not', () {
      expect(
        VoiceActionRouter.resolveMusicFollowUp('а теперь Metallica')?.kind,
        VoiceActionKind.musicPlayQuery,
      );
      expect(VoiceActionRouter.resolveMusicFollowUp('Metallica'), isNull);
    });
  });
}
