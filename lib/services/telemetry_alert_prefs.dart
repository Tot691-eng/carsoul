import 'package:shared_preferences/shared_preferences.dart';

/// Пользователь отключил повтор конкретного телеметрического предупреждения.
class TelemetryAlertPrefs {
  TelemetryAlertPrefs._();

  static String _key(int carId, String alertKey) =>
      'car_${carId}_telemetry_alert_dismiss_$alertKey';

  static Future<bool> isDismissed(int carId, String alertKey) async {
    if (alertKey.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_key(carId, alertKey));
  }

  static Future<void> dismiss(int carId, String alertKey) async {
    if (alertKey.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(carId, alertKey),
      DateTime.now().toIso8601String(),
    );
  }

  static Future<void> clearDismiss(int carId, String alertKey) async {
    if (alertKey.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(carId, alertKey));
  }
}
