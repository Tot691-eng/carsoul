import 'package:flutter/material.dart';

import '../services/nearby_poi_service.dart';
import '../ui/hub_theme.dart';

/// Ближайшие АЗС в радиусе 15 км (OSM Overpass / Nominatim).
class EconomyFuelDealsScreen extends StatefulWidget {
  const EconomyFuelDealsScreen({super.key, required this.car});

  final Map<String, dynamic> car;

  @override
  State<EconomyFuelDealsScreen> createState() => _EconomyFuelDealsScreenState();
}

class _EconomyFuelDealsScreenState extends State<EconomyFuelDealsScreen> {
  List<NearbyPoi> _stations = const [];
  bool _loading = false;
  bool _searched = false;
  String? _error;

  String get _nickname {
    final nick =
        (widget.car['nickname'] ?? widget.car['name'] ?? '').toString().trim();
    if (nick.isNotEmpty) return nick;
    final brand = (widget.car['brand'] ?? '').toString().trim();
    final model = (widget.car['model'] ?? '').toString().trim();
    final joined = ('$brand $model').trim();
    return joined.isEmpty ? 'авто' : joined;
  }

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
              'В радиусе 15 км АЗС не найдены. Откройте поиск в картах.';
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

  Future<void> _openMapsSearch() async {
    final ok = await NearbyPoiService.openExternalSearch('АЗС рядом');
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть карты')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Заправки'),
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Рядом с $_nickname: до 5 АЗС в радиусе 15 км. '
                  'Нажмите «Поиск», чтобы найти заправки рядом. '
                  'Сравнение цен с сервера пока не подключено.',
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
                    backgroundColor: HubTheme.primary,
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
              child: Text(
                _error!,
                style: TextStyle(color: Colors.orange.shade900),
              ),
            ),
          Expanded(
            child: !_searched && !_loading
                ? Center(
                    child: Text(
                      'Нажмите «Поиск», чтобы показать ближайшие АЗС',
                      style: TextStyle(color: HubTheme.mutedTextOf(context)),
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
                                  : HubTheme.panelOf(context),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: isFirst
                                      ? HubTheme.primary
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
                  onPressed: _openMapsSearch,
                  icon: const Icon(Icons.local_gas_station_outlined),
                  label: const Text('Ближайшие АЗС в картах'),
                  style: FilledButton.styleFrom(
                    backgroundColor: HubTheme.primary,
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
