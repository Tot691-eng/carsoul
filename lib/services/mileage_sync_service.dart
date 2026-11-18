import 'package:shared_preferences/shared_preferences.dart';
import '../services/virtual_odometer_service.dart';
import '../services/api_service.dart';
import '../services/telemetry_track_loader.dart';
import '../providers/auth_provider.dart';
import '../utils/prefs_parsing.dart';

/// Синхронизирует пробег с сервером и с последней точкой телематики.
class MileageSyncService {
  static bool _catchupRunning = false;
  static String odometerLastSyncPrefsKey(int carId) =>
      'car_${carId}_odometer_last_sync_utc';

  static String _catchupLockKey(int carId) => 'car_${carId}_odometer_catchup_lock';

  /// Не даём UI и фоновой задаче одновременно накручивать пробег по одному треку.
  static Future<bool> _tryAcquireCatchupLock(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.tryParse(prefs.getString(_catchupLockKey(carId)) ?? '');
    if (until != null && DateTime.now().isBefore(until)) return false;
    await prefs.setString(
      _catchupLockKey(carId),
      DateTime.now().add(const Duration(seconds: 50)).toIso8601String(),
    );
    return true;
  }

  static Future<void> _releaseCatchupLock(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_catchupLockKey(carId));
  }

  static String serverMileageCacheKey(int carId) =>
      'car_${carId}_server_current_mileage';

  static int? _parseMileage(dynamic raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '');
  }

  /// cars.current_mileage изменился на сервере (админка / API) с прошлого чтения.
  static bool serverMileageChanged(int? cached, int serverMileage) =>
      cached == null || cached != serverMileage;

  /// Админка или API уменьшили пробег — сбрасываем локальную GPS-дельту.
  /// Мелкий откат 1–5 км считаем гонкой/шумом: не затираем локальный прогресс.
  static bool serverMileageLowered(int? cached, int serverMileage) =>
      cached != null && serverMileage < cached && (cached - serverMileage) > 5;

  static bool _isAuthoritativeServerChange(int? cached, int serverMileage) =>
      serverMileageChanged(cached, serverMileage) ||
      serverMileageLowered(cached, serverMileage);

  /// Сложить локальную GPS-дельту в новую базу (не терять накопленные км).
  static Future<int> _foldLocalProgressIntoBase({
    required int carId,
    required int serverOrCanonical,
    required int fallbackBaseMileage,
    bool lockAgainstUpwardSync = false,
  }) {
    return VirtualOdometerService.foldProgressIntoBase(
      carId: carId,
      serverOrCanonical: serverOrCanonical,
      fallbackBaseMileage: fallbackBaseMileage,
      lockAgainstUpwardSync: lockAgainstUpwardSync,
    );
  }

  static bool _isLocalOnlyToken(String? token) =>
      token == null ||
      token.isEmpty ||
      token == 'demo_token' ||
      token == 'test2_token' ||
      token == 'test_access_token' ||
      token == 'admin_access_token';

  static Future<int?> syncOdometerAuthoritativeWithApi({
    required ApiService api,
    required int carId,
    required int fallbackBaseMileage,
    bool includeTelemetryLocation = true,
  }) async {
    if (_isLocalOnlyToken(api.token)) {
      return null;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = serverMileageCacheKey(carId);
      final lastCached = prefsTryGetInt(prefs, cacheKey);

      final carJson = await api.getCarById(carId).timeout(
        const Duration(seconds: 8),
        onTimeout: () => <String, dynamic>{},
      );
      var serverMileage = _parseMileage(carJson['current_mileage']);
      if (serverMileage == null && carJson.isEmpty) return null;
      serverMileage ??= fallbackBaseMileage;
      var resolvedServerMileage = serverMileage;

      final lowered = serverMileageLowered(lastCached, resolvedServerMileage);
      final authoritativeChange = _isAuthoritativeServerChange(
        lastCached,
        resolvedServerMileage,
      );

      var canonical = resolvedServerMileage;

      // Не поднимаем пробег из /telemetry/.../location выше cars.current_mileage
      // (там мог остаться старый mileage точки до выравнивания).
      if (!authoritativeChange && includeTelemetryLocation) {
        try {
          final loc = await api.getTelemetryLocation(carId).timeout(
            const Duration(seconds: 6),
            onTimeout: () => <String, dynamic>{},
          );
          final telMileage = _parseMileage(loc['mileage']);
          if (telMileage != null &&
              telMileage > canonical &&
              telMileage <= resolvedServerMileage + 3) {
            canonical = telMileage;
          }
        } catch (_) {}
      }

      final locked = await VirtualOdometerService.isManualMileageLocked(carId);
      if (locked) {
        final localBase = await VirtualOdometerService.getManualBaseMileage(
          carId: carId,
          fallbackBaseMileage: fallbackBaseMileage,
        );
        // Пока активна ручная правка — не поднимаем базу с сервера/телематики.
        if (canonical > localBase) {
          canonical = localBase;
        }
        // Если сервер уже ниже (админка/align) — принимаем.
      }

      if (lowered) {
        // Явное уменьшение (админ/пользователь) — принять и обнулить дельту.
        await VirtualOdometerService.setManualBaseMileage(
          carId: carId,
          baseMileage: canonical,
          resetTelematicsDelta: true,
          lockAgainstUpwardSync: true,
        );
      } else {
        // Рост/то же значение/шум ±5: складываем локальный прогресс.
        final folded = await _foldLocalProgressIntoBase(
          carId: carId,
          serverOrCanonical: canonical,
          fallbackBaseMileage: fallbackBaseMileage,
        );
        // Если локально уже больше сервера на 1–5 км — пушим накопление.
        if (!locked &&
            folded > resolvedServerMileage &&
            folded - resolvedServerMileage <= 5) {
          try {
            await api.updateCarProfile(carId, currentMileage: folded);
            resolvedServerMileage = folded;
          } catch (_) {}
        }
      }
      await prefs.setInt(cacheKey, resolvedServerMileage);

      return VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: canonical,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<int?> syncBaseMileageFromServer({
    required AuthProvider auth,
    required int carId,
    required int fallbackBaseMileage,
    bool includeTelemetryLocation = true,
  }) async {
    if (auth.isOfflineStyleAccount) return null;
    return syncOdometerAuthoritativeWithApi(
      api: auth.apiService,
      carId: carId,
      fallbackBaseMileage: fallbackBaseMileage,
      includeTelemetryLocation: includeTelemetryLocation,
    );
  }

  static Future<int?> syncVirtualOdometerCatchup({
    required AuthProvider auth,
    required int carId,
    required int fallbackBaseMileage,
    bool allowTrackCatchup = true,
  }) async {
    if (auth.isOfflineStyleAccount) return null;
    return syncVirtualOdometerCatchupWithApi(
      api: auth.apiService,
      carId: carId,
      fallbackBaseMileage: fallbackBaseMileage,
      allowTrackCatchup: allowTrackCatchup,
    );
  }

  /// Накопить пробег по одной точке /telemetry/.../location (лёгко, без /track).
  static Future<int?> applyTelemetryLocationForOdometer({
    required int carId,
    required Map<String, dynamic> loc,
    required int fallbackBaseMileage,
  }) async {
    final lat = (loc['latitude'] as num?)?.toDouble();
    final lon = (loc['longitude'] as num?)?.toDouble();
    if (lat == null || lon == null) return null;

    final ts = loc['timestamp']?.toString();
    final effective = await VirtualOdometerService.updateFromTelemetryPoint(
      carId: carId,
      fallbackBaseMileage: fallbackBaseMileage,
      latitude: lat,
      longitude: lon,
      timestampIso: ts,
    );

    // Одометр трекера (Galileosky/DTM), если есть — не выше cars.current_mileage + 3 км.
    final telMileage = _parseMileage(loc['mileage']);
    if (telMileage != null && telMileage > effective) {
      final locked = await VirtualOdometerService.isManualMileageLocked(carId);
      if (locked) return effective;
      final prefs = await SharedPreferences.getInstance();
      final serverCached = prefsTryGetInt(prefs, serverMileageCacheKey(carId));
      final cap = (serverCached ?? fallbackBaseMileage) + 3;
      if (telMileage <= cap) {
        // Складываем прогресс, не сбрасывая накопленную дельту «в ноль без учёта».
        return _foldLocalProgressIntoBase(
          carId: carId,
          serverOrCanonical: telMileage,
          fallbackBaseMileage: fallbackBaseMileage,
        );
      }
    }
    return effective;
  }

  /// Тяжёлый /track — только после долгого простоя приложения (офлайн-догон).
  static bool needsTrackCatchup(DateTime? lastSyncUtc, DateTime nowUtc) {
    if (lastSyncUtc == null) return true;
    return nowUtc.difference(lastSyncUtc) > const Duration(minutes: 45);
  }

  static int trackLimitForGap(Duration gap) {
    final mins = gap.inMinutes.clamp(1, 720);
    return (mins * 2).clamp(80, 600);
  }

  static Future<int?> syncVirtualOdometerCatchupWithApi({
    required ApiService api,
    required int carId,
    required int fallbackBaseMileage,
    bool allowTrackCatchup = true,
  }) async {
    if (_isLocalOnlyToken(api.token)) {
      return null;
    }

    if (_catchupRunning) {
      return VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );
    }
    if (!await _tryAcquireCatchupLock(carId)) {
      return VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );
    }
    _catchupRunning = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastSyncKey = odometerLastSyncPrefsKey(carId);
      final cacheKey = serverMileageCacheKey(carId);
      final nowUtc = DateTime.now().toUtc();
      final lastSyncUtc = DateTime.tryParse(prefs.getString(lastSyncKey) ?? '');
      final fromUtc = lastSyncUtc ?? nowUtc.subtract(const Duration(hours: 6));

      final lastCached = prefsTryGetInt(prefs, cacheKey);
      int rawServerMileage = lastCached ?? fallbackBaseMileage;
      var authoritativeChange = false;

      try {
        // Короткий таймаут: «Сервис» не должен ждать полный _defaultTimeout×ретраи.
        final carJson = await api.getCarById(carId).timeout(
          const Duration(seconds: 8),
          onTimeout: () => <String, dynamic>{},
        );
        // Пустой ответ/таймаут — не подставляем fallback как «серверный» пробег,
        // иначе после правки в админке локальный старый UI снова затрёт базу.
        final serverMileage = _parseMileage(carJson['current_mileage']);
        if (serverMileage != null) {
          rawServerMileage = serverMileage;

          authoritativeChange = _isAuthoritativeServerChange(
            lastCached,
            serverMileage,
          );

          if (authoritativeChange) {
            final locked =
                await VirtualOdometerService.isManualMileageLocked(carId);
            if (locked) {
              final localBase =
                  await VirtualOdometerService.getManualBaseMileage(
                carId: carId,
                fallbackBaseMileage: fallbackBaseMileage,
              );
              if (serverMileage > localBase) {
                // Ручная правка важнее — не откатываем вверх; пушим локальное на сервер.
                try {
                  await api.updateCarProfile(
                    carId,
                    currentMileage: localBase,
                  );
                  await prefs.setInt(cacheKey, localBase);
                } catch (_) {
                  await prefs.setInt(cacheKey, localBase);
                }
              } else {
                await VirtualOdometerService.setManualBaseMileage(
                  carId: carId,
                  baseMileage: serverMileage,
                  resetTelematicsDelta: true,
                  lockAgainstUpwardSync: true,
                );
                await prefs.setInt(cacheKey, serverMileage);
              }
            } else {
              final lowered =
                  serverMileageLowered(lastCached, serverMileage);
              if (lowered) {
                await VirtualOdometerService.setManualBaseMileage(
                  carId: carId,
                  baseMileage: serverMileage,
                  resetTelematicsDelta: true,
                  lockAgainstUpwardSync: true,
                );
              } else {
                await _foldLocalProgressIntoBase(
                  carId: carId,
                  serverOrCanonical: serverMileage,
                  fallbackBaseMileage: fallbackBaseMileage,
                );
              }
              await prefs.setInt(cacheKey, serverMileage);
            }
          } else {
            var mileage = serverMileage;
            try {
              final loc = await api.getTelemetryLocation(carId).timeout(
                const Duration(seconds: 6),
                onTimeout: () => <String, dynamic>{},
              );
              final telMileage = _parseMileage(loc['mileage']);
              if (telMileage != null &&
                  telMileage > mileage &&
                  telMileage <= serverMileage + 3) {
                mileage = telMileage;
              }
            } catch (_) {}

            final currentBase = await VirtualOdometerService.getManualBaseMileage(
              carId: carId,
              fallbackBaseMileage: fallbackBaseMileage,
            );
            final locked =
                await VirtualOdometerService.isManualMileageLocked(carId);
            // Подтягиваем сервер/тел. вверх, сохраняя локальную GPS-дельту (fold).
            if (!locked && mileage > currentBase) {
              await _foldLocalProgressIntoBase(
                carId: carId,
                serverOrCanonical: mileage,
                fallbackBaseMileage: fallbackBaseMileage,
              );
            }
            await prefs.setInt(cacheKey, serverMileage);
          }
        }
      } catch (_) {}

      final v2MigKey = 'car_${carId}_odometer_v2_migrated';
      if (!(prefs.getBool(v2MigKey) ?? false)) {
        final base = await VirtualOdometerService.getManualBaseMileage(
          carId: carId,
          fallbackBaseMileage: fallbackBaseMileage,
        );
        await VirtualOdometerService.setManualBaseMileage(
          carId: carId,
          baseMileage: base,
          resetTelematicsDelta: true,
        );
        await prefs.setBool(v2MigKey, true);
      }

      List<dynamic> lastTrackItems = const <dynamic>[];
      final syncGap = lastSyncUtc != null
          ? nowUtc.difference(lastSyncUtc)
          : const Duration(hours: 6);
      // Тяжёлый /track — только когда явно разрешено (карта/фон), не с вкладки «Сервис».
      if (!authoritativeChange &&
          allowTrackCatchup &&
          needsTrackCatchup(lastSyncUtc, nowUtc)) {
        try {
          final items = await TelemetryTrackLoader.fetchPoints(
            api: api,
            carId: carId,
            fromUtc: fromUtc,
            toUtc: nowUtc,
            pageLimit: trackLimitForGap(syncGap),
            maxPages: 2,
          ).timeout(
            const Duration(seconds: 10),
            onTimeout: () => const <Map<String, dynamic>>[],
          );
          lastTrackItems = items;
          await VirtualOdometerService.updateFromTrackItems(
            carId: carId,
            fallbackBaseMileage: fallbackBaseMileage,
            items: items,
          );
        } catch (_) {}
      }

      await prefs.setString(lastSyncKey, nowUtc.toIso8601String());
      final effective = await VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );

      if (!authoritativeChange) {
        try {
          const minDeltaKm = 1;
          const pushThrottle = Duration(minutes: 5);
          final pushTsKey = 'car_${carId}_odometer_last_push_utc';
          final lastPushUtc = DateTime.tryParse(prefs.getString(pushTsKey) ?? '');
          final canPush =
              lastPushUtc == null || nowUtc.difference(lastPushUtc) > pushThrottle;

          final deltaKm = effective - rawServerMileage;

          // Пушим рост даже без флага «в движении» — иначе пробег на сервере
          // не растёт, если ignition/speed в prefs устарели.
          if (canPush &&
              effective > rawServerMileage &&
              deltaKm >= minDeltaKm &&
              deltaKm <= 150) {
            await api.updateCarProfile(carId, currentMileage: effective);
            await prefs.setString(pushTsKey, nowUtc.toIso8601String());
            await prefs.setInt(cacheKey, effective);
            await VirtualOdometerService.foldProgressIntoBase(
              carId: carId,
              serverOrCanonical: effective,
              fallbackBaseMileage: fallbackBaseMileage,
            );
          }
        } catch (_) {}
      }

      return effective;
    } finally {
      _catchupRunning = false;
      await _releaseCatchupLock(carId);
    }
  }
}
