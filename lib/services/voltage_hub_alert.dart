import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';
import 'car_background_alert_service.dart';
import 'car_telemetry_cache.dart';

/// Состояние предупреждения по АКБ для главного экрана (без «Позже» и без задержки push).
typedef VoltageHubAlert = ({
  bool active,
  bool critical,
  String stripText,
  String cardText,
  String alertKey,
});

class VoltageHubAlertLogic {
  VoltageHubAlertLogic._();

  static bool engineRunningForHub({
    required bool? ignitionOn,
    required double? speedKmh,
  }) {
    if (ignitionOn == true) return true;
    if (speedKmh != null && speedKmh >= 5.0) return true;
    return false;
  }

  /// Как фоновые алерты и bond: не считать «работу» по ложному IN1 на стоянке.
  static bool resolveEngineRunning({
    required SharedPreferences? prefs,
    required int carId,
    required bool? ignitionOn,
    required double? speedKmh,
    required double voltageV,
    required int supplyVoltageV,
    String? movementLabel,
  }) {
    final label = (movementLabel ?? '').trim().toLowerCase();
    if (label.contains('припаркован')) return false;

    final supply = supplyVoltageV >= 24 ? 24 : 12;
    if (prefs != null && carId > 0) {
      if (prefs.getBool('car_${carId}_motion_confirmed') != true &&
          (speedKmh == null || speedKmh < CarTelemetryCache.kMovingSpeedKmh) &&
          CarTelemetryCache.isRestingBatteryVoltage(
            voltageV,
            supplyVoltageV: supply,
          )) {
        return false;
      }
      return CarTelemetryCache.isRunningConfirmed(
        ignitionOn: ignitionOn ?? false,
        prefs: prefs,
        carId: carId,
        fallbackSpeedKmh: speedKmh,
        voltage: voltageV,
        supplyVoltageV: supply,
      );
    }
    return engineRunningForHub(
      ignitionOn: ignitionOn,
      speedKmh: speedKmh,
    );
  }

  static VoltageHubAlert? fromTelemetry({
    required double voltageV,
    required int supplyVoltageV,
    required bool engineRunning,
  }) {
    if (voltageV <= 0) return null;
    final supply = supplyVoltageV >= 24 ? 24 : 12;
    final triple = CarBackgroundAlertService.voltageCriticalTriple(
      v: voltageV,
      supplyV: supply,
      running: engineRunning,
    );
    if (triple == null) return null;
    final (key, _, emo) = triple;
    final critical = emo == ChatMessageEmotion.alert;
    final vLabel = voltageV.toStringAsFixed(1);
    return (
      active: true,
      critical: critical,
      stripText: 'Низкое напряжение АКБ $vLabel V',
      cardText: critical
          ? 'Сейчас на борту только $vLabel V — аккумулятор сильно разряжен. '
              'Нужна зарядка или проверка утечки.'
          : 'Напряжение $vLabel V — ниже нормы. Лучше зарядить АКБ или проверить утечку.',
      alertKey: key,
    );
  }
}
