import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../services/virtual_odometer_service.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import 'add_car_screen.dart';
import 'car_details_screen.dart';

/// Выбор автомобиля (как CarSelectionScreen в Android) + AddCar / CarDetails.
class CarsScreen extends StatelessWidget {
  const CarsScreen({super.key});

  Future<void> _openAdd(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AddCarScreen()),
    );
  }

  Future<void> _openDetails(
    BuildContext context,
    Map<String, dynamic> car,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CarDetailsScreen(car: car)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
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
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: HubTheme.primary,
        foregroundColor: Colors.white,
        onPressed: () => _openAdd(context),
        icon: const Icon(Icons.add),
        label: const Text('Добавить'),
      ),
      body: session.cars.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Пока нет автомобилей в аккаунте.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: HubTheme.mutedTextOf(context)),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: HubTheme.primary,
                      ),
                      onPressed: () => _openAdd(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Добавить автомобиль'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              itemCount: session.cars.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final car = session.cars[i];
                final selected = session.selectedCar?['id'] == car['id'] ||
                    '${session.selectedCar?['id']}' == '${car['id']}';
                final nick =
                    (car['nickname'] ?? car['name'] ?? 'Авто').toString();
                final brand = (car['brand'] ?? '').toString();
                final model = (car['model'] ?? '').toString();
                final plate = (car['license_plate'] ?? '').toString();
                final carIdRaw = car['id'];
                final carId = carIdRaw is int
                    ? carIdRaw
                    : int.tryParse('$carIdRaw') ?? 0;
                final mileageRaw =
                    car['current_mileage'] ?? car['mileage'] ?? 0;
                final fallback = mileageRaw is num
                    ? mileageRaw.round()
                    : int.tryParse('$mileageRaw') ?? 0;
                final subtitle = [
                  '$brand $model'.trim(),
                  if (plate.isNotEmpty) plate,
                ].where((e) => e.isNotEmpty).join(' · ');
                return Material(
                  color: HubTheme.panelOf(context),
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
                          FutureBuilder<String?>(
                            future: LocalStore.loadCarField(
                              car['id'],
                              'avatar_url',
                            ),
                            builder: (context, snap) {
                              final url = snap.data;
                              return CircleAvatar(
                                backgroundColor:
                                    HubTheme.primary.withValues(alpha: 0.12),
                                backgroundImage: (url != null && url.isNotEmpty)
                                    ? NetworkImage(url)
                                    : null,
                                child: (url == null || url.isEmpty)
                                    ? const Icon(
                                        Icons.directions_car,
                                        color: HubTheme.primary,
                                      )
                                    : null,
                              );
                            },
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
                                if (carId > 0)
                                  FutureBuilder<int>(
                                    future: VirtualOdometerService
                                        .getEffectiveMileage(
                                      carId: carId,
                                      fallbackBaseMileage: fallback,
                                    ),
                                    builder: (context, snap) {
                                      final km = snap.data;
                                      if (km == null) return const SizedBox();
                                      return Text(
                                        'Пробег: $km км',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: HubTheme.mutedTextOf(context),
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Данные автомобиля',
                            onPressed: () => _openDetails(context, car),
                            icon: const Icon(Icons.tune_rounded),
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
