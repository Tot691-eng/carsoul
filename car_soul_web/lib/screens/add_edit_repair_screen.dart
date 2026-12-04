import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Полноэкранное добавление/редактирование ремонта (slim Android).
class AddEditRepairScreen extends StatefulWidget {
  const AddEditRepairScreen({super.key, this.existing});

  final Map<String, dynamic>? existing;

  @override
  State<AddEditRepairScreen> createState() => _AddEditRepairScreenState();
}

class _AddEditRepairScreenState extends State<AddEditRepairScreen> {
  late final TextEditingController _title;
  late final TextEditingController _cost;
  late final TextEditingController _note;
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _title = TextEditingController(text: e?['title']?.toString() ?? '');
    _cost = TextEditingController(
      text: e == null ? '' : '${e['cost'] ?? ''}',
    );
    _note = TextEditingController(text: e?['note']?.toString() ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _cost.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _scanWorkOrder() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => _scanning = true);
    try {
      final api = context.read<Session>().api;
      final bytes = await picked.readAsBytes();
      final res = await api.recognizeDocumentFromPhoto(
        bytes: bytes,
        filename: picked.name.isEmpty ? 'work_order.jpg' : picked.name,
        docType: 'work_order',
      );
      final fieldsRaw = res['fields'];
      if (fieldsRaw is Map) {
        final fields = <String, String>{};
        for (final e in fieldsRaw.entries) {
          final v = e.value?.toString().trim() ?? '';
          if (v.isNotEmpty) fields['${e.key}'] = v;
        }
        for (final k in ['title', 'works', 'work', 'description']) {
          final v = (fields[k] ?? '').trim();
          if (v.isNotEmpty) {
            _title.text = v;
            break;
          }
        }
        for (final k in ['amount_rub', 'amount', 'total', 'sum', 'cost']) {
          final v = (fields[k] ?? '').trim();
          if (v.isEmpty) continue;
          final digits = v.replaceAll(RegExp(r'[^\d]'), '');
          if (digits.isNotEmpty) {
            _cost.text = digits;
            break;
          }
        }
        if (mounted) setState(() {});
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OCR: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _save() {
    final t = _title.text.trim();
    if (t.isEmpty) return;
    final costRub = int.tryParse(_cost.text.trim()) ?? 0;
    final noteText = _note.text.trim();
    final item = {
      'id': widget.existing?['id'] ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      'title': t,
      'cost': costRub,
      'note': noteText,
      'date': widget.existing?['date'] ?? DateTime.now().toIso8601String(),
    };
    Navigator.of(context).pop(item);
  }

  @override
  Widget build(BuildContext context) {
    final adding = widget.existing == null;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: Text(adding ? 'Новый ремонт' : 'Редактировать'),
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text('Сохранить'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextButton.icon(
            onPressed: _scanning ? null : _scanWorkOrder,
            icon: _scanning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.document_scanner_outlined),
            label: const Text('Скан заказ-наряда'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Что сделали',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _cost,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Сумма, ₽',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Комментарий',
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}