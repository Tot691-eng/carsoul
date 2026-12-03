import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api_client.dart';
import '../models/car_document.dart';
import '../services/car_documents_cloud_sync.dart';
import '../services/car_documents_store.dart';
import '../services/document_recognition.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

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

  ApiClient get _api => context.read<Session>().api;

  void _scheduleCloudSync() {
    final session = context.read<Session>();
    if (session.isLoggedIn) {
      CarDocumentsCloudSync.schedulePush(_api, widget.carId);
    }
  }

  Future<void> _scanDocument() async {
    if (_scanning) return;
    final session = context.read<Session>();
    if (!session.isLoggedIn) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Распознавание по серверу доступно после входа. Поля можно заполнить вручную.',
            ),
          ),
        );
      }
      return;
    }

    setState(() => _scanning = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2800,
        maxHeight: 2800,
        imageQuality: 92,
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      Map<String, String> fields;
      try {
        fields = await DocumentRecognition.recognizeImageBytes(
          api: _api,
          bytes: bytes,
          filename: picked.name.isNotEmpty ? picked.name : 'scan.jpg',
          kind: widget.kind,
        );
      } on ApiException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Серверное распознавание недоступно: ${e.message}',
              ),
            ),
          );
        }
        return;
      }

      var filled = 0;
      for (final e in fields.entries) {
        final ctrl = _ctrls[e.key];
        if (ctrl == null) continue;
        final value = e.value.trim();
        if (value.isEmpty) continue;
        if (ctrl.text.trim().isEmpty ||
            value.length >= ctrl.text.trim().length) {
          ctrl.text = value;
          filled++;
        }
      }

      final mime = picked.mimeType ?? 'image/jpeg';
      final localPath = CarDocumentsStore.persistBytesLocally(
        bytes: bytes,
        mime: mime,
      );
      if (localPath != null && mounted) {
        setState(() {
          _filePath = localPath;
          _fileName = picked.name.isNotEmpty
              ? picked.name
              : '${widget.kind.title}.jpg';
        });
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
    final session = context.read<Session>();
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = file.bytes;
      final name = file.name.trim().isNotEmpty ? file.name.trim() : 'file';
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось прочитать файл')),
          );
        }
        return;
      }

      String? path;
      final lower = name.toLowerCase();
      final isPdf = lower.endsWith('.pdf');
      final mime = isPdf ? 'application/pdf' : 'image/jpeg';
      if (session.isLoggedIn) {
        try {
          path = await _api.uploadMediaBytes(
            bytes,
            filename: name,
            purpose: 'docs',
            contentType: mime,
          );
        } catch (_) {}
      }
      path ??= CarDocumentsStore.persistBytesLocally(bytes: bytes, mime: mime);
      if (path == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Файл слишком большой для офлайн-хранения в браузере. Войдите и сохраните с загрузкой в облако.',
              ),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _filePath = path;
        _fileName = name;
      });
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _openFile() async {
    final path = (_filePath ?? '').trim();
    if (path.isEmpty) return;
    final uri = Uri.tryParse(path);
    if (uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Файл недоступен')),
        );
      }
      return;
    }
    if (path.startsWith('data:')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Вложение сохранено локально в браузере — откройте после сохранения через «Скачать» на устройстве.',
            ),
          ),
        );
      }
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть файл')),
      );
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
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
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.panelOf(context),
        foregroundColor: HubTheme.textOf(context),
        title: Text(widget.kind.title),
        actions: [
          IconButton(
            tooltip: 'Распознать фото',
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
          Text(
            'В браузере нет камеры ML Kit — распознавание только через сервер после входа. '
            'Фото с диска или поля вручную всегда доступны.',
            style: TextStyle(color: HubTheme.mutedTextOf(context), height: 1.35),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _scanning ? null : _scanDocument,
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text('Распознать ${widget.kind.title} (фото)'),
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
            style: TextStyle(color: HubTheme.textOf(context)),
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
            style: FilledButton.styleFrom(backgroundColor: HubTheme.primary),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Сохранить'),
          ),
        ],
      ),
    );
  }
}