import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'virtual_odometer_service.dart';

/// Километры за день без трекера: только пока приложение на экране.
/// Сегмент принимается, если скорость и длина правдоподобны. Иначе точка отбрасывается.
class PhoneDayKmService {
  PhoneDayKmService._();

  static String _latKey(int carId) => 'car_${carId}_phone_km_lat';
  static String _lonKey(int carId) => 'car_${carId}_phone_km_lon';
  static String _tsKey(int carId) => 'car_${carId}_phone_km_ts';
  static String _sumKey(int carId, String ymd) => 'car_${carId}_phone_km_sum_$ymd';

  static Future<void> sample(int carId) async {
    if (carId <= 0) return;
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (!pos.latitude.isFinite || !pos.longitude.isFinite) return;
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final prevLat = prefs.getDouble(_latKey(carId));
      final prevLon = prefs.getDouble(_lonKey(carId));
      final prevTs = DateTime.tryParse(prefs.getString(_tsKey(carId)) ?? '');
      await prefs.setDouble(_latKey(carId), pos.latitude);
      await prefs.setDouble(_lonKey(carId), pos.longitude);
      await prefs.setString(_tsKey(carId), now.toIso8601String());
      if (prevLat == null || prevLon == null || prevTs == null) return;

      final dtSec = now.difference(prevTs).inSeconds;
      // Слишком редко или слишком часто — сегмент ненадёжен.
      if (dtSec < 20 || dtSec > 20 * 60) return;
      final meters = Geolocator.distanceBetween(
        prevLat,
        prevLon,
        pos.latitude,
        pos.longitude,
      );
      if (!meters.isFinite) return;
      final km = meters / 1000.0;
      if (km < 0.04 || km > 8) return;
      final speed = km / (dtSec / 3600.0);
      if (speed < 4 || speed > 130) return;

      final ymd = '${now.year}-${now.month}-${now.day}';
      final sum = (prefs.getDouble(_sumKey(carId, ymd)) ?? 0) + km;
      await prefs.setDouble(_sumKey(carId, ymd), sum);
      final rounded = sum.round();
      if (rounded < 1) return;
      await VirtualOdometerService.mergeDailyKmLedger(carId, {
        DateTime(now.year, now.month, now.day): rounded,
      });
    } catch (_) {}
  }
}
