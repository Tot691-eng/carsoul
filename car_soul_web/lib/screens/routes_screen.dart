import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../utils/saved_routes_utils.dart';
import 'map_screen.dart';

class RoutesScreen extends StatefulWidget {
  const RoutesScreen({super.key});

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  Object? get _carId => context.read<Session>().selectedCar?['id'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await LocalStore.loadRoutes(_carId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final title = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новый маршрут'),
        content: TextField(
          controller: title,
          decoration: const InputDecoration(labelText: 'Название'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final t = title.text.trim();
    if (t.isEmpty) return;
    _items.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'title': t,
      'meta': 'библиотека',
      'is_library': true,
      'created_ms': DateTime.now().millisecondsSinceEpoch,
      'track': const <List<double>>[],
    });
    _items = SavedRoutesUtils.capKept(_items);
    setState(() {});
    await LocalStore.saveRoutes(_carId, _items);
  }

  void _openOnMap(Map<String, dynamic> r) {
    final parsed = SavedRoutesUtils.parseTrack(r['track']);
    if (parsed.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('У маршрута нет трека — сохраните путь с карты'),
        ),
      );
      return;
    }
    final pts = [for (final p in parsed) LatLng(p.lat, p.lon)];
    final title = '${r['title'] ?? 'Маршрут'}';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MapScreen(
          initialTrack: pts,
          trackLabel: title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Маршруты'),
        actions: [
          IconButton(onPressed: _add, icon: const Icon(Icons.add)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Пока нет сохранённых маршрутов.\nДобавь через «+» или сохрани с карты.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: HubTheme.mutedTextOf(context)),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final r = _items[i];
                    final trackLen =
                        SavedRoutesUtils.parseTrack(r['track']).length;
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border:
                            Border.all(color: HubTheme.hairlineOf(context)),
                        boxShadow: HubTheme.softShadow,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.signpost_outlined,
                              color: HubTheme.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r['title']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  '${r['meta'] ?? ''}'
                                  '${trackLen >= 2 ? ' · $trackLen тчк' : ''}',
                                  style: TextStyle(
                                    color: HubTheme.mutedTextOf(context),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _openOnMap(r),
                            child: const Text('На карте'),
                          ),
                          IconButton(
                            onPressed: () async {
                              setState(() => _items.removeAt(i));
                              await LocalStore.saveRoutes(_carId, _items);
                            },
                            icon: Icon(
                              Icons.delete_outline,
                              color: HubTheme.mutedTextOf(context),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
