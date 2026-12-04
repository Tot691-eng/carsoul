import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../local_store.dart';
import '../services/car_telemetry_motion.dart';
import '../services/telemetry_poll_gate.dart';
import '../services/mileage_catchup_service.dart';
import '../services/virtual_odometer_service.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../utils/telemetry_fields.dart';
import '../utils/telemetry_link.dart';

/// Панель телематики на карте (паритет Android map telemetry panel, урезанно).
/// Только реальные `/telemetry/.../location|sensors` — без выдуманных строк.
class MapTelemetryPanel extends StatefulWidget {
  const MapTelemetryPanel({super.key, required this.carId});

  final int carId;

  static Future<void> open(BuildContext context, {required int carId}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => MapTelemetryPanel(carId: carId),
    );
  }

  @override
  State<MapTelemetryPanel> createState() => _MapTelemetryPanelState();
}

class _MapTelemetryPanelState extends State<MapTelemetryPanel> {
  bool _loading = true;
  String? _error;
  List<_Row> _rows = const [];
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final scope = 'map_panel_${widget.carId}';
    if (!TelemetryPollGate.shouldFetch(
      scope,
      interval: const Duration(seconds: 20),
    )) {
      return;
    }
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final session = context.read<Session>();
      final loc = await session.api.carLocation(widget.carId);
      final sensors = await session.api.carSensors(widget.carId);
      final merged = TelemetryFields.merge(loc, sensors);
      await CarTelemetryMotion.ingest(
        carId: widget.carId,
        location: loc,
        sensors: sensors,
      );

      final car = session.selectedCar;
      final mileageRaw = car?['mileage'] ?? car?['odometer_km'] ?? 0;
      final fallback = mileageRaw is num
          ? mileageRaw.round()
          : int.tryParse('$mileageRaw') ?? 0;
      final catchup = await MileageCatchupService.runIfNeeded(
        api: session.api,
        carId: widget.carId,
        fallbackBaseMileage: fallback,
      );
      final effective = catchup ??
          await VirtualOdometerService.getEffectiveMileage(
            carId: widget.carId,
            fallbackBaseMileage: fallback,
          );

      final enhanced = await LocalStore.loadEnhancedTelemetry();
      final rows = _buildRows(
        merged,
        effectiveMileage: effective,
        enhanced: enhanced,
      );
      TelemetryPollGate.markFetched(scope);
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
        if (rows.isEmpty) {
          _error =
              'Нет данных внутренней телематики. Проверьте IMEI и отправку точек.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Ошибка запроса телеметрии: $e';
      });
    }
  }

  List<_Row> _buildRows(
    Map<String, dynamic> data, {
    required int effectiveMileage,
    bool enhanced = true,
  }) {
    final out = <_Row>[];
    final ts = data['timestamp']?.toString();
    if (ts != null && ts.trim().isNotEmpty) {
      out.add(_Row('Время', _formatLocal(ts.trim())));
    }

    final (lat, lon) = ApiClient.parseLatLon(data);
    if (lat != null && lon != null) {
      out.add(
        _Row(
          'Координаты',
          '${lat.toStringAsFixed(6)}, ${lon.toStringAsFixed(6)}',
        ),
      );
    }

    final address =
        (data['address'] ?? data['addr'] ?? data['location_address'])
            ?.toString()
            .trim();
    if (address != null && address.isNotEmpty) {
      out.add(_Row('Адрес', address));
    }

    if (effectiveMileage > 0) {
      out.add(_Row('Пробег', '$effectiveMileage км'));
    }

    final speed = TelemetryFields.resolveSpeed(data);
    out.add(
      _Row('Скорость', speed == null ? '—' : '${speed.round()} км/ч'),
    );

    final volt = TelemetryFields.resolveVoltage(data);
    out.add(
      _Row('Напряжение', volt == null ? '—' : '${volt.toStringAsFixed(1)} V'),
    );

    final ign = TelemetryFields.resolveIgnition(data);
    if (ign != null) {
      out.add(_Row('Зажигание', ign ? 'Включено' : 'Выключено'));
    }

    final pointAt = TelemetryLink.parsePointTime(data['timestamp']);
    final link = TelemetryLink.classify(pointAt, now: DateTime.now());
    out.add(
      _Row(
        'Связь',
        switch (link) {
          TelemetryLinkKind.fresh => 'на связи',
          TelemetryLinkKind.quiet => 'тишина трекера',
          TelemetryLinkKind.unknown => 'нет данных',
        },
      ),
    );

    // Доп. скаляры из sensors[] (без выдуманных значений).
    // OFF «Расширенная телематика» — только базовые строки выше.
    final list = data['sensors'];
    if (enhanced && list is List) {
      var added = 0;
      for (final s in list) {
        if (added >= 20) break;
        if (s is! Map) continue;
        final title = (s['title'] ?? s['name'] ?? s['sensor_type'] ?? s['type'])
            .toString()
            .trim();
        if (title.isEmpty) continue;
        final lower = title.toLowerCase();
        if (lower.contains('speed') ||
            lower.contains('voltage') ||
            lower.contains('ignition') ||
            lower.contains('зажиган') ||
            lower.contains('скорост') ||
            lower.contains('напряж')) {
          continue;
        }
        final val = s['value'] ?? s['val'];
        if (val == null) continue;
        final unit = (s['unit'] ?? '').toString().trim();
        final display = unit.isEmpty ? '$val' : '$val $unit';
        out.add(_Row(title, display));
        added++;
      }
    }

    return out;
  }

  String _formatLocal(String raw) {
    var parsed = DateTime.tryParse(raw);
    final hasTz = RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(raw.trim());
    if (parsed != null && !hasTz) {
      parsed = DateTime.tryParse('${raw.trim()}Z') ?? parsed;
    }
    if (parsed == null) return raw;
    final local = parsed.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}.${two(local.month)}.${local.year} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    final maxH = MediaQuery.sizeOf(context).height * 0.72;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Телематика',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Обновить',
                    onPressed: _loading ? null : _refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              Text(
                'Данные с сервера `/telemetry`. Без демо-строк.',
                style: TextStyle(fontSize: 12.5, color: muted),
              ),
              const SizedBox(height: 10),
              if (_loading && _rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null && _rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!, style: TextStyle(color: Colors.orange.shade900)),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: _rows.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: HubTheme.hairlineOf(context)),
                    itemBuilder: (context, i) {
                      final r = _rows[i];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          r.label,
                          style: TextStyle(fontSize: 13, color: muted),
                        ),
                        trailing: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 220),
                          child: Text(
                            r.value,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row {
  const _Row(this.label, this.value);
  final String label;
  final String value;
}
