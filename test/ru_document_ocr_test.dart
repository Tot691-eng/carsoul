import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/models/car_document.dart';
import 'package:car_soul_flutter/services/ru_document_ocr.dart';

void main() {
  group('extractInsurer Т-Страхование', () {
    test('чистый полис', () {
      expect(
        RuDocumentOcr.extractInsurer(
          'Страховщик Акционерное общество «Т-Страхование»',
        ),
        'Т-Страхование',
      );
    });

    test('OCR-мусор как в приложении', () {
      expect(
        RuDocumentOcr.extractInsurer(
          'АКУМУНЕРНОЕ ОБЩЕСТВО «АТ-СТРАХОВАН',
        ),
        'Т-Страхование',
      );
    });

    test('canonicalize мусора', () {
      expect(
        RuDocumentOcr.canonicalizeInsurer(
          'АКУМУНЕРНОЕ ОБЩЕСТВО «АТ-СТРАХОВАН',
        ),
        'Т-Страхование',
      );
    });
  });

  group('ОСАГО parseFields', () {
    test('Т-Страхование полис как на бланке', () {
      const text = '''
Страховой полис ОСАГО
Страховщик Акционерное общество «Т-Страхование»
XXX № 0712188380
Срок страхования с 00 часов 00 минут 27.10.2026 по 24 часа 00 минут 26.10.2027
''';
      final fields = RuDocumentOcr.parseFields(
        kind: CarDocumentKind.osago,
        rawText: text,
      );
      expect(fields['insurer'], 'Т-Страхование');
      expect(fields['number'], '0712188380');
      expect(fields['validFrom'], '27.10.2026');
      expect(fields['validTo'], '26.10.2027');
    });

    test('битый OCR + номер', () {
      const text = '''
АКУМУНЕРНОЕ ОБЩЕСТВО «АТ-СТРАХОВАН
XXX № 0712188380
27.10.2026 26.10.2027
''';
      final fields = RuDocumentOcr.parseFields(
        kind: CarDocumentKind.osago,
        rawText: text,
      );
      expect(fields['insurer'], 'Т-Страхование');
      expect(fields['number'], '0712188380');
    });
  });

  group('СТС / собственник / VIN', () {
    test('ФИО заглавными', () {
      expect(
        RuDocumentOcr.extractOwner('СОБСТВЕННИК: ИВАНОВ ИВАН ИВАНОВИЧ'),
        'ИВАНОВ ИВАН ИВАНОВИЧ',
      );
    });

    test('СТС тянет VIN', () {
      const text = '''
Свидетельство о регистрации ТС
Собственник: Петров Пётр Петрович
Госномер А123ВС77
VIN WVWZZZ19ZHB889818
''';
      final fields = RuDocumentOcr.parseFields(
        kind: CarDocumentKind.sts,
        rawText: text,
      );
      expect(fields['vin'], 'WVWZZZ19ZHB889818');
      expect(fields['owner'], contains('Петров'));
    });
  });
}
