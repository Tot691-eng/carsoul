import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/car.dart';
import '../models/refuel_entry.dart';
import '../services/app_context_service.dart';
import 'add_edit_refuel_screen.dart';

const _keyRefuelsPrefix = 'refuels_car_';

/// Детализация по топливу: где заправлялись, объём, стоимость. Ручной ввод + заглушка под интеграцию с АЗС.
class FuelDetailScreen extends StatefulWidget {
  final Car car;
  final int dataVersion;

  const FuelDetailScreen({
    super.key,
    required this.car,
    this.dataVersion = 0,
  });

  @override
  State<FuelDetailScreen> createState() => _FuelDetailScreenState();
}

class _FuelDetailScreenState extends State<FuelDetailScreen> {
  List<RefuelEntry> _refuels = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRefuels();
  }

  @override
  void didUpdateWidget(covariant FuelDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataVersion != widget.dataVersion ||
        oldWidget.car.id != widget.car.id) {
      unawaited(_loadRefuels());
    }
  }

  Future<void> _loadRefuels() async {
    setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyRefuelsPrefix${widget.car.id}';
    final jsonList = prefs.getStringList(key);
    if (jsonList != null && jsonList.isNotEmpty) {
      setState(() {
        _refuels = jsonList
            .map((s) => RefuelEntry.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map)))
            .toList();
        _refuels.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
      });
    } else {
      // Для реальных машин не создаём фейковые записи.
      // Демо-данные добавляются отдельно для тестовых машин (AppContextService.ensureDemoData).
      setState(() => _refuels = []);
    }
    setState(() => _isLoading = false);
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

  Future<void> _saveRefuels(List<RefuelEntry> list) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyRefuelsPrefix${widget.car.id}';
    await prefs.setStringList(
      key,
      list.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }

  void _addRefuel() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => AddEditRefuelScreen(
          entry: null,
          onSave: (entry) {
            setState(() {
              _refuels.insert(0, entry);
              _refuels.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
            });
            _saveRefuels(_refuels);
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _editRefuel(RefuelEntry entry) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => AddEditRefuelScreen(
          entry: entry,
          onSave: (updated) {
            setState(() {
              final i = _refuels.indexWhere((e) => e.id == updated.id);
              if (i >= 0) _refuels[i] = updated;
              _refuels.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
            });
            _saveRefuels(_refuels);
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _deleteRefuel(RefuelEntry r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить заправку?'),
        content: Text('${r.date}, ${r.displayPlace} — ${r.costRub} ₽\nЗапись будет удалена из списка заправок и из экономики (категория «Топливо»), если она была добавлена оттуда.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _refuels = _refuels.where((e) => e.id != r.id).toList();
    });
    await _saveRefuels(_refuels);
    if (r.id.startsWith('fuel_')) {
      final expenseId = r.id.substring(5);
      await AppContextService.removeExpenseById(widget.car.id, 'fuel', expenseId);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Заправка удалена')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Топливо'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadRefuels,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Где заправлялись',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (_refuels.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.local_gas_station_outlined, size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            Text(
                              'Нет записей о заправках',
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: _addRefuel,
                              icon: const Icon(Icons.add),
                              label: const Text('Добавить заправку'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ..._refuels.map((r) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: Icon(Icons.local_gas_station, color: Theme.of(context).colorScheme.primary),
                            title: Text(r.displayPlace),
                            subtitle: Text(
                              '${r.date} · ${r.volumeLiters.toStringAsFixed(1)} л'
                              '${r.mileageKm != null ? ' · ${r.mileageKm} км' : ''}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${r.costRub} ₽', style: const TextStyle(fontWeight: FontWeight.bold)),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 20),
                                  onPressed: () => _editRefuel(r),
                                  tooltip: 'Редактировать',
                                ),
                                IconButton(
                                  icon: Icon(Icons.delete_outline, size: 20, color: Theme.of(context).colorScheme.error),
                                  onPressed: () => _deleteRefuel(r),
                                  tooltip: 'Удалить',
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
                      'В следующих версиях будет интеграция с сетями АЗС — данные о заправках будут подтягиваться автоматически.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _addRefuel,
                icon: const Icon(Icons.add),
                label: const Text('Добавить заправку'),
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
    );
  }
}
