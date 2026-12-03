import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';

/// Регион поиска ZZap по геолокации (кэш 12 ч) — как Android.
class ZzapRegionService {
  static const codeRegionKey = 'zzap_code_region_v1';
  static const regionLabelKey = 'zzap_region_label_v1';
  static const regionCityKey = 'zzap_region_city_v1';
  static const regionCachedAtKey = 'zzap_region_cached_at_v1';
  static const defaultCodeRegion = 1;
  static const _cacheTtl = Duration(hours: 12);

  static Future<({int codeRegion, String label, String? city})> resolve(
    ApiClient api, {
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (!forceRefresh) {
      final cached = prefs.getInt(codeRegionKey);
      final ts = prefs.getInt(regionCachedAtKey) ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - ts;
      if (cached != null && cached > 0 && age < _cacheTtl.inMilliseconds) {
        return (
          codeRegion: cached,
          label: prefs.getString(regionLabelKey) ?? '',
          city: prefs.getString(regionCityKey),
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
      if (perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always) {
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
    final code =
        (res['code_region'] as num?)?.toInt() ?? defaultCodeRegion;
    final label = res['class_region']?.toString() ?? '';
    final city = res['city']?.toString();

    await prefs.setInt(codeRegionKey, code);
    await prefs.setString(regionLabelKey, label);
    await prefs.setInt(
      regionCachedAtKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    if (city != null && city.isNotEmpty) {
      await prefs.setString(regionCityKey, city);
    }

    return (codeRegion: code, label: label, city: city);
  }
}
