import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';

/// Выбор автомобиля (как CarSelectionScreen в Android).
class CarsScreen extends StatelessWidget {
  const CarsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Мои автомобили',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: () async {
              try {
                await session.refreshCars();
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$e')),
                );
              }
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: session.cars.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Пока нет автомобилей в аккаунте.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: HubTheme.mutedTextOf(context)),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              itemCount: session.cars.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final car = session.cars[i];
                final selected = session.selectedCar?['id'] == car['id'];
                final nick =
                    (car['nickname'] ?? car['name'] ?? 'Авто').toString();
                final brand = (car['brand'] ?? '').toString();
                final model = (car['model'] ?? '').toString();
                final plate = (car['license_plate'] ?? '').toString();
                final subtitle = [
                  '$brand $model'.trim(),
                  if (plate.isNotEmpty) plate,
                ].where((e) => e.isNotEmpty).join(' · ');
                return Material(
                  color: Colors.white,
                  borderRadius: HubTheme.panelRadius,
                  child: InkWell(
                    borderRadius: HubTheme.panelRadius,
                    onTap: () async {
                      await session.selectCar(car);
                      if (context.mounted) Navigator.of(context).maybePop();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: HubTheme.panelRadius,
                        border: Border.all(
                          color: selected
                              ? HubTheme.primary
                              : HubTheme.hairlineOf(context),
                          width: selected ? 2 : 1,
                        ),
                        boxShadow: HubTheme.softShadow,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor:
                                HubTheme.primary.withValues(alpha: 0.12),
                            child: const Icon(
                              Icons.directions_car,
                              color: HubTheme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nick,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                if (subtitle.isNotEmpty)
                                  Text(
                                    subtitle,
                                    style: TextStyle(
                                      color: HubTheme.mutedTextOf(context),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (selected)
                            const Icon(
                              Icons.check_circle,
                              color: HubTheme.primary,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
