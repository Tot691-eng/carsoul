import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../services/mileage_catchup_service.dart';
import '../services/virtual_odometer_service.dart';
import '../session.dart';
import '../ui/hub_state_widgets.dart';
import '../ui/hub_theme.dart';
import '../widgets/car_documents_sheet.dart';
import 'economy_save_sheet.dart';
import 'fuel_detail_screen.dart';
import 'maintenance_expenses_screen.dart';
import 'parking_screen.dart';
import 'scan_screen.dart';
import 'toll_roads_screen.dart';

class EconomyScreen extends StatefulWidget {
  const EconomyScreen({super.key});

  @override
  State<EconomyScreen> createState() => _EconomyScreenState();
}

class _Cat {
  const _Cat(this.id, this.title, this.icon, this.color);
  final String id;
  final String title;
  final IconData icon;
  final Color color;
}

class _EconomyScreenState extends State<EconomyScreen> {
  static const _cats = <_Cat>[
    _Cat('топливо', 'Топливо', Icons.local_gas_station_outlined, Colors.orange),
    _Cat('страховка', 'Страховка', Icons.shield_outlined, Colors.green),
    _Cat('парковка', 'Парковка', Icons.local_parking_outlined, Colors.deepPurple),
    _Cat('дороги', 'Платные дороги', Icons.toll_outlined, Colors.deepOrange),
    _Cat('налоги', 'Налоги', Icons.account_balance_outlined, Colors.blueGrey),
    _Cat('мойка', 'Мойка', Icons.local_car_wash_outlined, Colors.lightBlue),
    _Cat('штрафы', 'Штрафы', Icons.gavel_outlined, Colors.redAccent),
    _Cat('обслуживание', 'Обслуживание', Icons.build_outlined, Colors.brown),
  ];

  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String _period = 'год';
  int? _mileageKm;
  double? _rubPerKm;

