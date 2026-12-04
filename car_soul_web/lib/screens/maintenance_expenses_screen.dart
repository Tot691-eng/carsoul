import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Журнал расходов «обслуживание» (slim Android MaintenanceExpensesScreen).
class MaintenanceExpensesScreen extends StatefulWidget {
  const MaintenanceExpensesScreen({super.key});

  @override
  State<MaintenanceExpensesScreen> createState() =>
      _MaintenanceExpensesScreenState();
}

class _MaintenanceExpensesScreenState extends State<MaintenanceExpensesScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  Object? get _carId => context.read<Session>().selectedCar?['id'];

  static bool isMaintenance(Map<String, dynamic> e) {
    final cat = (e['category'] ?? '').toString().toLowerCase();
    return cat == 'обслуживание' || cat == 'сервис' || cat == 'maintenance';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await LocalStore.loadExpenses(_carId);
    if (!mounted) return;
    setState(() {
      _items = all.where(isMaintenance).toList();
      _loading = false;
    });
  }

  int get _total => _items.fold<int>(
        0,
        (s, e) => s + ((e['amount'] as num?)?.toInt() ?? 0),
      );

  Future<void> _persistAll(List<Map<String, dynamic>> maintenance) async {
    final all = await LocalStore.loadExpenses(_carId);
    final others = all.where((e) => !isMaintenance(e)).toList();
    await LocalStore.saveExpenses(_carId, [...maintenance, ...others]);
  }

  Future<void> _edit({Map<String, dynamic>? existing}) async {
    final amount = TextEditingController(
      text: existing == null ? '' : '${existing['amount'] ?? ''}',
    );
    final note = TextEditingController(text: existing?['note']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Обслуживание' : 'Редактировать'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Сумма, ₽'),
            ),
            TextField(
              controller: note,
              decoration: const InputDecoration(labelText: 'Заметка'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final rub = int.tryParse(amount.text.trim()) ?? 0;
    if (rub <= 0) return;
    final item = {
      'id': existing?['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      'category': 'обслуживание',
      'amount': rub,
      'note': note.text.trim(),
      'date': existing?['date'] ?? DateTime.now().toIso8601String(),
      if (existing?['repair_id'] != null) 'repair_id': existing!['repair_id'],
    };
    setState(() {
      if (existing == null) {
        _items.insert(0, item);
      } else {
        final i = _items.indexWhere((e) => e['id'] == existing['id']);
        if (i >= 0) _items[i] = item;
      }
    });
    await _persistAll(_items);
  }

  Future<void> _delete(int index) async {
    setState(() => _items.removeAt(index));
    await _persistAll(_items);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Обслуживание'),
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Добавить',
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Text(
                  'Всего: $_total ₽',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 12),
                if (_items.isEmpty)
                  Text(
                    'Пока нет записей обслуживания. Добавьте вручную или '
                    'сохраните ремонт с суммой.',
                    style: TextStyle(color: HubTheme.mutedTextOf(context)),
                  ),
                for (var i = 0; i < _items.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${_items[i]['amount']} ₽'),
                    subtitle: Text(
                      [
                        if ((_items[i]['note'] ?? '').toString().isNotEmpty)
                          _items[i]['note'],
                        if (_items[i]['repair_id'] != null) 'из ремонта',
                        _items[i]['date'],
                      ].whereType<Object>().join(' · '),
                    ),
                    onTap: () => _edit(existing: _items[i]),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(i),
                    ),
                  ),
              ],
            ),
    );
  }
}
