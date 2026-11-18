import 'dart:math' as math;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/gps_segment_filter.dart';
import '../utils/prefs_parsing.dart';

/// Виртуальный одометр:
/// - базовый пробег задаёт пользователь/сервер;
/// - спутниковая дельта накапливается по GPS-точкам;
/// - итоговый (effective) пробег = base + satelliteDelta.
class VirtualOdometerService {
  static String _baseKey(int carId) => 'car_${carId}_mileage_base';
  static String _effectiveKey(int carId) => 'car_${carId}_mileage';
  static String _satelliteKmKey(int carId) => 'car_${carId}_satellite_km';
  static String _lastLatKey(int carId) => 'car_${carId}_last_geo_lat';
  static String _lastLonKey(int carId) => 'car_${carId}_last_geo_lon';
  static String _lastTsKey(int carId) => 'car_${carId}_last_geo_ts';
  static String _lastTrackTsProcessedKey(int carId) =>
      'car_${carId}_last_track_ts_processed';
  static String _dailyKmLedgerKey(int carId) => 'car_${carId}_daily_km_ledger_v1';

  static DateTime _dayKey(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Накопленные км/день по GPS (для графиков экономики).
  static Future<Map<DateTime, int>> readDailyKmLedger(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_dailyKmLedgerKey(carId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final out = <DateTime, int>{};
      for (final e in map.entries) {
        final d = DateTime.tryParse(e.key);
        final km = e.value is num ? e.value.round() : int.tryParse('${e.value}');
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

    final cutoff = _dayKey(
      DateTime.now().subtract(const Duration(days: 400)),
    );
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
    final base = prefsTryGetInt(prefs, _baseKey(carId));
    if (base != null) return base;

    // Миграция со старого ключа (раньше там хранился "текущий пробег").
    final legacy = prefsTryGetInt(prefs, _effectiveKey(carId));
    final initial = legacy ?? fallbackBaseMileage;
    await prefs.setInt(_baseKey(carId), initial);
    await _recomputeEffective(carId: carId);
    return initial;
  }

  /// Ручной пробег задаёт новую базу; накопленную по GPS/телематике дельту обнуляем.
  /// Если активен manual lock и новая база выше текущей — игнорируем (кроме явного lockAgainstUpwardSync от пользователя).
  static Future<void> setManualBaseMileage({
    required int carId,
    required int baseMileage,
    bool resetTelematicsDelta = true,
    bool lockAgainstUpwardSync = false,
    bool fromUserSave = false,
    /// При fold после sync не сбрасываем GPS-якорь — иначе теряются доли км.
    bool clearGeoAnchor = true,
    double? keepSatelliteKm,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = baseMileage < 0 ? 0 : baseMileage;
    if (!fromUserSave && !lockAgainstUpwardSync) {
      final locked = await isManualMileageLocked(carId);
      if (locked) {
        final currentBase =
            prefsTryGetInt(prefs, _baseKey(carId)) ?? normalized;
        if (normalized > currentBase) {
          return;
        }
      }
    }
    await prefs.setInt(_baseKey(carId), normalized);
    if (resetTelematicsDelta) {
      if (keepSatelliteKm != null && keepSatelliteKm > 0.001) {
        await prefs.setDouble(_satelliteKmKey(carId), keepSatelliteKm);
      } else {
        await prefs.remove(_satelliteKmKey(carId));
      }
      if (clearGeoAnchor) {
        await prefs.remove(_lastLatKey(carId));
        await prefs.remove(_lastLonKey(carId));
        await prefs.remove(_lastTsKey(carId));
        await prefs.remove(_lastTrackTsProcessedKey(carId));
      }
    }
    if (lockAgainstUpwardSync) {
      // После ручного уменьшения не даём sync/телематике снова поднять базу ~24 ч.
      await prefs.setString(
        _manualLockKey(carId),
        DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
      );
    }
    await _recomputeEffective(carId: carId);
  }

  /// Сложить локальный GPS-прогресс с серверным значением, сохранив дробные км и якорь.
  static Future<int> foldProgressIntoBase({
    required int carId,
    required int serverOrCanonical,
    required int fallbackBaseMileage,
    bool lockAgainstUpwardSync = false,
  }) async {
    await getManualBaseMileage(
      carId: carId,
      fallbackBaseMileage: fallbackBaseMileage,
    );
    final prefs = await SharedPreferences.getInstance();
    final base = prefsTryGetInt(prefs, _baseKey(carId)) ?? fallbackBaseMileage;
    final sat = prefs.getDouble(_satelliteKmKey(carId)) ?? 0.0;
    final localExact = base + sat;
    final target = serverOrCanonical > localExact
        ? serverOrCanonical.toDouble()
        : localExact;
    final newBase = target.floor();
    final newSat = target - newBase;
    await setManualBaseMileage(
      carId: carId,
      baseMileage: newBase,
      resetTelematicsDelta: true,
      clearGeoAnchor: false,
      keepSatelliteKm: newSat > 0.001 ? newSat : null,
      lockAgainstUpwardSync: lockAgainstUpwardSync,
    );
    return _recomputeEffective(carId: carId);
  }

  static String _manualLockKey(int carId) =>
      'car_${carId}_mileage_manual_lock_until';

  static Future<bool> isManualMileageLocked(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.tryParse(prefs.getString(_manualLockKey(carId)) ?? '');
    return until != null && DateTime.now().isBefore(until);
  }

  static Future<double> getSatelliteDeltaKm(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_satelliteKmKey(carId)) ?? 0.0;
  }

  static Future<int> getEffectiveMileage({
    required int carId,
    required int fallbackBaseMileage,
  }) async {
    await getManualBaseMileage(carId: carId, fallbackBaseMileage: fallbackBaseMileage);
    return _recomputeEffective(carId: carId);
  }

  static Future<int> _recomputeEffective({required int carId}) async {
    final prefs = await SharedPreferences.getInstance();
    final base = prefsTryGetInt(prefs, _baseKey(carId)) ?? 0;
    final satellite = prefs.getDouble(_satelliteKmKey(carId)) ?? 0.0;
    final effective = math.max(0, base + satellite.round());
    await prefs.setInt(_effectiveKey(carId), effective);
    return effective;
  }

  static Future<int> updateFromTelemetryPoint({
    required int carId,
    required int fallbackBaseMileage,
    required double latitude,
    required double longitude,
    String? timestampIso,
  }) async {
    // Lock только блокирует откат базы с сервера — GPS-накопление всегда идёт.
    final prefs = await SharedPreferences.getInstance();
    await getManualBaseMileage(carId: carId, fallbackBaseMileage: fallbackBaseMileage);

    final prevLat = prefs.getDouble(_lastLatKey(carId));
    final prevLon = prefs.getDouble(_lastLonKey(carId));
    final prevTs = prefs.getString(_lastTsKey(carId));

    if (!GpsSegmentFilter.isTrustworthyCoord(latitude, longitude)) {
      return _recomputeEffective(carId: carId);
    }

    // Дедупликация: та же телеметрическая точка по timestamp.
    if (timestampIso != null &&
        timestampIso.isNotEmpty &&
        prevTs != null &&
        prevTs == timestampIso) {
      return _recomputeEffective(carId: carId);
    }

    if (prevLat != null && prevLon != null) {
      final distanceKm = _haversineKm(prevLat, prevLon, latitude, longitude);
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
      }
    }

    // Всегда сдвигаем опорную точку на новую координату (даже если сегмент — прострел),
    // иначе следующая точка считается от старой позиции и пробег раздувается.
    await prefs.setDouble(_lastLatKey(carId), latitude);
    await prefs.setDouble(_lastLonKey(carId), longitude);
    if (timestampIso != null && timestampIso.isNotEmpty) {
      await prefs.setString(_lastTsKey(carId), timestampIso);
    }

    return _recomputeEffective(carId: carId);
  }

  /// Накопить пробег по пакету точек трека (один проход, как линия на карте).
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

    // Lock не останавливает накопление трека — только защищает базу от отката.
    final prefs = await SharedPreferences.getInstance();
    await getManualBaseMileage(carId: carId, fallbackBaseMileage: fallbackBaseMileage);

    final lastProcessedRaw = prefs.getString(_lastTrackTsProcessedKey(carId));
    final lastProcessed = DateTime.tryParse(lastProcessedRaw ?? '');

    final parsed = <GpsTrackPoint>[];
    for (final item in items) {
      if (item is! Map) continue;
      final m = Map<String, dynamic>.from(item);
      final latVal = m['latitude'];
      final lonVal = m['longitude'];
      if (latVal is! num || lonVal is! num) continue;
      final lat = latVal.toDouble();
      final lon = lonVal.toDouble();
      if (!GpsSegmentFilter.isTrustworthyCoord(lat, lon)) continue;

      final ts = DateTime.tryParse(m['timestamp']?.toString() ?? '');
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

    // Стыковка с последней обработанной точкой (не дублируем первую точку пакета).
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

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  static double _degToRad(double d) => d * math.pi / 180.0;
}
