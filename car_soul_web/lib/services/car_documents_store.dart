import 'dart:convert';

import '../local_store.dart';
import '../models/car_document.dart';

bool carDocumentPathIsHttp(String? path) {
  final p = (path ?? '').trim().toLowerCase();
  return p.startsWith('http://') || p.startsWith('https://');
}

/// Документы авто — ключ `car_documents_v1_$carId` через [LocalStore].
class CarDocumentsStore {
  CarDocumentsStore._();

  static Future<Map<CarDocumentKind, CarDocument>> load(int carId) async {
    final raw = await LocalStore.loadDocuments(carId);
    final out = <CarDocumentKind, CarDocument>{};
    for (final e in raw.entries) {
      final kind = CarDocumentKindX.fromId(e.key);
      if (kind == null) continue;
      final map = Map<String, dynamic>.from(e.value);
      if (!map.containsKey('kind')) map['kind'] = kind.id;
      // Legacy note-only stub → fields.note
      if (map['fields'] == null && map['note'] != null) {
        map['fields'] = {'note': '${map['note']}'};
      }
      out[kind] = CarDocument.fromJson(map);
    }
    return out;
  }

  static Future<void> saveOne(int carId, CarDocument doc) async {
    if (doc.isEmpty) {
      await delete(carId, doc.kind);
      return;
    }
    await LocalStore.saveDocument(carId, doc.kind.id, doc.toJson());
  }

  static Future<void> delete(int carId, CarDocumentKind kind) async {
    final all = await LocalStore.loadDocuments(carId);
    all.remove(kind.id);
    await LocalStore.saveDocumentsMap(carId, all);
  }

  static Map<String, dynamic> toSyncMap(
    Map<CarDocumentKind, CarDocument> docs,
  ) {
    final map = <String, dynamic>{};
    for (final e in docs.entries) {
      if (e.value.isEmpty) continue;
      map[e.key.id] = e.value.toJson();
    }
    return map;
  }

  /// Локальное хранение вложения без сервера (data URL, до ~1.5 МБ).
  static String? persistBytesLocally({
    required List<int> bytes,
    required String mime,
  }) {
    if (bytes.isEmpty || bytes.length > 1500000) return null;
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }

  static Future<Map<String, Map<String, dynamic>>> loadRawMap(int carId) =>
      LocalStore.loadDocuments(carId);

  static Future<void> saveRawMap(
    int carId,
    Map<String, Map<String, dynamic>> map,
  ) =>
      LocalStore.saveDocumentsMap(carId, map);
}
