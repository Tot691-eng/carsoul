import 'package:car_soul_flutter/navigation/navigation_voice.dart';
import 'package:car_soul_flutter/utils/voice_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('home / work voice destination', () {
    for (final s in [
      'домой',
      'поехали домой',
      'едем домой',
      'давай домой',
      'маршрут домой',
      'отвези меня домой',
    ]) {
      test('"$s" → домой', () {
        expect(NavigationVoice.looksLikeRouteRequest(s), isTrue);
        final d = NavigationVoice.destination(s) ?? VoiceText.extractNavigation(s);
        expect(d?.destination.toLowerCase(), 'домой');
      });
    }

    test('на работу → работа', () {
      final d = VoiceText.extractNavigation('на работу') ??
          NavigationVoice.destination('поехали на работу');
      expect(d, isNotNull);
      expect(d!.destination.toLowerCase(), anyOf('работа', 'работу', 'на работу'));
    });
  });
}
