import 'package:flutter/material.dart';

import '../models/car.dart';
import '../services/nearby_poi_service.dart';
import '../ui/hub_theme.dart';

/// Ближайшие АЗС в радиусе 15 км.
class EconomyFuelDealsScreen extends StatefulWidget {
  final Car car;

  const EconomyFuelDealsScreen({super.key, required this.car});

  @override
  State<EconomyFuelDealsScreen> createState() => _EconomyFuelDealsScreenState();
}

class _EconomyFuelDealsScreenState extends State<EconomyFuelDealsScreen> {
  List<NearbyPoi> _stations = const [];
  bool _loading = false;
  bool _searched = false;
  String? _error;

  Future<void> _search() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await NearbyPoiService.search(
        kind: NearbyPoiKind.fuel,
        radiusKm: 15,
        limit: 5,
      );
      if (!mounted) return;
      setState(() {
        _stations = list;
        _loading = false;
        _searched = true;
        if (list.isEmpty) {
          _error =
              'В радиусе 15 км АЗС не найдены. Откройте поиск в навигаторе.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _searched = true;
        _stations = const [];
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openNavigatorSearch() async {
    final ok = await NearbyPoiService.openExternalSearch('АЗС рядом');
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось открыть Яндекс Навигатор/Карты'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Заправки'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Рядом с ${widget.car.nickname}: до 5 АЗС в радиусе 15 км. '
                  'Нажмите «Поиск», чтобы найти заправки рядом.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: HubTheme.mutedTextOf(context),
                      ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading ? null : _search,
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.search),
                  label: Text(_loading ? 'Ищем…' : 'Поиск'),
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null && _stations.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!, style: TextStyle(color: Colors.orange.shade900)),
            ),
          Expanded(
            child: !_searched && !_loading
                ? Center(
                    child: Text(
                      'Нажмите «Поиск», чтобы показать ближайшие АЗС',
                      style: TextStyle(color: Colors.grey.shade600),
                      textAlign: TextAlign.center,
                    ),
                  )
                : _loading && _stations.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          ..._stations.asMap().entries.map((e) {
                            final s = e.value;
                            final isFirst = e.key == 0;
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              color: isFirst
                                  ? cs.primaryContainer.withValues(alpha: 0.45)
                                  : null,
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: isFirst
                                      ? cs.primary
                                      : Colors.grey.shade300,
                                  foregroundColor: isFirst
                                      ? Colors.white
                                      : Colors.black87,
                                  child: Text('${e.key + 1}'),
                                ),
                                title: Text(
                                  s.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle:
                                    Text('${s.address}\n${s.distanceLabel}'),
                                isThreeLine: true,
                                trailing: IconButton(
                                  tooltip: 'Маршрут',
                                  icon: const Icon(Icons.directions_outlined),
                                  onPressed: () =>
                                      NearbyPoiService.openInNavigator(
                                    lat: s.lat,
                                    lon: s.lon,
                                    name: s.name,
                                  ),
                                ),
                                onTap: () => NearbyPoiService.openInNavigator(
                                  lat: s.lat,
                                  lon: s.lon,
                                  name: s.name,
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _openNavigatorSearch,
                  icon: const Icon(Icons.local_gas_station_outlined),
                  label: const Text('Ближайшие АЗС'),
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
