import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'car_push_notification_service.dart';
import 'my_garage_activity_service.dart';

/// Бейдж на иконке приложения: гараж + непрочитанные сообщения чата + обновление.
///
/// На Android счётчик чаще всего берётся из `AndroidNotificationDetails.number`
/// (Samsung/Xiaomi и др.). На iOS — из `badgeNumber` в DarwinNotificationDetails.
///
/// Важно: не вызываем свой `initialize()` — второй init сбрасывает tap-handlers
/// у [CarPushNotificationService] и пуш снова открывает «последнюю вкладку» (карту).
class AppIconBadgeService {
  AppIconBadgeService._();

  /// Тот же плагин, что и у пушей — один owner инициализации.
  static FlutterLocalNotificationsPlugin get _plugin =>
      CarPushNotificationService.plugin;

  static const int _badgeNotifyId = 91001;
  static const String _channelId = 'carsoul_badge';

  static bool _listening = false;
  static int _garage = 0;
  static int _chat = 0;
  static int _update = 0;

  static final ValueNotifier<int> total = ValueNotifier<int>(0);

  static Future<void> setup() async {
    if (_listening) return;
    _listening = true;
    // Канал бейджа — после initialize пуш-сервиса (см. main.dart).
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        'Car Soul — счётчик',
        description: 'Служебный канал для бейджа на иконке',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
        showBadge: true,
      ),
    );
    MyGarageActivityService.badgeCount.addListener(_onGarageChanged);
    _garage = MyGarageActivityService.badgeCount.value;
    await _publish();
  }

  static void _onGarageChanged() {
    _garage = MyGarageActivityService.badgeCount.value;
    _publish();
  }

  static Future<void> setGarageCount(int count) async {
    _garage = count < 0 ? 0 : count;
    await _publish();
  }

  static Future<void> setChatUnread(int count) async {
    _chat = count < 0 ? 0 : count;
    await _publish();
  }

  static Future<void> incrementChatUnread([int by = 1]) async {
    _chat += by;
    if (_chat < 0) _chat = 0;
    await _publish();
  }

  static Future<void> clearChatUnread() async {
    _chat = 0;
    await _publish();
  }

  static Future<void> setUpdateAvailable(bool available) async {
    _update = available ? 1 : 0;
    await _publish();
  }

  /// Совместимость: старые вызовы трактуем как garage-only.
  static Future<void> update(int count) async {
    await setGarageCount(count);
  }

  static Future<void> clear() async {
    _garage = 0;
    _chat = 0;
    _update = 0;
    await _publish();
  }

  static int get currentTotal => _garage + _chat + _update;

  static Future<void> _publish() async {
    final n = currentTotal;
    total.value = n;
    debugPrint(
      'AppIconBadgeService total=$n (garage=$_garage chat=$_chat update=$_update)',
    );
    try {
      if (n <= 0) {
        await _plugin.cancel(_badgeNotifyId);
        return;
      }
      final android = AndroidNotificationDetails(
        _channelId,
        'Car Soul — счётчик',
        channelDescription: 'Служебный канал для бейджа на иконке',
        importance: Importance.low,
        priority: Priority.low,
        icon: 'ic_stat_carsoul',
        number: n,
        playSound: false,
        enableVibration: false,
        onlyAlertOnce: true,
        silent: true,
        category: AndroidNotificationCategory.status,
      );
      await _plugin.show(
        _badgeNotifyId,
        'Car Soul',
        n == 1 ? 'Есть новое уведомление' : 'Новых событий: $n',
        NotificationDetails(
          android: android,
          iOS: DarwinNotificationDetails(
            presentAlert: false,
            presentBadge: true,
            presentSound: false,
            badgeNumber: n,
          ),
        ),
        // Не путать с контентным пушем: тап по бейджу не меняет вкладку.
        payload: '{"kind":"badge"}',
      );
    } catch (e) {
      debugPrint('AppIconBadgeService._publish error: $e');
    }
  }
}
