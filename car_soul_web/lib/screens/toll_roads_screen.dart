import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Заглушка платных дорог (как Android) — без fake payment API.
class TollRoadsScreen extends StatelessWidget {
  const TollRoadsScreen({super.key});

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
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.toll,
                size: 64,
                color: HubTheme.primary.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 24),
              const Text(
                'Платные дороги',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Расходы на платные участки дорог появятся после интеграции '
                'с соответствующими сервисами. Пока можно записывать траты '
                'вручную в категории «Платные дороги».',
                style: TextStyle(
                  fontSize: 14,
                  color: HubTheme.mutedTextOf(context),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
