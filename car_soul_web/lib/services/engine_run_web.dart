import 'package:shared_preferences/shared_preferences.dart';

import '../utils/telemetry_time_utils.dart';
import 'car_telemetry_motion.dart';
import 'engine_run_state.dart';

/// Сбор evidence + тик EngineRun для Web drive sheet.
class EngineRunWeb {
  EngineRunWeb._();

  static EngineEvidence evidenceFromMaps({
    Map<String, dynamic>? location,
    Map<String, dynamic>? sensors,
    int supplyVoltageV = 12,
  }) {
    double? volt = _num(location, const [
          'voltage',
          'voltage_v',
          'power_voltage_v',
          'battery_voltage_v',
        ]) ??
        _num(sensors, const ['voltage', 'voltage_v', 'power_voltage_v']);
    final speed = _num(location, const ['speed', 'speed_kmh']) ??
        _num(sensors, const ['speed', 'speed_kmh']);
    final ign = location?['ignition'] == true ||
        location?['ignition_on'] == true ||
        sensors?['ignition'] == true ||
        sensors?['ignition_on'] == true;
    final at = TelemetryTimeUtils.parseUtc(location?['timestamp']) ??
        TelemetryTimeUtils.parseUtc(sensors?['timestamp']);
    return EngineEvidence(
      voltageV: (volt != null && volt > 0) ? volt : null,
      ignitionOn: ign,
      speedKmh: speed,
      motionConfirmed: speed != null && speed >= CarTelemetryMotion.kMovingSpeedKmh,
      observedAt: at,
      supplyVoltageV: supplyVoltageV >= 24 ? 24 : 12,
    );
  }

  static Future<EngineRunDisplay> refreshDisplay({
    required int carId,
    required Map<String, dynamic>? location,
    Map<String, dynamic>? sensors,
    int supplyVoltageV = 12,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final evidence = evidenceFromMaps(
      location: location,
      sensors: sensors,
      supplyVoltageV: supplyVoltageV,
    );
    var session = EngineRunStore.load(prefs, carId);
    final (next, _) = EngineRunLogic.advance(session, evidence, now);
    if (next.phase != session.phase ||
        next.commandAtMs != session.commandAtMs ||
        next.confirmedAtMs != session.confirmedAtMs) {
      await EngineRunStore.save(prefs, carId, next);
      session = next;
    }
    return EngineRunLogic.display(session, evidence, now);
  }

  static Future<String?> applyCommand({
    required int carId,
    required bool start,
    required Map<String, dynamic>? location,
    Map<String, dynamic>? sensors,
    int supplyVoltageV = 12,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final evidence = evidenceFromMaps(
      location: location,
      sensors: sensors,
      supplyVoltageV: supplyVoltageV,
    );
    final session = start
        ? EngineRunLogic.startCommand(evidence, now)
        : EngineRunLogic.stopCommand(now);
    await EngineRunStore.save(prefs, carId, session);
    return null;
  }

  static double? _num(Map<String, dynamic>? m, List<String> keys) {
    if (m == null) return null;
    for (final k in keys) {
      final v = m[k];
      if (v is num) return v.toDouble();
      final p = double.tryParse('$v'.replaceAll(',', '.'));
      if (p != null) return p;
    }
    return null;
  }
}
