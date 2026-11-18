import 'package:car_soul_flutter/services/car_voice_choice.dart';
import 'package:car_soul_flutter/utils/car_gender_grammar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('мужской образ задаёт мужской род и не зависит от голоса', () {
    final block = CarGenderGrammar.promptBlock('male');
    expect(block, contains('vehicle_persona_gender=male'));
    expect(block, contains('я готов'));
    expect(block, contains('я запомнил'));
    expect(block, contains('Запрещены женские формы'));
    final voice = CarVoiceChoice.route(selectedId: 'silero|aidar', carFemale: true);
    expect(voice.requestVoice, 'aidar');
    expect(voice.female, isFalse);
    expect(voice.engine, VoiceEngineKind.silero);
    expect(CarGenderGrammar.persona('male'), 'male');
  });

  test('женский образ задаёт женский род', () {
    final block = CarGenderGrammar.promptBlock('female');
    expect(block, contains('vehicle_persona_gender=female'));
    expect(block, contains('я готова'));
    expect(block, contains('я запомнила'));
    expect(block, contains('Запрещены мужские формы'));
  });

  test('пустой и неизвестный пол не оставляют модель без указания', () {
    for (final raw in ['', 'unknown', '  ', 'other']) {
      final block = CarGenderGrammar.promptBlock(raw);
      expect(CarGenderGrammar.persona(raw), 'female');
      expect(block, contains('vehicle_persona_gender=female'));
      expect(block, isNotEmpty);
    }
  });

  test('смена male и female меняет указание для следующего ответа', () {
    expect(CarGenderGrammar.persona('female'), 'female');
    expect(CarGenderGrammar.persona('male'), 'male');
    expect(CarGenderGrammar.persona('male'), isNot(CarGenderGrammar.persona('female')));
  });

  test('голос не подменяет грамматический пол', () {
    final maleVoiceFemaleCar = CarVoiceChoice.route(
      selectedId: 'silero|aidar',
      carFemale: true,
    );
    expect(maleVoiceFemaleCar.female, isFalse);
    expect(CarGenderGrammar.persona('female'), 'female');
    final phoneMale = CarVoiceChoice.route(selectedId: 'phone', carFemale: false);
    expect(phoneMale.requestVoice, isNull);
    expect(phoneMale.female, isFalse);
    expect(CarGenderGrammar.promptBlock('male'), contains('vehicle_persona_gender=male'));
  });
}
