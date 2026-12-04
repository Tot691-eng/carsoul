import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Сканирование: фото → `/ai/recognize-document` или ручной ввод (BROWSER_LIMIT fallback).
class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key});

  Future<Map<String, String>?> _recognizePhoto(
    BuildContext context, {
    required String docType,
  }) async {
    final session = context.read<Session>();
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 85,
    );
    if (picked == null) return null;
    if (!context.mounted) return null;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final bytes = await picked.readAsBytes();
      final res = await session.api.recognizeDocumentFromPhoto(
        bytes: bytes,
        filename: picked.name.isEmpty ? 'scan.jpg' : picked.name,
        docType: docType,
      );
      if (context.mounted) Navigator.of(context).pop();
      final fieldsRaw = res['fields'];
      if (fieldsRaw is! Map) return {};
      final out = <String, String>{};
      for (final e in fieldsRaw.entries) {
        final v = e.value?.toString().trim() ?? '';
        if (v.isNotEmpty) out['${e.key}'] = v;
      }
      return out;
    } on ApiException catch (e) {
      if (context.mounted) Navigator.of(context).pop();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
      return null;
    } catch (e) {
      if (context.mounted) Navigator.of(context).pop();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось распознать: $e')),
        );
      }
      return null;
    }
  }

  Future<void> _flow(
    BuildContext context, {
    required bool receipt,
    Map<String, String>? prefill,
  }) async {
    final amount = TextEditingController(
      text: _amountPrefill(prefill),
    );
    final note = TextEditingController(
      text: _notePrefill(prefill, receipt: receipt),
    );
    final title = receipt ? 'Чек / заправка' : 'Заказ-наряд';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            20 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                prefill == null
                    ? 'Можно внести сумму вручную — камера в браузере ограничена '
                        '(BROWSER_LIMIT). Или сначала выберите фото для OCR.'
                    : 'Проверьте поля после распознавания и сохраните.',
                style: TextStyle(color: HubTheme.mutedTextOf(ctx)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Сумма, ₽',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: note,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: receipt ? 'АЗС / комментарий' : 'Работы',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: HubTheme.primary),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Сохранить'),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true || !context.mounted) return;
    final session = context.read<Session>();
    final carId = session.selectedCar?['id'];
    final sum = int.tryParse(
          amount.text.trim().replaceAll(RegExp(r'[^\d]'), ''),
        ) ??
        0;
    if (receipt) {
      final expenses = await LocalStore.loadExpenses(carId);
      expenses.insert(0, {
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'category': 'топливо',
        'amount': sum,
        'note': note.text.trim().isEmpty ? 'Чек' : note.text.trim(),
        'date': DateTime.now().toIso8601String(),
      });
      await LocalStore.saveExpenses(carId, expenses);
    } else {
      final repairs = await LocalStore.loadRepairs(carId);
      repairs.insert(0, {
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'title':
            note.text.trim().isEmpty ? 'Заказ-наряд' : note.text.trim(),
        'cost': sum,
        'note': prefill == null ? 'Скан' : 'Скан OCR',
        'date': DateTime.now().toIso8601String(),
      });
      await LocalStore.saveRepairs(carId, repairs);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          receipt
              ? 'Чек сохранён в Экономику'
              : 'Заказ-наряд в Историю ремонтов',
        ),
      ),
    );
  }

  static String _amountPrefill(Map<String, String>? fields) {
    if (fields == null) return '';
    for (final k in ['amount_rub', 'amount', 'total', 'sum', 'cost']) {
      final v = (fields[k] ?? '').trim();
      if (v.isEmpty) continue;
      final digits = v.replaceAll(RegExp(r'[^\d]'), '');
      if (digits.isNotEmpty) return digits;
    }
    return '';
  }

  static String _notePrefill(
    Map<String, String>? fields, {
    required bool receipt,
  }) {
    if (fields == null) return '';
    for (final k in [
      'title',
      'works',
      'work',
      'description',
      'station',
      'azs',
      'merchant',
      'note',
    ]) {
      final v = (fields[k] ?? '').trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  Future<void> _scanPhoto(BuildContext context, {required bool receipt}) async {
    final fields = await _recognizePhoto(
      context,
      docType: receipt ? 'fuel_receipt' : 'work_order',
    );
    if (fields == null || !context.mounted) return;
    await _flow(context, receipt: receipt, prefill: fields);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Сканировать'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _card(
            context,
            icon: Icons.receipt_long_outlined,
            title: 'Чек',
            sub: 'Фото → OCR или ручной ввод → Экономика',
            onTap: () => _showChooser(context, receipt: true),
          ),
          const SizedBox(height: 10),
          _card(
            context,
            icon: Icons.assignment_outlined,
            title: 'Заказ-наряд',
            sub: 'Фото → OCR или ручной ввод → Ремонты',
            onTap: () => _showChooser(context, receipt: false),
          ),
        ],
      ),
    );
  }

  Future<void> _showChooser(
    BuildContext context, {
    required bool receipt,
  }) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Сканировать фото (OCR)'),
              subtitle: const Text('POST /ai/recognize-document'),
              onTap: () => Navigator.pop(ctx, 'photo'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Ввести вручную'),
              subtitle: const Text('BROWSER_LIMIT fallback'),
              onTap: () => Navigator.pop(ctx, 'manual'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'photo') {
      await _scanPhoto(context, receipt: receipt);
    } else {
      await _flow(context, receipt: receipt);
    }
  }

  Widget _card(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String sub,
    required VoidCallback onTap,
  }) {
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: HubTheme.hairlineOf(context)),
            boxShadow: HubTheme.softShadow,
          ),
          child: Row(
            children: [
              Icon(icon, color: HubTheme.primary, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      sub,
                      style: TextStyle(color: HubTheme.mutedTextOf(context)),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: HubTheme.mutedTextOf(context)),
            ],
          ),
        ),
      ),
    );
  }
}
