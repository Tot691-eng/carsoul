import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/prefs_parsing.dart';
import '../utils/telemetry_time_utils.dart';

/// Кеш последних значений телематики в SharedPreferences (контекст для AI и сценарии «стоянка»).
///
/// Движение и эвакуация — с антидребезгом: один GPS-скачок не должен
/// давать «Едем» или ложный алерт эвакуатора.
class CarTelemetryCache {
  CarTelemetryCache._();

  /// Подтверждённое движение (статус «Едет»).
  static const double kMovingSpeedKmh = 5.0;

  /// Сколько подряд «быстрых» тиков нужно для статуса «Едет».
  static const int kMovingConfirmTicks = 2;

  /// Порог сырой скорости для эвакуатора (без GPS-infer).
  static const double kTowSpeedKmh = 6.0;

  /// Подряд тиков tow-условий перед алертом.
  static const int kTowConfirmTicks = 2;

  /// Низкое напряжение при работе двигателя — ждём стабильный маркер (просадка при старте нормальна).
  static const Duration kRunningLowVoltageConfirmDuration =
      Duration(minutes: 3, seconds: 30);

  static String _runLowVSinceKey(int carId) => 'car_${carId}_run_low_v_since';

  /// Сырое условие «работа + низкое напряжение» (порог warning).
  static bool isRunningLowVoltageRaw({
    required double v,
    required int supplyV,
    required bool running,
  }) {
    if (!running) return false;
    if (supplyV <= 12) return v < 12.6;
    return v < 25.2;
  }

  /// true — условие держится непрерывно [kRunningLowVoltageConfirmDuration].
  static Future<bool> confirmRunningLowVoltage({
    required int carId,
    required bool rawActive,
  }) async {
    final sp = await SharedPreferences.getInstance();
    final key = _runLowVSinceKey(carId);
    if (!rawActive) {
      await sp.remove(key);
      return false;
    }
    final sinceRaw = sp.getString(key);
    final since = sinceRaw != null ? DateTime.tryParse(sinceRaw) : null;
    if (since == null) {
      await sp.setString(key, DateTime.now().toIso8601String());
      return false;
    }
    return DateTime.now().difference(since) >= kRunningLowVoltageConfirmDuration;
  }

  static bool isRunningLowVoltageAlertKey(String key) =>
      key == '12_run_a' ||
      key == '12_run_w' ||
      key == '24_run_a' ||
      key == '24_run_w';

  /// Владелец «рядом» с машиной (метры).
  static const double kOwnerNearMeters = 150.0;

  /// Сколько стоять без смещения координат, чтобы считать «заглушен».
  static const Duration kParkedStationaryDuration = Duration(minutes: 8);

  /// Макс. смещение якоря стоянки (метры) — GPS-шум на месте.
  static const double kParkAnchorMaxMeters = 45.0;

  static const double _kMinMoveDistanceKm = 0.035; // ~35 м
  /// Окно опроса хаба — до 4 минут. 40 км/ч за это время уже больше 2 км.
  static const double _kMaxInferDistanceKm = 12.0;
  static const double _kMaxInferSpeedKmh = 130.0;
  /// Сегмент длиннее минуты и быстрее порога эвакуации — это уже поездка, не прострел.
  static const int _kStrongMoveSeconds = 90;

  /// ~12 В на стоянке = нормальный покой АКБ (зажигание выкл).
  static bool isRestingBatteryVoltage(double? voltage, {int supplyVoltageV = 12}) {
    if (voltage == null) return false;
    if (supplyVoltageV >= 24) {
      return voltage >= 23.0 && voltage <= 26.0;
    }
    return voltage >= 11.5 && voltage <= 12.9;
  }

  /// Координаты почти не меняются уже [kParkedStationaryDuration].
  static bool isStationaryLong(
    SharedPreferences prefs,
    int carId, {
    Duration minDuration = kParkedStationaryDuration,
  }) {
    final since = DateTime.tryParse(prefs.getString('car_${carId}_park_since') ?? '');
    if (since == null) return false;
    return DateTime.now().difference(since) >= minDuration;
  }

