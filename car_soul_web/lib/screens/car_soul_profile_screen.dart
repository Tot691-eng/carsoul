import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../services/car_bond_service.dart';
import '../services/car_felt_age_service.dart';
import '../services/service_due_notices.dart';
import '../services/virtual_odometer_service.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import 'achievements_screen.dart';
import 'family_access_screen.dart';
import 'our_path_screen.dart';

/// Профиль «души» машины (slim Android CarSoulProfileScreen).
class CarSoulProfileScreen extends StatefulWidget {
  const CarSoulProfileScreen({super.key});

  @override
  State<CarSoulProfileScreen> createState() => _CarSoulProfileScreenState();
}

class _CarSoulProfileScreenState extends State<CarSoulProfileScreen> {
  CarBondSnapshot? _bond;
  int? _km;
  String? _feltAge;
  int _overdueCount = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    final car = session.selectedCar;
    final id = session.selectedCarId ?? 0;
    final bond = await CarBondService.load(carId: id, car: car);
    int? km;
    String? felt;
    var overdue = 0;
    if (id > 0) {
      final mileageRaw =
          car?['mileage'] ?? car?['odometer_km'] ?? car?['current_mileage'] ?? 0;
      final fallback = mileageRaw is num
          ? mileageRaw.round()
          : int.tryParse('$mileageRaw') ?? 0;
      km = await VirtualOdometerService.getEffectiveMileage(
        carId: id,
        fallbackBaseMileage: fallback,
      );
      final dates = await LocalStore.loadComponentDates(id);
      final compKm = await LocalStore.loadComponentMileages(id);
      final oilRaw = car?['oil_change_interval'];
      final oilInterval =
          oilRaw is num ? oilRaw.round() : int.tryParse('$oilRaw');
      overdue = ServiceDueNotices.collect(
        carId: id,
        mileage: km,
        lastDates: dates,
        lastMileageById: compKm,
        baselineInstallKm: fallback > 0 ? fallback : null,
        oilIntervalKm: oilInterval,
      ).length;
      felt = CarFeltAgeService.label(
        mileageKm: km,
        neglectedDays: bond.neglectedDays,
        overdueCount: overdue,
      );
    }
    if (!mounted) return;
    setState(() {
      _bond = bond;
      _km = km;
      _feltAge = felt;
      _overdueCount = overdue;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final name = session.carTitle;
    final bond = _bond;
    final unlocked =
        bond?.badges.where((b) => b.unlocked).toList(growable: false) ?? [];
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Car Soul'),
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  bond?.moodLabel ?? '—',
                  style: const TextStyle(
                    color: HubTheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                if (bond?.moodTip != null && bond!.moodTip.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    bond.moodTip,
                    style: TextStyle(color: HubTheme.mutedTextOf(context)),
                  ),
                ],
                if (_feltAge != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _feltAge!,
                    style: TextStyle(color: HubTheme.mutedTextOf(context)),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    _stat('Связь', '${bond?.score ?? 0}'),
                    _stat('Ранг', bond?.rank.title ?? '—'),
                    _stat('Пробег', _km == null ? '—' : '$_km км'),
                  ],
                ),
                if (_overdueCount > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Просрочено по сервису: $_overdueCount',
                    style: TextStyle(
                      color: HubTheme.mutedTextOf(context),
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (unlocked.isNotEmpty) ...[
                  const Text(
                    'Значки',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final b in unlocked)
                        Chip(
                          label: Text(b.title),
                          backgroundColor: HubTheme.panelOf(context),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                ListTile(
                  leading: const Icon(Icons.emoji_events_outlined),
                  title: const Text('Достижения'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AchievementsScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.timeline_outlined),
                  title: const Text('Наш путь'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const OurPathScreen()),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.family_restroom_outlined),
                  title: const Text('Семейный доступ'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    final id = session.selectedCarId ?? 0;
                    if (id <= 0) return;
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => FamilyAccessScreen(
                          carId: id,
                          carTitle: name,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: HubTheme.panelOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: HubTheme.hairlineOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: HubTheme.mutedTextOf(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}