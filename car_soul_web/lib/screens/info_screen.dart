import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Раздел «Информация» — факты о машине (не достижения).
class InfoScreen extends StatefulWidget {
  const InfoScreen({super.key, this.embedInParent = false});

  final bool embedInParent;

  @override
  State<InfoScreen> createState() => _InfoScreenState();
}

class _InfoScreenState extends State<InfoScreen> {
  List<Map<String, dynamic>> _facts = [];
  bool _loading = true;

  Object? get _carId => context.read<Session>().selectedCar?['id'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    final facts = await LocalStore.loadFacts(_carId);
    for (final f in facts) {
      if (f['id'] == 'brand' && (f['value']?.toString().isEmpty ?? true)) {
        f['value'] = session.selectedCar?['brand']?.toString() ?? '';
      }
      if (f['id'] == 'model' && (f['value']?.toString().isEmpty ?? true)) {
        f['value'] = session.selectedCar?['model']?.toString() ?? '';
      }
    }
    if (!mounted) return;
    setState(() {
      _facts = facts;
      _loading = false;
    });
  }

  Future<void> _edit(Map<String, dynamic> fact) async {
    final ctrl = TextEditingController(text: fact['value']?.toString() ?? '');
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
                fact['title']?.toString() ?? 'Факт',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Значение',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(backgroundColor: HubTheme.primary),
                child: const Text('Сохранить'),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true || !mounted) return;
    fact['value'] = ctrl.text.trim();
    fact['status'] = 'confirmed';
    setState(() {});
    await LocalStore.saveFacts(_carId, _facts);
  }

  Future<void> _add() async {
    final title = TextEditingController();
    final value = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новый факт'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Заголовок'),
            ),
            TextField(
              controller: value,
              decoration: const InputDecoration(labelText: 'Значение'),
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
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final t = title.text.trim();
    if (t.isEmpty) return;
    _facts.add({
      'id': 'note:${DateTime.now().millisecondsSinceEpoch}',
      'title': t,
      'value': value.text.trim(),
      'status': 'confirmed',
    });
    setState(() {});
    await LocalStore.saveFacts(_carId, _facts);
  }

  Color _statusColor(String? s) {
    switch (s) {
      case 'confirmed':
        return HubTheme.statusOk;
      case 'system':
        return HubTheme.primary;
      default:
        return HubTheme.statusWarn;
    }
  }

  String _statusLabel(String? s) {
    switch (s) {
      case 'confirmed':
        return 'подтверждено';
      case 'system':
        return 'из профиля';
      default:
        return 'догадка';
    }
  }

  Widget get _body {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Text(
          'Факты о машине',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: HubTheme.textOf(context),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Подтверждённые владельцем, из профиля и догадки — отдельно.',
          style: TextStyle(color: HubTheme.mutedTextOf(context)),
        ),
        const SizedBox(height: 12),
        for (final f in _facts)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: HubTheme.hairlineOf(context)),
              boxShadow: HubTheme.softShadow,
            ),
            child: ListTile(
              onTap: () => _edit(f),
              title: Text(
                f['title']?.toString() ?? '',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                (f['value']?.toString().isNotEmpty == true)
                    ? f['value'].toString()
                    : 'Не заполнено',
              ),
              trailing: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor(f['status']?.toString())
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _statusLabel(f['status']?.toString()),
                  style: TextStyle(
                    fontSize: 11,
                    color: _statusColor(f['status']?.toString()),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: const Text('Добавить факт'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedInParent) return _body;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Информация'),
        actions: [
          IconButton(onPressed: _add, icon: const Icon(Icons.add)),
        ],
      ),
      body: _body,
    );
  }
}
