import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car_document.dart';
import '../models/expense_entry.dart';

class CarDocumentsStore {
  static String _key(int carId) => 'car_documents_v1_$carId';
  static String _migratedKey(int carId) => 'car_documents_migrated_v1_$carId';

  static Future<Map<CarDocumentKind, CarDocument>> load(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    await _migrateInsuranceExpensesIfNeeded(carId, prefs);
    final raw = prefs.getString(_key(carId));
    final out = <CarDocumentKind, CarDocument>{};
    if (raw == null || raw.trim().isEmpty) return out;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        for (final e in decoded.entries) {
          final kind = CarDocumentKindX.fromId('${e.key}');
          if (kind == null || e.value is! Map) continue;
          out[kind] = CarDocument.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          );
        }
      }
    } catch (_) {}
    return out;
  }

  static Future<void> saveOne(int carId, CarDocument doc) async {
    final all = await load(carId);
    all[doc.kind] = doc;
    await _persist(carId, all);
  }

  static Future<void> delete(int carId, CarDocumentKind kind) async {
    final all = await load(carId);
    all.remove(kind);
    await _persist(carId, all);
  }

  static Future<void> _persist(
    int carId,
    Map<CarDocumentKind, CarDocument> all,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final map = <String, dynamic>{};
    for (final e in all.entries) {
      if (e.value.isEmpty) continue;
      map[e.key.id] = e.value.toJson();
    }
    await prefs.setString(_key(carId), jsonEncode(map));
  }

  static Future<({String path, String name})?> persistPickedFile({
    required PlatformFile file,
    required int carId,
    required CarDocumentKind kind,
  }) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final name = file.name.trim();
      var ext = '';
      final dot = name.lastIndexOf('.');
      if (dot > 0 && dot < name.length - 1) {
        ext = name.substring(dot).toLowerCase();
      }
      const allowed = {'.pdf', '.jpg', '.jpeg', '.png'};
      if (!allowed.contains(ext)) ext = '.pdf';
      final dest = File('${dir.path}/car_${carId}_doc_${kind.id}$ext');
      if (file.path != null && file.path!.isNotEmpty) {
        final src = File(file.path!);
        if (await src.exists()) {
          await src.copy(dest.path);
          return (path: dest.path, name: name.isNotEmpty ? name : dest.uri.pathSegments.last);
        }
      }
      final bytes = file.bytes;
      if (bytes != null && bytes.isNotEmpty) {
        await dest.writeAsBytes(bytes, flush: true);
        return (path: dest.path, name: name.isNotEmpty ? name : dest.uri.pathSegments.last);
      }
    } catch (_) {}
    return null;
  }

  static Future<({String path, String name})?> persistImageFile({
    required File file,
    required int carId,
    required CarDocumentKind kind,
  }) async {
    try {
      if (!await file.exists()) return null;
      final dir = await getApplicationDocumentsDirectory();
      final dest = File('${dir.path}/car_${carId}_doc_${kind.id}.jpg');
      await file.copy(dest.path);
      return (path: dest.path, name: '${kind.title}.jpg');
    } catch (_) {}
    return null;
  }

  static Future<void> _migrateInsuranceExpensesIfNeeded(
    int carId,
    SharedPreferences prefs,
  ) async {
    if (prefs.getBool(_migratedKey(carId)) == true) return;
    final list = prefs.getStringList('expenses_car_${carId}_insurance') ?? [];
    ExpenseEntry? best;
    for (final s in list) {
      try {
        final e = ExpenseEntry.fromJson(
          Map<String, dynamic>.from(jsonDecode(s) as Map),
        );
        final has = (e.policyNumber ?? '').trim().isNotEmpty ||
            (e.insurer ?? '').trim().isNotEmpty ||
            (e.policyFilePath ?? '').trim().isNotEmpty;
        if (!has) continue;
        best = e;
        break;
      } catch (_) {}
    }
    if (best != null) {
      final note = (best.note ?? '').toLowerCase();
      final kind = note.contains('каско') || note.contains('kasko')
          ? CarDocumentKind.kasko
          : CarDocumentKind.osago;
      final existingRaw = prefs.getString(_key(carId));
      var skip = false;
      if (existingRaw != null && existingRaw.contains('"${kind.id}"')) {
        skip = true;
      }
      if (!skip) {
        final doc = CarDocument(
          kind: kind,
          fields: {
            if ((best.insurer ?? '').trim().isNotEmpty) 'insurer': best.insurer!.trim(),
            if ((best.policyNumber ?? '').trim().isNotEmpty)
              'number': best.policyNumber!.trim(),
            if ((best.policyValidFrom ?? '').trim().isNotEmpty)
              'validFrom': best.policyValidFrom!.trim(),
            if ((best.policyValidTo ?? '').trim().isNotEmpty)
              'validTo': best.policyValidTo!.trim(),
            if ((best.note ?? '').trim().isNotEmpty) 'note': best.note!.trim(),
          },
          filePath: best.policyFilePath,
          fileName: _fileName(best.policyFilePath),
        );
        final all = <CarDocumentKind, CarDocument>{kind: doc};
        try {
          if (existingRaw != null && existingRaw.trim().isNotEmpty) {
            final decoded = jsonDecode(existingRaw);
            if (decoded is Map) {
              for (final e in decoded.entries) {
                final k = CarDocumentKindX.fromId('${e.key}');
                if (k == null || e.value is! Map) continue;
                all[k] = CarDocument.fromJson(
                  Map<String, dynamic>.from(e.value as Map),
                );
              }
            }
          }
        } catch (_) {}
        all[kind] = doc;
        final map = <String, dynamic>{};
        for (final e in all.entries) {
          map[e.key.id] = e.value.toJson();
        }
        await prefs.setString(_key(carId), jsonEncode(map));
      }
    }
    await prefs.setBool(_migratedKey(carId), true);
  }

  static String? _fileName(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final parts = path.split(RegExp(r'[/\\]'));
    return parts.isNotEmpty ? parts.last : path;
  }
}
