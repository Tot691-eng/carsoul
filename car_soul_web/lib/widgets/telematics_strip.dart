import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';
import '../services/car_telemetry_motion.dart';
import '../services/telemetry_poll_gate.dart';
import '../services/voltage_hub_alert.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../utils/telemetry_fields.dart';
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
  String? _alert;
  VoltageHubAlert? _voltageAlert;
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
    final scope = 'hub_strip_$id';
    if (!TelemetryPollGate.shouldFetch(scope)) return;
    try {
      final loc = await session.api.carLocation(id);
      final sensors = await session.api.carSensors(id);
      final now = DateTime.now();
      await CarTelemetryMotion.ingest(
        carId: id,
        location: loc,
        sensors: sensors,
        now: now,
      );
      final merged = TelemetryFields.merge(loc, sensors);
      final pointAt = await CarTelemetryMotion.lastPointAt(id) ??
          TelemetryLink.parsePointTime(merged['timestamp']);
      final link = TelemetryLink.classify(pointAt, now: now);
      final (lat, lon) = ApiClient.parseLatLon(loc);
      final speed = TelemetryFields.resolveSpeed(merged);
      final volt = TelemetryFields.resolveVoltage(merged);
      final ign = TelemetryFields.resolveIgnition(merged);
      final state = await CarTelemetryMotion.hubStateLine(id, now: now);
      VoltageHubAlert? vAlert;
      if (volt != null && volt > 0) {
        final prefs = await SharedPreferences.getInstance();
        final running = VoltageHubAlertLogic.resolveEngineRunning(
          prefs: prefs,
          carId: id,
          ignitionOn: ign,
          speedKmh: speed,
          voltageV: volt,
          supplyVoltageV: volt >= 18 ? 24 : 12,
          movementLabel: state,
        );
        vAlert = VoltageHubAlertLogic.fromTelemetry(
          voltageV: volt,
          supplyVoltageV: volt >= 18 ? 24 : 12,
          engineRunning: running,
        );
      }

      TelemetryPollGate.markFetched(scope);
      if (!mounted) return;
      final alert = CarTelemetryMotion.lastTowChargeAlert;
      setState(() {
        // Android Hub: speed == null → «—», не «0 км/ч».
        _speed = speed == null ? '— км/ч' : '${speed.round()} км/ч';
        _volt = volt == null ? '— V' : '${volt.toStringAsFixed(1)} V';
        _state = state;
        // Зелёный только при свежей точке с координатами (не тишина трекера).
        _ok = link == TelemetryLinkKind.fresh && lat != null && lon != null;
        _alert = alert;
        _voltageAlert = vAlert;
      });
      if (alert != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(alert),
            duration: const Duration(seconds: 6),
          ),
        );
        CarTelemetryMotion.lastTowChargeAlert = null;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _speed = '— км/ч';
        _volt = '— V';
        _state = 'нет данных';
        _ok = false;
        _alert = null;
        _voltageAlert = null;
      });
    }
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

    final voltColor = _voltageAlert == null
        ? null
        : (_voltageAlert!.critical ? Colors.redAccent : Colors.orange);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: _refresh,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: HubTheme.panelOf(context),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: voltColor ?? HubTheme.hairlineOf(context),
                width: voltColor == null ? 1 : 1.4,
              ),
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
                    color: _voltageAlert != null
                        ? (_voltageAlert!.critical
                            ? Colors.redAccent
                            : Colors.orange)
                        : (_ok ? HubTheme.statusOk : HubTheme.statusWarn),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _voltageAlert?.stripText ??
                        (_alert != null
                            ? 'проверь питание/эвакуацию'
                            : (_ok ? 'предупреждений нет' : 'проверь связь')),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: voltColor ?? muted,
                      fontWeight: _voltageAlert != null
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_voltageAlert != null) ...[
          const SizedBox(height: 6),
          Text(
            _voltageAlert!.cardText,
            style: TextStyle(fontSize: 12, height: 1.3, color: muted),
          ),
        ],
      ],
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
