import 'package:car_soul_flutter/services/music_artist_corrector.dart';
import 'package:car_soul_flutter/services/music_voice_query.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MusicArtistCorrector', () {
    test('cyrillic metallica', () {
      expect(MusicArtistCorrector.correct('металлика'), 'Metallica');
      expect(MusicArtistCorrector.correct('Металлику'), 'Metallica');
      expect(MusicArtistCorrector.correct('металика'), 'Metallica');
    });

    test('lacrimosa phonetics', () {
      expect(MusicArtistCorrector.correct('лакримоза'), 'Lacrimosa');
      expect(MusicArtistCorrector.correct('локримоза'), 'Lacrimosa');
    });

    test('diary of dreams', () {
      expect(
        MusicArtistCorrector.correct('дайри оф дримс'),
        'Diary of Dreams',
      );
      expect(
        MusicArtistCorrector.correct('diary of dreams'),
        'Diary of Dreams',
      );
    });

    test('garbage stt asks repeat', () {
      expect(MusicArtistCorrector.needsEnglishRepeat('я не ты'), isTrue);
      expect(MusicArtistCorrector.needsEnglishRepeat('Metallica'), isFalse);
      expect(MusicArtistCorrector.needsEnglishRepeat('металлика'), isFalse);
    });

    test('router play uses corrected name', () {
      final a = VoiceActionRouter.resolve('включи металлика');
      expect(a.kind, VoiceActionKind.musicPlayQuery);
      expect(a.musicQuery?.query, 'Metallica');
    });
  });
}
