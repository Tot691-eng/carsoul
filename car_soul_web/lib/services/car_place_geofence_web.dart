import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/saved_place.dart';
import '../utils/saved_places_storage.dart';

/// Foreground геозоны сохранённых мест (паритет Android CarPlaceGeofenceService).
///
/// Работает по координатам **трекера** пока вкладка открыта.
/// Фоновый phone GPS в браузере — BROWSER_LIMIT (не эмулируем).
class CarPlaceGeofenceWeb {
  CarPlaceGeofenceWeb._();

  static const double radiusM = 300;
  /// Минимальное время внутри зоны перед сообщением (антишум GPS).
  static const Duration dwell = Duration(seconds: 180);
  static const Duration placeCooldown = Duration(hours: 4);
  static const Duration globalCooldown = Duration(hours: 2);
  static const int maxMessagesPerDay = 3;

  static String _insideKey(int carId, String placeId) =>
      'web_geo_in_${carId}_$placeId';
  static String _enterAtKey(int carId, String placeId) =>
      'web_geo_enter_${carId}_$placeId';
  static String _placeMsgKey(int carId, String placeId) =>
      'web_geo_msg_${carId}_$placeId';
  static String _globalDayKey(int carId) => 'web_geo_day_$carId';
  static String _globalLastKey(int carId) => 'web_geo_last_$carId';
  static String _lastTickKey(int carId) => 'web_geo_tick_$carId';

  static double haversineM(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371000.0;
    final p1 = lat1 * math.pi / 180;
    final p2 = lat2 * math.pi / 180;
    final dp = (lat2 - lat1) * math.pi / 180;
    final dl = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dp / 2) * math.sin(dp / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static String _classify(SavedPlace place) {
    final name = place.name.toLowerCase();
    if (place.iconId == SavedPlaceIcons.home ||
        name.contains('дом') ||
        name.contains('квартир')) {
      return 'home';
    }
    if (place.iconId == SavedPlaceIcons.work ||
        name.contains('работ') ||
        name.contains('офис')) {
      return 'work';
    }
    if (place.iconId == SavedPlaceIcons.cottage || name.contains('дач')) {
      return 'cottage';
    }
    return 'other';
  }

  static String _lineFor(SavedPlace place, String kind, String carLabel) {
    final n = place.name.trim().isEmpty
        ? 'точке'
        : '«${place.name.trim()}»';
    switch (kind) {
      case 'home':
        return 'Мы дома. Я рядом — если что, напиши.\n\n— $carLabel';
      case 'work':
        return 'Мы на работе. Удачного дня!\n\n— $carLabel';
      case 'cottage':
        return 'Мы на даче. Хорошего отдыха!\n\n— $carLabel';
      default:
        return 'Мы у твоей точки $n. Всё в порядке, я на связи.\n\n— $carLabel';
    }
  }

  /// Проверка позиции авто; при dwell ≥ 180 с внутри 300 м — сообщение.
  static Future<String?> maybeEnterMessage({
    required int carId,
    required String userEmail,
    required String carLabel,
    required double latitude,
    required double longitude,
  }) async {
    if (carId <= 0) return null;
    final prefs = await SharedPreferences.getInstance();
    final places = await SavedPlacesStorage.load(
      prefs: prefs,
      userEmail: userEmail,
    );
    if (places.isEmpty) return null;

    final now = DateTime.now();
    final lastTickRaw = prefs.getString(_lastTickKey(carId));
    final lastTick =
        lastTickRaw != null ? DateTime.tryParse(lastTickRaw) : null;
    final staleSession =
        lastTick == null || now.difference(lastTick) > const Duration(hours: 2);

    final day =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final dayKey = _globalDayKey(carId);
    final dayRaw = prefs.getString(dayKey);
    var dayCount = 0;
    if (dayRaw != null && dayRaw.startsWith('$day:')) {
      dayCount = int.tryParse(dayRaw.split(':').last) ?? 0;
    }
    if (dayCount >= maxMessagesPerDay) {
      await prefs.setString(_lastTickKey(carId), now.toIso8601String());
      return null;
    }

    final lastAny = prefs.getString(_globalLastKey(carId));
    final lastAnyDt = lastAny != null ? DateTime.tryParse(lastAny) : null;
    if (lastAnyDt != null && now.difference(lastAnyDt) < globalCooldown) {
      await prefs.setString(_lastTickKey(carId), now.toIso8601String());
      return null;
    }

    SavedPlace? readyPlace;
    for (final place in places) {
      final dist =
          haversineM(latitude, longitude, place.latitude, place.longitude);
      final inside = dist <= radiusM;
      final wasInside = prefs.getBool(_insideKey(carId, place.id)) ?? false;

      if (inside) {
        if (!wasInside || staleSession) {
          await prefs.setBool(_insideKey(carId, place.id), true);
          await prefs.setString(
            _enterAtKey(carId, place.id),
            now.toIso8601String(),
          );
        } else {
          final enterRaw = prefs.getString(_enterAtKey(carId, place.id));
          final enterAt =
              enterRaw != null ? DateTime.tryParse(enterRaw) : null;
          final dwellOk =
              enterAt != null && now.difference(enterAt) >= dwell;
          if (dwellOk) {
            final lastMsg = prefs.getString(_placeMsgKey(carId, place.id));
            final lastMsgDt =
                lastMsg != null ? DateTime.tryParse(lastMsg) : null;
            if (lastMsgDt == null ||
                now.difference(lastMsgDt) >= placeCooldown) {
              readyPlace = place;
              break;
            }
          }
        }
      } else {
        await prefs.setBool(_insideKey(carId, place.id), false);
        await prefs.remove(_enterAtKey(carId, place.id));
      }
    }
    await prefs.setString(_lastTickKey(carId), now.toIso8601String());

    if (readyPlace == null) return null;
    final kind = _classify(readyPlace);
    final text = _lineFor(
      readyPlace,
      kind,
      carLabel.trim().isEmpty ? 'Car Soul' : carLabel.trim(),
    );
    await prefs.setString(
      _placeMsgKey(carId, readyPlace.id),
      now.toIso8601String(),
    );
    await prefs.setString(_globalLastKey(carId), now.toIso8601String());
    await prefs.setString(dayKey, '$day:${dayCount + 1}');
    return text;
  }
}
