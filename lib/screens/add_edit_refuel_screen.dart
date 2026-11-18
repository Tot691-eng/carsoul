import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/refuel_entry.dart';
import '../utils/app_locale.dart';
import '../utils/money_parse.dart';

/// Экран добавления или редактирования заправки
class AddEditRefuelScreen extends StatefulWidget {
  final RefuelEntry? entry; // null = добавление
  final void Function(RefuelEntry) onSave;

  const AddEditRefuelScreen({
    super.key,
    this.entry,
    required this.onSave,
  });

  @override
  State<AddEditRefuelScreen> createState() => _AddEditRefuelScreenState();
}

class _AddEditRefuelScreenState extends State<AddEditRefuelScreen> {
  late TextEditingController _dateController;
  late TextEditingController _placeController;
  late TextEditingController _volumeController;
  late TextEditingController _costController;
  late TextEditingController _mileageController;
  bool _isSaving = false;

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _dateController = TextEditingController(text: e?.date ?? _formatDate(DateTime.now()));
    _placeController = TextEditingController(text: e?.place ?? '');
    _volumeController = TextEditingController(text: e?.volumeLiters.toString() ?? '');
    _costController = TextEditingController(text: e?.costRub.toString() ?? '');
    _mileageController = TextEditingController(text: e?.mileageKm?.toString() ?? '');
  }

  @override
  void dispose() {
    _dateController.dispose();
    _placeController.dispose();
    _volumeController.dispose();
    _costController.dispose();
    _mileageController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final parts = _dateController.text.split('.');
    DateTime initial = DateTime.now();
    if (parts.length == 3) {
      final d = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final y = int.tryParse(parts[2]);
      if (d != null && m != null && y != null) {
        initial = DateTime(y, m, d);
      }
    }
    final picked = await showAppDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      _dateController.text = _formatDate(picked);
    }
  }

  Future<void> _save() async {
    final date = _dateController.text.trim();
    final place = _placeController.text.trim();
    final volume = double.tryParse(_volumeController.text.trim().replaceAll(',', '.'));
    final cost = parseRubRounded(_costController.text.trim());
    final mileage = int.tryParse(_mileageController.text.trim());

    if (date.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите дату заправки')),
      );
      return;
    }
    if (volume == null || volume <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите объём (л)')),
      );
      return;
    }
    if (cost == null || cost < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите стоимость (₽)')),
      );
      return;
    }

    setState(() => _isSaving = true);

    final entry = RefuelEntry(
      id: widget.entry?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      date: date,
      place: RefuelEntry.normalizePlace(place),
      volumeLiters: volume,
      costRub: cost,
      mileageKm: mileage != null && mileage > 0 ? mileage : null,
    );

    widget.onSave(entry);
    setState(() => _isSaving = false);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry == null ? 'Добавить заправку' : 'Редактировать заправку'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Дата', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dateController,
                    decoration: const InputDecoration(
                      hintText: 'ДД.ММ.ГГГГ',
                      border: OutlineInputBorder(),
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                      LengthLimitingTextInputFormatter(10),
                    ],
                  ),
                ),
                IconButton(icon: const Icon(Icons.calendar_today), onPressed: _pickDate),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Место (АЗС или адрес, необязательно)', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            TextField(
              controller: _placeController,
              decoration: const InputDecoration(
                hintText: 'Например: Лукойл, ул. Мира 10',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Объём, л', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            TextField(
              controller: _volumeController,
              decoration: const InputDecoration(
                hintText: '45',
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Стоимость, ₽', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            TextField(
              controller: _costController,
              decoration: const InputDecoration(
                hintText: '2500',
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Пробег, км (необязательно)', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            TextField(
              controller: _mileageController,
              decoration: const InputDecoration(
                hintText: '15000',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _isSaving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _isSaving
                  ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }
}
