import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/virtual_odometer_service.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import 'our_path_screen.dart';

class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key, this.embedInParent = false});

  final bool embedInParent;

  Future<void> _openOurPath(BuildContext context) async {
    final session = context.read<Session>();
    final car = session.selectedCar;
    final idRaw = car?['id'];
    final id = idRaw is int ? idRaw : int.tryParse('$idRaw') ?? 0;
    var days = 0;
    final created = DateTime.tryParse('${car?['created_at'] ?? ''}');
    if (created != null) {
      days = DateTime.now().difference(created).inDays.clamp(0, 100000);
    }
    var km = 0;
    if (id > 0) {
      final mileageRaw = car?['mileage'] ?? car?['odometer_km'] ?? 0;
      final fallback =
          mileageRaw is num ? mileageRaw.round() : int.tryParse('$mileageRaw') ?? 0;
      km = await VirtualOdometerService.getEffectiveMileage(
        carId: id,
        fallbackBaseMileage: fallback,
      );
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OurPathScreen(daysTogether: days, kmTogether: km),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final nick = session.carTitle;
    final brand = session.selectedCar?['brand']?.toString() ?? '';
    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Center(
          child: Image.asset(
            'assets/mood/mood_calm.png',
            height: 150,
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          brand.isEmpty ? nick : '$nick • $brand',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        const SizedBox(height: 4),
        Text(
          'Мне спокойно',
          textAlign: TextAlign.center,
          style: TextStyle(color: HubTheme.mutedTextOf(context)),
        ),
        const SizedBox(height: 14),
        InkWell(
          onTap: () => _openOurPath(context),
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
          '—',
          'Счётчики связи подтянутся с сервера (как Android bond)',
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.45,
          children: const [
            _Stat(Icons.favorite_border, 'Вместе', 'нет данных'),
            _Stat(Icons.route_outlined, 'Путь вместе', 'нет данных'),
            _Stat(Icons.emoji_events_outlined, 'Ранг', 'нет данных'),
            _Stat(Icons.military_tech_outlined, 'Значки', 'нет данных'),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'Достижения',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 8),
        for (final a in const [
          ('Первая поездка', 'Запиши маршрут на карте'),
          ('Сервисный журнал', 'Отметь замену в Сервисе'),
          ('Экономист', 'Добавь 3 расхода'),
          ('Память', 'Подтверди факт в Информации'),
        ])
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: HubTheme.hairlineOf(context)),
              boxShadow: HubTheme.softShadow,
            ),
            child: Row(
              children: [
                const Icon(Icons.lock_outline, color: HubTheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.$1,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        a.$2,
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
    );

    if (embedInParent) return body;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Достижения'),
      ),
      body: body,
    );
  }

  Widget _tile(IconData icon, String title, String value, String sub) {
    return Builder(
      builder: (context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HubTheme.hairlineOf(context)),
          boxShadow: HubTheme.softShadow,
        ),
        child: Row(
          children: [
            Icon(icon, color: HubTheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(sub,
                      style: TextStyle(
                        color: HubTheme.mutedTextOf(context),
                        fontSize: 12.5,
                      )),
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: HubTheme.hairlineOf(context)),
        boxShadow: HubTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: HubTheme.primary, size: 20),
          const Spacer(),
          Text(label,
              style: TextStyle(
                fontSize: 12,
                color: HubTheme.mutedTextOf(context),
              )),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
