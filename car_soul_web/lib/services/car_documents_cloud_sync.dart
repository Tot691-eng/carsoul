import 'dart:async';
import 'dart:convert';

import '../api_client.dart';
import '../local_store.dart';
import 'car_documents_store.dart';

/// Опциональная синхронизация только блока `documents` в local-sync (не затираем остальной payload).
class CarDocumentsCloudSync {
  CarDocumentsCloudSync._();

  static const Duration _debounce = Duration(seconds: 8);
  static const int payloadVersion = 1;

  static final Map<int, Timer> _timers = {};

  static String _revKey(int carId) => 'car_${carId}_local_sync_rev_ms';

  static void schedulePush(ApiClient api, int carId) {
    if (carId <= 0 || api.accessToken == null || api.accessToken!.isEmpty) {
      return;
    }
    _timers[carId]?.cancel();
    _timers[carId] = Timer(_debounce, () {
      unawaited(pushDocumentsNow(api, carId));
    });
  }

  static Future<void> pullDocumentsIfNewer(ApiClient api, int carId) async {
    if (carId <= 0 || api.accessToken == null || api.accessToken!.isEmpty) {
      return;
    }
    try {
      final remote = await api.getCarLocalSync(carId);
      final serverRev = (remote['updated_at_ms'] as num?)?.toInt() ?? 0;
      if (serverRev <= 0 || remote['exists'] != true) return;
      final payloadRaw = remote['payload'];
      if (payloadRaw is! Map) return;
      final payload = Map<String, dynamic>.from(payloadRaw);
      final docs = payload['documents'];
      if (docs is! Map || docs.isEmpty) return;

      final prefs = await LocalStore.sharedPreferences();
      final localRev = prefs.getInt(_revKey(carId)) ?? 0;
      if (serverRev <= localRev) return;

      final restored = <String, Map<String, dynamic>>{};
      for (final e in docs.entries) {
        if (e.value is Map) {
          restored[e.key] = Map<String, dynamic>.from(e.value as Map);
        }
      }
      await LocalStore.saveDocumentsMap(carId, restored);
      await prefs.setInt(_revKey(carId), serverRev);
    } catch (_) {}
  }

  static Future<void> pushDocumentsNow(ApiClient api, int carId) async {
    if (carId <= 0 || api.accessToken == null || api.accessToken!.isEmpty) {
      return;
    }
    try {
      final docs = await CarDocumentsStore.load(carId);
      var documents = CarDocumentsStore.toSyncMap(docs);
      documents = await _uploadDocumentFiles(api, documents);

      Map<String, dynamic> payload = {'v': payloadVersion};
      try {
        final remote = await api.getCarLocalSync(carId);
        final payloadRaw = remote['payload'];
        if (payloadRaw is Map) {
          payload = Map<String, dynamic>.from(payloadRaw);
          payload['v'] ??= payloadVersion;
        }
      } catch (_) {}

      payload['documents'] = documents;

      final prefs = await LocalStore.sharedPreferences();
      final now = DateTime.now().millisecondsSinceEpoch;
      final prev = prefs.getInt(_revKey(carId)) ?? 0;
      final rev = now > prev ? now : prev + 1;

      await api.putCarLocalSync(carId, updatedAtMs: rev, payload: payload);
      await prefs.setInt(_revKey(carId), rev);

      // Сохранить URL вложений локально после успешной выгрузки.
      final raw = <String, Map<String, dynamic>>{};
      for (final e in documents.entries) {
        if (e.value is Map) {
          raw[e.key] = Map<String, dynamic>.from(e.value as Map);
        }
      }
      await LocalStore.saveDocumentsMap(carId, raw);
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> _uploadDocumentFiles(
    ApiClient api,
    Map<String, dynamic> documents,
  ) async {
    final out = <String, dynamic>{};
    for (final e in documents.entries) {
      if (e.value is! Map) {
        out[e.key] = e.value;
        continue;
      }
      final doc = Map<String, dynamic>.from(e.value as Map);
      final path = '${doc['filePath'] ?? ''}'.trim();
      if (path.isNotEmpty && !carDocumentPathIsHttp(path)) {
        if (path.startsWith('data:')) {
          try {
            final comma = path.indexOf(',');
            final header = path.substring(0, comma);
            final b64 = path.substring(comma + 1);
            final bytes = base64Decode(b64);
            var mime = 'image/jpeg';
            final semi = header.indexOf(';');
            if (header.startsWith('data:') && semi > 5) {
              mime = header.substring(5, semi);
            }
            final ext = mime.contains('pdf')
                ? 'pdf'
                : mime.contains('png')
                    ? 'png'
                    : 'jpg';
            final url = await api.uploadMediaBytes(
              bytes,
              filename: 'doc_${e.key}.$ext',
              purpose: 'docs',
              contentType: mime,
            );
            doc['filePath'] = url;
            doc['fileUrl'] = url;
          } catch (_) {}
        }
      } else if (carDocumentPathIsHttp(path)) {
        doc['fileUrl'] = path;
      }
      out[e.key] = doc;
    }
    return out;
  }
}