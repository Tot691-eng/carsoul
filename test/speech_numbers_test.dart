import 'package:car_soul_flutter/services/car_speech_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String say(String s) => CarSpeechService.cleanForSpeech(s);

  test('mileage reads as a whole number with agreement', () {
    expect(say('Пробег 87 451 км.'),
        'Пробег восемьдесят семь тысяч четыреста пятьдесят один километр.');
    expect(say('Пробег 87\u00a0450 км'),
        'Пробег восемьдесят семь тысяч четыреста пятьдесят километров');
    expect(say('ещё 2 549 км до ТО'),
        'ещё две тысячи пятьсот сорок девять километров до тэ о');
  });

  test('units, decimals and money', () {
    expect(say('Расход 7,5 л на 100 км, бак 1,5 л.'),
        'Расход семь с половиной литров на сто километров, бак полтора литра.');
    expect(say('8,3 л/100 км'), 'восемь целых три десятых литра на сто километров');
    expect(say('ОСАГО 12 300 руб., КАСКО ~45 тыс. руб.'),
        'о са го двенадцать тысяч триста рублей, каско около сорок пять тысяч рублей');
    expect(say('21 рубль и 3% скидки, 2 недели'),
        'двадцать один рубль и три процента скидки, две недели');
    expect(say('150 л.с., 12,6 V'),
        'сто пятьдесят лошадиных сил, двенадцать целых шесть десятых вольта');
  });

  test('dates, time and sign', () {
    expect(say('В 2026 году, 12 ноября, в 14:05 -5°C'),
        'В две тысячи двадцать шестом году, двенадцатого ноября, в четырнадцать ноль пять минус пять градусов');
    expect(say('Замена 12.11.2026'),
        'Замена двенадцатого ноября две тысячи двадцать шестого года');
  });

  test('no dollar or literal group references', () {
    final out = say('Пробег 87 450 км — отлично! Заправься до 5 в пятницу.');
    expect(out.contains(r'$'), isFalse);
    expect(out.contains('доллар'), isFalse);
    expect(out, contains('до пять в пятницу'));
  });
}
