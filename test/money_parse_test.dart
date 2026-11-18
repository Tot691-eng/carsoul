import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/utils/money_parse.dart';

void main() {
  group('parseRubRounded', () {
    test('1.000 → 1000', () {
      expect(parseRubRounded('1.000'), 1000);
    });
    test('1 000 → 1000', () {
      expect(parseRubRounded('1 000'), 1000);
    });
    test('1499,90 → 1500', () {
      expect(parseRubRounded('1499,90'), 1500);
    });
  });

  group('extractExpenseAmountRubFromText', () {
    test('1.000 руб на 15 л → 1000, не 15', () {
      expect(
        extractExpenseAmountRubFromText(
          'Запиши пожалуйста заправку вот 1.000 руб на 15 л',
        ),
        1000,
      );
    });
    test('заправка на 3000 → 3000', () {
      expect(extractExpenseAmountRubFromText('добавь заправку на 3000'), 3000);
    });
    test('только литры без суммы → null', () {
      expect(extractExpenseAmountRubFromText('заправка 40 л'), isNull);
    });
    test('5000 руб 40л → 5000', () {
      expect(
        extractExpenseAmountRubFromText('запиши заправку 5000 руб 40л'),
        5000,
      );
    });
    test('за 1500 на АЗС → 1500', () {
      expect(extractExpenseAmountRubFromText('заправился за 1500'), 1500);
    });
    test('сначала литры, потом сумма с руб → 1000', () {
      expect(
        extractExpenseAmountRubFromText('Запиши заправку 15 л на 1.000 руб'),
        1000,
      );
    });
    test('на 15 л за 1500 → 1500, не 1', () {
      expect(
        extractExpenseAmountRubFromText('на 15 л за 1500'),
        1500,
      );
    });
    test('15 л на 1000 без руб → 1000', () {
      expect(extractExpenseAmountRubFromText('заправку 15 л на 1000'), 1000);
    });
  });
}
