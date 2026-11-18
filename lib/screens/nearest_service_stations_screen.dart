import 'package:flutter/material.dart';

import '../services/nearby_poi_service.dart';
import '../ui/hub_theme.dart';

/// Ближайшие автосервисы (СТО) в радиусе 10 км.
class NearestServiceStationsScreen extends StatefulWidget {
  final VoidCallback? onShowOnMap;

  const NearestServiceStationsScreen({super.key, this.onShowOnMap});

  @override
  State<NearestServiceStationsScreen> createState() =>
      _NearestServiceStationsScreenState();
}

class _NearestServiceStationsScreenState
    extends State<NearestServiceStationsScreen> {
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
        kind: NearbyPoiKind.serviceStation,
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
              'В радиусе 10 км СТО не найдены. Попробуйте «Показать ближайшие СТО» в навигаторе.';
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
    final ok = await NearbyPoiService.openExternalSearch('СТО рядом');
    if (!ok && mounted) {
      widget.onShowOnMap?.call();
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ближайшие СТО'),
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
                  'До 5 ближайших автосервисов в радиусе 10 км. '
                  'Нажмите «Поиск», чтобы найти СТО рядом.',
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
                      'Нажмите «Поиск», чтобы показать ближайшие СТО',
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
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              leading: CircleAvatar(
                                backgroundColor:
                                    cs.primary.withValues(alpha: 0.2),
                                child: Icon(Icons.build_circle, color: cs.primary),
                              ),
                              title: Text(
                                s.name,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text(s.address),
                                  Text(
                                    s.distanceLabel,
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 12,
                                    ),
                                  ),
                                  if (s.phone != null) ...[
                                    const SizedBox(height: 4),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton.icon(
                                        onPressed: () =>
                                            NearbyPoiService.callPhone(s.phone!),
                                        icon: const Icon(Icons.phone, size: 16),
                                        label: Text(
                                          s.phone!,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              trailing: FilledButton(
                                onPressed: () async {
                                  final ok =
                                      await NearbyPoiService.openInNavigator(
                                    lat: s.lat,
                                    lon: s.lon,
                                    name: s.name,
                                  );
                                  if (!ok && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Не удалось открыть навигатор',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: cs.primary,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Маршрут'),
                              ),
                            ),
                          );
                        },
                      ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _openNavigatorSearch,
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Показать ближайшие СТО'),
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
