import 'package:shared_preferences/shared_preferences.dart';

import '../utils/telemetry_fields.dart';

/// Эвакуация / низкое V при движении (slim Android CarTelemetryCache tow path).
class TowChargeAlerts {
  TowChargeAlerts._();

  static const double kTowSpeedKmh = 6.0;
  static const int kTowConfirmTicks = 2;

  static String towStreakKey(int carId) => 'car_${carId}_tow_streak';
  static String towTickKey(int carId) => 'car_${carId}_tow_tick_ms';
  static String towAlertAtKey(int carId) => 'car_${carId}_bg_tow_alert_at';
  static String liveKey(int carId) => 'car_${carId}_charge_or_tow_live';
  static String lastVoltageKey(int carId) => 'car_${carId}_last_voltage_v';
  static String lastSpeedKey(int carId) => 'car_${carId}_last_speed_kmh';

  /// Обновить streak; true — подтверждённый алерт.
  static Future<bool> updateTowCandidate({
    required int carId,
    required bool rawTowConditions,
  }) async {
    final sp = await SharedPreferences.getInstance();
    if (!rawTowConditions) {
      await sp.remove(towStreakKey(carId));
      await sp.remove(towTickKey(carId));
      await sp.setBool(liveKey(carId), false);
      return false;
    }
    await sp.setBool(liveKey(carId), true);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prevMs = sp.getInt(towTickKey(carId)) ?? 0;
    if (prevMs > 0 && nowMs - prevMs < 15000) {
      return (sp.getInt(towStreakKey(carId)) ?? 0) >= kTowConfirmTicks;
    }
    await sp.setInt(towTickKey(carId), nowMs);
    final streak = (sp.getInt(towStreakKey(carId)) ?? 0) + 1;
    await sp.setInt(towStreakKey(carId), streak);
    final active = streak >= kTowConfirmTicks;
    if (active) {
      await sp.setString(
        towAlertAtKey(carId),
        DateTime.now().toIso8601String(),
      );
    }
    return active;
  }

  /// Условия: скорость ≥6, зажигание выкл, V < порога покоя.
  static bool rawTowConditions({
    required double? speedKmh,
    required bool ignitionOn,
    required double? voltageV,
    int supplyVoltageV = 12,
  }) {
    final towV = supplyVoltageV >= 24 ? 24.5 : 12.5;
    return speedKmh != null &&
        speedKmh >= kTowSpeedKmh &&
        !ignitionOn &&
        voltageV != null &&
        voltageV < towV;
  }

  static Future<void> persistVoltageSpeed({
    required int carId,
    required double? voltageV,
    required double? speedKmh,
  }) async {
    final sp = await SharedPreferences.getInstance();
    if (voltageV != null) {
      await sp.setString(lastVoltageKey(carId), voltageV.toStringAsFixed(1));
    }
    if (speedKmh != null) {
      await sp.setString(lastSpeedKey(carId), speedKmh.toStringAsFixed(1));
    }
  }

  /// Текст без точного «рядом с машиной» (BROWSER_LIMIT GPS).
  static String ambiguousMotionLowVoltageMessage({required double voltage}) {
    final v = voltage.toStringAsFixed(1);
    return 'Я в движении, а бортовое напряжение низкое ($v В) — похоже, '
        'генератор сейчас не заряжает аккумулятор. Если ты не рядом, '
        'есть вероятность эвакуации или буксировки. Загляни, пожалуйста '
        '(точное «рядом с машиной» в браузере — BROWSER_LIMIT).';
  }

  /// Прогон после ingest: вернуть текст алерта или null.
  static Future<String?> evaluateAfterIngest({
    required int carId,
    required Map<String, dynamic>? location,
    Map<String, dynamic>? sensors,
    int supplyVoltageV = 12,
  }) async {
    final merged = TelemetryFields.merge(location, sensors);
    final speed = TelemetryFields.resolveSpeed(merged);
    final volt = TelemetryFields.resolveVoltage(merged);
    final ign = TelemetryFields.resolveIgnition(merged) ?? false;
    await persistVoltageSpeed(
      carId: carId,
      voltageV: volt,
      speedKmh: speed,
    );
    final raw = rawTowConditions(
      speedKmh: speed,
      ignitionOn: ign,
      voltageV: volt,
      supplyVoltageV: supplyVoltageV,
    );
    final active = await updateTowCandidate(
      carId: carId,
      rawTowConditions: raw,
    );
    if (!active || volt == null) return null;
    return ambiguousMotionLowVoltageMessage(voltage: volt);
  }

  static Future<bool> isTowAlertFresh(int carId, {Duration window = const Duration(hours: 2)}) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(towAlertAtKey(carId));
    if (raw == null || raw.isEmpty) return false;
    final at = DateTime.tryParse(raw);
    if (at == null) return false;
    return DateTime.now().difference(at) <= window;
  }

  static Future<({bool battery, bool critical})> batteryAlarm(int carId, {int supply = 12}) async {
    final sp = await SharedPreferences.getInstance();
    final rawV = (sp.getString(lastVoltageKey(carId)) ?? '').trim();
    final m = RegExp(r'(\d+[.,]\d+|\d+)').firstMatch(rawV);
    final v = m == null
        ? null
        : double.tryParse((m.group(1) ?? '').replaceAll(',', '.'));
    if (v == null) return (battery: false, critical: false);
    final rest = supply >= 24 ? 25.0 : 12.0;
    final crit = supply >= 24 ? 23.5 : 11.5;
    if (v < crit) return (battery: true, critical: true);
    if (v < rest) return (battery: true, critical: false);
    return (battery: false, critical: false);
  }
}
