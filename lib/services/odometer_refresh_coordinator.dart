import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import 'mileage_sync_service.dart';
import 'telemetry_poll_gate.dart';
import 'virtual_odometer_service.dart';

/// Единый планировщик обновления одометра: один канал вместо трёх таймеров.
///
/// - UI-тик каждые [uiTickInterval] — только локальный пересчёт (без сети).
/// - Синхронизация с сервером: [drivingSyncInterval] в движении,
///   [parkedSyncInterval] на стоянке.
class OdometerRefreshCoordinator {
  OdometerRefreshCoordinator._();

  /// Как часто экраны проверяют, не пора ли синхронизировать.
  static const Duration uiTickInterval = Duration(seconds: 30);

  /// Машина едет — сверка с сервером (пробег уже копится по /location).
  static const Duration drivingSyncInterval = Duration(minutes: 3);

  /// На стоянке — реже: cars.current_mileage + push дельты на сервер.
  static const Duration parkedSyncInterval = Duration(minutes: 5);

  static String _uiSyncKey(int carId) => 'car_${carId}_odometer_ui_last_sync';

  static Future<bool> isDriving(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    final ign = prefs.getBool('car_${carId}_last_ignition_on') ?? false;
    final speed =
        double.tryParse(prefs.getString('car_${carId}_last_speed_kmh') ?? '') ??
            0;
    return ign || speed >= 2.0;
  }

  static Duration syncIntervalFor({required bool driving}) =>
      driving ? drivingSyncInterval : parkedSyncInterval;

  /// Локальный effective-пробег без API (мгновенно для UI).
  static Future<int> readLocalEffective({
    required int carId,
    required int fallbackMileage,
  }) {
    return VirtualOdometerService.getEffectiveMileage(
      carId: carId,
      fallbackBaseMileage: fallbackMileage,
    );
  }

  /// Полная синхронизация с сервером/треком, если прошёл интервал или [force].
  /// [allowTrackCatchup] = false — лёгкий режим для вкладки «Сервис» (без /track).
  static Future<int?> syncWithServerIfDue({
    required AuthProvider auth,
    required int carId,
    required int fallbackMileage,
    bool force = false,
    bool allowTrackCatchup = true,
  }) async {
    if (carId <= 0) return null;
    final api = auth.apiService;
    if (auth.isOfflineStyleAccount ||
        api.token == null ||
        api.token!.isEmpty ||
        api.token == 'demo_token' ||
        api.token == 'test2_token' ||
        api.token == 'test_access_token' ||
        api.token == 'admin_access_token') {
      return readLocalEffective(carId: carId, fallbackMileage: fallbackMileage);
    }

    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final last = DateTime.tryParse(prefs.getString(_uiSyncKey(carId)) ?? '');
    final driving = await isDriving(carId);
    final interval = syncIntervalFor(driving: driving);

    if (!force && last != null && now.difference(last) < interval) {
      return readLocalEffective(carId: carId, fallbackMileage: fallbackMileage);
    }

    if (!TelemetryPollGate.allowOdometerSync) {
      return readLocalEffective(carId: carId, fallbackMileage: fallbackMileage);
    }

    final synced = await MileageSyncService.syncVirtualOdometerCatchup(
      auth: auth,
      carId: carId,
      fallbackBaseMileage: fallbackMileage,
      allowTrackCatchup: allowTrackCatchup,
    );
    await prefs.setString(_uiSyncKey(carId), now.toIso8601String());
    return synced ??
        await readLocalEffective(carId: carId, fallbackMileage: fallbackMileage);
  }
}
