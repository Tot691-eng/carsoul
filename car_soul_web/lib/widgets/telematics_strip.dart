import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../utils/telemetry_link.dart';

/// Живая телематика хаба (скорость / напряжение / связь).
/// Паритет Android HubMetrics: нет подмены null→0; устаревшая точка ≠ «на связи».
class LiveTelematicsStrip extends StatefulWidget {
  const LiveTelematicsStrip({super.key});

  @override
  State<LiveTelematicsStrip> createState() => _LiveTelematicsStripState();
}

class _LiveTelematicsStripState extends State<LiveTelematicsStrip> {
  String _speed = '— км/ч';
  String _volt = '— V';
  String _state = 'нет данных';
  bool _ok = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final session = context.read<Session>();
    final rawId = session.selectedCar?['id'];
    final id = rawId is int ? rawId : int.tryParse('$rawId');
    if (id == null) return;
    try {
      final loc = await session.api.carLocation(id);
      final sensors = await session.api.carSensors(id);
      final now = DateTime.now();
      final pointAt = TelemetryLink.parsePointTime(
            loc?['timestamp'],
          ) ??
          TelemetryLink.parsePointTime(sensors?['timestamp']);
      final link = TelemetryLink.classify(pointAt, now: now);

      final (lat, lon) = ApiClient.parseLatLon(loc);
      final speed = _pickNum(loc, const [
            'speed',
            'speed_kmh',
            'speedKmh',
          ]) ??
          _pickNum(sensors, const ['speed', 'speed_kmh']);
      final volt = _pickNum(loc, const [
            'voltage',
            'voltage_v',
            'power_voltage_v',
            'battery_voltage_v',
          ]) ??
          _pickNum(sensors, const [
            'voltage',
            'voltage_v',
            'power_voltage_v',
          ]);
      final ign = loc?['ignition'] == true ||
          loc?['ignition_on'] == true ||
          sensors?['ignition'] == true ||
          sensors?['ignition_on'] == true;

      final movement = TelemetryLink.movementLabel(
        speedKmh: speed,
        ignitionOn: ign,
      );
      final state = TelemetryLink.homeStatus(
        movement: movement,
        kind: link,
        pointAt: pointAt,
        now: now,
      );

      if (!mounted) return;
      setState(() {
        // Android Hub: speed == null → «—», не «0 км/ч».
        _speed = speed == null ? '— км/ч' : '${speed.round()} км/ч';
        _volt = (volt == null || volt <= 0)
            ? '— V'
            : '${volt.toStringAsFixed(1)} V';
        _state = state;
        // Зелёный только при свежей точке с координатами (не тишина трекера).
        _ok = link == TelemetryLinkKind.fresh && lat != null && lon != null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _speed = '— км/ч';
        _volt = '— V';
        _state = 'нет данных';
        _ok = false;
      });
    }
  }

  double? _pickNum(Map<String, dynamic>? m, List<String> keys) {
    if (m == null) return null;
    for (final k in keys) {
      final v = m[k];
      if (v is num) return v.toDouble();
      final p = double.tryParse('$v'.replaceAll(',', '.'));
      if (p != null) return p;
    }
    final sensors = m['sensors'];
    if (sensors is List) {
      for (final s in sensors) {
        if (s is! Map) continue;
        final type = '${s['sensor_type'] ?? s['type'] ?? ''}'.toLowerCase();
        for (final k in keys) {
          if (type.contains(k.replaceAll('_', ''))) {
            final v = s['value'] ?? s['val'];
            if (v is num) return v.toDouble();
          }
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    final text = HubTheme.textOf(context);
    Widget cell(IconData icon, String label) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: muted),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: text,
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      onTap: _refresh,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: HubTheme.panelOf(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: HubTheme.hairlineOf(context)),
          boxShadow: HubTheme.softShadowOf(context),
        ),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    cell(Icons.speed_outlined, _speed),
                    _div(context),
                    cell(Icons.bolt_outlined, _volt),
                    _div(context),
                    cell(Icons.sensors_rounded, _state),
                  ],
                ),
              ),
            ),
            Container(
              width: 1,
              height: 16,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: HubTheme.hairlineOf(context),
            ),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: _ok ? HubTheme.statusOk : HubTheme.statusWarn,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _ok ? 'предупреждений нет' : 'проверь связь',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _div(BuildContext context) {
    return Container(
      width: 1,
      height: 14,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: HubTheme.hairlineOf(context),
    );
  }
}
