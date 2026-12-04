import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';
import '../widgets/tariff_change_sheet.dart';
import 'app_settings_screen.dart';

/// Экран преимуществ телематического трекера (апселл Free → tracker).
/// Паритет Android: CTA оплаты + TariffChangeSheet заявка менеджеру.
class TrackerBenefitsScreen extends StatelessWidget {
  const TrackerBenefitsScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TrackerBenefitsScreen()),
    );
  }

  Future<void> _openSubscription(BuildContext context) async {
    // Закрываем экран преимуществ и открываем настройки (секция Подписка сверху).
    Navigator.of(context).pop();
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AppSettingsScreen()),
    );
  }

  Future<void> _openTariffSheet(BuildContext context) async {
    await showTariffChangeSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = HubTheme.mutedTextOf(context);

    final benefits = <(IconData, String, String)>[
      (
        Icons.location_on_outlined,
        'Местоположение автомобиля',
        'Отображение положения машины, даже если смартфон находится не в автомобиле.',
      ),
      (
        Icons.speed_outlined,
        'Автоматический пробег',
        'Корректный учёт пробега для обслуживания без ручного ввода одометра.',
      ),
      (
        Icons.battery_charging_full_outlined,
        'Контроль питания',
        'Информирование о напряжении бортовой сети и связанных рисках.',
      ),
      (
        Icons.notifications_active_outlined,
        'Оповещения по состоянию',
        'Проактивные сообщения на основе телематики трекера. '
            'Push в браузере — BLOCKED без WebPush (Stage 3.6.10).',
      ),
      (
        Icons.settings_remote_outlined,
        'Дистанционные сценарии',
        'Команды и расширенные функции — в рамках выбранного тарифа и оборудования.',
      ),
    ];

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Возможности с трекером'),
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text(
            'Car Soul Free',
            style: theme.textTheme.labelLarge?.copyWith(
              color: HubTheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Ежедневник автомобиля без трекера',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'В бесплатном режиме доступны учёт расходов и обслуживания, '
            'документы, сообщество «Мой гараж», подбор ОСАГО, рекомендации. '
            'Данные основаны на сведениях, введённых пользователем, и при наличии '
            'разрешения — на геолокации браузера (BROWSER_LIMIT vs phone GPS).',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.45,
              color: muted,
            ),
          ),
          const SizedBox(height: 22),
          Text(
            'После подключения трекера',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'История ежедневника, документы и профиль сохраняются. '
            'Дополнительно открывается телематика автомобиля.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.4,
              color: muted,
            ),
          ),
          const SizedBox(height: 16),
          for (final b in benefits) ...[
            _BenefitTile(icon: b.$1, title: b.$2, body: b.$3),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => _openSubscription(context),
            style: FilledButton.styleFrom(
              backgroundColor: HubTheme.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: const Text('Подключить трекер'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => _openTariffSheet(context),
            child: const Text('Сменить тариф'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Продолжить в режиме ежедневника'),
          ),
          const SizedBox(height: 12),
          Text(
            '«Сменить тариф» — заявка менеджеру (support). '
            'Оплата — Настройки → Подписка (YooKassa /billing).',
            style: TextStyle(fontSize: 12, color: muted, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _BenefitTile extends StatelessWidget {
  const _BenefitTile({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: HubTheme.panelOf(context),
        border: Border.all(color: HubTheme.hairlineOf(context)),
        borderRadius: BorderRadius.circular(12),
        boxShadow: HubTheme.softShadowOf(context),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: HubTheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: TextStyle(
                      height: 1.35,
                      color: muted,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Хелпер: Free-тариф по полям `/auth/me`.
bool isFreeTierMe(Map<String, dynamic>? me) {
  if (me == null) return true;
  final status =
      (me['subscription_status'] ?? me['status'] ?? '').toString().trim();
  final tariff =
      (me['tariff_name'] ?? me['subscription_tariff_name'] ?? '').toString();
  final key = (me['tariff_key'] ?? '').toString();
  return status == 'free' ||
      key == 'free' ||
      tariff.toLowerCase().contains('free');
}

/// Открыть benefits, если пользователь на Free; иначе false.
Future<bool> openTrackerBenefitsIfFree(BuildContext context) async {
  final me = context.read<Session>().me;
  if (!isFreeTierMe(me)) return false;
  await TrackerBenefitsScreen.open(context);
  return true;
}
