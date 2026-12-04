import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/car_bond_service.dart';
import '../services/virtual_odometer_service.dart';
import '../session.dart';
import '../ui/hub_state_widgets.dart';
import '../ui/hub_theme.dart';
import 'our_path_screen.dart';

class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key, this.embedInParent = false});

  final bool embedInParent;

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  CarBondSnapshot? _bond;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    final session = context.read<Session>();
    final car = session.selectedCar;
    final idRaw = car?['id'];
    final id = idRaw is int ? idRaw : int.tryParse('$idRaw') ?? 0;
    if (id > 0) await CarBondService.touchOpened(id);
    final snap = await CarBondService.load(carId: id, car: car);
    if (!mounted) return;
    setState(() {
      _bond = snap;
      _loading = false;
    });
  }

  Future<void> _openOurPath() async {
    final session = context.read<Session>();
    final car = session.selectedCar;
    final idRaw = car?['id'];
    final id = idRaw is int ? idRaw : int.tryParse('$idRaw') ?? 0;
    final bond = _bond;
    var days = bond?.daysTogether ?? 0;
    var km = bond?.kmTogether ?? 0;
    if (bond == null && id > 0) {
      final mileageRaw = car?['mileage'] ?? car?['odometer_km'] ?? 0;
      final fallback = mileageRaw is num
          ? mileageRaw.round()
          : int.tryParse('$mileageRaw') ?? 0;
      km = await VirtualOdometerService.getEffectiveMileage(
        carId: id,
        fallbackBaseMileage: fallback,
      );
      final created = DateTime.tryParse('${car?['created_at'] ?? ''}');
      if (created != null) {
        days = DateTime.now().difference(created).inDays.clamp(0, 100000);
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OurPathScreen(daysTogether: days, kmTogether: km),
      ),
    );
  }

  String _moodAsset(String key) {
    switch (key) {
      case 'joyful':
        return 'assets/mood/mood_joyful.png';
      case 'tired':
        return 'assets/mood/mood_tired.png';
      case 'sleepy':
        return 'assets/mood/mood_sleepy.png';
      case 'alert':
        return 'assets/mood/mood_alert.png';
      default:
        return 'assets/mood/mood_calm.png';
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final nick = session.carTitle;
    final brand = session.selectedCar?['brand']?.toString() ?? '';
    final bond = _bond;

    final body = _loading
        ? const HubLoading()
        : RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Center(
                  child: Image.asset(
                    _moodAsset(bond?.moodKey ?? 'calm'),
                    height: 150,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Icon(
                      Icons.directions_car_filled_outlined,
                      size: 96,
                      color: HubTheme.primary.withValues(alpha: 0.55),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  brand.isEmpty ? nick : '$nick • $brand',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  bond?.moodLabel ?? 'Мне спокойно',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: HubTheme.mutedTextOf(context)),
                ),
                if ((bond?.moodTip ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    bond!.moodTip,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: HubTheme.mutedTextOf(context),
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                InkWell(
                  onTap: _openOurPath,
                  borderRadius: BorderRadius.circular(16),
                  child: _tile(
                    Icons.auto_stories_outlined,
                    'Наш путь',
                    '→',
                    'Пробег, заправки и траты по месяцам',
                  ),
                ),
                const SizedBox(height: 10),
                _tile(
                  Icons.auto_awesome,
                  'Связь',
                  '${bond?.score ?? 0}',
                  bond?.label ?? 'Локальный счётчик (без server sync)',
                ),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.45,
                  children: [
                    _Stat(
                      Icons.favorite_border,
                      'Вместе',
                      _daysLabel(bond?.daysTogether ?? 0),
                    ),
                    _Stat(
                      Icons.route_outlined,
                      'Путь вместе',
                      '${_fmtKm(bond?.kmTogether ?? 0)} км',
                    ),
                    _Stat(
                      Icons.emoji_events_outlined,
                      'Ранг',
                      bond?.rank.title ?? 'Искра',
                    ),
                    _Stat(
                      Icons.military_tech_outlined,
                      'Значки',
                      '${bond?.unlockedCount ?? 0}/${bond?.badges.length ?? 0}',
                    ),
                  ],
                ),
                if (bond != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    bond.rank.blurb,
                    style: TextStyle(
                      color: HubTheme.mutedTextOf(context),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    bond.rank.nextHint,
                    style: TextStyle(
                      color: HubTheme.mutedTextOf(context),
                      fontSize: 12.5,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                const Text(
                  'Достижения',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(
                  'Локально на устройстве (Stage 3.7). Server bond sync — LIMIT.',
                  style: TextStyle(
                    color: HubTheme.mutedTextOf(context),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                if (bond == null || bond.badges.isEmpty)
                  const HubEmptyState(
                    title: 'Пока без значков',
                    subtitle: 'Ездите, пишите в чат и ведите расходы.',
                    icon: Icons.military_tech_outlined,
                  )
                else
                  for (final a in bond.badges)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: HubTheme.panelOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: HubTheme.hairlineOf(context),
                        ),
                        boxShadow: HubTheme.softShadowOf(context),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            a.unlocked
                                ? Icons.military_tech
                                : Icons.lock_outline,
                            color: a.unlocked
                                ? HubTheme.primary
                                : HubTheme.mutedTextOf(context),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.title,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: a.unlocked
                                        ? null
                                        : HubTheme.mutedTextOf(context),
                                  ),
                                ),
                                Text(
                                  a.description,
                                  style: TextStyle(
                                    color: HubTheme.mutedTextOf(context),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          );

    final constrained = HubContentWidth(child: body);

    if (widget.embedInParent) return constrained;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Достижения'),
      ),
      body: constrained,
    );
  }

  String _daysLabel(int days) {
    if (days <= 0) return 'сегодня';
    if (days == 1) return '1 день';
    if (days >= 2 && days <= 4) return '$days дня';
    return '$days дней';
  }

  String _fmtKm(int km) {
    final s = km.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return buf.toString().trim();
  }

  Widget _tile(IconData icon, String title, String value, String sub) {
    return Builder(
      builder: (context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HubTheme.panelOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HubTheme.hairlineOf(context)),
          boxShadow: HubTheme.softShadowOf(context),
        ),
        child: Row(
          children: [
            Icon(icon, color: HubTheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    sub,
                    style: TextStyle(
                      color: HubTheme.mutedTextOf(context),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: HubTheme.panelOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: HubTheme.hairlineOf(context)),
        boxShadow: HubTheme.softShadowOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: HubTheme.primary, size: 20),
          const Spacer(),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: HubTheme.mutedTextOf(context),
            ),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
