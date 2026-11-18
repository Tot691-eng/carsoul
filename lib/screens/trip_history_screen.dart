import 'package:flutter/material.dart';

import '../models/geo_point.dart';
import '../models/saved_route.dart';
import '../services/saved_routes_store.dart';
import '../ui/hub_theme.dart';

/// Список поездок с коротким эскизом линии. На телефоне держим не больше
/// [SavedRoutesStore.maxKept] маршрутов, каждый уже прорежен при записи.
class TripHistoryScreen extends StatefulWidget {
  const TripHistoryScreen({
    super.key,
    required this.userId,
    required this.onOpenOnMap,
  });

  final int? userId;
  final void Function(SavedRoute route) onOpenOnMap;

  @override
  State<TripHistoryScreen> createState() => _TripHistoryScreenState();
}

class _TripHistoryScreenState extends State<TripHistoryScreen> {
  List<SavedRoute> _routes = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await SavedRoutesStore.load(userId: widget.userId);
    if (!mounted) return;
    setState(() {
      _routes = list;
      _loading = false;
    });
  }

  Future<void> _delete(SavedRoute route) async {
    await SavedRoutesStore.delete(route.id, userId: widget.userId);
    await _load();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(title: const Text('История поездок')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _routes.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Поездок пока нет. Когда запись маршрута закончится, '
                    'она появится здесь с коротким эскизом. '
                    'На телефоне хранится до 40 последних поездок.',
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  itemCount: _routes.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final route = _routes[index];
                    final duration = _duration(route);
                    return Material(
                      color: HubTheme.panelOf(context),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => widget.onOpenOnMap(route),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              _TripSketch(points: route.track),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _when(route),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${route.distanceKm.toStringAsFixed(1)} км'
                                      '${duration.isEmpty ? '' : ' · $duration'}',
                                      style: TextStyle(
                                        color: HubTheme.mutedTextOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Удалить',
                                onPressed: () => _delete(route),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

class _TripSketch extends StatelessWidget {
  const _TripSketch({required this.points});

  final List<GeoPoint> points;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      height: 72,
      decoration: BoxDecoration(
        color: const Color(0xFFF4F1EA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2A241C)),
      ),
      child: points.length < 2
          ? const Icon(Icons.route, color: Color(0xFF8A8175))
          : CustomPaint(
              painter: _TripSketchPainter(points),
              child: const SizedBox.expand(),
            ),
    );
  }
}

class _TripSketchPainter extends CustomPainter {
  _TripSketchPainter(this.points);

  final List<GeoPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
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
    const pad = 8.0;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = pad + (points[i].lon - minLon) / lonSpan * (size.width - pad * 2);
      final y = pad + (maxLat - points[i].lat) / latSpan * (size.height - pad * 2);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF1A56DB)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TripSketchPainter oldDelegate) =>
      oldDelegate.points != points;
}
