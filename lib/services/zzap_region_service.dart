import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';
import 'api_service.dart';

/// Регион поиска ZZap по геолокации / городу (кэш 12 ч).
class ZzapRegionService {
  static const _cacheTtl = Duration(hours: 12);

  static Future<({int codeRegion, String label, String? city})> resolve(
    ApiService api, {
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (!forceRefresh) {
      final cached = prefs.getInt(AppConstants.zzapCodeRegionKey);
      final ts = prefs.getInt(AppConstants.zzapRegionCachedAtKey) ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - ts;
      if (cached != null && cached > 0 && age < _cacheTtl.inMilliseconds) {
        return (
          codeRegion: cached,
          label: prefs.getString(AppConstants.zzapRegionLabelKey) ?? '',
          city: prefs.getString(AppConstants.zzapRegionCityKey),
        );
      }
    }

    double? lat;
    double? lon;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 10),
          ),
        );
        lat = pos.latitude;
        lon = pos.longitude;
      }
    } catch (_) {}

    final res = await api.resolvePartsRegion(lat: lat, lon: lon);
    final code = (res['code_region'] as num?)?.toInt() ?? AppConstants.zzapDefaultCodeRegion;
    final label = res['class_region']?.toString() ?? '';
    final city = res['city']?.toString();

    await prefs.setInt(AppConstants.zzapCodeRegionKey, code);
    await prefs.setString(AppConstants.zzapRegionLabelKey, label);
    await prefs.setInt(AppConstants.zzapRegionCachedAtKey, DateTime.now().millisecondsSinceEpoch);
    if (city != null && city.isNotEmpty) {
      await prefs.setString(AppConstants.zzapRegionCityKey, city);
    }

    return (codeRegion: code, label: label, city: city);
  }

  static Future<int> codeRegion(ApiService api) async {
    final r = await resolve(api);
    return r.codeRegion;
  }
}
