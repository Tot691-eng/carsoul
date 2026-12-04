import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/nearby_poi_service.dart';
import '../ui/hub_theme.dart';

/// Ближайшие пункты техосмотра в радиусе 10 км — паритет Android.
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
              'В радиусе 10 км пункты ТО не найдены. Откройте поиск в картах.';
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
    final ok =
        await NearbyPoiService.openExternalSearch('пункт техосмотра рядом');
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть карты')),
      );
    }
  }

  Future<void> _call(String? phone) async {
    final p = (phone ?? '').trim();
    if (p.isEmpty) return;
    final uri = Uri.parse('tel:${p.replaceAll(RegExp(r'[^\d+]'), '')}');
    if (!await launchUrl(uri)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось набрать номер')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Пункты техосмотра'),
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
                  'До 5 пунктов техосмотра в радиусе 10 км (OSM). '
                  'Геолокация браузера — BROWSER_LIMIT без GPS. '
                  'Запись на ТО онлайн не подключена.',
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
                      'Нажмите «Поиск», чтобы показать пункты ТО рядом',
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
                            final phone = (s.phone ?? '').trim();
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
                                subtitle: Text(
                                  '${s.address}\n${s.distanceLabel}'
                                  '${phone.isEmpty ? '' : '\n$phone'}',
                                ),
                                isThreeLine: true,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (phone.isNotEmpty)
                                      IconButton(
                                        tooltip: 'Позвонить',
                                        icon: const Icon(Icons.phone_outlined),
                                        onPressed: () => _call(phone),
                                      ),
                                    IconButton(
                                      tooltip: 'Маршрут',
                                      icon: const Icon(
                                        Icons.directions_outlined,
                                      ),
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
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Пункты ТО в картах'),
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
