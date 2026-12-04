import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/telemetry_fields.dart';
import '../utils/telemetry_link.dart';
import '../utils/telemetry_time_utils.dart';
import 'tow_charge_alerts.dart';
import 'virtual_odometer_service.dart';

/// Урезанный порт правил движения Android `CarTelemetryCache.writeMotion`
/// (streak «Едет», статус, last ts) + tow/charge evaluate hook.
class CarTelemetryMotion {
  CarTelemetryMotion._();

  static const double kMovingSpeedKmh = 5.0;
  static const int kMovingConfirmTicks = 2;

  /// Последний текст tow/charge после ingest (если был).
  static String? lastTowChargeAlert;

  static String _statusKey(int carId) => 'car_${carId}_movement_status';
  static String _tsKey(int carId) => 'car_${carId}_last_telemetry_ts';
  static String _streakKey(int carId) => 'car_${carId}_move_streak';
  static String _ignKey(int carId) => 'car_${carId}_last_ignition_on';
  static String _speedKey(int carId) => 'car_${carId}_candidate_speed_kmh';
  static String _latKey(int carId) => 'car_${carId}_move_lat';
  static String _lonKey(int carId) => 'car_${carId}_move_lon';
  static String _moveTsKey(int carId) => 'car_${carId}_move_ts';

  /// Обновить кеш по ответу location (+ optional sensors fields).
  static Future<String> ingest({
    required int carId,
    required Map<String, dynamic>? location,
    Map<String, dynamic>? sensors,
    DateTime? now,
    int supplyVoltageV = 12,
  }) async {
    final clock = now ?? DateTime.now();
    final sp = await SharedPreferences.getInstance();
    final merged = TelemetryFields.merge(location, sensors);
    final pointAt = TelemetryTimeUtils.parseUtc(merged['timestamp']);

    final speed = TelemetryFields.resolveSpeed(merged);
    final lat = _num(merged, const ['latitude', 'lat']);
    final lon = _num(merged, const ['longitude', 'lon', 'lng']);
    final ign = TelemetryFields.resolveIgnition(merged) ?? false;

    var inferred = speed;
    if ((speed == null || speed < kMovingSpeedKmh) &&
        lat != null &&
        lon != null) {
      inferred = await _inferSpeed(sp, carId, lat, lon, clock) ?? speed;
    }

    final lookMoving = inferred != null && inferred >= kMovingSpeedKmh;
    var streak = sp.getInt(_streakKey(carId)) ?? 0;
    if (lookMoving) {
      streak = (streak + 1).clamp(0, 20);
    } else {
      streak = 0;
    }
    await sp.setInt(_streakKey(carId), streak);

    final confirmedMoving = streak >= kMovingConfirmTicks;
    final statusText = confirmedMoving
        ? 'Едет'
        : (ign ? 'На холостых' : 'Припаркован');

    await sp.setString(_statusKey(carId), 'Статус: $statusText');
    await sp.setBool(_ignKey(carId), ign);
    if (pointAt != null) {
      await sp.setString(_tsKey(carId), pointAt.toUtc().toIso8601String());
    }
    if (inferred != null) {
      await sp.setString(_speedKey(carId), inferred.toStringAsFixed(1));
    }
    if (lat != null && lon != null) {
      await sp.setDouble(_latKey(carId), lat);
      await sp.setDouble(_lonKey(carId), lon);
      await sp.setString(_moveTsKey(carId), clock.toIso8601String());
      // Трекерный пробег (не phone GPS).
      final fallback =
          (_num(location, const ['mileage', 'odometer_km']) ?? 0).round();
      final ts = pointAt?.toUtc().toIso8601String() ??
          location?['timestamp']?.toString();
      await VirtualOdometerService.updateFromTelemetryPoint(
        carId: carId,
        fallbackBaseMileage: fallback > 0 ? fallback : 0,
        latitude: lat,
        longitude: lon,
        timestampIso: ts,
      );
    }
    lastTowChargeAlert = await TowChargeAlerts.evaluateAfterIngest(
      carId: carId,
      location: location,
      sensors: sensors,
      supplyVoltageV: supplyVoltageV,
    );
    return statusText;
  }

  static Future<String?> movementStatus(int carId) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_statusKey(carId)) ?? '';
    return raw.replaceFirst('Статус:', '').trim().isEmpty
        ? null
        : raw.replaceFirst('Статус:', '').trim();
  }

  static Future<DateTime?> lastPointAt(int carId) async {
    final sp = await SharedPreferences.getInstance();
    return TelemetryTimeUtils.parseUtc(sp.getString(_tsKey(carId)));
  }

  static Future<String> hubStateLine(int carId, {DateTime? now}) async {
    final clock = now ?? DateTime.now();
    final pointAt = await lastPointAt(carId);
    final move = await movementStatus(carId) ?? '';
    final kind = TelemetryLink.classify(pointAt, now: clock);
    return TelemetryLink.homeStatus(
      movement: move,
      kind: kind,
      pointAt: pointAt,
      now: clock,
    );
  }

  static Future<String> mapLinkLine({
    required int carId,
    DateTime? pointAt,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final at = pointAt ?? await lastPointAt(carId);
    final kind = TelemetryLink.classify(at, now: clock);
    return TelemetryLink.mapLabel(kind: kind, pointAt: at, now: clock);
  }

  static Future<double?> _inferSpeed(
    SharedPreferences sp,
    int carId,
    double lat,
    double lon,
    DateTime now,
  ) async {
    final prevLat = sp.getDouble(_latKey(carId));
    final prevLon = sp.getDouble(_lonKey(carId));
    final prevTs = DateTime.tryParse(sp.getString(_moveTsKey(carId)) ?? '');
    if (prevLat == null || prevLon == null || prevTs == null) return null;
    final dtSec = now.difference(prevTs).inSeconds;
    if (dtSec < 2 || dtSec > 120) return null;
    final km = _haversineKm(prevLat, prevLon, lat, lon);
    final kmh = km / (dtSec / 3600.0);
    if (kmh < kMovingSpeedKmh) return null;
    return kmh;
  }

  static double _haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(lat1)) *
            math.cos(_rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * r * math.asin(math.sqrt(a));
  }

  static double _rad(double d) => d * math.pi / 180.0;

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
