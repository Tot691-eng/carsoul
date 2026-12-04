import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../models/route_difficulty.dart';
import '../services/garage_route_compose_flow.dart';
import '../services/gpx_service.dart';
import '../services/tracker_trip_library_sync.dart';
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
    final session = context.read<Session>();
    final idRaw = session.selectedCar?['id'];
    final carId = idRaw is int ? idRaw : int.tryParse('$idRaw') ?? 0;
    if (carId > 0) {
      try {
        await TrackerTripLibrarySync.sync(api: session.api, carId: carId);
      } catch (_) {}
    }
    final items = await LocalStore.loadRoutes(_carId);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final title = TextEditingController();
    var difficulty = RouteDifficulty.medium;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Новый маршрут'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Название'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<RouteDifficulty>(
                initialValue: difficulty,
                decoration: const InputDecoration(labelText: 'Сложность'),
                items: [
                  for (final d in RouteDifficulty.values)
                    DropdownMenuItem(value: d, child: Text(d.label)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setLocal(() => difficulty = v);
                },
              ),
            ],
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
      ),
    );
    if (ok != true || !mounted) return;
    final t = title.text.trim();
    if (t.isEmpty) return;
    _items.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'title': t,
      'meta': difficulty.label,
      'difficulty': difficulty.apiName,
      'is_library': true,
      'created_ms': DateTime.now().millisecondsSinceEpoch,
      'track': const <List<double>>[],
    });
    _items = SavedRoutesUtils.capKept(_items);
    setState(() {});
    await LocalStore.saveRoutes(_carId, _items);
  }

  Future<void> _importGpx() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['gpx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось прочитать GPX')),
      );
      return;
    }
    final parsed = GpxService.parseBytes(
      bytes,
      fallbackTitle: file.name.replaceAll(RegExp(r'\.gpx$', caseSensitive: false), ''),
    );
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('В GPX мало точек маршрута')),
      );
      return;
    }
    final item = SavedRoutesUtils.buildLibraryItem(
      title: parsed.title,
      track: parsed.points,
      difficulty: RouteDifficulty.medium,
    );
    setState(() {
      _items.insert(0, item);
      _items = SavedRoutesUtils.capKept(_items);
    });
    await LocalStore.saveRoutes(_carId, _items);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Импортирован: ${item['title']}')),
    );
  }

  Future<void> _editRoute(int index, Map<String, dynamic> r) async {
    final title = TextEditingController(text: '${r['title'] ?? ''}');
    final notes = TextEditingController(text: '${r['notes'] ?? ''}'.toString());
    var difficulty = RouteDifficulty.fromString(r['difficulty']?.toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Редактировать маршрут'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Название'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notes,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Заметки'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<RouteDifficulty>(
                initialValue: difficulty,
                decoration: const InputDecoration(labelText: 'Сложность'),
                items: [
                  for (final d in RouteDifficulty.values)
                    DropdownMenuItem(value: d, child: Text(d.label)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setLocal(() => difficulty = v);
                },
              ),
            ],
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
      ),
    );
    if (ok != true || !mounted) return;
    final t = title.text.trim();
    if (t.isEmpty) return;
    setState(() {
      _items[index] = {
        ...r,
        'title': t,
        'notes': notes.text.trim(),
        'difficulty': difficulty.apiName,
        'meta': difficulty.label,
      };
    });
    await LocalStore.saveRoutes(_carId, _items);
  }

  Future<void> _exportGpx(Map<String, dynamic> r) async {
    final track = SavedRoutesUtils.parseTrack(r['track']);
    if (track.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Нет трека для экспорта')),
      );
      return;
    }
    final xml = GpxService.buildXml(
      title: '${r['title'] ?? 'Маршрут'}',
      points: track,
    );
    await Clipboard.setData(ClipboardData(text: xml));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('GPX скопирован в буфер')),
    );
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
          IconButton(
            tooltip: 'Импорт GPX',
            onPressed: _importGpx,
            icon: const Icon(Icons.upload_file_outlined),
          ),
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
                    final track = SavedRoutesUtils.parseTrack(r['track']);
                    final trackLen = track.length;
                    final diff = RouteDifficulty.fromString(
                      r['difficulty']?.toString(),
                    );
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: HubTheme.panelOf(context),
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
                                  '${r['meta'] ?? diff.label}'
                                  '${trackLen >= 2 ? ' · $trackLen тчк' : ''}'
                                  ' · ${diff.label}',
                                  style: TextStyle(
                                    color: HubTheme.mutedTextOf(context),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Редактировать',
                            onPressed: () => _editRoute(i, r),
                            icon: Icon(
                              Icons.edit_outlined,
                              color: HubTheme.mutedTextOf(context),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _openOnMap(r),
                            child: const Text('На карте'),
                          ),
                          if (trackLen >= 2)
                            IconButton(
                              tooltip: 'В гараж',
                              onPressed: () async {
                                final session = context.read<Session>();
                                final idRaw = session.selectedCar?['id'];
                                final carId = idRaw is int
                                    ? idRaw
                                    : int.tryParse('$idRaw');
                                await GarageRouteComposeFlow.composeAndPublish(
                                  context: context,
                                  api: session.api,
                                  title: '${r['title'] ?? 'Маршрут'}',
                                  track: track,
                                  notes: r['notes']?.toString(),
                                  createdMs: (r['created_ms'] as num?)?.toInt(),
                                  carId: carId,
                                  difficulty: diff,
                                );
                              },
                              icon: const Icon(Icons.garage_outlined),
                            ),
                          IconButton(
                            tooltip: 'Экспорт GPX',
                            onPressed: () => _exportGpx(r),
                            icon: Icon(
                              Icons.copy_all_outlined,
                              color: HubTheme.mutedTextOf(context),
                            ),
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