  Object? get _carId => context.read<Session>().selectedCar?['id'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    final car = session.selectedCar;
    final carId = session.selectedCarId;
    final items = await LocalStore.loadExpenses(_carId);
    int? km;
    double? rpk;
    if (carId != null) {
      final mileageRaw = car?['mileage'] ?? car?['odometer_km'] ?? 0;
      final fallback = mileageRaw is num
          ? mileageRaw.round()
          : int.tryParse('$mileageRaw') ?? 0;
      try {
        await MileageCatchupService.runIfNeeded(
          api: session.api,
          carId: carId,
          fallbackBaseMileage: fallback,
        );
      } catch (_) {}
      km = await VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallback,
      );
      final total = items.fold<int>(
        0,
        (s, e) => s + ((e['amount'] as num?)?.toInt() ?? 0),
      );
      if (km > 0 && total > 0) {
        rpk = total / km;
      }
    }
    if (!mounted) return;
    setState(() {
      _items = items;
      _mileageKm = km;
      _rubPerKm = rpk;
      _loading = false;
    });
  }

  int get _total => _items.fold<int>(
        0,
        (s, e) => s + ((e['amount'] as num?)?.toInt() ?? 0),
      );

  String get _mileageLine {
    final km = _mileageKm;
    final rpk = _rubPerKm;
    final kmPart = km == null ? '—' : '$km км';
    final rpkPart = rpk == null ? '—' : '${rpk.toStringAsFixed(1)} ₽/км';
    return 'Пробег: $kmPart · стоимость км: $rpkPart';
  }

  int _sumCat(String id) => _items
      .where((e) => e['category'] == id)
      .fold<int>(0, (s, e) => s + ((e['amount'] as num?)?.toInt() ?? 0));

  Future<void> _addExpense(String category) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(category),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Сумма, ₽'),
            ),
            TextField(
              controller: noteCtrl,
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
    final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) return;
    final item = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'category': category,
      'amount': amount,
      'note': noteCtrl.text.trim(),
      'date': DateTime.now().toIso8601String(),
    };
    setState(() => _items.insert(0, item));
    await LocalStore.saveExpenses(_carId, _items);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: Text(session.carTitle),
        actions: [
          IconButton(
            tooltip: 'Поделиться',
            onPressed: () async {
              final text =
                  'Car Soul · расходы за $_period: $_total ₽ (${session.carTitle})';
              await Clipboard.setData(ClipboardData(text: text));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Скопировано в буфер обмена')),
              );
            },
            icon: const Icon(Icons.ios_share_outlined),
          ),
        ],
      ),
      body: _loading
          ? const HubLoading()
          : HubContentWidth(
              child: Stack(
              children: [
                ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final p in ['неделя', 'месяц', 'год'])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(p),
                                selected: _period == p,
                                selectedColor:
                                    HubTheme.primary.withValues(alpha: 0.15),
                                labelStyle: TextStyle(
                                  color: _period == p
                                      ? HubTheme.primary
                                      : HubTheme.textOf(context),
                                  fontWeight: FontWeight.w600,
                                ),
                                onSelected: (_) =>
                                    setState(() => _period = p),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: HubTheme.softShadow,
                        border:
                            Border.all(color: HubTheme.hairlineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Расходы за $_period',
                            style: TextStyle(
                              color: HubTheme.mutedTextOf(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$_total ₽',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 28,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _mileageLine,
                            style: TextStyle(
                              color: HubTheme.mutedTextOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.35,
                      children: [
                        for (final c in _cats)
                          Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                if (c.id == 'топливо') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const FuelDetailScreen(),
                                    ),
                                  );
                                  return;
                                }
                                if (c.id == 'обслуживание') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const MaintenanceExpensesScreen(),
                                    ),
                                  );
                                  return;
                                }
                                _addExpense(c.id);
                              },
                              onLongPress: () {
                                if (c.id == 'топливо' ||
                                    c.id == 'обслуживание') {
                                  _addExpense(c.id);
                                } else if (c.id == 'парковка') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const ParkingScreen(),
                                    ),
                                  );
                                } else if (c.id == 'дороги') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const TollRoadsScreen(),
                                    ),
                                  );
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: HubTheme.hairlineOf(context),
                                  ),
                                  boxShadow: HubTheme.softShadow,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(c.icon, color: c.color),
                                    const Spacer(),
                                    Text(
                                      c.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${_sumCat(c.id)} ₽',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: HubTheme.mutedTextOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Последние записи',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    if (_items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: HubEmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'Пока нет расходов',
                          subtitle:
                              'Нажми категорию или скан чека, чтобы добавить запись.',
                        ),
                      )
                    else
                      for (final e in _items.take(20))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.receipt_long_outlined,
                              color: HubTheme.primary),
                          title: Text(
                            '${e['category']} · ${e['amount']} ₽',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            (e['note']?.toString().isNotEmpty == true)
                                ? e['note'].toString()
                                : (e['date']?.toString() ?? ''),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              setState(() => _items.remove(e));
                              await LocalStore.saveExpenses(_carId, _items);
                            },
                          ),
                        ),
                  ],
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 12,
                  child: SafeArea(
                    top: false,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _roundAction(
                          icon: Icons.document_scanner_outlined,
                          label: 'Скан\nчека',
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ScanScreen(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 14),
                        _roundAction(
                          icon: Icons.folder_outlined,
                          label: 'Всё под\nрукой',
                          onTap: () => showCarDocumentsSheet(context),
                        ),
                        const SizedBox(width: 14),
                        _roundAction(
                          icon: Icons.savings_outlined,
                          label: 'Давай\nэкономить',
                          onTap: () => showEconomySaveSheet(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _roundAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 74,
          height: 74,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: HubTheme.primary, width: 1.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: HubTheme.primary, size: 20),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 9.5,
                  height: 1.05,
                  fontWeight: FontWeight.w700,
                  color: HubTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
