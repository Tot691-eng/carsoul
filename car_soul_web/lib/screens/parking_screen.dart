import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';
import 'economy_screen.dart';
import 'nearest_parking_screen.dart';

/// Парковка: без payment API (как Android), но с actionable CTA.
class ParkingScreen extends StatelessWidget {
  const ParkingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Парковка'),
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
              Icons.local_parking,
              size: 56,
              color: HubTheme.primary.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 20),
            const Text(
              'Парковка рядом',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'Оплата парковки в приложении пока недоступна (нет платёжного API). '
              'Можно найти места рядом (OSM) или записать расход вручную.',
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
                  MaterialPageRoute(
                    builder: (_) => const NearestParkingScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.map_outlined),
              label: const Text('Ближайшие парковки'),
              style: FilledButton.styleFrom(
                backgroundColor: HubTheme.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const EconomyScreen()),
                );
              },
              icon: const Icon(Icons.edit_note_outlined),
              label: const Text('Записать расход «парковка»'),
            ),
          ],
        ),
      ),
    );
  }
}
