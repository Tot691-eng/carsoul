import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import 'car_life_engagement_service.dart';
import 'car_living_context_service.dart';

/// Кэш погоды для проактивных реплик и подсказок в чате.
class CarWeatherEngagementService {
  CarWeatherEngagementService._();

  static String _snapshotKey(int carId) => 'car_${carId}_weather_snapshot';
  static String _pushDayKey(int carId) => 'car_${carId}_wx_push_day';
  static String _pushSevKey(int carId) => 'car_${carId}_wx_push_sev';
  static String _tomorrowDayKey(int carId) => 'car_${carId}_wx_tomorrow_day';

  static Future<void> persistSnapshot(
    SharedPreferences prefs,
    int carId,
    Map<String, dynamic> data,
  ) async {
    final withTs = Map<String, dynamic>.from(data);
    if ((withTs['fetched_at'] ?? '').toString().trim().isEmpty) {
      withTs['fetched_at'] = DateTime.now().toIso8601String();
    }
    await prefs.setString(_snapshotKey(carId), jsonEncode(withTs));
  }

  static bool _isFemale(SharedPreferences prefs, Car car) =>
      (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase() ==
      'female';

  static String _ymd(DateTime d) {
    final l = d.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  }

  /// Вечернее окно для брифинга «на завтра» (18:00–22:59).
  static bool inTomorrowBriefingWindow(DateTime now) =>
      now.hour >= 18 && now.hour <= 22;

  /// Построить алерт без записи day/severity — mark после успешной доставки.
  static Future<({CarEngagementMessage message, int priority})?> peekWeatherAlert({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    final raw = prefs.getString(_snapshotKey(car.id));
    if (raw == null || raw.isEmpty) return null;
    late final Map<String, dynamic> m;
    try {
      m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }

    final at = DateTime.tryParse(m['fetched_at']?.toString() ?? '');
    if (at == null) return null;
    if (DateTime.now().difference(at) > const Duration(hours: 3)) return null;

    final code = (m['weather_code'] as num?)?.toInt() ?? 0;
    final icon = (m['icon_key'] ?? '').toString();
    final wind = (m['wind_kmh'] as num?)?.toDouble() ?? 0.0;
    final snowCm = (m['snowfall_cm'] as num?)?.toDouble() ?? 0.0;
    final temp = (m['temperature_c'] as num?)?.toDouble();
    final isFemale = _isFemale(prefs, car);
    final risk = isFemale ? 'рисковала' : 'рисковал';
    const worried = 'Переживаю чуть сильнее обычного';
    final iceForecast = icon == 'ice_rain' || code == 66 || code == 67;

    int priority = 0;
    String? line;

    if (icon == 'storm' || code >= 95) {
      priority = 5;
      line =
          'По данным для моих координат сейчас гроза. $worried: без парковки под деревьями, '
          'побольше дистанции и осторожнее на мокром.';
    } else if (iceForecast && (temp == null || temp <= 3)) {
      priority = 4;
      line =
          'Тут ледяной дождь или гололёд по прогнозу. Обязательно мягче с газом и тормозом — '
          'я бы на твоём месте не $risk с резкими манёврами.';
    } else if (icon == 'heavy_rain' || code == 65 || code == 82) {
      priority = 3;
      line =
          'Ливень по моему положению. Включи головной свет, держи дистанцию и не геройствуй с водой на дороге.';
    } else if (icon == 'snow' || snowCm >= 0.8 || {71, 73, 75, 77, 85, 86}.contains(code)) {
      priority = 3;
      line =
          'Снег или слякоть рядом со мной. Плавнее руль и газ, побольше дистанции — зимняя резина, надеюсь, на месте?';
    } else if (icon == 'wind' || wind >= 48) {
      priority = 2;
      line =
          'Ветер сильный в точке, где я стою. На скорости может тянуть полосу — держи руль увереннее и смотри на порывы.';
    }

    if (priority < 2 || line == null) return null;

    final dayKey = _ymd(DateTime.now());
    final lastDay = prefs.getString(_pushDayKey(car.id));
    final lastSev = prefs.getInt(_pushSevKey(car.id)) ?? 0;
    if (lastDay == dayKey && priority <= lastSev) return null;

    final living = await CarLivingContextService.compactLine(car: car, prefs: prefs);
    final extra = living == null || living.isEmpty ? '' : ' $living';
    final displayName =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();

    final ChatMessageEmotion e;
    if (priority >= 5) {
      e = ChatMessageEmotion.alert;
    } else if (priority >= 3) {
      e = ChatMessageEmotion.warning;
    } else {
      e = ChatMessageEmotion.care;
    }

    return (
      message: CarEngagementMessage(
        text: '$line$extra\n\n— $displayName',
        emotion: e,
      ),
      priority: priority,
    );
  }

  static Future<void> markWeatherAlertSent(
    SharedPreferences prefs,
    int carId,
    int priority,
  ) async {
    final dayKey = _ymd(DateTime.now());
    await prefs.setString(_pushDayKey(carId), dayKey);
    await prefs.setInt(_pushSevKey(carId), priority);
    await prefs.setString(
      'car_${carId}_last_wx_alert_at',
      DateTime.now().toIso8601String(),
    );
  }

  /// Одно предупреждение о погоде за день — по наивысшему приоритету (при обновлении снимка).
  static Future<CarEngagementMessage?> maybeBuildWeatherAlert({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    final peek = await peekWeatherAlert(car: car, prefs: prefs);
    if (peek == null) return null;
    await markWeatherAlertSent(prefs, car.id, peek.priority);
    return peek.message;
  }

  /// Вечерний брифинг: что ждать завтра по daily forecast.
  static Future<CarEngagementMessage?> maybeBuildTomorrowBriefing({
    required Car car,
    required SharedPreferences prefs,
    required List<Map<String, dynamic>> forecastDays,
  }) async {
    if (car.id <= 0) return null;
    final now = DateTime.now();
    if (!inTomorrowBriefingWindow(now)) return null;

    final dayKey = _ymd(now);
    if (prefs.getString(_tomorrowDayKey(car.id)) == dayKey) return null;
    if (forecastDays.isEmpty) return null;

    final tomorrow = now.add(const Duration(days: 1));
    final want =
        '${tomorrow.year}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';

    Map<String, dynamic>? row;
    for (final d in forecastDays) {
      final date = (d['date'] ?? '').toString();
      if (date.startsWith(want)) {
        row = d;
        break;
      }
    }
    row ??= forecastDays.length > 1 ? forecastDays[1] : forecastDays.first;

    final code = (row['weather_code'] as num?)?.toInt() ?? 0;
    final icon = (row['icon_key'] ?? '').toString();
    final tmax = (row['temperature_max_c'] as num?)?.round();
    final tmin = (row['temperature_min_c'] as num?)?.round();
    final t = (row['temperature_c'] as num?)?.round() ?? tmax;

    final isFemale = _isFemale(prefs, car);
    final ready = isFemale ? 'готова' : 'готов';

    String sky;
    if (icon == 'storm' || code >= 95) {
      sky = 'гроза или сильные ливни';
    } else if (icon == 'snow' || {71, 73, 75, 77, 85, 86}.contains(code)) {
      sky = 'снег или слякоть';
    } else if (icon == 'ice_rain' || code == 66 || code == 67) {
      sky = 'ледяной дождь / гололёд';
    } else if (icon == 'heavy_rain' || code == 65 || code == 82) {
      sky = 'сильный дождь';
    } else if (icon == 'rain' ||
        {51, 53, 55, 56, 57, 61, 63, 80, 81}.contains(code)) {
      sky = 'осадки';
    } else if (icon == 'fog' || code == 45 || code == 48) {
      sky = 'туман';
    } else if (icon == 'cloudy' || code >= 2) {
      sky = 'облачно';
    } else {
      sky = 'относительно спокойно';
    }

    final tempPart = (tmin != null && tmax != null)
        ? 'температура примерно $tmin…$tmax°C'
        : (t != null ? 'около $t°C' : 'температуру уточню утром');

    String tip = '';
    if (icon == 'storm' || code >= 95) {
      tip = ' Если поедешь — без парковки под деревьями и с запасом по времени.';
    } else if (icon == 'ice_rain' || code == 66 || code == 67 || (tmin != null && tmin <= 0)) {
      tip = ' Заложи лишние минуты и мягче с газом/тормозом.';
    } else if (icon == 'snow' || {71, 73, 75, 77, 85, 86}.contains(code)) {
      tip = ' Проверь омывайку и плавность разгона.';
    } else if (icon == 'heavy_rain' || icon == 'rain') {
      tip = ' Щётки и дистанция пригодятся.';
    }

    final living = await CarLivingContextService.compactLine(car: car, prefs: prefs);
    final livingBit = living == null || living.isEmpty ? '' : ' $living';
    final displayName =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();

    return CarEngagementMessage(
      text:
          'На завтра по моей точке: $sky, $tempPart. Я уже $ready предупредить.$tip$livingBit\n\n— $displayName',
      emotion: (icon == 'storm' || icon == 'ice_rain' || code >= 95)
          ? ChatMessageEmotion.warning
          : ChatMessageEmotion.care,
    );
  }

  static Future<void> markTomorrowBriefingDelivered(
    SharedPreferences prefs,
    int carId,
  ) async {
    if (carId <= 0) return;
    await prefs.setString(_tomorrowDayKey(carId), _ymd(DateTime.now()));
    await prefs.setString(
      'car_${carId}_last_wx_tomorrow_at',
      DateTime.now().toIso8601String(),
    );
  }

  /// Раз в ~3 дня: практические советы по погоде.
  static Future<CarEngagementMessage?> maybeBuildWeatherUtilityHint({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    final lastRaw = prefs.getString('car_${car.id}_wx_util_hint_last');
    final last = lastRaw != null ? DateTime.tryParse(lastRaw) : null;
    if (last != null && DateTime.now().difference(last) < const Duration(days: 3)) {
      return null;
    }

    final raw = prefs.getString(_snapshotKey(car.id));
    if (raw == null || raw.isEmpty) return null;
    late final Map<String, dynamic> m;
    try {
      m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
    final at = DateTime.tryParse(m['fetched_at']?.toString() ?? '');
    if (at == null || DateTime.now().difference(at) > const Duration(hours: 4)) {
      return null;
    }

    final code = (m['weather_code'] as num?)?.toInt() ?? 0;
    final icon = (m['icon_key'] ?? '').toString();
    final temp = (m['temperature_c'] as num?)?.toDouble();

    if (icon == 'storm' || code >= 95) return null;

    final tips = <String>[];
    if (temp != null && temp <= 4.0) {
      tips.add(
        'На улице холодно ($temp°C) — имеет смысл проверить давление в шинах и запас незамерзающей омывайки.',
      );
    }
    final iceForecast = icon == 'ice_rain' || code == 66 || code == 67;
    final wet = icon == 'rain' ||
        icon == 'heavy_rain' ||
        icon == 'ice_rain' ||
        icon == 'snow' ||
        icon == 'fog' ||
        {51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 71, 73, 75, 77, 80, 81, 82, 85, 86}.contains(code);
    if (wet) {
      final mentionIce = iceForecast || (temp != null && temp <= 0);
      tips.add(
        mentionIce
            ? 'Осадки или гололёд по прогнозу — глянь щётки и уровень омывателя, на дороге бери дистанцию.'
            : 'Осадки по прогнозу — глянь щётки и уровень омывателя, на мокрой дороге бери дистанцию.',
      );
    }
    if (tips.isEmpty) return null;

    await prefs.setString(
      'car_${car.id}_wx_util_hint_last',
      DateTime.now().toIso8601String(),
    );
    final displayName =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    return CarEngagementMessage(
      text: '${tips.join(' ')}\n\n— $displayName',
      emotion: ChatMessageEmotion.care,
    );
  }
}
