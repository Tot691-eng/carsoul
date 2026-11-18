import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/constants.dart';
import 'api_service.dart';
import 'car_push_notification_service.dart';
import 'chat_persistence_service.dart';
import '../models/chat_message.dart';
import 'sos_client.dart';

/// Фоновый handler (должен быть top-level).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    await CarFcmService.deliverRemoteMessage(
      message,
      fromBackground: true,
    );
  } catch (_) {}
}

class _FcmAppLifecycleObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    CarFcmService._appInForeground = state == AppLifecycleState.resumed;
  }
}

/// FCM: мгновенные алерты с сервера. Без Firebase-конфига — no-op.
class CarFcmService {
  CarFcmService._();

  static bool _ready = false;
  static bool _tried = false;
  static bool _appInForeground = false;
  static _FcmAppLifecycleObserver? _lifecycleObserver;
  static StreamSubscription<String>? _tokenRefreshSub;

  static Future<void> deliverRemoteMessage(
    RemoteMessage message, {
    required bool fromBackground,
  }) async {
    await CarPushNotificationService.initialize();

    final data = message.data;
    final n = message.notification;
    final title = (n?.title ?? data['title'] ?? 'Car Soul').toString();
    final body = (n?.body ?? data['body'] ?? '').toString();
    if (body.isEmpty) return;

    final type = (data['type'] ?? '').toString().toLowerCase();
    if (type == 'sos') {
      final prefs = await SharedPreferences.getInstance();
      var carId = int.tryParse('${data['car_id']}') ?? 0;
      if (carId <= 0) {
        carId = prefs.getInt(AppConstants.selectedCarIdKey) ?? 0;
      }
      final sosId = int.tryParse('${data['sos_id']}') ?? 0;
      final lat = double.tryParse('${data['lat']}');
      final lon = double.tryParse('${data['lon']}');
      if (sosId > 0 && lat != null && lon != null) {
        await SosClient.storePendingFocus(sosId: sosId, lat: lat, lon: lon);
      }
      final chatBody = (data['chat_body'] ?? body).toString();
      final firstSeen = sosId > 0 ? await SosClient.markFriendSosSeen(sosId) : true;
      // Чат машины друга: даже без car_id в payload пишем в выбранную машину.
      if (sosId > 0 && chatBody.isNotEmpty) {
        if (carId <= 0) {
          SosClient.onFriendSosReceived?.call();
        } else {
          await SosClient.appendFriendSosChat(
            carId: carId,
            text: chatBody,
            sosId: sosId,
            lat: lat,
            lon: lon,
          );
          SosClient.onFriendSosReceived?.call();
        }
      }
      final notify = await SosClient.notificationsEnabled();
      // Локальный пуш только если ещё не показали через poll.
      if (notify && firstSeen) {
        await CarPushNotificationService.showAlert(
          carId: carId > 0 ? carId : 0,
          title: title,
          summary: title,
          body: body,
          critical: true,
          topic: 'map',
          type: 'sos',
          sosId: sosId > 0 ? sosId : null,
          lat: lat,
          lon: lon,
          chatBody: chatBody,
        );
      }
      return;
    }

    // В активном приложении чат обновляет MainScreen — не дублируем push/историю.
    if (!fromBackground && _appInForeground) return;

    final carId = int.tryParse('${data['car_id']}') ?? 0;
    final critical = data['critical'] == '1' ||
        data['alert_key'] == 'tow_evacuation';
    final alertKey = data['alert_key']?.toString();
    final chatBody = (data['chat_body'] ?? body).toString();
    final summary = (data['summary'] ?? title).toString();
    final topic = (data['open_tab'] ?? data['topic'] ?? 'chat').toString();

    await CarPushNotificationService.showAlert(
      carId: carId,
      title: title,
      summary: summary,
      body: body,
      chatBody: chatBody,
      critical: critical,
      topic: topic,
      type: type,
    );
    await ChatPersistenceService.appendAiAlert(
      carId: carId,
      text: chatBody,
      emotion: critical ? ChatMessageEmotion.alert : ChatMessageEmotion.warning,
      alertKey: alertKey,
    );
  }

  static Future<void> _handleNotificationOpen(RemoteMessage message) async {
    final data = message.data;
    final chatBody = (data['chat_body'] ?? data['body'] ?? '').toString();
    final critical = data['critical'] == '1' ||
        data['alert_key'] == 'tow_evacuation';
    await CarPushNotificationService.requestOpenFromPayload({
      'type': (data['type'] ?? '').toString(),
      'topic': (data['open_tab'] ?? data['topic'] ?? 'chat').toString(),
      'open_tab': (data['open_tab'] ?? data['topic'] ?? 'chat').toString(),
      'car_id': (data['car_id'] ?? '').toString(),
      'sos_id': (data['sos_id'] ?? '').toString(),
      'lat': (data['lat'] ?? '').toString(),
      'lon': (data['lon'] ?? '').toString(),
      'title': (data['title'] ?? data['summary'] ?? '').toString(),
      'body': (data['body'] ?? message.notification?.body ?? '').toString(),
      'chat_body': chatBody,
      'critical': critical ? '1' : '0',
      'summary': (data['summary'] ?? '').toString(),
      'kind': (data['kind'] ?? '').toString(),
    });
  }

  static Future<bool> ensureInitialized() async {
    if (_ready) return true;
    if (_tried) return false;
    _tried = true;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      if (Platform.isIOS) {
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
      }
      // Показываем только локальные уведомления из Flutter — без системного дубля FCM.
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );
      _lifecycleObserver ??= _FcmAppLifecycleObserver();
      WidgetsBinding.instance.addObserver(_lifecycleObserver!);
      _appInForeground =
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      _ready = true;
      return true;
    } catch (e) {
      debugPrint('FCM unavailable (add google-services.json): $e');
      return false;
    }
  }

  static Future<void> setupHandlers() async {
    if (!await ensureInitialized()) return;
    await CarPushNotificationService.initialize();

    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      await deliverRemoteMessage(message, fromBackground: false);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) async {
      await _handleNotificationOpen(message);
    });

    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      await _handleNotificationOpen(initial);
    }
  }

  static Future<void> registerWithBackend(ApiService api) async {
    if (api.token == null ||
        api.token == 'demo_token' ||
        api.token == 'test2_token') {
      return;
    }
    if (!await ensureInitialized()) return;

    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;

      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString('fcm_token_last');
      if (last != token || prefs.getBool('fcm_token_synced') != true) {
        await api.registerFcmToken(
          token: token,
          platform: Platform.isIOS ? 'ios' : 'android',
          appVersion: AppConstants.appVersionLabel,
        );
        await prefs.setString('fcm_token_last', token);
        await prefs.setBool('fcm_token_synced', true);
      }

      // Один listener на процесс — повторный login не должен плодить handlers.
      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub =
          FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
        try {
          await api.registerFcmToken(
            token: newToken,
            platform: Platform.isIOS ? 'ios' : 'android',
            appVersion: AppConstants.appVersionLabel,
          );
          final p = await SharedPreferences.getInstance();
          await p.setString('fcm_token_last', newToken);
          await p.setBool('fcm_token_synced', true);
        } catch (_) {}
      });
    } catch (e) {
      debugPrint('FCM register failed: $e');
    }
  }
}
