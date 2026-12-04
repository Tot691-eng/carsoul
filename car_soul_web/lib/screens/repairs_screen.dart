import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../services/repair_component_update_service.dart';
import '../utils/service_component_map.dart';
import 'nearest_service_stations_screen.dart';

class RepairsScreen extends StatefulWidget {
  const RepairsScreen({super.key, this.embedInParent = false});

  final bool embedInParent;

  @override
  State<RepairsScreen> createState() => _RepairsScreenState();
}

class _RepairsScreenState extends State<RepairsScreen> {
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _trash = [];
  bool _loading = true;
  bool _trashExpanded = false;

  Object? get _carId => context.read<Session>().selectedCar?['id'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await LocalStore.loadRepairs(_carId);
    final trash = await LocalStore.loadRepairsTrash(_carId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _trash = trash;
      _loading = false;
    });
  }

  Future<void> _scanWorkOrderInto(
    TextEditingController title,
    TextEditingController cost,
    TextEditingController note,
  ) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    final api = context.read<Session>().api;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final bytes = await picked.readAsBytes();
      final res = await api.recognizeDocumentFromPhoto(
            bytes: bytes,
            filename: picked.name.isEmpty ? 'work_order.jpg' : picked.name,
            docType: 'work_order',
          );
      if (mounted) Navigator.of(context).pop();
      final fieldsRaw = res['fields'];
      if (fieldsRaw is! Map) return;
      final fields = <String, String>{};
      for (final e in fieldsRaw.entries) {
        final v = e.value?.toString().trim() ?? '';
        if (v.isNotEmpty) fields['${e.key}'] = v;
      }
      for (final k in ['title', 'works', 'work', 'description']) {
        final v = (fields[k] ?? '').trim();
        if (v.isNotEmpty) {
          title.text = v;
          break;
        }
      }
      for (final k in ['amount_rub', 'amount', 'total', 'sum', 'cost']) {
        final v = (fields[k] ?? '').trim();
        if (v.isEmpty) continue;
        final digits = v.replaceAll(RegExp(r'[^\d]'), '');
        if (digits.isNotEmpty) {
          cost.text = digits;
          break;
        }
      }
      final noteBits = [
        for (final k in ['station', 'merchant', 'note', 'comment'])
          if ((fields[k] ?? '').trim().isNotEmpty) fields[k]!.trim(),
      ];
      if (noteBits.isNotEmpty) note.text = noteBits.join(' · ');
      if (mounted) setState(() {});
    } on ApiException catch (e) {
      if (mounted) Navigator.of(context).pop();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OCR: $e')),
        );
      }
    }
  }

  Future<void> _edit({Map<String, dynamic>? existing}) async {
    final title = TextEditingController(text: existing?['title']?.toString());
    final cost = TextEditingController(
      text: existing == null ? '' : '${existing['cost'] ?? ''}',
    );
    final note = TextEditingController(text: existing?['note']?.toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Новый ремонт' : 'Редактировать'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _scanWorkOrderInto(title, cost, note),
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: const Text('Скан заказ-наряда'),
                ),
              ),
              TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Что сделали'),
              ),
              TextField(
                controller: cost,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Сумма, ₽'),
              ),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Комментарий'),
                maxLines: 2,
              ),
            ],
          ),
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
    final t = title.text.trim();
    if (t.isEmpty) return;
    final noteText = note.text.trim();
    final matched = RepairComponentUpdateService.matchComponentsFromWorkNames([
      t,
      if (noteText.isNotEmpty) noteText,
    ]);
    final componentId = matched.isEmpty
        ? ServiceComponentMap.guessId(t, note: noteText)
        : matched.first;
    final costRub = int.tryParse(cost.text.trim()) ?? 0;
    final item = {
      'id': existing?['id'] ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      'title': t,
      'cost': costRub,
      'note': noteText,
      'date': existing?['date'] ?? DateTime.now().toIso8601String(),
      if (componentId != null) 'component_id': componentId,
    };
    setState(() {
      if (existing == null) {
        _items.insert(0, item);
      } else {
        final i = _items.indexWhere((e) => e['id'] == existing['id']);
        if (i >= 0) _items[i] = item;
      }
    });
    await LocalStore.saveRepairs(_carId, _items);

    // Stage 3.51: repair cost → maintenance expense ledger.
    if (costRub > 0 && existing == null) {
      final expenses = await LocalStore.loadExpenses(_carId);
      expenses.insert(0, {
        'id': 'rep_${item['id']}',
        'category': 'обслуживание',
        'amount': costRub,
        'note': t,
        'date': item['date'],
        'repair_id': item['id'],
      });
      await LocalStore.saveExpenses(_carId, expenses);
    }

    // Stage 3.53: multi-component update with newer-date guard.
    final repairDate = DateTime.tryParse('${item['date']}') ?? DateTime.now();
    final ids = matched.isEmpty && componentId != null
        ? {componentId}
        : matched;
    if (ids.isNotEmpty) {
      final eligible = await RepairComponentUpdateService.listEligibleUpdates(
        carId: _carId,
        repairDate: repairDate,
        matchedIds: ids,
      );
      if (eligible.isNotEmpty && mounted) {
        final apply = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Обновить сервис?'),
            content: Text(
              'Отметить замену:\n${eligible.map((e) => '• ${e.title}').join('\n')}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Нет'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Да'),
              ),
            ],
          ),
        );
        if (apply == true) {
          await RepairComponentUpdateService.applyRepairToComponents(
            carId: _carId,
            repairDate: repairDate,
            componentIds: eligible.map((e) => e.id),
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Сервис обновлён: ${eligible.map((e) => e.title).join(', ')}',
                ),
              ),
            );
          }
        }
      }
    }
  }

  Future<void> _moveToTrash(int index) async {
    final item = _items.removeAt(index);
    setState(() {
      _trash.insert(0, item);
    });
    await LocalStore.saveRepairs(_carId, _items);
    await LocalStore.saveRepairsTrash(_carId, _trash);
  }

  Future<void> _restore(int index) async {
    final item = _trash.removeAt(index);
    setState(() {
      _items.insert(0, item);
    });
    await LocalStore.saveRepairs(_carId, _items);
    await LocalStore.saveRepairsTrash(_carId, _trash);
  }

  Future<void> _emptyTrash() async {
    setState(() => _trash = []);
    await LocalStore.saveRepairsTrash(_carId, _trash);
  }

  String _orderText(Map<String, dynamic> e) {
    final when = DateTime.tryParse('${e['date']}');
    final dateLabel = when == null
        ? ''
        : '${when.day.toString().padLeft(2, '0')}.'
            '${when.month.toString().padLeft(2, '0')}.${when.year}';
    final cost = (e['cost'] as num?)?.toInt() ?? 0;
    final note = (e['note']?.toString() ?? '').trim();
    return [
      'Заказ-наряд Car Soul',
      if (dateLabel.isNotEmpty) 'Дата: $dateLabel',
      'Работы: ${e['title']}',
      if (cost > 0) 'Сумма: $cost ₽',
      if (note.isNotEmpty) 'Комментарий: $note',
    ].join('\n');
  }

  Future<void> _shareOrder(Map<String, dynamic> e) async {
    final text = _orderText(e);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Заказ-наряд скопирован')),
    );
  }

  void _openNearestSto() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NearestServiceStationsScreen()),
    );
  }

  Widget _repairTile(Map<String, dynamic> e, {required bool inTrash, required int index}) {
    final when = DateTime.tryParse('${e['date']}');
    final dateLabel = when == null
        ? ''
        : '${when.day.toString().padLeft(2, '0')}.'
            '${when.month.toString().padLeft(2, '0')}.${when.year}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: HubTheme.hairlineOf(context)),
        boxShadow: HubTheme.softShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            inTrash ? Icons.delete_outline : Icons.build_outlined,
            color: HubTheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: inTrash ? null : () => _edit(existing: e),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${e['title']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (dateLabel.isNotEmpty) dateLabel,
                      if ((e['cost'] as num?)?.toInt() != 0) '${e['cost']} ₽',
                      if ((e['note']?.toString() ?? '').isNotEmpty)
                        e['note'].toString(),
                    ].join(' · '),
                    style: TextStyle(
                      color: HubTheme.mutedTextOf(context),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (inTrash)
            IconButton(
              tooltip: 'Восстановить',
              onPressed: () => _restore(index),
              icon: const Icon(Icons.restore, color: HubTheme.primary),
            )
          else ...[
            IconButton(
              tooltip: 'Копировать заказ-наряд',
              onPressed: () => _shareOrder(e),
              icon: Icon(
                Icons.copy_outlined,
                color: HubTheme.mutedTextOf(context),
              ),
            ),
            IconButton(
              tooltip: 'В корзину',
              onPressed: () => _moveToTrash(index),
              icon: Icon(
                Icons.delete_outline,
                color: HubTheme.mutedTextOf(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget get _body {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (_items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'История ремонтов пуста.\nДобавь заказ-наряд или запись вручную.',
              textAlign: TextAlign.center,
              style: TextStyle(color: HubTheme.mutedTextOf(context)),
            ),
          )
        else
          for (var i = 0; i < _items.length; i++) ...[
            _repairTile(_items[i], inTrash: false, index: i),
            const SizedBox(height: 10),
          ],
        if (_trash.isNotEmpty) ...[
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_sweep_outlined),
            title: Text(
              'Корзина (${_trash.length})',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            trailing: Icon(
              _trashExpanded ? Icons.expand_less : Icons.expand_more,
            ),
            onTap: () => setState(() => _trashExpanded = !_trashExpanded),
          ),
          if (_trashExpanded) ...[
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _emptyTrash,
                child: const Text('Очистить корзину'),
              ),
            ),
            for (var i = 0; i < _trash.length; i++) ...[
              _repairTile(_trash[i], inTrash: true, index: i),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedInParent) {
      return Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add),
              label: const Text('Добавить'),
            ),
          ),
          Expanded(child: _body),
        ],
      );
    }
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('История ремонтов'),
        actions: [
          IconButton(
            tooltip: 'Ближайшие СТО',
            onPressed: _openNearestSto,
            icon: const Icon(Icons.car_repair_outlined),
          ),
          IconButton(onPressed: () => _edit(), icon: const Icon(Icons.add)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: HubTheme.primary,
        onPressed: () => _edit(),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _body,
    );
  }
}
