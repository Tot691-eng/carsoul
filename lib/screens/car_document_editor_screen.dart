import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import '../models/car_document.dart';
import '../providers/auth_provider.dart';
import '../services/car_cloud_sync_service.dart';
import '../services/car_documents_store.dart';
import '../services/document_scan_service.dart';
import '../widgets/document_scan_flow.dart';

class CarDocumentEditorScreen extends StatefulWidget {
  final int carId;
  final CarDocumentKind kind;
  final CarDocument? initial;

  const CarDocumentEditorScreen({
    super.key,
    required this.carId,
    required this.kind,
    this.initial,
  });

  @override
  State<CarDocumentEditorScreen> createState() =>
      _CarDocumentEditorScreenState();
}

class _CarDocumentEditorScreenState extends State<CarDocumentEditorScreen> {
  late final Map<String, TextEditingController> _ctrls;
  String? _filePath;
  String? _fileName;
  bool _picking = false;
  bool _scanning = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _ctrls = {
      for (final f in widget.kind.fields)
        f.key: TextEditingController(text: initial?.fields[f.key] ?? ''),
    };
    _filePath = initial?.filePath;
    _fileName = initial?.fileName;
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _scanDocument() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final outcome = await showCarDocumentScanFlow(
        context: context,
        kind: DocumentScanKind.carDocument,
        carDocumentKind: widget.kind,
      );
      if (outcome == null || !mounted) return;

      final fields = outcome.result.carDocumentFields;
      var filled = 0;
      for (final e in fields.entries) {
        final key = e.key;
        final value = e.value.trim();
        if (value.isEmpty) continue;
        final ctrl = _ctrls[key];
        if (ctrl == null) continue;
        // Перезаписываем пустые; непустые — только если новое значение длиннее/полнее.
        if (ctrl.text.trim().isEmpty || value.length >= ctrl.text.trim().length) {
          ctrl.text = value;
          filled++;
        }
      }

      final saved = await CarDocumentsStore.persistImageFile(
        file: outcome.imageFile,
        carId: widget.carId,
        kind: widget.kind,
      );
      if (saved != null && mounted) {
        setState(() {
          _filePath = saved.path;
          _fileName = saved.name;
        });
      } else if (mounted) {
        setState(() {});
      }

      if (!mounted) return;
      final msg = filled > 0
          ? 'Заполнено полей: $filled. Проверьте и сохраните.'
          : 'Текст распознан, но поля не найдены — заполните вручную.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _pickFile() async {
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final saved = await CarDocumentsStore.persistPickedFile(
        file: result.files.single,
        carId: widget.carId,
        kind: widget.kind,
      );
      if (saved == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось сохранить файл')),
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _filePath = saved.path;
        _fileName = saved.name;
      });
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _openFile() async {
    final path = (_filePath ?? '').trim();
    if (path.isEmpty || !await File(path).exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Файл не найден на устройстве')),
        );
      }
      return;
    }
    await OpenFilex.open(path);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final fields = <String, String>{};
    for (final e in _ctrls.entries) {
      final v = e.value.text.trim();
      if (v.isNotEmpty) fields[e.key] = v;
    }
    final doc = CarDocument(
      kind: widget.kind,
      fields: fields,
      filePath: _filePath,
      fileName: _fileName,
    );
    await CarDocumentsStore.saveOne(widget.carId, doc);
    _scheduleCloudSync();
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  void _scheduleCloudSync() {
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (!auth.isOfflineStyleAccount) {
        CarCloudSyncService.schedulePush(auth.apiService, widget.carId);
      }
    } catch (_) {}
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить документ?'),
        content: Text('«${widget.kind.title}» будет удалён.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await CarDocumentsStore.delete(widget.carId, widget.kind);
    _scheduleCloudSync();
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.kind.title),
        actions: [
          IconButton(
            tooltip: 'Сканировать',
            onPressed: _scanning ? null : _scanDocument,
            icon: _scanning
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.document_scanner_outlined),
          ),
          if (widget.initial != null && !widget.initial!.isEmpty)
            IconButton(
              tooltip: 'Удалить',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          OutlinedButton.icon(
            onPressed: _scanning ? null : _scanDocument,
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text('Сканировать ${widget.kind.title}'),
          ),
          const SizedBox(height: 16),
          for (final f in widget.kind.fields) ...[
            TextField(
              controller: _ctrls[f.key],
              decoration: InputDecoration(
                labelText: f.label,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            'Файл: ${_fileName?.trim().isNotEmpty == true ? _fileName : '—'}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: (_filePath ?? '').trim().isEmpty ? null : _openFile,
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Открыть'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _picking ? null : _pickFile,
                  icon: _picking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.attach_file, size: 18),
                  label: Text(
                    (_filePath ?? '').trim().isEmpty ? 'Прикрепить' : 'Заменить',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Сохранить'),
          ),
        ],
      ),
    );
  }
}
