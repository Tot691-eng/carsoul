import 'dart:io';

import 'package:open_filex/open_filex.dart';

import '../models/car_document.dart';
import 'car_documents_store.dart';

enum CarDocumentVoiceOpenStatus {
  openedFile,
  noFile,
  openFailed,
}

class CarDocumentVoiceOpenResult {
  const CarDocumentVoiceOpenResult({
    required this.status,
    required this.kind,
    this.fileName,
  });

  final CarDocumentVoiceOpenStatus status;
  final CarDocumentKind kind;
  final String? fileName;
}

/// Голос → открыть прикреплённый файл документа (без второго viewer).
class CarDocumentVoiceOpen {
  CarDocumentVoiceOpen._();

  static Future<CarDocumentVoiceOpenResult> openAttached({
    required int carId,
    required CarDocumentKind kind,
  }) async {
    final all = await CarDocumentsStore.load(carId);
    final doc = all[kind];
    final path = (doc?.filePath ?? '').trim();
    if (path.isEmpty || !File(path).existsSync()) {
      return CarDocumentVoiceOpenResult(
        status: CarDocumentVoiceOpenStatus.noFile,
        kind: kind,
      );
    }
    try {
      final r = await OpenFilex.open(path);
      if (r.type == ResultType.error) {
        return CarDocumentVoiceOpenResult(
          status: CarDocumentVoiceOpenStatus.openFailed,
          kind: kind,
          fileName: doc?.fileName,
        );
      }
      return CarDocumentVoiceOpenResult(
        status: CarDocumentVoiceOpenStatus.openedFile,
        kind: kind,
        fileName: doc?.fileName,
      );
    } catch (_) {
      return CarDocumentVoiceOpenResult(
        status: CarDocumentVoiceOpenStatus.openFailed,
        kind: kind,
        fileName: doc?.fileName,
      );
    }
  }

  static String speech({
    required String carName,
    required CarDocumentVoiceOpenResult result,
  }) {
    final title = result.kind.title;
    switch (result.status) {
      case CarDocumentVoiceOpenStatus.openedFile:
        return '$carName: открываю $title.';
      case CarDocumentVoiceOpenStatus.noFile:
        return '$carName: файл «$title» ещё не прикреплён. '
            'Открываю «Всё под рукой» — добавь его туда.';
      case CarDocumentVoiceOpenStatus.openFailed:
        return '$carName: не удалось открыть файл «$title». '
            'Попробуй из «Всё под рукой».';
    }
  }
}
