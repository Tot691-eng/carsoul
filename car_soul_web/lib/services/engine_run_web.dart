import 'package:shared_preferences/shared_preferences.dart';

import '../utils/telemetry_fields.dart';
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
    final merged = TelemetryFields.merge(location, sensors);
    final volt = TelemetryFields.resolveVoltage(merged);
    final speed = TelemetryFields.resolveSpeed(merged);
    final ign = TelemetryFields.resolveIgnition(merged) ?? false;
    final at = TelemetryTimeUtils.parseUtc(merged['timestamp']);
    return EngineEvidence(
      voltageV: volt,
      ignitionOn: ign,
      speedKmh: speed,
      motionConfirmed:
          speed != null && speed >= CarTelemetryMotion.kMovingSpeedKmh,
      observedAt: at,
      supplyVoltageV: supplyVoltageV >= 24 ? 24 : 12,
    );
  }

  static Future<({EngineRunDisplay display, String? transition})>
      refreshDisplay({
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
    final (next, transition) = EngineRunLogic.advance(session, evidence, now);
    if (next.phase != session.phase ||
        next.commandAtMs != session.commandAtMs ||
        next.confirmedAtMs != session.confirmedAtMs) {
      await EngineRunStore.save(prefs, carId, next);
      session = next;
    }
    final text = transition == null
        ? null
        : EngineRunLogic.transitionText(transition, evidence);
    return (
      display: EngineRunLogic.display(session, evidence, now),
      transition: text,
    );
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

}
