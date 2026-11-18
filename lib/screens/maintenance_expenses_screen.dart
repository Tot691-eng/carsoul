import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/car.dart';
import '../models/expense_entry.dart';
import '../models/repair_entry.dart';
import '../services/app_context_service.dart';
import '../utils/constants.dart';
import 'add_edit_repair_screen.dart';
import '../ui/hub_theme.dart';

/// Расходы на обслуживание и ремонт: загрузка из SharedPreferences (в т.ч. данные из чата), ручное добавление.
class MaintenanceExpensesScreen extends StatefulWidget {
  final Car car;

  const MaintenanceExpensesScreen({super.key, required this.car});

  @override
  State<MaintenanceExpensesScreen> createState() => _MaintenanceExpensesScreenState();
}

class _MaintenanceExpensesScreenState extends State<MaintenanceExpensesScreen> {
  static const String _categoryId = 'maintenance';
  bool _loading = true;
  List<ExpenseEntry> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.expensesPrefix}${widget.car.id}_$_categoryId';
    final list = prefs.getStringList(key);
    if (list != null && list.isNotEmpty) {
      _items = list
          .map((s) {
            try {
              return ExpenseEntry.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
            } catch (_) {
              return null;
            }
          })
          .whereType<ExpenseEntry>()
          .toList();
      _items.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
    } else {
      _items = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  DateTime _parseDate(String dateStr) {
    final parts = dateStr.split('.');
    if (parts.length != 3) return DateTime.now();
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return DateTime.now();
    return DateTime(y, m, d);
  }

  Future<void> _openAddExpense() async {
    final now = DateTime.now();
    String dateStr = '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
    int? amount;
    final dateController = TextEditingController(text: dateStr);
    final amountController = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Добавить расход: Обслуживание и ремонт'),
        content: StatefulBuilder(
          builder: (context, setDialogState) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: dateController,
                  decoration: const InputDecoration(labelText: 'Дата (дд.мм.гггг)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  decoration: const InputDecoration(labelText: 'Сумма (₽)', border: OutlineInputBorder()),
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              amount = int.tryParse(amountController.text.trim());
              if (amount == null || amount! < 0) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Введите сумму (₽)')));
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    if (saved == true && amount != null && amount! >= 0 && mounted) {
      final entry = ExpenseEntry(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        categoryId: _categoryId,
        date: dateController.text.trim(),
        amountRub: amount!,
        note: null,
      );
      await AppContextService.addExpense(widget.car.id, _categoryId, entry);
      // Параллельно добавляем запись в историю ремонтов
      final repair = RepairEntry(
        id: 'exp_${entry.id}',
        date: entry.date,
        mileage: widget.car.currentMileage,
        station: 'Обслуживание и ремонт',
        phone: null,
        telegram: null,
        email: null,
        services: [
          RepairServiceItem(name: 'Расход на обслуживание', cost: entry.amountRub),
        ],
        cost: entry.amountRub,
        isManual: true,
      );
      await AppContextService.addRepair(widget.car.id, repair);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Расход добавлен')));
      }
    }
  }

  /// Находит запись ремонта, связанную со строкой расхода (`exp_<id>` или `rep_<repairId>` в id расхода).
  Future<RepairEntry?> _findRepairForExpense(ExpenseEntry e) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.repairsPrefix}${widget.car.id}';
    final raw = prefs.getStringList(key) ?? [];
    String? wantId;
    if (e.id.startsWith('rep_')) {
      wantId = e.id.substring(4);
    } else {
      wantId = 'exp_${e.id}';
    }
    for (final s in raw) {
      try {
        final r = RepairEntry.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
        if (r.id == wantId) return r;
      } catch (_) {}
    }
    return null;
  }

  RepairEntry _syntheticRepairFromExpense(ExpenseEntry e) {
    final note = e.note?.trim();
    final station = (note != null && note.startsWith('Ремонт:')) ? note.substring('Ремонт:'.length).trim() : (note?.isNotEmpty == true ? note! : 'Обслуживание и ремонт');
    final rid = e.id.startsWith('rep_') ? e.id.substring(4) : 'exp_${e.id}';
    return RepairEntry(
      id: rid,
      date: e.date,
      mileage: widget.car.currentMileage,
      station: station,
      phone: null,
      telegram: null,
      email: null,
      services: [
        RepairServiceItem(name: 'Расход на обслуживание', cost: e.amountRub),
      ],
      cost: e.amountRub,
      isManual: true,
    );
  }

  Future<void> _editExpense(ExpenseEntry e) async {
    final existing = await _findRepairForExpense(e);
    final repair = existing ?? _syntheticRepairFromExpense(e);

    final updated = await Navigator.of(context).push<RepairEntry?>(
      MaterialPageRoute(
        builder: (context) => AddEditRepairScreen(repair: repair),
      ),
    );
    if (updated == null || !mounted) return;

    await AppContextService.replaceRepair(widget.car.id, updated);
    await AppContextService.updateExpense(
      widget.car.id,
      _categoryId,
      ExpenseEntry(
        id: e.id,
        categoryId: _categoryId,
        date: updated.date,
        amountRub: updated.cost,
        note: 'Ремонт: ${updated.station}',
      ),
    );
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Сохранено')));
    }
  }

  Future<void> _deleteExpense(ExpenseEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить расход?'),
        content: Text('${e.date} — ${e.amountRub} ₽\nЗапись будет удалена из экономики и из истории ремонтов (если была связана).'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    await AppContextService.removeExpenseById(widget.car.id, _categoryId, e.id);
    if (e.id.startsWith('rep_')) {
      await AppContextService.removeRepairById(widget.car.id, e.id.substring(4));
    } else {
      await AppContextService.removeRepairById(widget.car.id, 'exp_${e.id}');
    }
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Удалено')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Обслуживание и ремонт'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text(
                          'Записи о расходах на ТО и ремонт',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        if (_items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'Пока нет записей. Добавьте расход через кнопку ниже или напишите ассистенту в чате, например: «Запиши визит в сервис 5000».',
                              style: TextStyle(fontSize: 14, color: HubTheme.mutedTextOf(context)),
                              textAlign: TextAlign.center,
                            ),
                          )
                        else
                          ..._items.map((e) => Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: Icon(Icons.build, color: Theme.of(context).colorScheme.primary),
                                  title: Text(e.note != null && e.note!.isNotEmpty ? e.note! : 'Расход'),
                                  subtitle: Text(e.date),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('${e.amountRub} ₽', style: const TextStyle(fontWeight: FontWeight.bold)),
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined, size: 20),
                                        tooltip: 'Редактировать',
                                        onPressed: () => _editExpense(e),
                                      ),
                                      IconButton(
                                        icon: Icon(Icons.delete_outline, size: 20, color: Theme.of(context).colorScheme.error),
                                        tooltip: 'Удалить',
                                        onPressed: () => _deleteExpense(e),
                                      ),
                                    ],
                                  ),
                                ),
                              )),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'В следующих версиях появится интеграция с партнёрскими СТО — данные о ремонтах будут подтягиваться автоматически.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _openAddExpense,
                        icon: const Icon(Icons.add),
                        label: const Text('Добавить расход'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
