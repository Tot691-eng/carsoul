import 'package:car_soul_flutter/services/car_speech_personality.dart';
import 'package:flutter_test/flutter_test.dart';

CarSpeechDelivery _voice({
  required String personality,
  required String mood,
  CarSpeechMessageKind kind = CarSpeechMessageKind.conversation,
  bool moodAdapt = true,
  bool female = true,
  String voiceId = 'device|ru|ru-ru-x-ruf-network',
}) {
  return CarSpeechPersonality.resolve(
    personality: personality,
    moodKey: mood,
    kind: kind,
    moodAdapt: moodAdapt,
    female: female,
    voiceId: voiceId,
  );
}

void main() {
  test('заботливый в хорошем настроении звучит тепло, но не на пределе', () {
    final d = _voice(personality: 'careful', mood: 'joyful');
    expect(d.androidRate, 1.14);
    expect(d.pitch, 1.07);
    expect(d.androidRate, lessThan(1.18));
  });

  test('заботливый и обеспокоенный говорит внимательно, не медленнее пола', () {
    final d = _voice(personality: 'careful', mood: 'alert');
    expect(d.androidRate, 1.08);
    expect(d.pitch, 1.03);
    expect(d.androidRate, greaterThanOrEqualTo(CarSpeechPersonality.minRate));
  });

  test('весёлый в спокойном настроении сохраняет лёгкость', () {
    final d = _voice(personality: 'humor', mood: 'calm');
    expect(d.androidRate, 1.12);
    expect(d.pitch, 1.04);
  });

  test('весёлый в отличном настроении живее, но в пределах', () {
    final d = _voice(personality: 'humor', mood: 'joyful');
    expect(d.androidRate, 1.18);
    expect(d.pitch, 1.08);
  });

  test('серьёзный в хорошем настроении увереннее заботливого', () {
    final serious = _voice(personality: 'attentive', mood: 'joyful');
    final caring = _voice(personality: 'careful', mood: 'joyful');
    expect(serious.androidRate, 1.15);
    expect(serious.pitch, 1.05);
    expect(serious.androidRate, isNot(caring.androidRate));
  });

  test('критическое предупреждение собирает голос и убирает шутку', () {
    final serious = _voice(
      personality: 'attentive',
      mood: 'joyful',
      kind: CarSpeechMessageKind.critical,
    );
    final funny = _voice(
      personality: 'humor',
      mood: 'joyful',
      kind: CarSpeechMessageKind.critical,
    );
    expect(serious.androidRate, 1.10);
    expect(serious.pitch, 0.99);
    expect(funny.androidRate, 1.10);
    expect(funny.pitch, 1.0);
    expect(funny.pitch, lessThan(1.04));
  });

  test('энергичный обычный разговор быстрее спокойной базы', () {
    final d = _voice(personality: 'energetic', mood: 'calm');
    expect(d.androidRate, 1.13);
    expect(d.pitch, 1.03);
  });

  test('энергичный при технической проблеме не паникует и не шутит', () {
    final problem = _voice(
      personality: 'energetic',
      mood: 'alert',
      kind: CarSpeechMessageKind.technical,
    );
    final chat = _voice(personality: 'energetic', mood: 'alert');
    expect(problem.androidRate, 1.10);
    expect(problem.pitch, 1.01);
    expect(problem.androidRate, lessThan(chat.androidRate));
    expect(problem.androidRate, greaterThanOrEqualTo(1.08));
  });

  test('два характера на одном голосе получают разную подачу', () {
    const voice = 'device|ru|ru-ru-x-ruf-network';
    final caring = _voice(personality: 'careful', mood: 'calm', voiceId: voice);
    final funny = _voice(personality: 'humor', mood: 'calm', voiceId: voice);
    expect(caring.voiceId, funny.voiceId);
    expect(caring.androidRate, isNot(funny.androidRate));
    expect(caring.pitch, isNot(funny.pitch));
  });

  test('смена настроения между ответами меняет подачу, характер тот же', () {
    final bright = _voice(personality: 'careful', mood: 'joyful');
    final worried = _voice(personality: 'careful', mood: 'alert');
    expect(bright.personality, worried.personality);
    expect(bright.androidRate, isNot(worried.androidRate));
  });

  test('пол и идентификатор голоса не переписывают манеру', () {
    final female = _voice(personality: 'calm', mood: 'calm', female: true);
    final male = _voice(personality: 'calm', mood: 'calm', female: false, voiceId: 'other');
    expect(female.androidRate, male.androidRate);
    expect(female.pitch, male.pitch);
    expect(female.female, isTrue);
    expect(male.female, isFalse);
  });

  test('выключенное настроение не стирает характер', () {
    final withMood = _voice(personality: 'humor', mood: 'tired');
    final personalityOnly = _voice(
      personality: 'humor',
      mood: 'tired',
      moodAdapt: false,
    );
    expect(personalityOnly.androidRate, isNot(withMood.androidRate));
    expect(personalityOnly.personality, 'humor');
    expect(personalityOnly.androidRate, greaterThan(CarSpeechPersonality.androidBaseRate - 0.01));
  });

  test('уставшая речь не опускается ниже бодрого пола', () {
    final d = _voice(personality: 'careful', mood: 'tired');
    expect(d.androidRate, CarSpeechPersonality.minRate);
    expect(d.pitch, greaterThanOrEqualTo(0.97));
  });

  test('короткий ответ остаётся одной фразой', () {
    final chunks = CarSpeechPersonality.deviceChunks('Я рядом и готова ехать.');
    expect(chunks, ['Я рядом и готова ехать.']);
  });

  test('короткие соседние предложения не режутся на отдельные паузы', () {
    final chunks = CarSpeechPersonality.deviceChunks(
      'Пробег 120000. Масло в порядке. Давление в норме.',
    );
    expect(chunks, hasLength(1));
    expect(chunks.single, contains('120000'));
  });

  test('числа, дата и адрес не разрезаются', () {
    final chunks = CarSpeechPersonality.deviceChunks(
      'Заправка 12,5 литра, около 120 км/ч, 14 ноября 2026 года. '
      'Адрес: ул. Ленина, дом 12. Дальше прямо.',
    );
    final joined = chunks.join(' ');
    expect(joined, contains('12,5'));
    expect(joined, contains('120 км/ч'));
    expect(joined, contains('14 ноября 2026'));
    expect(joined, contains('ул. Ленина'));
    expect(chunks.any((c) => c == '5' || c == 'Ленина'), isFalse);
  });

  test('длинный ответ делится по предложениям, без разрыва числа', () {
    final sentence = 'На маршруте держим 90 км/ч и смотрим дорогу спокойно. ';
    final chunks = CarSpeechPersonality.deviceChunks(sentence * 12);
    expect(chunks.length, greaterThan(1));
    for (final chunk in chunks) {
      expect(chunk.contains('90 км/ч'), isTrue);
      expect(chunk.length, lessThanOrEqualTo(320));
    }
  });

  test('абзац даёт отдельный фрагмент', () {
    final chunks = CarSpeechPersonality.deviceChunks('Первая мысль.\n\nВторая мысль.');
    expect(chunks, ['Первая мысль.', 'Вторая мысль.']);
  });

  test('flutter передаёт в Android скорость вдвое выше своего числа', () {
    final d = _voice(personality: 'careful', mood: 'joyful');
    expect(d.flutterRate, d.androidRate / 2);
    expect(d.flutterRate, closeTo(0.57, 0.001));
  });
}
