import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Сканирование на вебе: ручной ввод чека / заказ-наряда (как после OCR).
class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key});

  Future<void> _flow(BuildContext context, {required bool receipt}) async {
    final amount = TextEditingController();
    final note = TextEditingController();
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
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(height: 8),
              Text(
                'На iPhone камера в браузере ограничена — внеси сумму и текст, '
                'как после скана в Android.',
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
    final sum = int.tryParse(amount.text.trim()) ?? 0;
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
        'note': 'Скан',
        'date': DateTime.now().toIso8601String(),
      });
      await LocalStore.saveRepairs(carId, repairs);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          receipt ? 'Чек сохранён в Экономику' : 'Заказ-наряд в Историю ремонтов',
        ),
      ),
    );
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
            sub: 'Заправка или расход → Экономика',
            onTap: () => _flow(context, receipt: true),
          ),
          const SizedBox(height: 10),
          _card(
            context,
            icon: Icons.assignment_outlined,
            title: 'Заказ-наряд',
            sub: 'Ремонт / ТО → История ремонтов',
            onTap: () => _flow(context, receipt: false),
          ),
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String sub,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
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
                    Text(title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(sub,
                        style: TextStyle(
                            color: HubTheme.mutedTextOf(context))),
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
