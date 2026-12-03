import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';

class TripHistoryScreen extends StatefulWidget {
  const TripHistoryScreen({super.key, this.embedInParent = false});

  final bool embedInParent;

  @override
  State<TripHistoryScreen> createState() => _TripHistoryScreenState();
}

class _TripHistoryScreenState extends State<TripHistoryScreen> {
  bool _loading = true;
  String? _error;
  List<_TripItem> _items = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<Session>();
    final id = session.selectedCarId;
    if (id == null) {
      setState(() {
        _loading = false;
        _error = 'Авто не выбрано';
        _items = const [];
      });
      return;
    }
    try {
      final raw = await session.api.telemetryTrips(id, days: 45);
      final parsed = <_TripItem>[];
      for (final m in raw) {
        final started = DateTime.tryParse('${m['started_at'] ?? ''}');
        final ended = DateTime.tryParse('${m['ended_at'] ?? ''}');
        final km = (m['distance_km'] is num)
            ? (m['distance_km'] as num).toDouble()
            : double.tryParse('${m['distance_km'] ?? ''}');
        String when;
        if (started != null) {
          final local = started.toLocal();
          when =
              '${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')} ${local.year} • '
              '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
        } else {
          when = '${m['started_at'] ?? 'Поездка'}';
        }
        String dur = '';
        if (started != null && ended != null) {
          final mins = ended.difference(started).inMinutes;
          if (mins >= 60) {
            dur = '${mins ~/ 60} ч ${mins % 60} мин';
          } else {
            dur = '$mins мин';
          }
        }
        final src = (m['source'] ?? m['provider'] ?? 'трекер').toString();
        final metaParts = <String>[
          if (km != null) '${km.toStringAsFixed(1)} км',
          if (dur.isNotEmpty) dur,
          src,
        ];
        parsed.add(_TripItem(when: when, meta: metaParts.join(' • ')));
      }
      if (!mounted) return;
      setState(() {
        _items = parsed;
        _loading = false;
        if (parsed.isEmpty) {
          _error = 'Поездок за 45 дней пока нет';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
        _items = const [];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_items.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error ?? 'Нет поездок',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: HubTheme.primary),
                onPressed: _load,
                child: const Text('Обновить'),
              ),
            ],
          ),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          itemCount: _items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final trip = _items[i];
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: HubTheme.softShadow,
                border: Border.all(color: HubTheme.hairlineOf(context)),
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 88,
                          height: 88,
                          color: const Color(0xFFE8EEF5),
                          child: CustomPaint(
                            painter: _MiniRoutePainter(),
                            child: const Center(
                              child: Icon(
                                Icons.map_outlined,
                                color: HubTheme.primary,
                                size: 28,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              trip.when,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: text,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              trip.meta,
                              style: TextStyle(fontSize: 13, color: muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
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
                              borderRadius: BorderRadius.circular(14),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  '«В гараж» с медиа — следующий этап (social/posts)',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.garage_outlined, size: 18),
                          label: const Text('В гараж'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: text,
                            side: BorderSide(
                              color: HubTheme.hairlineOf(context),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  '«Как маршрут»: отрисовка трека на карте — следующий шаг parity',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.route_outlined, size: 18),
                          label: const Text('Как маршрут'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    if (widget.embedInParent) return body;
    return Scaffold(
      backgroundColor: HubTheme.pageBg,
      appBar: AppBar(
        title: const Text('История поездок'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: body,
    );
  }
}

class _TripItem {
  const _TripItem({required this.when, required this.meta});
  final String when;
  final String meta;
}

class _MiniRoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = HubTheme.primary.withValues(alpha: 0.35)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(size.width * 0.15, size.height * 0.7)
      ..quadraticBezierTo(
        size.width * 0.4,
        size.height * 0.2,
        size.width * 0.85,
        size.height * 0.45,
      );
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
