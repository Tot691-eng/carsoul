import 'package:car_soul_flutter/services/car_voice_choice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('пол не задан — выбор голоса не переписывается', () {
    expect(
      CarVoiceChoice.chooseForPersona(
        persona: null,
        currentId: 'silero|aidar',
        rememberedId: 'silero|kseniya',
        sameEngineMatches: CarVoiceChoice.sileroOptions,
      ),
      'silero|aidar',
    );
    expect(CarVoiceChoice.explicitPersona(''), isNull);
    expect(CarVoiceChoice.explicitPersona('unknown'), isNull);
  });

  test('женский автомобиль оставляет женский голос того же источника', () {
    final next = CarVoiceChoice.chooseForPersona(
      persona: 'female',
      currentId: 'silero|kseniya',
      rememberedId: 'silero|aidar',
      sameEngineMatches: CarVoiceChoice.voicesFor(
        persona: 'female',
        engine: VoiceEngineKind.silero,
        deviceVoices: const [],
      ),
    );
    expect(next, 'silero|kseniya');
  });

  test('смена пола возвращает прошлый голос и не меняет источник', () async {
    await CarVoiceChoice.save('silero|kseniya', carId: 7, persona: 'female');
    await CarVoiceChoice.save('silero|eugene', carId: 7, persona: 'male');
    await CarVoiceChoice.save('silero|kseniya', carId: 7, persona: 'female');

    final male = await CarVoiceChoice.alignStoredVoice(
      carId: 7,
      genderRaw: 'male',
    );
    expect(male.voiceId, 'silero|eugene');
    expect(male.gap, isFalse);
    expect(CarVoiceChoice.engineOf(male.voiceId), VoiceEngineKind.silero);

    final female = await CarVoiceChoice.alignStoredVoice(
      carId: 7,
      genderRaw: 'female',
    );
    expect(female.voiceId, 'silero|kseniya');
    expect(await CarVoiceChoice.selectedId(), 'silero|kseniya');
  });

  test('телефонный женский голос при мужском поле остаётся на телефоне', () async {
    await CarVoiceChoice.save('phone-female', carId: 7, persona: 'female');
    final male = await CarVoiceChoice.alignStoredVoice(
      carId: 7,
      genderRaw: 'male',
    );
    expect(male.voiceId, 'phone-male');
    expect(CarVoiceChoice.engineOf(male.voiceId), VoiceEngineKind.device);
    final back = await CarVoiceChoice.alignStoredVoice(
      carId: 7,
      genderRaw: 'female',
    );
    expect(back.voiceId, 'phone-female');
  });

  test('женские 5–6, мужские 3–4 и голос телефона 1 уходят в свой пол', () {
    final voices = CarVoiceChoice.fromTtsVoices([
      {'name': 'ru-RU-language', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-dfc-local', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-dfc-network', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-ruc-local', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-ruc-network', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-rud-local', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-rud-network', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-rue-local', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-rue-network', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-ruf-local', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-ruf-network', 'locale': 'ru-RU'},
    ]);
    final female = CarVoiceChoice.voicesFor(
      persona: 'female',
      engine: VoiceEngineKind.device,
      deviceVoices: voices,
    );
    final male = CarVoiceChoice.voicesFor(
      persona: 'male',
      engine: VoiceEngineKind.device,
      deviceVoices: voices,
    );
    expect(female.map((item) => item.id), isNot(contains('phone-female')));
    expect(
      female.map((item) => item.id).join(' '),
      isNot(contains('ruf')),
    );
    expect(female.map((item) => item.id), contains('device|ru-RU|ru-RU-language'));
    expect(female.map((item) => item.id), contains('device|ru-RU|ru-ru-x-rue-local'));
    expect(female.map((item) => item.id), contains('device|ru-RU|ru-ru-x-rue-network'));
    expect(
      male.map((item) => item.id).join(' '),
      isNot(contains('rue-')),
    );
    expect(male.map((item) => item.id), isNot(contains('device|ru-RU|ru-RU-language')));
    expect(male.map((item) => item.id), contains('device|ru-RU|ru-ru-x-ruf-local'));
    expect(male.map((item) => item.id), contains('device|ru-RU|ru-ru-x-ruf-network'));
    expect(male.map((item) => item.id), contains('phone-male'));
  });

  test('сохранённый женский голос телефона сменяется настоящим женским', () async {
    await CarVoiceChoice.save('phone-female', carId: 7, persona: 'female');
    final voices = CarVoiceChoice.fromTtsVoices([
      {'name': 'ru-ru-x-rue-network', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-ruf-network', 'locale': 'ru-RU'},
    ]);
    final aligned = await CarVoiceChoice.alignStoredVoice(
      carId: 7,
      genderRaw: 'female',
      deviceVoices: voices,
    );
    expect(aligned.voiceId, 'device|ru-RU|ru-ru-x-rue-network');
    expect(aligned.gap, isFalse);
  });

  test('нет голоса нужного пола — противоположный не выбирается', () {
    final next = CarVoiceChoice.chooseForPersona(
      persona: 'male',
      currentId: 'silero|baya',
      rememberedId: 'phone-male',
      sameEngineMatches: const [],
    );
    expect(next, isNull);
    expect(
      CarVoiceChoice.gapNotice(
        engine: VoiceEngineKind.silero,
        persona: 'male',
      ),
      contains('другой источник'),
    );
  });

  test('в мужской группе только мужские голоса источника', () {
    final phone = CarVoiceChoice.voicesFor(
      persona: 'male',
      engine: VoiceEngineKind.device,
      deviceVoices: CarVoiceChoice.fromTtsVoices([
        {'name': 'ru-ru-x-rud-network', 'locale': 'ru-RU'},
        {'name': 'ru-ru-x-dfc-local', 'locale': 'ru-RU'},
      ]),
    );
    expect(phone.map((item) => item.id), [
      'device|ru-RU|ru-ru-x-rud-network',
      'phone-male',
    ]);
    final silero = CarVoiceChoice.voicesFor(
      persona: 'female',
      engine: VoiceEngineKind.silero,
      deviceVoices: const [],
    );
    expect(
      silero.map((item) => item.id),
      ['silero|baya', 'silero|kseniya', 'silero|xenia'],
    );
  });
}
