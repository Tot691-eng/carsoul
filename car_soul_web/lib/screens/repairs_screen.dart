import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

class RepairsScreen extends StatefulWidget {
  const RepairsScreen({super.key, this.embedInParent = false});

  final bool embedInParent;

  @override
  State<RepairsScreen> createState() => _RepairsScreenState();
}

class _RepairsScreenState extends State<RepairsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  Object? get _carId => context.read<Session>().selectedCar?['id'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await LocalStore.loadRepairs(_carId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final title = TextEditingController();
    final cost = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новый ремонт'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
    final t = title.text.trim();
    if (t.isEmpty) return;
    final item = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'title': t,
      'cost': int.tryParse(cost.text.trim()) ?? 0,
      'note': note.text.trim(),
      'date': DateTime.now().toIso8601String(),
    };
    setState(() => _items.insert(0, item));
    await LocalStore.saveRepairs(_carId, _items);
  }

  Widget get _body {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'История ремонтов пуста.\nДобавь заказ-наряд или запись вручную.',
            textAlign: TextAlign.center,
            style: TextStyle(color: HubTheme.mutedTextOf(context)),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: _items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final e = _items[i];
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
              const Icon(Icons.build_outlined, color: HubTheme.primary),
              const SizedBox(width: 10),
              Expanded(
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
                        if ((e['cost'] as num?)?.toInt() != 0)
                          '${e['cost']} ₽',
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
              IconButton(
                onPressed: () async {
                  setState(() => _items.removeAt(i));
                  await LocalStore.saveRepairs(_carId, _items);
                },
                icon: Icon(
                  Icons.delete_outline,
                  color: HubTheme.mutedTextOf(context),
                ),
              ),
            ],
          ),
        );
      },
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
              onPressed: _add,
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
          IconButton(onPressed: _add, icon: const Icon(Icons.add)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: HubTheme.primary,
        onPressed: _add,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _body,
    );
  }
}
