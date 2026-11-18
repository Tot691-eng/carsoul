import 'package:flutter/material.dart';

import '../widgets/tariff_change_sheet.dart';

/// Экран преимуществ подключения телематического трекера (апселл из Free).
class TrackerBenefitsScreen extends StatelessWidget {
  const TrackerBenefitsScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TrackerBenefitsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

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
        'Проактивные сообщения на основе телематики трекера.',
      ),
      (
        Icons.settings_remote_outlined,
        'Дистанционные сценарии',
        'Команды и расширенные функции — в рамках выбранного тарифа и оборудования.',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Возможности с трекером'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text(
            'Car Soul Free',
            style: theme.textTheme.labelLarge?.copyWith(
              color: cs.primary,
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
            'документы, сообщество «Мой гараж», подбор ОСАГО, рекомендации и новости. '
            'Данные основаны на сведениях, введённых пользователем, и при наличии '
            'разрешения — на геолокации смартфона.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.45,
              color: cs.onSurfaceVariant,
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
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          for (final b in benefits) ...[
            _BenefitTile(icon: b.$1, title: b.$2, body: b.$3),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => showTariffChangeSheet(context),
            child: const Text('Подключить трекер'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Продолжить в режиме ежедневника'),
          ),
        ],
      ),
    );
  }
}

class _BenefitTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _BenefitTile({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: cs.primary),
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
                      color: cs.onSurfaceVariant,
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