  /// Стоянка: долго без движения + напряжение покоя → не «работа двигателя».
  static bool shouldTreatAsIgnitionOff({
    required SharedPreferences prefs,
    required int carId,
    double? voltage,
    int supplyVoltageV = 12,
  }) {
    if (!isRestingBatteryVoltage(voltage, supplyVoltageV: supplyVoltageV)) {
      return false;
    }
    if (prefs.getBool('car_${carId}_motion_confirmed') == true) return false;
    final streak = prefsGetInt(prefs, 'car_${carId}_move_streak');
    if (streak >= kMovingConfirmTicks) return false;
    return isStationaryLong(prefs, carId);
  }

  static Future<void> _updateParkAnchor({
    required SharedPreferences sp,
    required int carId,
    required double latitude,
    required double longitude,
  }) async {
    final nowIso = DateTime.now().toIso8601String();
    final parkLat = sp.getDouble('car_${carId}_park_lat');
    final parkLon = sp.getDouble('car_${carId}_park_lon');
    if (parkLat == null || parkLon == null) {
      await sp.setDouble('car_${carId}_park_lat', latitude);
      await sp.setDouble('car_${carId}_park_lon', longitude);
      await sp.setString('car_${carId}_park_since', nowIso);
      return;
    }
    final distM = _haversineKm(parkLat, parkLon, latitude, longitude) * 1000.0;
    if (distM > kParkAnchorMaxMeters) {
      await sp.setDouble('car_${carId}_park_lat', latitude);
      await sp.setDouble('car_${carId}_park_lon', longitude);
      await sp.setString('car_${carId}_park_since', nowIso);
    }
  }

  static String candidateSpeedKey(int carId) =>
      'car_${carId}_candidate_speed_kmh';

  static String motionStrongKey(int carId) => 'car_${carId}_motion_strong';

