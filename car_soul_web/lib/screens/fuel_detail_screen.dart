import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Журнал заправок (slim Android fuel_detail_screen).
class FuelDetailScreen extends StatefulWidget {
  const FuelDetailScreen({super.key});

  @override
  State<FuelDetailScreen> createState() => _FuelDetailScreenState();
}

class _FuelDetailScreenState extends State<FuelDetailScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  Object? get _carId => context.read<Session>().selectedCar?['id'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await LocalStore.loadRefuels(_carId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  int get _totalRub => _items.fold<int>(
        0,
        (s, e) => s + ((e['amount'] as num?)?.toInt() ?? 0),
      );

  double get _totalLiters => _items.fold<double>(0, (s, e) {
        final lit = e['liters'];
        if (lit is num) return s + lit.toDouble();
        return s + (double.tryParse('$lit') ?? 0);
      });

  double? get _avgRubPerLiter {
    if (_totalLiters <= 0 || _totalRub <= 0) return null;
    return _totalRub / _totalLiters;
  }

  Future<void> _edit({Map<String, dynamic>? existing}) async {
    final amount = TextEditingController(
      text: existing == null ? '' : '${existing['amount'] ?? ''}',
    );
    final liters = TextEditingController(
      text: existing == null ? '' : '${existing['liters'] ?? ''}',
    );
    final note = TextEditingController(text: existing?['note']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Заправка' : 'Редактировать'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Сумма, ₽'),
            ),
            TextField(
              controller: liters,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Литры'),
            ),
            TextField(
              controller: note,
              decoration: const InputDecoration(labelText: 'АЗС / заметка'),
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
    final rub = int.tryParse(amount.text.trim().replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
    final lit = double.tryParse(liters.text.trim().replaceAll(',', '.')) ?? 0;
    if (rub <= 0 && lit <= 0) return;
    final item = {
      'id': existing?['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      'amount': rub,
      'liters': lit,
      'note': note.text.trim(),
      'date': existing?['date'] ?? DateTime.now().toIso8601String(),
    };
    setState(() {
      if (existing == null) {
        _items.insert(0, item);
      } else {
        final i = _items.indexWhere((e) => e['id'] == existing['id']);
        if (i >= 0) _items[i] = item;
      }
    });
    await LocalStore.saveRefuels(_carId, _items);
    // Зеркало в expenses для экономики / our path.
    final expenses = await LocalStore.loadExpenses(_carId);
    expenses.removeWhere((e) => e['refuel_id'] == item['id']);
    expenses.insert(0, {
      'id': 'exp_${item['id']}',
      'refuel_id': item['id'],
      'category': 'топливо',
      'amount': rub,
      'liters': lit,
      'note': note.text.trim().isEmpty ? 'Заправка' : note.text.trim(),
      'date': item['date'],
    });
    await LocalStore.saveExpenses(_carId, expenses);
  }

  @override
  Widget build(BuildContext context) {
    final avg = _avgRubPerLiter;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Топливо'),
        actions: [
          IconButton(onPressed: () => _edit(), icon: const Icon(Icons.add)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: HubTheme.hairlineOf(context)),
                    boxShadow: HubTheme.softShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$_totalRub ₽ · ${_totalLiters.toStringAsFixed(1)} л',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                          )),
                      const SizedBox(height: 4),
                      Text(
                        avg == null
                            ? 'Средняя цена литра: —'
                            : 'Средняя: ${avg.toStringAsFixed(1)} ₽/л',
                        style: TextStyle(color: HubTheme.mutedTextOf(context)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_items.isEmpty)
                  Text(
                    'Пока нет заправок. Добавь через «+».',
                    style: TextStyle(color: HubTheme.mutedTextOf(context)),
                  )
                else
                  for (final e in _items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${e['amount'] ?? 0} ₽'),
                      subtitle: Text(
                        [
                          if ((e['liters'] as num?)?.toDouble() != null &&
                              (e['liters'] as num) > 0)
                            '${(e['liters'] as num).toStringAsFixed(1)} л',
                          '${e['note'] ?? ''}',
                          '${e['date'] ?? ''}'.split('T').first,
                        ].where((s) => s.trim().isNotEmpty).join(' · '),
                      ),
                      onTap: () => _edit(existing: e),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          setState(() => _items.remove(e));
                          await LocalStore.saveRefuels(_carId, _items);
                          final expenses = await LocalStore.loadExpenses(_carId);
                          expenses.removeWhere((x) => x['refuel_id'] == e['id']);
                          await LocalStore.saveExpenses(_carId, expenses);
                        },
                      ),
                    ),
              ],
            ),
    );
  }
}
