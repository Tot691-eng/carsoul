import 'package:flutter/material.dart';
import '../ui/hub_theme.dart';

/// Расходы на платные дороги — заглушка под интеграцию.
class TollRoadsScreen extends StatelessWidget {
  const TollRoadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Платные дороги'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.toll, size: 64, color: Theme.of(context).colorScheme.primary.withOpacity(0.6)),
              const SizedBox(height: 24),
              const Text(
                'Платные дороги',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Расходы на платные участки дорог появятся после интеграции с соответствующими сервисами.',
                style: TextStyle(fontSize: 14, color: HubTheme.mutedTextOf(context)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
