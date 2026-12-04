import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ui/hub_theme.dart';
import 'economy_screen.dart';

/// Платные дороги: без payment API, с записью расхода и картами.
class TollRoadsScreen extends StatelessWidget {
  const TollRoadsScreen({super.key});

  Future<void> _openMaps() async {
    final uri = Uri.parse(
      'https://yandex.ru/maps/?text=${Uri.encodeComponent('платные дороги')}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Платные дороги'),
        backgroundColor: HubTheme.pageOf(context),
        foregroundColor: HubTheme.primary,
        surfaceTintColor: Colors.transparent,
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.toll,
              size: 56,
              color: HubTheme.primary.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 20),
            const Text(
              'Платные дороги',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'Интеграции с операторами платных дорог нет. '
              'Запишите трату в Экономике или откройте карты снаружи.',
              style: TextStyle(
                fontSize: 14,
                color: HubTheme.mutedTextOf(context),
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const EconomyScreen()),
                );
              },
              icon: const Icon(Icons.edit_note_outlined),
              label: const Text('Записать расход «дороги»'),
              style: FilledButton.styleFrom(
                backgroundColor: HubTheme.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _openMaps,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Открыть в картах'),
            ),
          ],
        ),
      ),
    );
  }
}
