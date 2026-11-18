import 'package:car_soul_flutter/services/voice_endpoint.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('короткое начало фразы не закрывается за полсекунды', () {
    expect(
      VoiceEndpoint.delayFor('да'),
      const Duration(milliseconds: 1100),
    );
    expect(
      VoiceEndpoint.delayFor('да', segmentClosed: true),
      const Duration(milliseconds: 420),
    );
    expect(
      VoiceEndpoint.delayFor('запиши', segmentClosed: true),
      const Duration(milliseconds: 1000),
    );
    expect(
      VoiceEndpoint.delayFor(
        'запиши заправку сорок литров девяносто пятого',
        segmentClosed: true,
      ),
      const Duration(milliseconds: 700),
    );
    expect(
      VoiceEndpoint.delayFor('тоже'),
      const Duration(milliseconds: 1100),
    );
    expect(
      VoiceEndpoint.delayFor('как там масло'),
      const Duration(milliseconds: 800),
    );
    expect(
      VoiceEndpoint.delayFor(
        'расскажи что с пробегом маслом и давлением в шинах сегодня вечером пожалуйста',
      ),
      const Duration(milliseconds: 720),
    );
  });

  test('куски Vosk склеиваются в одну фразу и не уходят в чат по первому final', () {
    final cases = <List<String>>[
      ['да', 'да'],
      ['тоже', 'тоже'],
      ['почему', 'почему'],
      ['запиши', 'запиши заправку', 'запиши заправку'],
      ['запиши заправку', 'сорок литров', 'запиши заправку сорок литров'],
      ['как', 'как дела птичка', 'как дела птичка'],
      ['проверь', 'проверь тормозные колодки', 'проверь тормозные колодки'],
      ['toyota', 'toyota camry', 'toyota camry'],
      ['сорок', 'сорок литров девяносто пятого', 'сорок литров девяносто пятого'],
      ['привет', 'привет птичка как дела', 'привет птичка как дела'],
    ];
    expect(cases.length, greaterThanOrEqualTo(10));
    for (final row in cases) {
      final hold = EarPhraseHold();
      for (final piece in row.take(row.length - 1)) {
        hold.offer(piece);
      }
      expect(hold.pending, row.last, reason: row.join(' | '));
      expect(hold.take(), row.last);
      expect(hold.pending, isEmpty);
    }

    final paused = EarPhraseHold();
    paused.offer('запиши');
    paused.clear();
    expect(paused.pending, isEmpty);

    final repeat = EarPhraseHold();
    expect(repeat.offer('почему'), isTrue);
    expect(repeat.offer('почему'), isFalse);

    final grow = EarPhraseHold()
      ..offer('запиши')
      ..offer('запиши заправку сорок литров девяносто пятого бензина');
    expect(grow.take(), 'запиши заправку сорок литров девяносто пятого бензина');

    final afterFinal = EarPhraseHold()
      ..offer('запиши заправку')
      ..offer('сорок')
      ..offer('сорок литров');
    expect(afterFinal.take(), 'запиши заправку сорок литров');

    final numbers = EarPhraseHold()
      ..offer('две тысячи')
      ..offer('две тысячи пятьсот рублей');
    expect(numbers.pending, 'две тысячи пятьсот рублей');

    final quiet = EarPhraseHold()..offer('да');
    expect(quiet.take(), 'да');

    final fast = EarPhraseHold()
      ..offer('расскажи как работают гибридные двигатели');
    expect(fast.pending.split(' ').length, greaterThanOrEqualTo(4));

    final cancel = EarPhraseHold()..offer('открой историю');
    cancel.clear();
    expect(cancel.offer('другая фраза'), isTrue);
    expect(cancel.pending, 'другая фраза');
  });

  test('черновики Vosk заменяют друг друга и не повторяют фразу', () {
    final revised = EarPhraseHold();
    for (final step in [
      'я понял хорошо скажи',
      'скажи пожалуйста',
      'скажи пожалуйста когда',
      'скажи пожалуйста как данном',
      'скажи пожалуйста когда нам нужно менять',
      'скажи пожалуйста когда нам нужно менять воздушный фильтр',
      'скажи пожалуйста когда нам нужно менять воздушный фильтр',
    ]) {
      revised.offerPartial(step);
    }
    expect(
      revised.pending,
      'скажи пожалуйста когда нам нужно менять воздушный фильтр',
    );

    final grew = EarPhraseHold();
    grew.offerPartial('я понял');
    grew.offerPartial('я понял хорошо');
    grew.offerPartial(
      'я понял хорошо скажи пожалуйста когда нам нужно менять воздушный фильтр',
    );
    expect(
      grew.pending,
      'я понял хорошо скажи пожалуйста когда нам нужно менять воздушный фильтр',
    );

    final continued = EarPhraseHold()..offer('я понял хорошо');
    continued.offerPartial(
      'скажи пожалуйста когда нам нужно менять воздушный фильтр',
    );
    expect(
      continued.pending,
      'я понял хорошо скажи пожалуйста когда нам нужно менять воздушный фильтр',
    );

    final again = EarPhraseHold()
      ..offer('скажи пожалуйста когда нам нужно менять воздушный фильтр');
    expect(
      again.offer('скажи пожалуйста когда нам нужно менять воздушный фильтр'),
      isFalse,
    );
    expect(
      again.pending,
      'скажи пожалуйста когда нам нужно менять воздушный фильтр',
    );

    final fuel = EarPhraseHold()..offer('запиши заправку');
    fuel.offerPartial('сорок');
    fuel.offerPartial('сорок литров');
    expect(fuel.pending, 'запиши заправку сорок литров');
  });
}
