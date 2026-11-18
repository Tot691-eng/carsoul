import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';

/// Хранение путей к мультяшным аватарам машины (локально, по carId и настроению).
class AvatarManager {
  AvatarManager._();

  static const List<String> moodKeys = [
    'joyful',
    'calm',
    'tired',
    'alert',
    'sleepy',
  ];

  static final Map<String, String> _pathCache = {};

  static String _moodPrefsKey(int carId, String moodKey) =>
      'car_${carId}_${AppConstants.cartoonAvatarMoodPrefix}$moodKey';

  static String _generatedFlagKey(int carId) =>
      'car_${carId}_${AppConstants.cartoonAvatarGeneratedSuffix}';

  /// Имя файла базового аватара (после стилизации, до mood-фильтров).
  static String baseFileName(int carId) => 'avatar_$carId.jpg';

  static String moodFileName(int carId, String moodKey) =>
      'avatar_${carId}_$moodKey.jpg';

  static Future<bool> hasCartoonAvatar(int carId) async {
    if (carId <= 0) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_generatedFlagKey(carId)) == true) {
      for (final mood in moodKeys) {
        final path = await getMoodAvatarPath(carId, mood);
        if (path != null) return true;
      }
    }
    return false;
  }

  static Future<String?> getMoodAvatarPath(int carId, String moodKey) async {
    if (carId <= 0) return null;
    final normalized = moodKey.trim().toLowerCase();
    final cacheKey = '$carId|$normalized';
    final cached = _pathCache[cacheKey];
    if (cached != null && await File(cached).exists()) return cached;

    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_moodPrefsKey(carId, normalized));
    if (stored != null && stored.isNotEmpty && await File(stored).exists()) {
      _pathCache[cacheKey] = stored;
      return stored;
    }
    _pathCache.remove(cacheKey);
    return null;
  }

  /// Совместимость с ТЗ: путь к базовому аватару (calm по умолчанию).
  static Future<String?> getAvatarPath(int carId) =>
      getMoodAvatarPath(carId, 'calm');

  static Future<void> saveMoodAvatarPath(
    int carId,
    String moodKey,
    String path,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = moodKey.trim().toLowerCase();
    await prefs.setString(_moodPrefsKey(carId, normalized), path);
    _pathCache['$carId|$normalized'] = path;
  }

  static Future<void> saveAvatarPath(int carId, String path) async {
    await saveMoodAvatarPath(carId, 'calm', path);
  }

  static Future<void> markGenerated(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_generatedFlagKey(carId), true);
  }

  static Future<void> clearAvatar(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    for (final mood in moodKeys) {
      final key = _moodPrefsKey(carId, mood);
      final path = prefs.getString(key);
      if (path != null && path.isNotEmpty) {
        try {
          final f = File(path);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      await prefs.remove(key);
      _pathCache.remove('$carId|$mood');
    }
    await prefs.remove(_generatedFlagKey(carId));
  }

  static void evictCache([int? carId]) {
    if (carId == null) {
      _pathCache.clear();
      return;
    }
    _pathCache.removeWhere((k, _) => k.startsWith('$carId|'));
  }
}