  /// Скорость, по которой решаем «едет / нет зарядки / эвакуатор».
  /// Если трекер пишет 0, а координаты сместились — берём скорость по GPS.
  static Future<double?> writeMotion({
    required int carId,
    double? speedKmh,
    required bool ignitionOn,
    double? latitude,
    double? longitude,
    double? courseDeg,
    double? voltage,
    int supplyVoltageV = 12,
    DateTime? observedAt,
  }) async {
    final sp = await SharedPreferences.getInstance();
    final prevTs = DateTime.tryParse(sp.getString('car_${carId}_move_ts') ?? '');
    final prevLat = sp.getDouble('car_${carId}_move_lat');
    final prevLon = sp.getDouble('car_${carId}_move_lon');
    final sameFix = prevTs != null &&
        latitude != null &&
        longitude != null &&
        prevLat != null &&
        prevLon != null &&
        DateTime.now().difference(prevTs).inSeconds < 3 &&
        _haversineKm(prevLat, prevLon, latitude, longitude) < 0.02;
    if (sameFix) {
      return double.tryParse(sp.getString(candidateSpeedKey(carId)) ?? '');
    }

    final reportedSpeed = speedKmh;
    double? inferred;
    var inferDtSec = 0;
    final reportedMoving =
        reportedSpeed != null && reportedSpeed >= kMovingSpeedKmh;
    if (!reportedMoving && latitude != null && longitude != null) {
      final guess = await _inferSpeedFromPosition(
        carId: carId,
        latitude: latitude,
        longitude: longitude,
      );
      inferred = guess.kmh;
      inferDtSec = guess.dtSec;
    }

    // Ноль с прибора не должен затирать реальное смещение по координатам.
    final candidateSpeed = reportedMoving ? reportedSpeed : (inferred ?? reportedSpeed);
    final lookMoving = candidateSpeed != null && candidateSpeed >= kMovingSpeedKmh;
    final strongMove = !reportedMoving &&
        inferred != null &&
        inferDtSec >= _kStrongMoveSeconds &&
        inferred >= kTowSpeedKmh;

    if (latitude != null && longitude != null) {
      await _updateParkAnchor(
        sp: sp,
        carId: carId,
        latitude: latitude,
        longitude: longitude,
      );
    }

    var streak = prefsGetInt(sp, 'car_${carId}_move_streak');
    if (lookMoving) {
      streak = (streak + 1).clamp(0, 20);
      if (strongMove && streak < kMovingConfirmTicks) {
        streak = kMovingConfirmTicks;
      }
    } else {
      streak = 0;
    }
    await sp.setInt('car_${carId}_move_streak', streak);

    final confirmedMoving = streak >= kMovingConfirmTicks;
    final parkedResting = shouldTreatAsIgnitionOff(
      prefs: sp,
      carId: carId,
      voltage: voltage,
      supplyVoltageV: supplyVoltageV,
    );
    // Долгая стоянка + ~12 В: не считаем «зажигание вкл» / «холостые».
    final treatIgnition = ignitionOn && !parkedResting;
    final statusText = confirmedMoving
        ? 'Едет'
        : (treatIgnition ? 'На холостых' : 'Припаркован');

    final effectiveSpeed = confirmedMoving
        ? (candidateSpeed ?? reportedSpeed)
        : reportedSpeed;

    await sp.setString('car_${carId}_movement_status', 'Статус: $statusText');
    await sp.setBool('car_${carId}_last_ignition_on', treatIgnition);
    await sp.setBool('car_${carId}_motion_confirmed', confirmedMoving);
    await sp.setBool(motionStrongKey(carId), strongMove);
    final storedCandidate = candidateSpeed ?? reportedSpeed;
    if (storedCandidate != null) {
      await sp.setString(
        candidateSpeedKey(carId),
        storedCandidate.toStringAsFixed(1),
      );
    } else {
      await sp.remove(candidateSpeedKey(carId));
    }
    if (effectiveSpeed != null) {
      await sp.setString(
        'car_${carId}_last_speed_kmh',
        effectiveSpeed.toStringAsFixed(1),
      );
    } else if (speedKmh != null) {
      await sp.setString(
        'car_${carId}_last_speed_kmh',
        speedKmh.toStringAsFixed(1),
      );
    } else {
      await sp.remove('car_${carId}_last_speed_kmh');
    }
    if (observedAt != null) {
      await sp.setString(
        'car_${carId}_last_telemetry_ts',
        observedAt.toUtc().toIso8601String(),
      );
    }
    if (latitude != null && longitude != null) {
      await sp.setDouble('car_${carId}_move_lat', latitude);
      await sp.setDouble('car_${carId}_move_lon', longitude);
      if (courseDeg != null && courseDeg >= 0 && courseDeg < 360) {
        await sp.setDouble('car_${carId}_last_course', courseDeg);
      }
      await sp.setString(
        'car_${carId}_move_ts',
        DateTime.now().toIso8601String(),
      );
    }
    return candidateSpeed ?? reportedSpeed;
  }

  /// Двигатель/движение для порогов АКБ и утреннего «в пути».
  static bool isRunningConfirmed({
    required bool ignitionOn,
    required SharedPreferences prefs,
    required int carId,
    double? fallbackSpeedKmh,
    double? voltage,
    int supplyVoltageV = 12,
  }) {
    if (shouldTreatAsIgnitionOff(
      prefs: prefs,
      carId: carId,
      voltage: voltage,
      supplyVoltageV: supplyVoltageV,
    )) {
      return false;
    }
    if (ignitionOn) return true;
    if (prefs.getBool('car_${carId}_motion_confirmed') == true) return true;
    final streak = prefsGetInt(prefs, 'car_${carId}_move_streak');
    if (streak >= kMovingConfirmTicks) return true;
    // Не поднимаем running по одиночному GPS-infer.
    return false;
  }

