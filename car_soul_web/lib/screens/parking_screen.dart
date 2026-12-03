import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Заглушка оплаты парковки (как Android) — без fake payment API.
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
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.local_parking,
                size: 64,
                color: HubTheme.primary.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 24),
              const Text(
                'Оплата парковки',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'После интеграции с сервисом оплаты парковок здесь появятся '
                'место и время стоянки, а также возможность оплатить парковку. '
                'Пока расходы можно записывать вручную в Экономике.',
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
