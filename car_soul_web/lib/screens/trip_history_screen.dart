import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../models/route_difficulty.dart';
import '../services/garage_route_compose_flow.dart';
import '../services/tracker_trip_library_sync.dart';
import '../services/trip_history_dedupe.dart';
import '../services/trip_map_thumb_cache.dart';
import '../services/gpx_service.dart';
import '../services/trip_track_quality.dart';
import '../session.dart';
import '../ui/hub_state_widgets.dart';
import '../ui/hub_theme.dart';
import 'map_screen.dart';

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
  int? _openingIndex;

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
      final hidden = await TripHistoryDedupe.loadHiddenTripIds(id);
      final deduped = TripHistoryDedupe.dedupe(
        TripHistoryDedupe.applyHidden(raw, hidden: hidden),
      );
      // Stage 3.44: purge junk + sync good trips into routes library.
      try {
        await TrackerTripLibrarySync.sync(api: session.api, carId: id);
      } catch (_) {}
      // Stage 3.33: lazy /track для поездок без плотного embedded track.
      final enriched = await _enrichSparseTracks(session.api, id, deduped);
      // Как Android TrackerTripHistorySync: отсечь GPS-мусор (score < 0.62).
      final quality = TripTrackQuality.keepRealTrips(enriched);
      final parsed = <_TripItem>[];
      for (final m in quality) {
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
        final track = TripTrackQuality.trackFromTripItem(m);
        final thumbKey =
            'trip_${started?.toUtc().toIso8601String() ?? when}';
        if (track.length >= 2) {
          TripMapThumbCache.put(thumbKey, track);
        }
        parsed.add(
          _TripItem(
            tripId: TripHistoryDedupe.tripIdOf(m),
            when: when,
            meta: metaParts.join(' • '),
            startedAt: started,
            endedAt: ended,
            track: track,
            thumbKey: thumbKey,
          ),
        );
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

  /// Подгрузить треки пачками (≤4 параллельно) перед quality filter.
  Future<List<Map<String, dynamic>>> _enrichSparseTracks(
    ApiClient api,
    int carId,
    List<Map<String, dynamic>> trips,
  ) async {
    final out = List<Map<String, dynamic>>.from(trips);
    final indexes = <int>[];
    for (var i = 0; i < out.length; i++) {
      if (TripTrackQuality.needsLazyTrack(out[i])) indexes.add(i);
    }
    // Ограничим число lazy-запросов за один экран.
    final capped = indexes.take(12).toList();
    const concurrency = 4;
    for (var i = 0; i < capped.length; i += concurrency) {
      final slice = capped.skip(i).take(concurrency).toList();
      await Future.wait(slice.map((ix) async {
        final trip = out[ix];
        final started = DateTime.tryParse('${trip['started_at'] ?? ''}');
        final ended = DateTime.tryParse('${trip['ended_at'] ?? ''}');
        if (started == null || ended == null) return;
        try {
          final res = await api.telemetryTrack(
            carId,
            fromIso: started.toUtc().toIso8601String(),
            toIso: ended.toUtc().toIso8601String(),
            limit: 2500,
          );
          final parsed = ApiClient.parseTrackItems(res['items']);
          if (parsed.length < 2) return;
          out[ix] = TripTrackQuality.enrichTripWithTrack(
            trip,
            [for (final p in parsed) (lat: p.lat, lon: p.lon)],
          );
        } catch (_) {
          // Без трека quality filter отсечёт или оставит по start/end.
        }
      }));
    }
    return out;
  }

  Future<void> _publishToGarage(_TripItem trip, int index) async {
    final session = context.read<Session>();
    final carId = session.selectedCarId;
    if (carId == null) {
      _toast('Авто не выбрано');
      return;
    }
    if (trip.startedAt == null || trip.endedAt == null) {
      _toast('У поездки нет интервала времени — трек недоступен');
      return;
    }
    setState(() => _openingIndex = index);
    try {
      final res = await session.api.telemetryTrack(
        carId,
        fromIso: trip.startedAt!.toUtc().toIso8601String(),
        toIso: trip.endedAt!.toUtc().toIso8601String(),
        limit: 2500,
      );
      final parsed = ApiClient.parseTrackItems(res['items']);
      if (parsed.length < 2) {
        _toast('Мало точек трека для публикации');
        return;
      }
      final track = [for (final p in parsed) (lat: p.lat, lon: p.lon)];
      TripMapThumbCache.put(trip.thumbKey, track);
      if (!mounted) return;
      final api = session.api;
      await GarageRouteComposeFlow.composeAndPublish(
        context: context,
        api: api,
        title: 'Поездка ${trip.when}',
        track: track,
        notes: trip.meta,
        createdMs: trip.startedAt?.millisecondsSinceEpoch,
        carId: carId,
        difficulty: RouteDifficulty.medium,
      );
    } catch (e) {
      if (!mounted) return;
      _toast('Не удалось опубликовать: $e');
    } finally {
      if (mounted) setState(() => _openingIndex = null);
    }
  }

  Future<void> _openAsRoute(_TripItem trip, int index) async {
    final session = context.read<Session>();
    final carId = session.selectedCarId;
    if (carId == null) {
      _toast('Авто не выбрано');
      return;
    }
    if (trip.startedAt == null || trip.endedAt == null) {
      _toast('У поездки нет интервала времени — трек недоступен');
      return;
    }
    setState(() => _openingIndex = index);
    try {
      // Как Android TelemetryTrackLoader: from/to ISO UTC + limit.
      final res = await session.api.telemetryTrack(
        carId,
        fromIso: trip.startedAt!.toUtc().toIso8601String(),
        toIso: trip.endedAt!.toUtc().toIso8601String(),
        limit: 2500,
      );
      final parsed = ApiClient.parseTrackItems(res['items']);
      if (!mounted) return;
      if (parsed.isEmpty) {
        _toast('Координат за эту поездку нет');
        return;
      }
      final points = [
        for (final p in parsed) LatLng(p.lat, p.lon),
      ];
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MapScreen(
            initialTrack: points,
            trackLabel: 'Поездка ${trip.when}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _toast('Не удалось загрузить трек: $e');
    } finally {
      if (mounted) setState(() => _openingIndex = null);
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _copyGpx(_TripItem trip) async {
    if (trip.track.length < 2) {
      _toast('Мало точек для GPX');
      return;
    }
    final xml = GpxService.buildXml(
      title: 'Поездка ${trip.when}',
      points: trip.track,
    );
    await Clipboard.setData(ClipboardData(text: xml));
    _toast('GPX скопирован в буфер');
  }

  Future<void> _hideTrip(_TripItem trip) async {
    final carId = context.read<Session>().selectedCarId;
    if (carId == null) return;
    await TripHistoryDedupe.hideTripId(carId, trip.tripId);
    if (!mounted) return;
    setState(() {
      _items = _items.where((t) => t.tripId != trip.tripId).toList();
    });
    _toast('Поездка скрыта из списка');
  }

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);

    Widget body;
    if (_loading) {
      body = const HubLoading();
    } else if (_items.isEmpty) {
      body = HubEmptyState(
        icon: Icons.route_outlined,
        title: _error ?? 'Нет поездок',
        subtitle: 'Поездки за последние 45 дней появятся здесь.',
        action: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: HubTheme.primary),
          onPressed: _load,
          child: const Text('Обновить'),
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
            final opening = _openingIndex == i;
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: HubTheme.panelOf(context),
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
                        child: TripMapThumbCache.buildThumb(
                          key: trip.thumbKey,
                          track: trip.track,
                          size: 88,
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
                      IconButton(
                        tooltip: 'GPX в буфер',
                        onPressed: opening ? null : () => _copyGpx(trip),
                        icon: const Icon(Icons.copy_all_outlined, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Скрыть дубль',
                        onPressed: opening ? null : () => _hideTrip(trip),
                        icon: Icon(
                          Icons.visibility_off_outlined,
                          size: 20,
                          color: HubTheme.mutedTextOf(context),
                        ),
                      ),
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
                          onPressed: opening
                              ? null
                              : () => _publishToGarage(trip, i),
                          icon: const Icon(Icons.garage_outlined, size: 18),
                          label: const Text('В гараж'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: HubTheme.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: opening
                              ? null
                              : () => _openAsRoute(trip, i),
                          icon: opening
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.route_outlined, size: 18),
                          label: Text(opening ? 'Загрузка…' : 'Как маршрут'),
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
      backgroundColor: HubTheme.pageOf(context),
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
  const _TripItem({
    required this.tripId,
    required this.when,
    required this.meta,
    required this.thumbKey,
    this.startedAt,
    this.endedAt,
    this.track = const [],
  });
  final String tripId;
  final String when;
  final String meta;
  final String thumbKey;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final List<({double lat, double lon})> track;
}