  /// Обновить счётчик эвакуации; true — пора слать алерт (после подтверждения).
  static Future<bool> updateTowCandidate({
    required int carId,
    required bool rawTowConditions,
    bool strongEvidence = false,
  }) async {
    final sp = await SharedPreferences.getInstance();
    final key = 'car_${carId}_tow_streak';
    final tickKey = 'car_${carId}_tow_tick_ms';
    if (!rawTowConditions) {
      await sp.remove(key);
      await sp.remove(tickKey);
      return false;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prevMs = prefsGetInt(sp, tickKey);
    // Один и тот же опрос телеметрии вызывает проверку дважды.
    if (prevMs > 0 && nowMs - prevMs < 15000) {
      return prefsGetInt(sp, key) >= kTowConfirmTicks;
    }
    await sp.setInt(tickKey, nowMs);
    if (strongEvidence) {
      await sp.setInt(key, kTowConfirmTicks);
      return true;
    }
    final streak = prefsGetInt(sp, key) + 1;
    await sp.setInt(key, streak);
    return streak >= kTowConfirmTicks;
  }

  /// Рядом ли телефон владельца с машиной.
  /// `true` — рядом, `false` — далеко, `null` — неизвестно (нет GPS/разрешения).
  static Future<bool?> isOwnerNearCar({
    required double? carLat,
    required double? carLon,
    double maxMeters = kOwnerNearMeters,
  }) async {
    if (carLat == null || carLon == null) return null;
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      ).timeout(const Duration(seconds: 7));
      final d = Geolocator.distanceBetween(
        carLat,
        carLon,
        pos.latitude,
        pos.longitude,
      );
      return d <= maxMeters;
    } catch (_) {
      return null;
    }
  }

  /// Сообщение при движении без явного зажигания и низком напряжении.
  /// Без IN1 низкое V легко перепутать с «выкл»; движение = второй признак «жива».
  static String ambiguousMotionLowVoltageMessage({
    required double voltage,
    required bool? ownerNear,
  }) {
    final v = voltage.toStringAsFixed(1);
    final chargeLine =
        'Я в движении, а бортовое напряжение низкое ($v В) — похоже, генератор сейчас не заряжает аккумулятор. '
        'Когда будет минута, проверь зарядку (ремень, генератор, клеммы) — мне спокойнее с нормальным питанием.';
    final towLine =
        'Если ты сейчас не рядом со мной, есть вероятность, что меня перемещают без тебя '
        '(эвакуатор или буксировка). Загляни, пожалуйста — мне важна твоя проверка.';

    if (ownerNear == true) {
      return chargeLine;
    }
    if (ownerNear == false) {
      return '$chargeLine\n\n$towLine';
    }
    // Не знаем, рядом ли владелец — обе линии, мягко.
    return '$chargeLine\n\n$towLine';
  }

  static bool? parseIgnition(dynamic v) {
    if (v == null) return null;
    if (v is bool) return v;
    if (v is num) return v.toInt() != 0;
    final s = v.toString().trim().toLowerCase();
    if (s == '1' || s == 'true' || s == 'on' || s == 'вкл') return true;
    if (s == '0' || s == 'false' || s == 'off' || s == 'выкл') return false;
    return null;
  }

  static double? parseSpeed(dynamic speedRaw) {
    if (speedRaw is num) return speedRaw.toDouble();
    return double.tryParse(speedRaw?.toString().trim() ?? '');
  }

  static double? parseCoord(dynamic raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw?.toString().trim() ?? '');
  }

  /// Скорость из ответа sensors/location (Galileo часто кладёт speed только в inputs).
  static double? resolveSpeed(Map<String, dynamic> merged) {
    final inputs = merged['inputs'] is Map
        ? Map<String, dynamic>.from(merged['inputs'] as Map)
        : <String, dynamic>{};

    const keys = [
      'speed',
      'Speed',
      'speed_kmh',
      'current_speed',
      'velocity',
    ];
    for (final k in keys) {
      final v = parseSpeed(merged[k] ?? inputs[k]);
      if (v != null) return v;
    }
    return null;
  }

  /// DTM: зажигание по маске `inputs.pin` (биты 0 и 2), как на бэкенде.
  static bool? _ignitionFromDtmPin(dynamic pin) {
    int? pinInt;
    if (pin is int) {
      pinInt = pin;
    } else if (pin is num) {
      pinInt = pin.toInt();
    } else if (pin is String) {
      final s = pin.trim().toLowerCase();
      try {
        pinInt = s.startsWith('0x') ? int.parse(s, radix: 16) : int.parse(s);
      } catch (_) {
        pinInt = null;
      }
    }
    if (pinInt == null) return null;
    return (pinInt & 0x0001) != 0 || (pinInt & 0x0004) != 0;
  }

  static bool resolveIgnition(Map<String, dynamic> merged) {
    final inputs = merged['inputs'] is Map
        ? Map<String, dynamic>.from(merged['inputs'] as Map)
        : <String, dynamic>{};
    return parseIgnition(merged['ignition'] ?? inputs['ignition']) ??
        _ignitionFromDtmPin(inputs['pin']) ??
        false;
  }

  static (double? lat, double? lon) resolveCoordinates(Map<String, dynamic> merged) {
    final lat = parseCoord(merged['latitude'] ?? merged['lat']);
    final lon = parseCoord(merged['longitude'] ?? merged['lon']);
    return (lat, lon);
  }

  static double? _asVolts(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim().replaceAll(',', '.'));
  }

  static double? _voltsFromMv(dynamic raw) {
    final mv = _asVolts(raw);
    if (mv == null) return null;
    if (mv > 40) return mv / 1000.0;
    return mv;
  }

  /// Предпочитаем борт/внешнее питание (power_voltage_v), не минимум по всем
  /// датчикам: battery_voltage_v на DTM/Galileo часто = АКБ трекера (~4 В), не машины.
  static double? _voltageFromConfiguredSensors(Map<String, dynamic> merged) {
    final sensors = merged['sensors'];
    if (sensors is! List) return null;
    double? boardV;
    double? otherMin;
    for (final raw in sensors) {
      if (raw is! Map) continue;
      final type =
          (raw['sensor_type'] ?? raw['type'] ?? '').toString().toLowerCase();
      final title = (raw['title'] ?? '').toString().toLowerCase();
      final cfg = raw['config'];
      var sourceKey = '';
      if (cfg is Map) {
        sourceKey = (cfg['source_key'] ?? '').toString().toLowerCase();
      }
      final looksLikeVoltage = type.contains('volt') ||
          type.contains('battery') ||
          sourceKey.contains('volt') ||
          title.contains('напряж');
      if (!looksLikeVoltage) continue;
      final v = _asVolts(raw['value']);
      if (v == null || v < 5.0 || v > 45.0) continue;
      final isBoard = sourceKey == 'power_voltage_v' ||
          sourceKey == 'voltage' ||
          sourceKey == 'power_voltage' ||
          type.contains('power_voltage') ||
          (type.contains('power') && !type.contains('battery'));
      if (isBoard) {
        boardV = boardV == null ? v : math.min(boardV!, v);
      } else {
        otherMin = otherMin == null ? v : math.min(otherMin!, v);
      }
    }
    return boardV ?? otherMin;
  }

  static bool _isPlausibleCarBatteryVolts(double v) => v >= 9.0 && v <= 45.0;

  /// Как на бэкенде (`telemetry_instant_alerts._voltage_from_inputs`).
  static double? resolveVoltage(Map<String, dynamic> merged) {
    final fromSensors = _voltageFromConfiguredSensors(merged);
    if (fromSensors != null) return fromSensors;

    final inputs = merged['inputs'] is Map
        ? Map<String, dynamic>.from(merged['inputs'] as Map)
        : <String, dynamic>{};
    for (final key in [
      'power_voltage_v',
      'voltage',
      'battery_voltage_v',
      'power_voltage_mv',
      'battery_voltage_mv',
    ]) {
      final fromInputs = inputs[key];
      final fromRoot = merged[key];
      final v = key.endsWith('_mv')
          ? (_voltsFromMv(fromInputs) ?? _voltsFromMv(fromRoot))
          : (_asVolts(fromInputs) ?? _asVolts(fromRoot));
      if (v != null && v >= 5.0 && v <= 45.0) return v;
    }
    return null;
  }

  /// Для алертов АКБ — то же, что [resolveVoltage]: борт/внешнее питание машины.
  /// Раньше брался min с battery_voltage_v → ложные «10.5 В» при 12 В на борту (DTM: внутр. АКБ трекера).
  static double? resolveAlertVoltage(Map<String, dynamic> merged) {
    final board = resolveVoltage(merged);
    if (board != null) return board;

    final inputs = merged['inputs'] is Map
        ? Map<String, dynamic>.from(merged['inputs'] as Map)
        : <String, dynamic>{};
    for (final key in ['battery_voltage_v', 'battery_voltage_mv']) {
      final v = key.endsWith('_mv')
          ? (_voltsFromMv(inputs[key]) ?? _voltsFromMv(merged[key]))
          : (_asVolts(inputs[key]) ?? _asVolts(merged[key]));
      if (v != null && _isPlausibleCarBatteryVolts(v)) return v;
    }
    return null;
  }

  static Future<void> persistLastVoltage({
    required SharedPreferences prefs,
    required int carId,
    required double? voltage,
  }) async {
    if (carId <= 0 || voltage == null) return;
    await prefs.setString(
      'car_${carId}_last_voltage_v',
      '${voltage.toStringAsFixed(2)} V',
    );
  }

  static Future<void> writeMotionFromMerged({
    required int carId,
    required Map<String, dynamic> merged,
    int supplyVoltageV = 12,
  }) async {
    final speed = resolveSpeed(merged);
    final ignition = resolveIgnition(merged);
    final (lat, lon) = resolveCoordinates(merged);
    final courseRaw = merged['course'] ?? merged['heading'];
    final course = courseRaw is num
        ? courseRaw.toDouble()
        : double.tryParse('${courseRaw ?? ''}');
    await writeMotion(
      carId: carId,
      speedKmh: speed,
      ignitionOn: ignition,
      latitude: lat,
      longitude: lon,
      courseDeg: course,
      voltage: resolveVoltage(merged),
      supplyVoltageV: supplyVoltageV,
      observedAt: TelemetryTimeUtils.parseUtc(merged['timestamp']),
    );
  }

  static Future<({double? kmh, int dtSec})> _inferSpeedFromPosition({
    required int carId,
    required double latitude,
    required double longitude,
  }) async {
    const none = (kmh: null, dtSec: 0);
    final sp = await SharedPreferences.getInstance();
    final prevLat = sp.getDouble('car_${carId}_move_lat');
    final prevLon = sp.getDouble('car_${carId}_move_lon');
    final prevTs = DateTime.tryParse(sp.getString('car_${carId}_move_ts') ?? '');
    if (prevLat == null || prevLon == null || prevTs == null) return none;

    final dtSec = DateTime.now().difference(prevTs).inSeconds;
    // Короткий интервал + скачок = типичный GPS-прострел при стоянке.
    // Верхняя граница — пауза между опросами хаба (около 4 минут).
    if (dtSec <= 2 || dtSec > 360) return none;

    final distKm = _haversineKm(prevLat, prevLon, latitude, longitude);
    if (distKm < _kMinMoveDistanceKm) return none;
    if (distKm > _kMaxInferDistanceKm) return none;

    final kmh = distKm / (dtSec / 3600.0);
    if (kmh > _kMaxInferSpeedKmh) return none;
    if (kmh < kMovingSpeedKmh) return (kmh: null, dtSec: dtSec);
    return (kmh: kmh, dtSec: dtSec);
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
