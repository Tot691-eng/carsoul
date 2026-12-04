import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/gps_segment_filter.dart';

/// Виртуальный одометр (паритет Android keys):
/// effective = base + satelliteDelta; источник дельты — трекер (location),
/// не телефонный GPS Web (BROWSER_LIMIT для phone path).
class VirtualOdometerService {
  VirtualOdometerService._();

  static String _baseKey(int carId) => 'car_${carId}_mileage_base';
  static String _effectiveKey(int carId) => 'car_${carId}_mileage';
  static String _satelliteKmKey(int carId) => 'car_${carId}_satellite_km';
  static String _lastLatKey(int carId) => 'car_${carId}_last_geo_lat';
  static String _lastLonKey(int carId) => 'car_${carId}_last_geo_lon';
  static String _lastTsKey(int carId) => 'car_${carId}_last_geo_ts';
  static String _manualLockKey(int carId) =>
      'car_${carId}_mileage_manual_lock_until';
  static String _dailyKmLedgerKey(int carId) =>
      'car_${carId}_daily_km_ledger_v1';
  static String _lastTrackTsProcessedKey(int carId) =>
      'car_${carId}_last_track_ts_processed';

  static DateTime _dayKey(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Есть ли км в дневном ledger за сегодня (для bond / drivenToday).
  static Future<bool> hasDrivenToday(int carId) async {
    final ledger = await readDailyKmLedger(carId);
    final today = _dayKey(DateTime.now());
    return (ledger[today] ?? 0) > 0;
  }

  /// Накопленные км/день по GPS (для «Наш путь» / экономики).
  static Future<Map<DateTime, int>> readDailyKmLedger(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_dailyKmLedgerKey(carId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final out = <DateTime, int>{};
      for (final e in map.entries) {
        final d = DateTime.tryParse(e.key);
        final km =
            e.value is num ? e.value.round() : int.tryParse('${e.value}');
        if (d != null && km != null && km > 0) {
          out[_dayKey(d)] = km;
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<void> mergeDailyKmLedger(
    int carId,
    Map<DateTime, int> batch,
  ) async {
    if (batch.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final existing = await readDailyKmLedger(carId);
    for (final e in batch.entries) {
      final key = _dayKey(e.key);
      final prev = existing[key] ?? 0;
      if (e.value > prev) existing[key] = e.value;
    }
    final cutoff = _dayKey(DateTime.now().subtract(const Duration(days: 400)));
    existing.removeWhere((d, _) => d.isBefore(cutoff));
    final encoded = <String, int>{
      for (final e in existing.entries) e.key.toIso8601String(): e.value,
    };
    await prefs.setString(_dailyKmLedgerKey(carId), jsonEncode(encoded));
  }

  static Future<int> getManualBaseMileage({
    required int carId,
    required int fallbackBaseMileage,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final base = prefs.getInt(_baseKey(carId));
    if (base != null) return base;
    final legacy = prefs.getInt(_effectiveKey(carId));
    final initial = legacy ?? fallbackBaseMileage;
    await prefs.setInt(_baseKey(carId), initial < 0 ? 0 : initial);
    return _recomputeEffective(carId: carId);
  }

  static Future<void> setManualBaseMileage({
    required int carId,
    required int baseMileage,
    bool resetTelematicsDelta = true,
    bool fromUserSave = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = baseMileage < 0 ? 0 : baseMileage;
    if (!fromUserSave) {
      final locked = await isManualMileageLocked(carId);
      if (locked) {
        final current = prefs.getInt(_baseKey(carId)) ?? normalized;
        if (normalized > current) return;
      }
    }
    await prefs.setInt(_baseKey(carId), normalized);
    if (resetTelematicsDelta) {
      await prefs.remove(_satelliteKmKey(carId));
      await prefs.remove(_lastLatKey(carId));
      await prefs.remove(_lastLonKey(carId));
      await prefs.remove(_lastTsKey(carId));
      await prefs.remove(_lastTrackTsProcessedKey(carId));
    }
    if (fromUserSave) {
      await prefs.setString(
        _manualLockKey(carId),
        DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
      );
    }
    await _recomputeEffective(carId: carId);
  }

  static Future<bool> isManualMileageLocked(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    final until =
        DateTime.tryParse(prefs.getString(_manualLockKey(carId)) ?? '');
    return until != null && DateTime.now().isBefore(until);
  }

  static Future<int> getEffectiveMileage({
    required int carId,
    required int fallbackBaseMileage,
  }) async {
    await getManualBaseMileage(
      carId: carId,
      fallbackBaseMileage: fallbackBaseMileage,
    );
    return _recomputeEffective(carId: carId);
  }

  static Future<int> _recomputeEffective({required int carId}) async {
    final prefs = await SharedPreferences.getInstance();
    final base = prefs.getInt(_baseKey(carId)) ?? 0;
    final satellite = prefs.getDouble(_satelliteKmKey(carId)) ?? 0.0;
    final effective = math.max(0, base + satellite.round());
    await prefs.setInt(_effectiveKey(carId), effective);
    return effective;
  }

  /// Дельта только от трекерных координат (не phone GPS).
  static Future<int> updateFromTelemetryPoint({
    required int carId,
    required int fallbackBaseMileage,
    required double latitude,
    required double longitude,
    String? timestampIso,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await getManualBaseMileage(
      carId: carId,
      fallbackBaseMileage: fallbackBaseMileage,
    );

    if (!GpsSegmentFilter.isTrustworthyCoord(latitude, longitude)) {
      return _recomputeEffective(carId: carId);
    }

    final prevTs = prefs.getString(_lastTsKey(carId));
    if (timestampIso != null &&
        timestampIso.isNotEmpty &&
        prevTs != null &&
        prevTs == timestampIso) {
      return _recomputeEffective(carId: carId);
    }

    final prevLat = prefs.getDouble(_lastLatKey(carId));
    final prevLon = prefs.getDouble(_lastLonKey(carId));
    if (prevLat != null && prevLon != null) {
      final distanceKm = GpsSegmentFilter.haversineKm(
        prevLat,
        prevLon,
        latitude,
        longitude,
      );
      final prevDt = DateTime.tryParse(prevTs ?? '');
      final currDt = DateTime.tryParse(timestampIso ?? '');
      final seconds = (prevDt != null && currDt != null)
          ? currDt.difference(prevDt).inSeconds
          : null;
      if (GpsSegmentFilter.isTrustworthySegmentKm(
        distanceKm: distanceKm,
        dtSeconds: seconds,
      )) {
        final old = prefs.getDouble(_satelliteKmKey(carId)) ?? 0.0;
        await prefs.setDouble(_satelliteKmKey(carId), old + distanceKm);
        final day = _dayKey(currDt ?? DateTime.now());
        final ledger = await readDailyKmLedger(carId);
        final prevDay = ledger[day] ?? 0;
        await mergeDailyKmLedger(carId, {
          day: prevDay + distanceKm.round(),
        });
      }
    }

    await prefs.setDouble(_lastLatKey(carId), latitude);
    await prefs.setDouble(_lastLonKey(carId), longitude);
    if (timestampIso != null && timestampIso.isNotEmpty) {
      await prefs.setString(_lastTsKey(carId), timestampIso);
    }
    return _recomputeEffective(carId: carId);
  }

  /// Накопить пробег по пакету точек трека (паритет Android).
  static Future<int> updateFromTrackItems({
    required int carId,
    required int fallbackBaseMileage,
    required List<dynamic> items,
  }) async {
    if (items.isEmpty) {
      return getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );
    }

    final prefs = await SharedPreferences.getInstance();
    await getManualBaseMileage(
      carId: carId,
      fallbackBaseMileage: fallbackBaseMileage,
    );

    final lastProcessedRaw = prefs.getString(_lastTrackTsProcessedKey(carId));
    final lastProcessed = DateTime.tryParse(lastProcessedRaw ?? '');

    final parsed = <GpsTrackPoint>[];
    for (final item in items) {
      if (item is! Map) continue;
      final m = Map<String, dynamic>.from(item);
      final latVal = m['latitude'] ?? m['lat'];
      final lonVal = m['longitude'] ?? m['lon'] ?? m['lng'];
      if (latVal is! num || lonVal is! num) continue;
      final lat = latVal.toDouble();
      final lon = lonVal.toDouble();
      if (!GpsSegmentFilter.isTrustworthyCoord(lat, lon)) continue;

      final ts = DateTime.tryParse('${m['timestamp'] ?? ''}');
      if (lastProcessed != null && ts != null && !ts.isAfter(lastProcessed)) {
        continue;
      }
      parsed.add(GpsTrackPoint(latitude: lat, longitude: lon, timestamp: ts));
    }

    if (parsed.isEmpty) {
      return _recomputeEffective(carId: carId);
    }

    parsed.sort((a, b) {
      final at = a.timestamp;
      final bt = b.timestamp;
      if (at == null && bt == null) return 0;
      if (at == null) return -1;
      if (bt == null) return 1;
      return at.compareTo(bt);
    });

    final deduped = GpsSegmentFilter.dedupeConsecutive(parsed);

    final chain = <GpsTrackPoint>[];
    final prevLat = prefs.getDouble(_lastLatKey(carId));
    final prevLon = prefs.getDouble(_lastLonKey(carId));
    final prevTsStr = prefs.getString(_lastTsKey(carId));
    final prevTs = DateTime.tryParse(prevTsStr ?? '');
    if (prevLat != null &&
        prevLon != null &&
        GpsSegmentFilter.isTrustworthyCoord(prevLat, prevLon)) {
      chain.add(
        GpsTrackPoint(
          latitude: prevLat,
          longitude: prevLon,
          timestamp: prevTs,
        ),
      );
      final first = deduped.first;
      final sameAsPrev = (first.latitude - prevLat).abs() < 1e-9 &&
          (first.longitude - prevLon).abs() < 1e-9;
      if (sameAsPrev) {
        chain.addAll(deduped.skip(1));
      } else {
        chain.addAll(deduped);
      }
    } else {
      chain.addAll(deduped);
    }

    final addKm = GpsSegmentFilter.pathLengthKm(chain);
    if (addKm > 0) {
      final old = prefs.getDouble(_satelliteKmKey(carId)) ?? 0.0;
      await prefs.setDouble(_satelliteKmKey(carId), old + addKm);
    }

    final dailyBatch = GpsSegmentFilter.dailyKmByDay(deduped);
    if (dailyBatch.isNotEmpty) {
      await mergeDailyKmLedger(carId, dailyBatch);
    }

    final last = deduped.last;
    await prefs.setDouble(_lastLatKey(carId), last.latitude);
    await prefs.setDouble(_lastLonKey(carId), last.longitude);
    if (last.timestamp != null) {
      await prefs.setString(
        _lastTsKey(carId),
        last.timestamp!.toUtc().toIso8601String(),
      );
      await prefs.setString(
        _lastTrackTsProcessedKey(carId),
        last.timestamp!.toUtc().toIso8601String(),
      );
    }

    return _recomputeEffective(carId: carId);
  }
}
