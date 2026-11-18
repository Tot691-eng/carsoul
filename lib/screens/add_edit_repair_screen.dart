import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/repair_entry.dart';
import '../services/document_scan_service.dart';
import '../utils/app_locale.dart';
import '../widgets/document_scan_flow.dart';

/// Экран добавления или редактирования ручного визита в сервис.
/// После сохранения возвращает [RepairEntry] через [Navigator.pop].
class AddEditRepairScreen extends StatefulWidget {
  final RepairEntry? repair; // null = добавление
  /// Опционально; иначе родитель забирает результат из [Navigator.pop].
  final void Function(RepairEntry)? onSave;

  const AddEditRepairScreen({
    super.key,
    this.repair,
    this.onSave,
  });

  @override
  State<AddEditRepairScreen> createState() => _AddEditRepairScreenState();
}

class _AddEditRepairScreenState extends State<AddEditRepairScreen> {
  late TextEditingController _dateController;
  late TextEditingController _mileageController;
  late TextEditingController _stationController;
  late TextEditingController _phoneController;
  late TextEditingController _telegramController;
  late TextEditingController _emailController;
  final List<_ServiceRow> _serviceRows = [];
  final List<_ServiceRow> _partsRows = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.repair;
    _dateController = TextEditingController(text: r?.date ?? _formatDate(DateTime.now()));
    _mileageController = TextEditingController(text: r?.mileage.toString() ?? '');
    _stationController = TextEditingController(text: r?.station ?? '');
    _phoneController = TextEditingController(text: r?.phone ?? '');
    _telegramController = TextEditingController(text: r?.telegram ?? '');
    _emailController = TextEditingController(text: r?.email ?? '');
    if (r != null && r.services.isNotEmpty) {
      for (final s in r.services) {
        _serviceRows.add(_ServiceRow(
          nameController: TextEditingController(text: s.name),
          costController: TextEditingController(text: s.cost.toString()),
        ));
      }
    } else {
      _addServiceRow();
    }
    if (r != null && r.parts.isNotEmpty) {
      for (final p in r.parts) {
        _partsRows.add(_ServiceRow(
          nameController: TextEditingController(text: p.name),
          costController: TextEditingController(text: p.cost.toString()),
        ));
      }
    }
  }

  String _formatDate(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  void _addServiceRow() {
    setState(() {
      _serviceRows.add(_ServiceRow(
        nameController: TextEditingController(),
        costController: TextEditingController(),
      ));
    });
  }

  void _removeServiceRow(int index) {
    if (_serviceRows.length <= 1) return;
    setState(() {
      _serviceRows[index].nameController.dispose();
      _serviceRows[index].costController.dispose();
      _serviceRows.removeAt(index);
    });
  }

  void _addPartsRow() {
    setState(() {
      _partsRows.add(_ServiceRow(
        nameController: TextEditingController(),
        costController: TextEditingController(),
      ));
    });
  }

  void _removePartsRow(int index) {
    setState(() {
      _partsRows[index].nameController.dispose();
      _partsRows[index].costController.dispose();
      _partsRows.removeAt(index);
    });
  }

  int _sumRows(List<_ServiceRow> rows) {
    var sum = 0;
    for (final row in rows) {
      sum += int.tryParse(row.costController.text.trim()) ?? 0;
    }
    return sum;
  }

  int get _totalCost => _sumRows(_serviceRows) + _sumRows(_partsRows);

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
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      _dateController.text = _formatDate(picked);
    }
  }

  Future<void> _scanWorkOrder() async {
    final scanned = await showDocumentScanFlow(
      context: context,
      kind: DocumentScanKind.workOrder,
    );
    if (scanned == null || !mounted) return;
    setState(() {
      if ((scanned.title ?? '').trim().isNotEmpty &&
          _stationController.text.trim().isEmpty) {
        _stationController.text = scanned.title!.trim();
      }
      if ((scanned.phone ?? '').trim().isNotEmpty) {
        _phoneController.text = scanned.phone!.trim();
      }
      final works = scanned.workLineItems.isNotEmpty
          ? scanned.workLineItems
          : scanned.workItems
              .map((n) => ScannedLineItem(name: n))
              .toList();
      final parts = scanned.partLineItems.isNotEmpty
          ? scanned.partLineItems
          : scanned.parts.map((n) => ScannedLineItem(name: n)).toList();
      for (final w in works) {
        _serviceRows.add(_ServiceRow(
          nameController: TextEditingController(text: w.name),
          costController: TextEditingController(text: w.amountRub ?? ''),
        ));
      }
      for (final p in parts) {
        _partsRows.add(_ServiceRow(
          nameController: TextEditingController(text: p.name),
          costController: TextEditingController(text: p.amountRub ?? ''),
        ));
      }
      if (_serviceRows.isEmpty) _addServiceRow();
    });
    if (!mounted) return;
    final hint = [
      if (scanned.address != null) 'Адрес: ${scanned.address}',
      if (scanned.amountRub != null) 'Сумма ≈ ${scanned.amountRub}',
      if (scanned.workItems.isEmpty && scanned.parts.isEmpty && scanned.rawText.isNotEmpty)
        'Текст распознан — проверьте строки вручную',
    ].join(' · ');
    if (hint.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hint)));
    }
  }

  Future<void> _save() async {
    final date = _dateController.text.trim();
    final mileage = int.tryParse(_mileageController.text.trim());
    final station = _stationController.text.trim();

    if (date.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите дату визита')),
      );
      return;
    }
    if (mileage == null || mileage < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите пробег (км)')),
      );
      return;
    }
    if (station.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите название СТО')),
      );
      return;
    }

    final services = <RepairServiceItem>[];
    for (final row in _serviceRows) {
      final name = row.nameController.text.trim();
      final cost = int.tryParse(row.costController.text.trim()) ?? 0;
      if (name.isNotEmpty) {
        services.add(RepairServiceItem(name: name, cost: cost));
      }
    }
    if (services.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Добавьте хотя бы одну выполненную работу')),
      );
      return;
    }

    final parts = <RepairServiceItem>[];
    for (final row in _partsRows) {
      final name = row.nameController.text.trim();
      final cost = int.tryParse(row.costController.text.trim()) ?? 0;
      if (name.isNotEmpty) {
        parts.add(RepairServiceItem(name: name, cost: cost));
      }
    }

    setState(() => _isSaving = true);

    final entry = RepairEntry(
      id: widget.repair?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      date: date,
      mileage: mileage,
      station: station,
      phone: _phoneController.text.trim().isEmpty ? null : _phoneController.text.trim(),
      telegram: _telegramController.text.trim().isEmpty ? null : _telegramController.text.trim(),
      email: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
      services: services,
      parts: parts,
      cost: _totalCost,
      isManual: true,
    );

    widget.onSave?.call(entry);
    setState(() => _isSaving = false);
    if (mounted) Navigator.of(context).pop(entry);
  }

  @override
  void dispose() {
    _dateController.dispose();
    _mileageController.dispose();
    _stationController.dispose();
    _phoneController.dispose();
    _telegramController.dispose();
    _emailController.dispose();
    for (final row in _serviceRows) {
      row.nameController.dispose();
      row.costController.dispose();
    }
    for (final row in _partsRows) {
      row.nameController.dispose();
      row.costController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.repair == null ? 'Добавить визит в сервис' : 'Редактировать запись'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.repair == null) ...[
              OutlinedButton.icon(
                onPressed: _isSaving ? null : _scanWorkOrder,
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Сканировать заказ-наряд'),
              ),
              const SizedBox(height: 16),
            ],
            _buildLabel('Дата'),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dateController,
                    decoration: const InputDecoration(
                      hintText: 'ДД.ММ.ГГГГ',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.datetime,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                      LengthLimitingTextInputFormatter(10),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.calendar_today),
                  onPressed: _pickDate,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildLabel('Пробег (км)'),
            TextField(
              controller: _mileageController,
              decoration: const InputDecoration(
                hintText: 'Например 15000',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 12),
            _buildLabel('Название СТО'),
            TextField(
              controller: _stationController,
              decoration: const InputDecoration(
                hintText: 'СТО "Название"',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            _buildLabel('Контакт СТО (необязательно)'),
            TextField(
              controller: _phoneController,
              decoration: const InputDecoration(
                hintText: 'Телефон',
                prefixIcon: Icon(Icons.phone_outlined),
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _telegramController,
              decoration: const InputDecoration(
                hintText: 'Telegram',
                prefixIcon: Icon(Icons.send_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _emailController,
              decoration: const InputDecoration(
                hintText: 'Email',
                prefixIcon: Icon(Icons.email_outlined),
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Выполненные работы',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                TextButton.icon(
                  onPressed: _addServiceRow,
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить'),
                ),
              ],
            ),
            ...List.generate(_serviceRows.length, (i) {
              final row = _serviceRows[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: row.nameController,
                        decoration: const InputDecoration(
                          labelText: 'Работа',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 100,
                      child: TextField(
                        controller: row.costController,
                        decoration: const InputDecoration(
                          labelText: '₽',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _serviceRows.length > 1 ? () => _removeServiceRow(i) : null,
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Запчасти',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                TextButton.icon(
                  onPressed: _addPartsRow,
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить'),
                ),
              ],
            ),
            if (_partsRows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Необязательно — добавьте, если покупали запчасти отдельно',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ...List.generate(_partsRows.length, (i) {
              final row = _partsRows[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: row.nameController,
                        decoration: const InputDecoration(
                          labelText: 'Запчасть',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 100,
                      child: TextField(
                        controller: row.costController,
                        decoration: const InputDecoration(
                          labelText: '₽',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => _removePartsRow(i),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Итого:',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    Text(
                      '${_totalCost} ₽',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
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

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _ServiceRow {
  final TextEditingController nameController;
  final TextEditingController costController;
  _ServiceRow({required this.nameController, required this.costController});
}
