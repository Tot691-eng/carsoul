import 'package:car_soul_flutter/navigation/navigation_voice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('arrivedSpeech names the destination in the text panel message', () {
    final withDest = NavigationVoice.arrivedSpeech(
      carName: 'Птичка',
      destinationLabel: 'Точка на карте',
    );
    expect(withDest, contains('Птичка'));
    expect(withDest, contains('приехали'));
    expect(withDest, contains('Точка на карте'));
    expect(withDest, contains('пройден'));

    final bare = NavigationVoice.arrivedSpeech(carName: 'Птичка');
    expect(bare, contains('на месте'));
    expect(bare, contains('пройден'));
  });
}
