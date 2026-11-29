import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/geo_point.dart';
import '../models/route_difficulty.dart';
import '../models/saved_route.dart';
import '../services/garage_route_compose_flow.dart';
import '../services/gpx_service.dart';
import '../services/saved_routes_store.dart';
import '../services/api_service.dart';
import '../ui/hub_theme.dart';

/// Сохранение маршрута локально, экспорт GPX, публикация в «Мой гараж».
Future<SavedRoute?> showSaveRouteSheet({
  required BuildContext context,
  required List<GeoPoint> track,
  List<int> timesMs = const [],
  double? distanceKm,
  String suggestedTitle = 'Маршрут',
  int? userId,
  ApiService? api,
  int? carId,
  SavedRoute? existing,
  bool allowGaragePublish = true,
  bool useRootNavigator = false,
}) {
  return showModalBottomSheet<SavedRoute>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    builder: (ctx) {
      return _SaveRouteSheetBody(
        track: track,
        timesMs: timesMs,
        distanceKm: distanceKm ?? GpxService.trackLengthKm(track),
        suggestedTitle: suggestedTitle,
        userId: userId,
        api: api,
        carId: carId,
        existing: existing,
        allowGaragePublish: allowGaragePublish,
      );
    },
  );
}

class _SaveRouteSheetBody extends StatefulWidget {
  const _SaveRouteSheetBody({
    required this.track,
    required this.timesMs,
    required this.distanceKm,
    required this.suggestedTitle,
    this.userId,
    this.api,
    this.carId,
    this.existing,
    this.allowGaragePublish = true,
  });

  final List<GeoPoint> track;
  final List<int> timesMs;
  final double distanceKm;
  final String suggestedTitle;
  final int? userId;
  final ApiService? api;
  final int? carId;
  final SavedRoute? existing;
  final bool allowGaragePublish;

  @override
  State<_SaveRouteSheetBody> createState() => _SaveRouteSheetBodyState();
}

class _SaveRouteSheetBodyState extends State<_SaveRouteSheetBody> {
  late final TextEditingController _title;
  late final TextEditingController _notes;
  RouteDifficulty _difficulty = RouteDifficulty.medium;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(
      text: widget.existing?.title ?? widget.suggestedTitle,
    );
    _notes = TextEditingController(text: widget.existing?.notes ?? '');
    if (widget.existing != null) {
      _difficulty = widget.existing!.difficulty;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _saveLocal() async {
    if (widget.track.length < 2) return;
    setState(() => _busy = true);
    try {
      SavedRoute route;
      if (widget.existing != null && widget.existing!.isLibraryRoute) {
        route = widget.existing!.copyWith(
          title: _title.text.trim().isEmpty ? 'Маршрут' : _title.text.trim(),
          distanceKm: widget.distanceKm,
          difficulty: _difficulty,
          notes: _notes.text.trim(),
          track: widget.track,
          trackTimesMs: widget.timesMs,
          isLibraryRoute: true,
        );
        await SavedRoutesStore.update(route, userId: widget.userId);
      } else {
        // Из поездки — копия в библиотеку; саму поездку не трогаем.
        route = await SavedRoutesStore.insert(
          userId: widget.userId,
          draft: SavedRoute(
            id: 0,
            title: _title.text.trim().isEmpty ? 'Маршрут' : _title.text.trim(),
            distanceKm: widget.distanceKm,
            difficulty: _difficulty,
            notes: _notes.text.trim(),
            track: widget.track,
            trackTimesMs: widget.timesMs,
            isLibraryRoute: true,
          ),
        );
      }
      if (!mounted) return;
      Navigator.pop(context, route);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Маршрут сохранён')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportGpx() async {
    final file = await GpxService.writeTempFile(
      title: _title.text.trim().isEmpty ? 'Маршрут' : _title.text.trim(),
      points: widget.track,
      notes: _notes.text.trim(),
      timesMs: widget.timesMs.isNotEmpty ? widget.timesMs : null,
    );
    await Share.shareXFiles([XFile(file.path)], text: 'Маршрут CarSoul');
  }

  Future<void> _shareGarage() async {
    final api = widget.api;
    if (api == null || widget.track.length < 2) return;
    final route = SavedRoute(
      id: 0,
      title: _title.text.trim().isEmpty ? 'Маршрут' : _title.text.trim(),
      distanceKm: widget.distanceKm,
      difficulty: _difficulty,
      notes: _notes.text.trim(),
      track: widget.track,
      trackTimesMs: widget.timesMs,
    );
    final host = context;
    Navigator.pop(host);
    if (!host.mounted) return;
    await composeAndPublishRouteToGarage(
      context: host,
      api: api,
      route: route,
      carId: widget.carId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final km = widget.distanceKm.toStringAsFixed(1);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: 16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Сохранить маршрут',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: HubTheme.textOf(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$km км · ${widget.track.length} точек',
            style: TextStyle(color: HubTheme.mutedTextOf(context)),
          ),
          if (!widget.allowGaragePublish) ...[
            const SizedBox(height: 4),
            Text(
              'Только на этом телефоне. На сервер — если позже отправите маршрут в «Мой гараж» из списка маршрутов.',
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                color: HubTheme.mutedTextOf(context),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Название',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Заметки',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<RouteDifficulty>(
            value: _difficulty,
            decoration: const InputDecoration(
              labelText: 'Сложность',
              border: OutlineInputBorder(),
            ),
            items: RouteDifficulty.values
                .map(
                  (d) => DropdownMenuItem(value: d, child: Text(d.label)),
                )
                .toList(),
            onChanged: _busy ? null : (v) => setState(() => _difficulty = v ?? _difficulty),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _saveLocal,
            child: const Text('Сохранить в маршруты'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _exportGpx,
            icon: const Icon(Icons.ios_share_outlined),
            label: const Text('Экспорт GPX'),
          ),
          if (widget.api != null && widget.allowGaragePublish) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _shareGarage,
              icon: const Icon(Icons.garage_outlined),
              label: const Text('В «Мой гараж»'),
            ),
          ],
        ],
      ),
    );
  }
}
