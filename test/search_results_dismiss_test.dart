import 'package:car_soul_flutter/navigation/navigation_voice.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('search results dismiss', () {
    test('voice soft cancel dismisses search list', () {
      for (final p in [
        'отмена',
        'не нужно',
        'передумал',
        'закрой список',
        'отмени поиск',
      ]) {
        expect(
          NavigationVoice.dismissesSearchResults(p),
          isTrue,
          reason: p,
        );
        expect(
          VoiceActionRouter.resolve(p).kind,
          VoiceActionKind.searchResultsDismiss,
          reason: p,
        );
      }
    });

    test('hard nav cancel is not search dismiss', () {
      for (final p in [
        'отмени навигацию',
        'выключи маршрут',
        'останови навигацию',
      ]) {
        expect(NavigationVoice.dismissesSearchResults(p), isFalse, reason: p);
        expect(
          VoiceActionRouter.resolve(p).kind,
          VoiceActionKind.navigationCancel,
          reason: p,
        );
      }
    });

    test('close music is not search dismiss', () {
      expect(NavigationVoice.dismissesSearchResults('закрой музыку'), isFalse);
      expect(
        VoiceActionRouter.resolve('закрой музыку').kind,
        isNot(VoiceActionKind.searchResultsDismiss),
      );
    });
  });
}
