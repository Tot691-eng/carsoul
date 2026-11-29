import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/car.dart';
import '../models/geo_point.dart';
import '../models/saved_route.dart';
import '../providers/auth_provider.dart';
import '../services/garage_route_compose_flow.dart';
import '../services/saved_routes_store.dart';
import '../services/tracker_trip_history_sync.dart';
import '../services/trip_map_thumb_cache.dart';
import '../services/trip_track_quality.dart';
import '../ui/hub_theme.dart';
import '../widgets/save_route_sheet.dart';

/// Список поездок (телефон + трекер) с миниатюрой линии на «карте».
class TripHistoryScreen extends StatefulWidget {
  const TripHistoryScreen({
    super.key,
    required this.userId,
    required this.onOpenOnMap,
    this.car,
    this.embedInParent = false,
  });

  final int? userId;
  final void Function(SavedRoute route) onOpenOnMap;
  final Car? car;
  /// Без собственного AppBar — внутри [HubTabHostScreen].
  final bool embedInParent;

  @override
  State<TripHistoryScreen> createState() => _TripHistoryScreenState();
}

class _TripHistoryScreenState extends State<TripHistoryScreen> {
  List<SavedRoute> _routes = const [];
  bool _loading = true;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _load(syncTracker: true);
  }

  Future<void> _load({bool syncTracker = false}) async {
    if (syncTracker && widget.car != null) {
      setState(() => _syncing = true);
      try {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        await TrackerTripHistorySync.sync(
          api: auth.apiService,
          car: widget.car!,
          userId: widget.userId,
        );
      } catch (_) {}
    }
    // На всякий случай ещё раз вычистить мусор после синка.
    await TripTrackQuality.purgeJunkTrackerRoutes(
      load: () => SavedRoutesStore.load(userId: widget.userId),
      delete: (id) => SavedRoutesStore.delete(id, userId: widget.userId),
    );
    final list = await SavedRoutesStore.loadTrips(userId: widget.userId);
    if (!mounted) return;
    setState(() {
      _routes = list
          .where(
            (r) =>
                !TrackerTripHistorySync.isTrackerRoute(r) ||
                TripTrackQuality.isRealTrip(r),
          )
          .toList();
      _loading = false;
      _syncing = false;
    });
  }

  Future<void> _delete(SavedRoute route) async {
    await SavedRoutesStore.delete(route.id, userId: widget.userId);
    await _load();
  }

  Future<void> _shareToGarage(SavedRoute route) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    await composeAndPublishRouteToGarage(
      context: context,
      api: auth.apiService,
      route: route,
      carId: widget.car?.id,
    );
  }

  Future<void> _saveAsRoute(SavedRoute route) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    // Всегда новая запись в «Маршруты»; поездку в истории не затираем.
    final saved = await showSaveRouteSheet(
      context: context,
      track: route.track,
      timesMs: route.trackTimesMs,
      distanceKm: route.distanceKm,
      suggestedTitle: route.title.trim().isEmpty ||
              route.title.trim().toLowerCase().startsWith('поездка')
          ? 'Маршрут'
          : route.title,
      userId: widget.userId,
      api: auth.apiService,
      carId: widget.car?.id,
      existing: null,
      allowGaragePublish: true,
    );
    if (!mounted) return;
    if (saved != null) {
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сохранено в маршруты')),
      );
    }
  }

  String _when(SavedRoute route) {
    final ms = route.createdMs > 0
        ? route.createdMs
        : (route.trackTimesMs.isNotEmpty ? route.trackTimesMs.first : 0);
    if (ms <= 0) return route.title;
    final at = DateTime.fromMillisecondsSinceEpoch(ms);
    final d = at.day.toString().padLeft(2, '0');
    final m = at.month.toString().padLeft(2, '0');
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    return '$d.$m ${at.year} · $hh:$mm';
  }

  String _duration(SavedRoute route) {
    final times = route.trackTimesMs;
    if (times.length < 2) return '';
    final sec = ((times.last - times.first) / 1000).round();
    if (sec <= 0) return '';
    final min = sec ~/ 60;
    if (min < 60) return '$min мин';
    return '${min ~/ 60} ч ${min % 60} мин';
  }

  String _sourceLabel(SavedRoute route) {
    if (TrackerTripHistorySync.isTrackerRoute(route)) return 'трекер';
    return 'запись';
  }

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _routes.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                  child: Text(
                    'Поездок пока нет. Сюда попадают поездки с трекера '
                    '(стоянка дольше 20 минут — конец поездки) и записи '
                    'с кнопки «Запись поездки». На телефоне хранится до 40 последних.',
                    style: TextStyle(height: 1.4, color: muted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  itemCount: _routes.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final route = _routes[index];
                    final duration = _duration(route);
                    return Material(
                      color: HubTheme.panelOf(context),
                      elevation: HubTheme.cardElevation,
                      shadowColor: Colors.black26,
                      borderRadius: HubTheme.panelRadius,
                      child: InkWell(
                        borderRadius: HubTheme.panelRadius,
                        onTap: () => widget.onOpenOnMap(route),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
                          child: Column(
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _MapTripThumb(points: route.track),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _when(route),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                            color: text,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${route.distanceKm.toStringAsFixed(1)} км'
                                          '${duration.isEmpty ? '' : ' · $duration'}'
                                          ' · ${_sourceLabel(route)}',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Удалить',
                                    onPressed: () => _delete(route),
                                    icon: Icon(
                                      Icons.delete_outline,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: text,
                                        side: BorderSide(
                                          color: HubTheme.hairlineOf(context),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () => _shareToGarage(route),
                                      icon: const Icon(
                                        Icons.garage_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('В гараж'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: HubTheme.primary,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () => _saveAsRoute(route),
                                      icon: const Icon(
                                        Icons.bookmark_add_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('Как маршрут'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );

    if (widget.embedInParent) {
      return ColoredBox(
        color: HubTheme.pageOf(context),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Обновить с трекера',
                onPressed: _syncing ? null : () => _load(syncTracker: true),
                icon: _syncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: text,
        title: const Text('История поездок'),
        actions: [
          if (_syncing)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Обновить с трекера',
              onPressed: () => _load(syncTracker: true),
              icon: const Icon(Icons.sync_rounded),
            ),
        ],
      ),
      body: body,
    );
  }
}

/// Миниатюра: реальные тайлы карты + линия трека.
class _MapTripThumb extends StatelessWidget {
  const _MapTripThumb({required this.points});

  final List<GeoPoint> points;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 104,
        height: 78,
        child: FutureBuilder(
          future: TripMapThumbCache.ensure(points),
          builder: (context, snap) {
            final file = snap.data;
            if (file != null) {
              return Image.file(
                file,
                fit: BoxFit.cover,
                width: 104,
                height: 78,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => _FallbackThumb(points: points),
              );
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                _FallbackThumb(points: points),
                if (snap.connectionState != ConnectionState.done)
                  const ColoredBox(
                    color: Color(0x22FFFFFF),
                    child: Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FallbackThumb extends StatelessWidget {
  const _FallbackThumb({required this.points});

  final List<GeoPoint> points;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      painter: _MapTripThumbPainter(
        points: points,
        land: dark ? const Color(0xFF2A2E36) : const Color(0xFFE8EEF2),
        water: dark ? const Color(0xFF1E3A4C) : const Color(0xFFD2E4F0),
        grid: dark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.05),
        route: HubTheme.primary,
      ),
      child: points.length < 2
          ? Center(
              child: Icon(
                Icons.route,
                color: HubTheme.mutedTextOf(context),
                size: 22,
              ),
            )
          : null,
    );
  }
}

class _MapTripThumbPainter extends CustomPainter {
  _MapTripThumbPainter({
    required this.points,
    required this.land,
    required this.water,
    required this.grid,
    required this.route,
  });

  final List<GeoPoint> points;
  final Color land;
  final Color water;
  final Color grid;
  final Color route;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = land);
    final waterPath = Path()
      ..moveTo(0, size.height * 0.55)
      ..quadraticBezierTo(
        size.width * 0.35,
        size.height * 0.35,
        size.width * 0.7,
        size.height * 0.7,
      )
      ..lineTo(size.width, size.height * 0.85)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(waterPath, Paint()..color = water);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var x = 12.0; x < size.width; x += 14) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = 10.0; y < size.height; y += 12) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (points.length < 2) return;

    var minLat = points.first.lat;
    var maxLat = minLat;
    var minLon = points.first.lon;
    var maxLon = minLon;
    for (final p in points) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    }
    final latSpan = (maxLat - minLat).abs() < 1e-6 ? 1e-4 : maxLat - minLat;
    final lonSpan = (maxLon - minLon).abs() < 1e-6 ? 1e-4 : maxLon - minLon;
    const pad = 10.0;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x =
          pad + (points[i].lon - minLon) / lonSpan * (size.width - pad * 2);
      final y =
          pad + (maxLat - points[i].lat) / latSpan * (size.height - pad * 2);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = route
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    Offset proj(GeoPoint p) => Offset(
          pad + (p.lon - minLon) / lonSpan * (size.width - pad * 2),
          pad + (maxLat - p.lat) / latSpan * (size.height - pad * 2),
        );
    canvas.drawCircle(proj(points.first), 3.2, Paint()..color = HubTheme.statusOk);
    canvas.drawCircle(proj(points.last), 3.2, Paint()..color = route);
  }

  @override
  bool shouldRepaint(covariant _MapTripThumbPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.land != land ||
      oldDelegate.route != route;
}
