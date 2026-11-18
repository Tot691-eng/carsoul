import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/services/document_scan_service.dart';

/// Обходной доступ к приватным хелперам через публичный recognize-путь не нужен:
/// тестируем через те же regex-правила, вынесенные проверкой _parseFuel косвенно
/// — дублируем критичные инварианты вызовом package-private нельзя,
/// поэтому проверяем merge и эвристики через публичный mergeWithGptFields.
void main() {
  group('fuel merge GPT vs local', () {
    test('не затирает итог ценой за литр от GPT', () {
      const base = ScannedDocumentResult(
        rawText: 'Итого 3500.00 АИ-95 40 л',
        amountRub: '3500.00',
        liters: '40',
        fuelType: 'АИ-95',
      );
      final merged = DocumentScanService.mergeWithGptFields(
        base,
        {
          'fields': {
            'amount_rub': '56.90',
            'liters': '40',
            'fuel_type': 'АИ-95',
          },
        },
        DocumentScanKind.fuelReceipt,
      );
      expect(merged.amountRub, '3500.00');
    });

    test('отбрасывает fuel_type=магазин от GPT', () {
      const base = ScannedDocumentResult(
        rawText: 'магазин АЗС АИ-95',
        fuelType: 'АИ-95',
      );
      final merged = DocumentScanService.mergeWithGptFields(
        base,
        {
          'fields': {'fuel_type': 'магазин'},
        },
        DocumentScanKind.fuelReceipt,
      );
      expect(merged.fuelType, 'АИ-95');
    });

    test('work_items не принимает str(dict)', () {
      const base = ScannedDocumentResult(
        rawText: 'x',
        workItems: ['Замена масла'],
        workLineItems: [ScannedLineItem(name: 'Замена масла', amountRub: '2500')],
      );
      final merged = DocumentScanService.mergeWithGptFields(
        base,
        {
          'fields': {
            'work_items': '{name: Замена, amount: 1}; Диагностика',
          },
        },
        DocumentScanKind.workOrder,
      );
      expect(merged.workItems, isNot(contains(startsWith('{'))));
      expect(merged.workLineItems.first.amountRub, '2500');
    });
  });
}
