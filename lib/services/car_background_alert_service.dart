import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';
import 'api_service.dart';
import 'car_push_notification_service.dart';
import 'car_telemetry_cache.dart';
import 'chat_persistence_service.dart';
import 'telemetry_alert_prefs.dart';
import 'telemetry_snapshot_service.dart';
import 'widget_data_service.dart';
import '../utils/constants.dart';
import '../utils/telemetry_time_utils.dart';

/// Фоновые алерты (эвакуатор, АКБ) — работают и при закрытом приложении
/// через WorkManager (опрос ~раз в 15 мин при наличии сети).
class CarBackgroundAlertService {
  CarBackgroundAlertService._();

  static const Duration towRepeat = Duration(minutes: 30);
  static const Duration alertRepeat = Duration(minutes: 45);
  static const Duration warningRepeat = Duration(hours: 4);

  static String _towAtKey(int carId) => 'car_${carId}_bg_tow_alert_at';
  static String _voltAtKey(int carId) => 'car_${carId}_bg_volt_alert_at';
  static String _voltKeyKey(int carId) => 'car_${carId}_bg_volt_alert_key';
  static String displayNameKey(int carId) => 'car_${carId}_bg_display_name';
  static String supplyVoltageKey(int carId) => 'car_${carId}_bg_supply_voltage_v';

