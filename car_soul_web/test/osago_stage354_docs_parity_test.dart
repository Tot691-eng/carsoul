import 'dart:convert';
import 'dart:io';

import 'package:car_soul_web/local_store.dart';
import 'package:car_soul_web/models/car_document.dart';
import 'package:car_soul_web/services/car_documents_expiry.dart';
import 'package:car_soul_web/services/car_documents_store.dart';
import 'package:car_soul_web/utils/dd_mm_yyyy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('CarDocument model fields match Android kinds', () {
    expect(CarDocumentKind.osago.fields.map((f) => f.key), [
      'insurer',
      'number',
      'validFrom',
      'validTo',
      'note',
    ]);
    expect(CarDocumentKind.license.fields.any((f) => f.key == 'categories'), isTrue);
    expect(CarDocument.fromJson({'kind': 'sts', 'fields': {'number': '99'}}).kind,
        CarDocumentKind.sts);
  });

  test('CarDocumentsStore one slot per kind via LocalStore key', () async {
    const carId = 42;
    await CarDocumentsStore.saveOne(
      carId,
      CarDocument(
        kind: CarDocumentKind.osago,
        fields: {'number': 'AAA', 'insurer': 'СК'},
      ),
    );
  await CarDocumentsStore.saveOne(
      carId,
      CarDocument(
        kind: CarDocumentKind.kasko,
        fields: {'number': 'K1'},
      ),
    );
    final loaded = await CarDocumentsStore.load(carId);
    expect(loaded[CarDocumentKind.osago]?.fields['number'], 'AAA');
    expect(loaded[CarDocumentKind.kasko]?.fields['number'], 'K1');

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('car_documents_v1_$carId');
    expect(raw, isNotNull);
    final map = jsonDecode(raw!) as Map;
    expect(map.keys, containsAll(['osago', 'kasko']));
  });

  test('subtitle uses insurer number validTo like Android', () {
    const doc = CarDocument(
      kind: CarDocumentKind.osago,
      fields: {
        'insurer': 'Росгосстрах',
        'number': 'ХХХ123',
        'validTo': '01.12.2026',
      },
    );
    expect(doc.subtitle, contains('Росгосстрах'));
    expect(doc.subtitle, contains('ХХХ123'));
    expect(doc.subtitle, contains('до 01.12.2026'));
  });

  test('parseDdMmYyyy and soft expiry within 14 days (OSAGO tie)', () {
    final today = DateTime.now();
    final soon = DateTime(today.year, today.month, today.day + 5);
    final dd = '${soon.day.toString().padLeft(2, '0')}.'
        '${soon.month.toString().padLeft(2, '0')}.'
        '${soon.year}';
    expect(parseDdMmYyyy(dd), isNotNull);

    final hint = CarDocumentsExpiry.softHint({
      CarDocumentKind.osago: CarDocument(
        kind: CarDocumentKind.osago,
        fields: {'validTo': dd},
      ),
      CarDocumentKind.kasko: CarDocument(
        kind: CarDocumentKind.kasko,
        fields: {'validTo': dd},
      ),
    });
    expect(hint, isNotNull);
    expect(hint!, contains('ОСАГО'));
  });

  test('ApiClient local-sync and recognize-document endpoints in source', () {
    final src = File('lib/api_client.dart').readAsStringSync();
    expect(src, contains('/cars/\$carId/local-sync'));
    expect(src, contains("'updated_at_ms': updatedAtMs"));
    expect(src, contains('ai/recognize-document'));
    expect(src, contains("req.fields['doc_type']"));
  });

  test('Legacy note-only stub migrates to fields.note on load', () async {
    const carId = 9;
    await LocalStore.saveDocument(carId, 'osago', {
      'note': 'старый комментарий',
    });
    final loaded = await CarDocumentsStore.load(carId);
    expect(loaded[CarDocumentKind.osago]?.fields['note'], 'старый комментарий');
  });

  test('documents are isolated by carId; delete removes slot', () async {
    await CarDocumentsStore.saveOne(
      1,
      const CarDocument(
        kind: CarDocumentKind.osago,
        fields: {'number': 'CAR1'},
      ),
    );
    await CarDocumentsStore.saveOne(
      2,
      const CarDocument(
        kind: CarDocumentKind.osago,
        fields: {'number': 'CAR2'},
      ),
    );
    expect(
      (await CarDocumentsStore.load(1))[CarDocumentKind.osago]?.fields['number'],
      'CAR1',
    );
    expect(
      (await CarDocumentsStore.load(2))[CarDocumentKind.osago]?.fields['number'],
      'CAR2',
    );
    await CarDocumentsStore.delete(1, CarDocumentKind.osago);
    expect((await CarDocumentsStore.load(1))[CarDocumentKind.osago], isNull);
    expect(
      (await CarDocumentsStore.load(2))[CarDocumentKind.osago]?.fields['number'],
      'CAR2',
    );
  });

  test('media upload purpose=docs present in ApiClient', () {
    final src = File('lib/api_client.dart').readAsStringSync();
    expect(src, contains('purpose='));
    expect(src, contains('uploadMediaBytes'));
    final editor =
        File('lib/screens/car_document_editor_screen.dart').readAsStringSync();
    expect(editor, contains("purpose: 'docs'"));
    expect(editor, contains('recognizeImageBytes'));
  });

  test('hub and economy open shared documents sheet', () {
    final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
    final economy = File('lib/screens/economy_screen.dart').readAsStringSync();
    final actions =
        File('lib/widgets/economy_actions_panel.dart').readAsStringSync();
    expect(hub, contains('showCarDocumentsSheet'));
    expect(
      economy.contains('showCarDocumentsSheet') ||
          actions.contains('showCarDocumentsSheet'),
      isTrue,
    );
    expect(economy.contains('Документы — кнопка'), isFalse);
  });
}