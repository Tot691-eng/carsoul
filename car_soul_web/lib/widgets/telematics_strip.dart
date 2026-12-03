import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Живая телематика хаба (скорость / напряжение / связь).
class LiveTelematicsStrip extends StatefulWidget {
  const LiveTelematicsStrip({super.key});

  @override
  State<LiveTelematicsStrip> createState() => _LiveTelematicsStripState();
}

class _LiveTelematicsStripState extends State<LiveTelematicsStrip> {
  String _speed = '— км/ч';
  String _volt = '— V';
  String _state = 'нет связи';
  bool _ok = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final session = context.read<Session>();
    final rawId = session.selectedCar?['id'];
    final id = rawId is int ? rawId : int.tryParse('$rawId');
    if (id == null) return;
    try {
      final loc = await session.api.carLocation(id);
      final sensors = await session.api.carSensors(id);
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
          sensors?['ignition'] == true;
      if (!mounted) return;
      setState(() {
        _speed = speed == null ? '0 км/ч' : '${speed.round()} км/ч';
        _volt = volt == null ? '— V' : '${volt.toStringAsFixed(1)} V';
        if (lat != null && lon != null) {
          _state = ign ? 'На холостых' : 'Припаркован';
          _ok = true;
        } else {
          _state = 'нет связи';
          _ok = false;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _state = 'нет связи';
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
