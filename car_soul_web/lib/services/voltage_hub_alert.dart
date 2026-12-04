import 'package:shared_preferences/shared_preferences.dart';

/// Состояние предупреждения по АКБ для хаба (slim Android VoltageHubAlertLogic).
typedef VoltageHubAlert = ({
  bool active,
  bool critical,
  String stripText,
  String cardText,
  String alertKey,
});

class VoltageHubAlertLogic {
  VoltageHubAlertLogic._();

  static const movingSpeedKmh = 3.0;

  static bool engineRunningForHub({
    required bool? ignitionOn,
    required double? speedKmh,
  }) {
    if (ignitionOn == true) return true;
    if (speedKmh != null && speedKmh >= 5.0) return true;
    return false;
  }

  static bool isRestingBatteryVoltage(
    double voltageV, {
    required int supplyVoltageV,
  }) {
    if (supplyVoltageV >= 24) return voltageV > 0 && voltageV < 26.0;
    return voltageV > 0 && voltageV < 13.0;
  }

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
      final motion = prefs.getBool('car_${carId}_motion_confirmed') == true;
      if (!motion &&
          (speedKmh == null || speedKmh < movingSpeedKmh) &&
          isRestingBatteryVoltage(voltageV, supplyVoltageV: supply)) {
        return false;
      }
    }
    return engineRunningForHub(ignitionOn: ignitionOn, speedKmh: speedKmh);
  }

  /// Порт `CarBackgroundAlertService.voltageCriticalTriple` без emotion enum.
  static (String key, String message, bool critical)? voltageCriticalTriple({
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
            true,
          );
        }
        if (v < 11.0) {
          return (
            '12_park_w',
            'Предупреждение: при стоянке ${v.toStringAsFixed(1)} В — аккумулятор разряжен.',
            false,
          );
        }
      } else {
        if (v < 12.0) {
          return (
            '12_run_a',
            'Критично: при работе двигателя ${v.toStringAsFixed(1)} В — проблема зарядки.',
            true,
          );
        }
        if (v < 12.6) {
          return (
            '12_run_w',
            'Предупреждение: при работе ${v.toStringAsFixed(1)} В — слабый заряд генератора.',
            false,
          );
        }
        if (v > 15.2) {
          return (
            '12_hi_a',
            'Критично: очень высокое напряжение ${v.toStringAsFixed(1)} В — риск для АКБ.',
            true,
          );
        }
        if (v > 14.8) {
          return (
            '12_hi_w',
            'Предупреждение: повышенное напряжение ${v.toStringAsFixed(1)} В — возможен перезаряд.',
            false,
          );
        }
      }
    } else {
      if (!running) {
        if (v < 21.0) {
          return (
            '24_park_a',
            'Критично: для 24 В при стоянке ${v.toStringAsFixed(1)} В — сильный разряд.',
            true,
          );
        }
        if (v < 22.2) {
          return (
            '24_park_w',
            'Предупреждение: для 24 В при стоянке ${v.toStringAsFixed(1)} В — зарядить.',
            false,
          );
        }
      } else {
        if (v < 24.0) {
          return (
            '24_run_a',
            'Критично: при работе 24 В низкое ${v.toStringAsFixed(1)} В — проблема зарядки.',
            true,
          );
        }
        if (v < 25.2) {
          return (
            '24_run_w',
            'Предупреждение: при работе ${v.toStringAsFixed(1)} В для 24 В — проверь генератор.',
            false,
          );
        }
      }
    }
    return null;
  }

  static VoltageHubAlert? fromTelemetry({
    required double voltageV,
    required int supplyVoltageV,
    required bool engineRunning,
  }) {
    if (voltageV <= 0) return null;
    final supply = supplyVoltageV >= 24 ? 24 : 12;
    final triple = voltageCriticalTriple(
      v: voltageV,
      supplyV: supply,
      running: engineRunning,
    );
    if (triple == null) return null;
    final (key, _, critical) = triple;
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
