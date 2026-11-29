import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../main.dart' show rootNavigatorKey;
import '../models/geo_point.dart';
import '../models/route_difficulty.dart';
import '../models/saved_route.dart';
import '../providers/auth_provider.dart';
import '../services/garage_route_compose_flow.dart';
import '../services/gpx_service.dart';
import '../services/saved_routes_store.dart';
import '../ui/hub_theme.dart';
import 'save_route_sheet.dart';
import 'package:provider/provider.dart';

typedef ShowSavedRouteOnMap = Future<void> Function(SavedRoute route);

Future<void> showRoutesMenuSheet(
  BuildContext context, {
  bool useRootNavigator = false,
  ShowSavedRouteOnMap? onShowRouteOnMap,
}) async {
  final hostContext = context;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    builder: (ctx) => _RoutesMenuBody(
      hostContext: hostContext,
      onShowRouteOnMap: onShowRouteOnMap,
    ),
  );
}

/// Импорт GPX с экрана карты (контекст карты, не bottom sheet).
Future<void> importGpxRouteFromMap(BuildContext hostContext) async {
  if (!hostContext.mounted) return;
  final auth = Provider.of<AuthProvider>(hostContext, listen: false);
  await _pickAndSaveGpxRoute(
    hostContext: hostContext,
    userId: auth.userId,
    api: auth.apiService,
    reopenRoutesMenu: true,
    onShowRouteOnMap: null,
  );
}

class _RoutesMenuBody extends StatefulWidget {
  const _RoutesMenuBody({
    required this.hostContext,
    this.onShowRouteOnMap,
  });

  /// Контекст экрана карты — остаётся после закрытия sheet.
  final BuildContext hostContext;
  final ShowSavedRouteOnMap? onShowRouteOnMap;

  @override
  State<_RoutesMenuBody> createState() => _RoutesMenuBodyState();
}

class _RoutesMenuBodyState extends State<_RoutesMenuBody> {
  List<SavedRoute> _routes = const [];
  bool _loading = true;
  bool _importBusy = false;

