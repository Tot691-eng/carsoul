import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';
import 'economy_mileage_cache.dart';
import 'virtual_odometer_service.dart';

/// Slim catchup одометра по `/telemetry/{id}/track` (паритет Android MileageSync).
class MileageCatchupService {
  MileageCatchupService._();

  static bool _running = false;

  static String _lockKey(int carId) => 'car_${carId}_odometer_catchup_lock';
  static String _lastSyncKey(int carId) => 'car_${carId}_odometer_last_sync';

  static Future<bool> _tryLock(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.tryParse(prefs.getString(_lockKey(carId)) ?? '');
    if (until != null && DateTime.now().isBefore(until)) return false;
    await prefs.setString(
      _lockKey(carId),
      DateTime.now().add(const Duration(minutes: 2)).toIso8601String(),
    );
    return true;
  }

  /// Один проход: если с прошлого sync прошло >15 мин — подтянуть трек.
  static Future<int?> runIfNeeded({
    required ApiClient api,
    required int carId,
    required int fallbackBaseMileage,
  }) async {
    if (api.accessToken == null || api.accessToken!.isEmpty) return null;
    if (_running) {
      return VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );
    }
    if (!await _tryLock(carId)) {
      return VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );
    }
    if (await EconomyMileageCache.shouldSkipCatchup(carId)) {
      return VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );
    }
    _running = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().toUtc();
      final lastSync =
          DateTime.tryParse(prefs.getString(_lastSyncKey(carId)) ?? '');
      final from = lastSync ?? now.subtract(const Duration(hours: 6));
      final gap = now.difference(from);
      if (gap.inMinutes < 15 && lastSync != null) {
        return VirtualOdometerService.getEffectiveMileage(
          carId: carId,
          fallbackBaseMileage: fallbackBaseMileage,
        );
      }

      final limit = (gap.inMinutes.clamp(1, 720) * 2).clamp(80, 600);
      final res = await api.telemetryTrack(
        carId,
        fromIso: from.toIso8601String(),
        toIso: now.toIso8601String(),
        limit: limit,
      );
      final items = res['items'];
      if (items is List && items.isNotEmpty) {
        await VirtualOdometerService.updateFromTrackItems(
          carId: carId,
          fallbackBaseMileage: fallbackBaseMileage,
          items: items,
        );
      }
      await prefs.setString(_lastSyncKey(carId), now.toIso8601String());
      await EconomyMileageCache.markCatchupDone(carId);
      return VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );
    } catch (_) {
      return VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallbackBaseMileage,
      );
    } finally {
      _running = false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lockKey(carId));
    }
  }
}
