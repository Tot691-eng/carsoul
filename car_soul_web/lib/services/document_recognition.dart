import '../models/car_document.dart';
import '../api_client.dart';

/// Серверное OCR: POST `/ai/recognize-document` (без локального fake OCR).
class DocumentRecognition {
  DocumentRecognition._();

  static String docTypeFor(CarDocumentKind kind) => kind.id;

  static Map<String, String> fieldsFromApi(Map<String, dynamic> response) {
    final fieldsRaw = response['fields'];
    if (fieldsRaw is! Map) return const {};
    final out = <String, String>{};
    for (final e in fieldsRaw.entries) {
      final v = e.value?.toString().trim() ?? '';
      if (v.isNotEmpty) out['${e.key}'] = v;
    }
    return out;
  }

  static Map<String, String> mergeIntoExisting(
    Map<String, String> existing,
    Map<String, String> recognized,
  ) {
    final merged = Map<String, String>.from(existing);
    for (final e in recognized.entries) {
      final key = e.key;
      final value = e.value.trim();
      if (value.isEmpty) continue;
      final prev = (merged[key] ?? '').trim();
      if (prev.isEmpty || value.length >= prev.length) {
        merged[key] = value;
      }
    }
    return merged;
  }

  static Future<Map<String, String>> recognizeImageBytes({
    required ApiClient api,
    required List<int> bytes,
    required String filename,
    required CarDocumentKind kind,
  }) async {
    final res = await api.recognizeDocumentFromPhoto(
      bytes: bytes,
      filename: filename,
      docType: docTypeFor(kind),
      localOcr: '',
    );
    return fieldsFromApi(res);
  }
}