  int? get _userId => Provider.of<AuthProvider>(context, listen: false).userId;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isDemoAccount) {
      await SavedRoutesStore.ensureDemoSamples(userId: auth.userId);
    }
    final list = await SavedRoutesStore.loadLibrary(userId: _userId);
    if (!mounted) return;
    setState(() {
      _routes = list;
      _loading = false;
    });
  }

  Future<void> _importGpx() async {
    if (_importBusy) return;
    final host = widget.hostContext;
    final userId = _userId;
    final api = Provider.of<AuthProvider>(host, listen: false).apiService;
    setState(() => _importBusy = true);
    Navigator.of(context).pop();
    await Future<void>.delayed(const Duration(milliseconds: 320));
    try {
      await _pickAndSaveGpxRoute(
        hostContext: host,
        userId: userId,
        api: api,
        reopenRoutesMenu: true,
        onShowRouteOnMap: widget.onShowRouteOnMap,
      );
    } finally {
      // Sheet уже закрыт.
    }
  }

  Future<void> _showRouteOnMap(SavedRoute route) async {
    final show = widget.onShowRouteOnMap;
    if (show == null) {
      _routesUserNotice(
        widget.hostContext,
        title: 'Карта',
        message: 'Откройте маршруты с вкладки «Карта», чтобы показать линию на карте.',
      );
      return;
    }
    Navigator.of(context).pop();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await show(route);
  }

  Future<void> _exportRoute(SavedRoute route) async {
    final file = await GpxService.writeTempFile(
      title: route.title,
      points: route.track,
      notes: route.notes,
      timesMs: route.trackTimesMs.isNotEmpty ? route.trackTimesMs : null,
    );
    await Share.shareXFiles([XFile(file.path)], text: route.title);
  }

  Future<void> _deleteRoute(SavedRoute route) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить маршрут?'),
        content: Text(route.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return;
    await SavedRoutesStore.delete(route.id, userId: _userId);
    await _reload();
  }

  Future<void> _editRoute(SavedRoute route) async {
    await showSaveRouteSheet(
      context: context,
      track: route.track,
      timesMs: route.trackTimesMs,
      distanceKm: route.distanceKm,
      suggestedTitle: route.title,
      userId: _userId,
      existing: route,
      api: Provider.of<AuthProvider>(context, listen: false).apiService,
    );
    await _reload();
  }

  Future<void> _garageShare(SavedRoute route) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    await composeAndPublishRouteToGarage(
      context: context,
      api: auth.apiService,
      route: route,
      carId: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height * 0.72;
    return SizedBox(
      height: h,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Маршруты',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _importBusy ? null : () => unawaited(_importGpx()),
                  icon: _importBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file_outlined, size: 20),
                  label: const Text('GPX'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _routes.isEmpty
                    ? Center(
                        child: Text(
                          'Пока нет сохранённых маршрутов.\nИмпортируйте GPX или сохраните трек с карты.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: HubTheme.mutedTextOf(context)),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                        itemCount: _routes.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, i) {
                          final r = _routes[i];
                          return Material(
                            color: HubTheme.pageOf(context),
                            borderRadius: BorderRadius.circular(14),
                            child: ListTile(
                              leading: const Icon(Icons.map_outlined),
                              title: Text(
                                r.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${r.distanceKm.toStringAsFixed(1)} км · ${r.difficulty.label}',
                              ),
                              onTap: widget.onShowRouteOnMap != null
                                  ? () => unawaited(_showRouteOnMap(r))
                                  : null,
                              trailing: PopupMenuButton<String>(
                                onSelected: (v) async {
                                  switch (v) {
                                    case 'map':
                                      await _showRouteOnMap(r);
                                    case 'edit':
                                      await _editRoute(r);
                                    case 'gpx':
                                      await _exportRoute(r);
                                    case 'garage':
                                      await _garageShare(r);
                                    case 'del':
                                      await _deleteRoute(r);
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (widget.onShowRouteOnMap != null)
                                    const PopupMenuItem(
                                      value: 'map',
                                      child: Text('Показать на карте'),
                                    ),
                                  const PopupMenuItem(value: 'edit', child: Text('Изменить')),
                                  const PopupMenuItem(value: 'gpx', child: Text('Экспорт GPX')),
                                  const PopupMenuItem(value: 'garage', child: Text('В «Мой гараж»')),
                                  const PopupMenuItem(value: 'del', child: Text('Удалить')),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _GpxPickOutcome {
  const _GpxPickOutcome.ok(this.data) : errorMessage = null;
  const _GpxPickOutcome.fail(this.errorMessage) : data = null;

  final GpxReadResult? data;
  final String? errorMessage;
}

Future<_GpxPickOutcome> _readGpxFromPick(PlatformFile f) async {
  final titleFallback = f.name.trim().isEmpty ? 'Маршрут' : f.name;
  List<int> bytes = f.bytes ?? const [];
  if (bytes.isEmpty) {
    final path = f.path;
    if (path != null && path.isNotEmpty) {
      try {
        bytes = await File(path).readAsBytes();
      } catch (_) {
        bytes = const [];
      }
    }
  }
  if (bytes.isEmpty) {
    return const _GpxPickOutcome.fail(
      'Файл пустой или недоступен. Выберите другой GPX.',
    );
  }
  final rawCount = GpxService.countRawPointsInBytes(bytes);
  if (rawCount == 0) {
    return const _GpxPickOutcome.fail(
      'В GPX нет точек трека (trkpt/wpt). Маршрут не загружен.',
    );
  }
  if (rawCount == 1) {
    return const _GpxPickOutcome.fail(
      'В GPX только одна точка — для маршрута нужно минимум две.',
    );
  }
  final parsed = GpxService.parseBytes(bytes, fallbackTitle: titleFallback);
  if (parsed == null || parsed.points.length < 2) {
    return const _GpxPickOutcome.fail(
      'Не удалось разобрать координаты в GPX. Проверьте файл или экспортируйте трек заново.',
    );
  }
  return _GpxPickOutcome.ok(parsed);
}

Future<void> _pickAndSaveGpxRoute({
  required BuildContext hostContext,
  required int? userId,
  required dynamic api,
  required bool reopenRoutesMenu,
  ShowSavedRouteOnMap? onShowRouteOnMap,
}) async {
  if (!hostContext.mounted) return;

  FilePickerResult? pick;
  try {
    pick = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['gpx'],
      allowMultiple: false,
      withData: true,
    );
  } catch (_) {
    pick = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
      withData: true,
    );
  }

  await Future<void>.delayed(const Duration(milliseconds: 120));
  if (!hostContext.mounted) return;

  if (pick == null || pick.files.isEmpty) {
    if (reopenRoutesMenu) {
      await showRoutesMenuSheet(
        hostContext,
        useRootNavigator: true,
        onShowRouteOnMap: onShowRouteOnMap,
      );
    }
    return;
  }

  final f = pick.files.first;
  final nameLower = f.name.toLowerCase();
  if (!nameLower.endsWith('.gpx') && !nameLower.endsWith('.xml')) {
    await _routesUserNotice(
      hostContext,
      title: 'GPX',
      message: 'Выберите файл с расширением .gpx',
    );
    if (reopenRoutesMenu) {
      await showRoutesMenuSheet(
        hostContext,
        useRootNavigator: true,
        onShowRouteOnMap: onShowRouteOnMap,
      );
    }
    return;
  }

  final outcome = await _readGpxFromPick(f);
  if (outcome.data == null) {
    await _routesUserNotice(
      hostContext,
      title: 'GPX не загружен',
      message: outcome.errorMessage ?? 'Не удалось прочитать файл.',
    );
    if (reopenRoutesMenu && hostContext.mounted) {
      await showRoutesMenuSheet(
        hostContext,
        useRootNavigator: true,
        onShowRouteOnMap: onShowRouteOnMap,
      );
    }
    return;
  }
  final parsed = outcome.data!;

  if (!hostContext.mounted) return;

  final km = GpxService.trackLengthKm(parsed.points);
  final saved = await SavedRoutesStore.insert(
    userId: userId,
    draft: SavedRoute(
      id: 0,
      title: parsed.title.trim().isEmpty ? 'Маршрут из GPX' : parsed.title.trim(),
      distanceKm: km,
      difficulty: RouteDifficulty.medium,
      track: List<GeoPoint>.from(parsed.points),
      trackTimesMs: List<int>.from(parsed.timesMs),
      isLibraryRoute: true,
    ),
  );

  _routesSnack(hostContext, 'Маршрут «${saved.title}» добавлен в список');

  await showSaveRouteSheet(
    context: hostContext,
    track: saved.track,
    timesMs: saved.trackTimesMs,
    distanceKm: saved.distanceKm,
    suggestedTitle: saved.title,
    userId: userId,
    api: api,
    existing: saved,
    useRootNavigator: true,
  );

  if (reopenRoutesMenu && hostContext.mounted) {
    await showRoutesMenuSheet(
      hostContext,
      useRootNavigator: true,
      onShowRouteOnMap: onShowRouteOnMap,
    );
  }
}

Future<void> _routesUserNotice(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  if (!context.mounted) {
    final root = rootNavigatorKey.currentContext;
    if (root == null || !root.mounted) return;
    context = root;
  }
  await showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Понятно'),
        ),
      ],
    ),
  );
}

void _routesSnack(BuildContext context, String text) {
  if (!context.mounted) return;
  final root = rootNavigatorKey.currentContext;
  final messenger = (root != null ? ScaffoldMessenger.maybeOf(root) : null) ??
      ScaffoldMessenger.maybeOf(context);
  messenger?.showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 4)),
  );
}
