import 'package:flutter/material.dart';

import '../services/nearby_poi_service.dart';
import '../ui/hub_theme.dart';

/// Ближайшие пункты техосмотра в радиусе 10 км.
class NearestInspectionStationsScreen extends StatefulWidget {
  const NearestInspectionStationsScreen({super.key});

  @override
  State<NearestInspectionStationsScreen> createState() =>
      _NearestInspectionStationsScreenState();
}

class _NearestInspectionStationsScreenState
    extends State<NearestInspectionStationsScreen> {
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
        kind: NearbyPoiKind.inspection,
        radiusKm: 10,
        limit: 5,
      );
      if (!mounted) return;
      setState(() {
        _stations = list;
        _loading = false;
        _searched = true;
        if (list.isEmpty) {
          _error =
              'В радиусе 10 км пункты ТО не найдены. '
              'Используйте «Показать ближайшие пункты ТО» в навигаторе.';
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
    final ok = await NearbyPoiService.openExternalSearch('пункт техосмотра рядом');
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
        title: const Text('Техосмотр'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: cs.primary,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'До 5 ближайших пунктов техосмотра в радиусе 10 км. '
                  'Нажмите «Поиск», чтобы найти пункты рядом.',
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
                      'Нажмите «Поиск», чтобы показать ближайшие пункты ТО',
                      style: TextStyle(color: Colors.grey.shade600),
                      textAlign: TextAlign.center,
                    ),
                  )
                : _loading && _stations.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _stations.length,
                        itemBuilder: (context, index) {
                          final s = _stations[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: cs.primaryContainer,
                                child: Icon(
                                  Icons.fact_check_outlined,
                                  color: cs.primary,
                                ),
                              ),
                              title: Text(
                                s.name,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text('${s.address}\n${s.distanceLabel}'),
                              isThreeLine: true,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (s.phone != null)
                                    IconButton(
                                      icon: const Icon(Icons.phone_outlined),
                                      onPressed: () =>
                                          NearbyPoiService.callPhone(s.phone!),
                                    ),
                                  IconButton(
                                    tooltip: 'Маршрут',
                                    icon: const Icon(Icons.directions_outlined),
                                    onPressed: () =>
                                        NearbyPoiService.openInNavigator(
                                      lat: s.lat,
                                      lon: s.lon,
                                      name: s.name,
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () => NearbyPoiService.openInNavigator(
                                lat: s.lat,
                                lon: s.lon,
                                name: s.name,
                              ),
                            ),
                          );
                        },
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
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Показать ближайшие пункты ТО'),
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
