import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/car_document.dart';
import '../providers/auth_provider.dart';
import '../services/document_scan_service.dart';

String _cameraTitle(DocumentScanKind kind, CarDocumentKind? carKind) {
  switch (kind) {
    case DocumentScanKind.fuelReceipt:
      return 'Сфотографировать чек';
    case DocumentScanKind.workOrder:
      return 'Сфотографировать заказ-наряд';
    case DocumentScanKind.carDocument:
      return 'Сфотографировать ${carKind?.title ?? 'документ'}';
  }
}

/// Выбор источника → OCR → результат для заполнения формы.
Future<ScannedDocumentResult?> showDocumentScanFlow({
  required BuildContext context,
  required DocumentScanKind kind,
  CarDocumentKind? carDocumentKind,
}) async {
  final picked = await showCarDocumentScanFlow(
    context: context,
    kind: kind,
    carDocumentKind: carDocumentKind,
  );
  return picked?.result;
}

class CarDocumentScanOutcome {
  final ScannedDocumentResult result;
  final File imageFile;

  const CarDocumentScanOutcome({
    required this.result,
    required this.imageFile,
  });
}

/// Как [showDocumentScanFlow], но возвращает ещё файл фото (для вложения).
Future<CarDocumentScanOutcome?> showCarDocumentScanFlow({
  required BuildContext context,
  required DocumentScanKind kind,
  CarDocumentKind? carDocumentKind,
}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(_cameraTitle(kind, carDocumentKind)),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Выбрать из галереи'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;

  final file = await DocumentScanService.pickImage(source: source);
  if (file == null || !context.mounted) return null;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Распознаём документ…\nэто может занять несколько секунд'),
            ],
          ),
        ),
      ),
    ),
  );

  try {
    var result = await DocumentScanService.recognize(
      file,
      kind: kind,
      carDocumentKind: carDocumentKind,
    );
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final token = auth.apiService.token;
        if (token != null &&
          token != 'demo_token' &&
          !auth.isOfflineStyleAccount) {
        final gpt = await auth.apiService.recognizeDocumentFromPhoto(
          imagePath: file.path,
          docType: DocumentScanService.docTypeForApi(
            kind: kind,
            carDocumentKind: carDocumentKind,
          ),
          localOcr: result.rawText,
        );
        result = DocumentScanService.mergeWithGptFields(result, gpt, kind);
        final gptUsed = gpt['gpt_used'] == true;
        if (!gptUsed && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Распознано локально. Для точного разбора по серверу проверьте интернет.',
              ),
              duration: Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Серверное распознавание недоступно: ${e.toString().split('\n').first}',
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }
      // Локальный OCR остаётся, если сервер недоступен.
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    return CarDocumentScanOutcome(result: result, imageFile: file);
  } catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось распознать: $e')),
      );
    }
    return null;
  }
}
