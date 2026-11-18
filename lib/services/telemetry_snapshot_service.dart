import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import 'api_service.dart';
import 'car_telemetry_cache.dart';
import 'reverse_geocode_service.dart';
import 'telemetry_poll_gate.dart';
import 'virtual_odometer_service.dart';
import 'widget_data_service.dart';

/// Единая точка опроса sensors + location с TTL и дедупликацией параллельных запросов.
class TelemetrySnapshotService {
  TelemetrySnapshotService._();

  static final Map<int, _CarCache> _cacheByCar = {};

  static void clearCar(int carId) => _cacheByCar.remove(carId);

  /// Полный снимок (location + sensors).
  static Future<Map<String, dynamic>> fetchMerged({
    required ApiService api,
    required int carId,
    bool force = false,
    Duration ttl = const Duration(seconds: 12),
  }) async {
    final c = _cacheByCar.putIfAbsent(carId, () => _CarCache());
    final now = DateTime.now();

    if (!TelemetryPollGate.allowTelemetryNetwork &&
        c.merged != null &&
        c.mergedAt != null) {
      return Map<String, dynamic>.from(c.merged!);
    }

    if (!force &&
        c.merged != null &&
        c.mergedAt != null &&
        now.difference(c.mergedAt!) < ttl) {
      return Map<String, dynamic>.from(c.merged!);
    }

    if (c.mergedInFlight != null) {
      return Map<String, dynamic>.from(await c.mergedInFlight!);
    }

    final future = _loadMerged(api, carId);
    c.mergedInFlight = future;
    try {
      final merged = await future;
      c.merged = merged;
      c.mergedAt = DateTime.now();
      return Map<String, dynamic>.from(merged);
    } finally {
      c.mergedInFlight = null;
    }
  }

  /// Только координаты — для частого обновления маркера на карте.
  static Future<Map<String, dynamic>> fetchLocation({
    required ApiService api,
    required int carId,
    bool force = false,
    Duration ttl = const Duration(seconds: 12),
  }) async {
    final c = _cacheByCar.putIfAbsent(carId, () => _CarCache());
    final now = DateTime.now();

    if (!TelemetryPollGate.allowTelemetryNetwork &&
        c.location != null &&
        c.locationAt != null) {
      return Map<String, dynamic>.from(c.location!);
    }

    if (!force &&
        c.location != null &&
        c.locationAt != null &&
        now.difference(c.locationAt!) < ttl) {
      return Map<String, dynamic>.from(c.location!);
    }

    if (c.locationInFlight != null) {
      return Map<String, dynamic>.from(await c.locationInFlight!);
    }

    final future = api.getTelemetryLocation(carId);
    c.locationInFlight = future;
    try {
      final loc = await future;
      c.location = loc;
      c.locationAt = DateTime.now();
      await _feedOdometerFromLocation(carId, loc);
      return Map<String, dynamic>.from(loc);
    } finally {
      c.locationInFlight = null;
    }
  }

  static Future<Map<String, dynamic>> _loadMerged(
    ApiService api,
    int carId,
  ) async {
    Map<String, dynamic> sensors = const {};
    Map<String, dynamic> loc = const {};
    try {
      sensors = await api.getTelemetrySensors(carId);
    } catch (_) {}
    try {
      loc = await api.getTelemetryLocation(carId);
      await _feedOdometerFromLocation(carId, loc);
    } catch (_) {}
    // sensors поверх location, но timestamp/coords берём из location (фильтр «разумного» времени).
    final merged = <String, dynamic>{...sensors, ...loc};
    if (loc['timestamp'] != null) {
      merged['timestamp'] = loc['timestamp'];
    }
    if (loc['latitude'] != null) {
      merged['latitude'] = loc['latitude'];
    }
    if (loc['longitude'] != null) {
      merged['longitude'] = loc['longitude'];
    }
    return merged;
  }

  /// Инкремент пробега по GPS: одна точка location, без тяжёлого /track.
  static Future<void> _feedOdometerFromLocation(
    int carId,
    Map<String, dynamic> loc,
  ) async {
    final lat = CarTelemetryCache.parseCoord(loc['latitude']);
    final lon = CarTelemetryCache.parseCoord(loc['longitude']);
    if (lat == null || lon == null) return;
    await VirtualOdometerService.updateFromTelemetryPoint(
      carId: carId,
      fallbackBaseMileage: 0,
      latitude: lat,
      longitude: lon,
      timestampIso: loc['timestamp']?.toString(),
    );
  }

  /// Запись motion/адреса/напряжения в prefs + виджет (общая логика main/map).
  static Future<void> persistMergedLocally({
    required int carId,
    required Map<String, dynamic> merged,
    required SharedPreferences prefs,
    Car? carForWidget,
  }) async {
    final enriched = await ReverseGeocodeService.enrichMergedWithAddress(
      merged: merged,
      carId: carId,
      prefs: prefs,
    );

    await CarTelemetryCache.writeMotionFromMerged(carId: carId, merged: enriched);

    final address = (enriched['address'] ??
            enriched['addr'] ??
            enriched['location_address'])
        ?.toString()
        .trim();
    if (address != null && address.isNotEmpty) {
      await prefs.setString('car_${carId}_last_address', address);
    }

    await CarTelemetryCache.persistLastVoltage(
      prefs: prefs,
      carId: carId,
      voltage: CarTelemetryCache.resolveAlertVoltage(enriched),
    );

    if (carForWidget != null) {
      await WidgetDataService.updateWidgetData(carForWidget);
    }
  }
}

class _CarCache {
  Map<String, dynamic>? merged;
  DateTime? mergedAt;
  Future<Map<String, dynamic>>? mergedInFlight;

  Map<String, dynamic>? location;
  DateTime? locationAt;
  Future<Map<String, dynamic>>? locationInFlight;
}
