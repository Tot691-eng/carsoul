import 'package:car_soul_flutter/services/car_personality_voice.dart';
import 'package:car_soul_flutter/services/car_soul_presence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('companion block keeps the car in the conversation', () {
    final text = CarPersonalityVoice.companionBehaviorBlock();
    expect(text, contains('80% польза'));
    expect(text, contains('Не жалуйся'));
    expect(text, contains('я на связи'));
    final styled = CarPersonalityVoice.stylePromptBlock('attentive', displayName: 'Птичка');
    expect(styled, contains('80% польза'));
    expect(styled, contains('Птичка'));
  });

  test('quiet home voice invites a talk instead of a complaint', () {
    final calm = CarSoulPresence.hubMessage(
      carName: 'Птичка',
      moodKey: 'calm',
      female: true,
      neglectedDays: 0,
      drivenToday: false,
      overdueCount: 1,
      daysTogether: 12,
      towAlert: false,
      batteryAlert: false,
      voltageV: null,
      ignitionOn: false,
      statusLine: 'Припаркован',
    );
    expect(calm.toLowerCase(), isNot(contains('устал')));
    expect(calm.toLowerCase(), isNot(contains('нужна твоя забота')));
    expect(calm, contains('?'));

    final label = CarSoulPresence.moodLabel(
      moodKey: 'sleepy',
      female: false,
      towAlert: false,
      batteryAlert: false,
      neglectedDays: 0,
      overdueCount: 0,
      drivenToday: false,
    );
    expect(label, 'Я рядом');
  });
}
