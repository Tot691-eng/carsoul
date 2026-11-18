import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/utils/diagnostic_context.dart';

void main() {
  group('diagnostic context', () {
    test('уточнение берёт симптом текущей ветки, не старый вопрос про АКБ', () {
      final history = [
        {'role': 'user', 'text': 'что по заряду аккумулятора?'},
        {'role': 'assistant', 'text': 'Напряжение 12.6 В — нормально.'},
        {'role': 'user', 'text': 'бьёт руль во время движения'},
        {
          'role': 'assistant',
          'text':
              '🔧 Диагностика\n\nПоняла: бьёт руль во время движения.\n\n'
              '**Когда сильнее: при торможении, в движении на скорости?**',
        },
      ];

      final symptom = DiagnosticContext.activeSymptomFromHistory(
        history,
        currentMessage: 'при торможении',
      );
      expect(symptom, 'бьёт руль во время движения');

      final search = DiagnosticContext.searchText(
        'при торможении',
        history,
        inDiagnosticSession: true,
      );
      expect(search, 'бьёт руль во время движения — при торможении');
      expect(search, isNot(contains('аккумулятор')));
    });

    test('уточнение с торможением — симптом про руль', () {
      final history = [
        {'role': 'user', 'text': 'бьёт руль во время движения'},
        {
          'role': 'assistant',
          'text':
              '🔧 Диагностика\n\n**Когда сильнее: при торможении, в движении на скорости?**',
        },
      ];
      final search = DiagnosticContext.searchText(
        'при торможении',
        history,
        inDiagnosticSession: true,
      );
      expect(search, contains('бьёт руль'));
      expect(search, contains('тормож'));
    });

    test('без диагностической сессии — исходный текст', () {
      expect(
        DiagnosticContext.searchText(
          'при торможении',
          const [],
          inDiagnosticSession: false,
        ),
        'при торможении',
      );
    });
  });
}