  /// Сохранять при открытии MainScreen — чтобы фон знал имя и 12/24 В.
  static Future<void> persistCarMeta({
    required int carId,
    required String displayName,
    required int supplyVoltageV,
  }) async {
    if (carId <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(displayNameKey(carId), displayName);
    await prefs.setInt(
      supplyVoltageKey(carId),
      supplyVoltageV >= 24 ? 24 : 12,
    );
  }

  /// Вызов из WorkManager / при старте приложения.
  static Future<void> checkAndNotify() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(AppConstants.tokenKey);
    if (token == null ||
        token.isEmpty ||
        token == 'demo_token' ||
        token == 'test2_token') {
      await prefs.setString('bg_alert_status', 'skip_auth');
      return;
    }

    final carId = prefs.getInt(AppConstants.selectedCarIdKey);
    if (carId == null || carId <= 0) {
      await prefs.setString('bg_alert_status', 'skip_no_car');
      return;
    }

    final api = ApiService();
    api.setToken(token);
    api.setRefreshToken(prefs.getString(AppConstants.refreshTokenKey));
    api.onSessionTokensUpdated = (access, refresh) async {
      final p = await SharedPreferences.getInstance();
      await p.setString(AppConstants.tokenKey, access);
      if (refresh != null && refresh.isNotEmpty) {
        await p.setString(AppConstants.refreshTokenKey, refresh);
      }
    };

    try {
      final sensors = await TelemetrySnapshotService.fetchMerged(
        api: api,
        carId: carId,
        force: true,
        ttl: Duration.zero,
      );
      final fired = await evaluateAndNotify(
        carId: carId,
        prefs: prefs,
        sensors: sensors,
      );
      await prefs.setString(
        'bg_alert_status',
        fired > 0 ? 'ok_fired_$fired' : 'ok_quiet',
      );
      await prefs.setString(
        'bg_alert_last_utc',
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (e) {
      await prefs.setString('bg_alert_status', 'error');
      await prefs.setString('bg_alert_last_error', e.toString());
    }
  }

  static Future<int> evaluateAndNotify({
    required int carId,
    required SharedPreferences prefs,
    required Map<String, dynamic> sensors,
  }) async {
    final voltage = CarTelemetryCache.resolveAlertVoltage(sensors);
    final speed = CarTelemetryCache.resolveSpeed(sensors);
    final ignition = CarTelemetryCache.resolveIgnition(sensors);
    final (lat, lon) = CarTelemetryCache.resolveCoordinates(sensors);

    final motionSpeed = await CarTelemetryCache.writeMotion(
      carId: carId,
      speedKmh: speed,
      ignitionOn: ignition,
      latitude: lat,
      longitude: lon,
      voltage: voltage,
      supplyVoltageV: prefs.getInt(supplyVoltageKey(carId)) ?? 12,
      observedAt: TelemetryTimeUtils.parseUtc(sensors['timestamp']),
    );
    final speedForAlert = (motionSpeed != null &&
            motionSpeed >= CarTelemetryCache.kTowSpeedKmh)
        ? motionSpeed
        : speed;

    final supplyV = prefs.getInt(supplyVoltageKey(carId)) ?? 12;
    final running = CarTelemetryCache.isRunningConfirmed(
      ignitionOn: ignition,
      prefs: prefs,
      carId: carId,
      fallbackSpeedKmh: speedForAlert,
      voltage: voltage,
      supplyVoltageV: supplyV,
    );
    final title = (prefs.getString(displayNameKey(carId)) ?? 'Car Soul').trim();
    final now = DateTime.now();
    var fired = 0;

    // --- Движение без зажигания + низкое V: зарядка vs эвакуация ---
    // Скорость с DTM часто 0, пока координаты уже едут. Берём GPS-оценку.
    final towV = supplyV >= 24 ? 24.5 : 12.5;
    final rawTow = speedForAlert != null &&
        speedForAlert >= CarTelemetryCache.kTowSpeedKmh &&
        !ignition &&
        voltage != null &&
        voltage < towV;
    await prefs.setBool('car_${carId}_charge_or_tow_live', rawTow);
    final towActive = await CarTelemetryCache.updateTowCandidate(
      carId: carId,
      rawTowConditions: rawTow,
      strongEvidence:
          rawTow && (prefs.getBool(CarTelemetryCache.motionStrongKey(carId)) ?? false),
    );

    if (!towActive) {
      await prefs.remove(_towAtKey(carId));
    } else {
      final lastRaw = prefs.getString(_towAtKey(carId));
      final last = lastRaw != null ? DateTime.tryParse(lastRaw) : null;
      if (last == null || now.difference(last) > towRepeat) {
        final ownerNear = await CarTelemetryCache.isOwnerNearCar(
          carLat: lat,
          carLon: lon,
        );
        final alertKey = ownerNear == true
            ? 'generator_not_charging'
            : 'tow_evacuation';
        if (!await TelemetryAlertPrefs.isDismissed(carId, alertKey)) {
          await prefs.setString(_towAtKey(carId), now.toIso8601String());
          final body = CarTelemetryCache.ambiguousMotionLowVoltageMessage(
            voltage: voltage!,
            ownerNear: ownerNear,
          );
          await CarPushNotificationService.showAlert(
            carId: carId,
            title: title.isEmpty ? 'Car Soul' : title,
            body: body.length > 220 ? '${body.substring(0, 217)}…' : body,
            chatBody: body,
            critical: true,
            summary: ownerNear == true
                ? 'Нет зарядки от генератора'
                : 'Проверь: зарядка или перемещение',
            subText: 'Напряжение ${voltage.toStringAsFixed(1)} В',
          );
          await ChatPersistenceService.appendAiAlert(
            carId: carId,
            text: body,
            emotion: ChatMessageEmotion.alert,
            alertKey: alertKey,
          );
          fired++;
        }
      }
    }

    // --- АКБ / генератор (не дублируем, если уже сработало движение+низкое V) ---
    if (voltage != null && !towActive) {
      final triple = voltageCriticalTriple(
        v: voltage,
        supplyV: supplyV >= 24 ? 24 : 12,
        running: running,
      );
      if (triple == null) {
        final prevKey = prefs.getString(_voltKeyKey(carId));
        await prefs.remove(_voltAtKey(carId));
        await prefs.remove(_voltKeyKey(carId));
        await CarTelemetryCache.confirmRunningLowVoltage(
          carId: carId,
          rawActive: false,
        );
        if (prevKey != null && prevKey.isNotEmpty) {
          await TelemetryAlertPrefs.clearDismiss(carId, prevKey);
        }
        await WidgetDataService.clearVoltageCriticalBanner(carId);
      } else {
        final (vKey, vMsg, vEmo) = triple;
        if (await TelemetryAlertPrefs.isDismissed(carId, vKey)) {
          return fired;
        }
        if (CarTelemetryCache.isRunningLowVoltageAlertKey(vKey)) {
          final rawLow = CarTelemetryCache.isRunningLowVoltageRaw(
            v: voltage,
            supplyV: supplyV >= 24 ? 24 : 12,
            running: running,
          );
          final confirmed = await CarTelemetryCache.confirmRunningLowVoltage(
            carId: carId,
            rawActive: rawLow,
          );
          if (!confirmed) {
            return fired;
          }
        }
        final lastKey = prefs.getString(_voltKeyKey(carId));
        final lastRaw = prefs.getString(_voltAtKey(carId));
        final last = lastRaw != null ? DateTime.tryParse(lastRaw) : null;
        final repeat =
            vEmo == ChatMessageEmotion.alert ? alertRepeat : warningRepeat;
        final shouldFire = lastKey != vKey ||
            last == null ||
            now.difference(last) > repeat;
        if (shouldFire) {
          await prefs.setString(_voltAtKey(carId), now.toIso8601String());
          await prefs.setString(_voltKeyKey(carId), vKey);
          final voltageLabel = '${voltage.toStringAsFixed(1)} В';
          final summary = vEmo == ChatMessageEmotion.alert
              ? 'Критичное состояние АКБ'
              : 'Предупреждение по АКБ';
          await CarPushNotificationService.showAlert(
            carId: carId,
            title: title.isEmpty ? 'Car Soul' : title,
            body: vMsg.length > 180 ? '${vMsg.substring(0, 177)}…' : vMsg,
            chatBody: vMsg,
            critical: vEmo == ChatMessageEmotion.alert,
            summary: summary,
            subText: 'Напряжение $voltageLabel',
          );
          await ChatPersistenceService.appendAiAlert(
            carId: carId,
            text: vMsg,
            emotion: vEmo,
            alertKey: vKey,
          );
          fired++;
        }
      }
    }

    return fired;
  }

  static (String key, String message, ChatMessageEmotion)? voltageCriticalTriple({
    required double v,
    required int supplyV,
    required bool running,
  }) {
    if (supplyV <= 12) {
      if (!running) {
        if (v < 10.5) {
          return (
            '12_park_a',
            'Критично: при стоянке напряжение ${v.toStringAsFixed(1)} В — АКБ сильно разряжен.',
            ChatMessageEmotion.alert,
          );
        }
        if (v < 11.0) {
          return (
            '12_park_w',
            'Предупреждение: при стоянке ${v.toStringAsFixed(1)} В — аккумулятор разряжен.',
            ChatMessageEmotion.warning,
          );
        }
      } else {
        if (v < 12.0) {
          return (
            '12_run_a',
            'Критично: при работе двигателя ${v.toStringAsFixed(1)} В — проблема зарядки.',
            ChatMessageEmotion.alert,
          );
        }
        if (v < 12.6) {
          return (
            '12_run_w',
            'Предупреждение: при работе ${v.toStringAsFixed(1)} В — слабый заряд генератора.',
            ChatMessageEmotion.warning,
          );
        }
        if (v > 15.2) {
          return (
            '12_hi_a',
            'Критично: очень высокое напряжение ${v.toStringAsFixed(1)} В — риск для АКБ.',
            ChatMessageEmotion.alert,
          );
        }
        if (v > 14.8) {
          return (
            '12_hi_w',
            'Предупреждение: повышенное напряжение ${v.toStringAsFixed(1)} В — возможен перезаряд.',
            ChatMessageEmotion.warning,
          );
        }
      }
    } else {
      if (!running) {
        if (v < 21.0) {
          return (
            '24_park_a',
            'Критично: для 24 В при стоянке ${v.toStringAsFixed(1)} В — сильный разряд.',
            ChatMessageEmotion.alert,
          );
        }
        if (v < 22.2) {
          return (
            '24_park_w',
            'Предупреждение: для 24 В при стоянке ${v.toStringAsFixed(1)} В — зарядить.',
            ChatMessageEmotion.warning,
          );
        }
      } else {
        if (v < 24.0) {
          return (
            '24_run_a',
            'Критично: при работе 24 В низкое ${v.toStringAsFixed(1)} В — проблема зарядки.',
            ChatMessageEmotion.alert,
          );
        }
        if (v < 25.2) {
          return (
            '24_run_w',
            'Предупреждение: при работе ${v.toStringAsFixed(1)} В для 24 В — проверь генератор.',
            ChatMessageEmotion.warning,
          );
        }
        if (v > 30.5) {
          return (
            '24_hi_a',
            'Критично: очень высокое ${v.toStringAsFixed(1)} В (24 В) — риск для системы.',
            ChatMessageEmotion.alert,
          );
        }
        if (v > 29.6) {
          return (
            '24_hi_w',
            'Предупреждение: повышенное ${v.toStringAsFixed(1)} В для 24 В — возможен перезаряд.',
            ChatMessageEmotion.warning,
          );
        }
      }
    }
    return null;
  }
}
