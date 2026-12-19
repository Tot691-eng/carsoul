import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/chat_message.dart';
import '../utils/constants.dart';
import '../utils/time_aware_greeting.dart';
import 'chat_persistence_service.dart';
import 'car_routine_engagement_service.dart';
import 'sos_client.dart';

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  unawaited(CarPushNotificationService.handleNotificationResponse(response));
}

/// Отложенное действие после tap по push (холодный старт / resume).
class PushPendingOpen {
  const PushPendingOpen({this.tab, this.carId, this.chatBody, this.route, this.notice});

  final String? tab;
  final int? carId;
  final String? chatBody;
  /// chat | service | map | garage | osago | settings
  final String? route;
  /// Коротко, о чём было уведомление — показываем на экране после перехода.
  final String? notice;

  bool get hasAny =>
      (tab != null && tab!.isNotEmpty) ||
      (carId != null && carId! > 0) ||
      (chatBody != null && chatBody!.isNotEmpty) ||
      (route != null && route!.isNotEmpty);
}

/// Локальные push-уведомления: утро, день, вечер + срочные алерты.
class CarPushNotificationService {
  CarPushNotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Общий плагин для бейджа и локальных пушей (один initialize).
  static FlutterLocalNotificationsPlugin get plugin => _plugin;

  static bool _initialized = false;
  static Future<void>? _initFuture;
  static bool _launchDetailsHandled = false;

  /// Если [MainScreen] уже открыт — переключить вкладку сразу.
  static void Function(String tab)? onNavigateTab;

  static const String _channelIdRoutine = 'carsoul_routine';
  static const String _channelIdAlert = 'carsoul_alert';

  static const int idMorning = 1001;
  static const int idMidday = 1002;
  static const int idEvening = 1003;
  static const int idWelcome = 1000;
  static const int idAlertBase = 2000;
  static const int idPlannedBase = 3000;
  static const int plannedDaysAhead = 14;

  static String _notificationLevel(SharedPreferences prefs) =>
      prefs.getString(AppConstants.notificationLevelKey) ??
      AppConstants.notificationLevelAll;

  static bool _allowRoutinePush(SharedPreferences prefs) {
    if (prefs.getBool('push_notifications_enabled') == false) return false;
    return _notificationLevel(prefs) == AppConstants.notificationLevelAll;
  }

  static bool _allowAlertPush(SharedPreferences prefs) {
    if (prefs.getBool('push_notifications_enabled') == false) return false;
    return _notificationLevel(prefs) != AppConstants.notificationLevelOff;
  }

  static Map<String, String> _decodePayload(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
        );
      }
    } catch (_) {}
    return const {};
  }

  static String _encodePayload(Map<String, String> payload) => jsonEncode(payload);

  /// Куда вести по типу события. Не «просто в приложение».
  /// Автоновости / travel / weather / events → чат; SOS → карта.
  static String routeFor({String? topic, String? type}) {
    final t = (topic ?? '').trim().toLowerCase();
    final kind = (type ?? '').trim().toLowerCase();
    if (kind == 'sos' || t == 'map' || t == 'sos') return 'map';
    if (t == 'service') return 'service';
    if (t == 'garage') return 'garage';
    if (t == 'osago') return 'osago';
    if (t == 'settings') return 'settings';
    // news / travel / weekly / weather / events / chat / telemetry → чат
    return 'chat';
  }

  /// Заголовок шторки: событие, а не только кличка машины.
  static String shadeTitle({required String title, String? summary}) {
    final event = (summary ?? '').trim();
    final name = title.trim();
    if (event.length >= 8) return event;
    if (name.isEmpty) return 'Car Soul';
    return name;
  }

  static List<AndroidNotificationAction> _routineActions(String topic) {
    final primaryLabel = switch (topic) {
      'news' => 'Новости',
      'travel' => 'Маршрут',
      'weekly' => 'Сводка',
      _ => 'Открыть чат',
    };
    return [
      AndroidNotificationAction(
        'routine_open',
        primaryLabel,
        showsUserInterface: true,
      ),
    ];
  }

  static List<AndroidNotificationAction> _alertActions() {
    return const [
      AndroidNotificationAction(
        'alert_open',
        'Проверить',
        showsUserInterface: true,
      ),
    ];
  }

  static Future<void> initialize() {
    return _initFuture ??= _initializeBody();
  }

  static Future<void> _initializeBody() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    _configureLocalTimeZone();

    const android = AndroidInitializationSettings('@drawable/ic_stat_carsoul');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(android: android, iOS: ios);

    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: _onTap,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    await _ensureChannels();
    _initialized = true;

    // Холодный старт по тапу локального пуша: callback может не прийти.
    // Один раз за процесс — иначе повторный open с иконки снова применит тот же tap.
    if (_launchDetailsHandled) return;
    _launchDetailsHandled = true;
    try {
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true &&
          launch!.notificationResponse != null) {
        await handleNotificationResponse(launch.notificationResponse!);
      }
    } catch (e) {
      debugPrint('CarPushNotificationService launch details: $e');
    }
  }

  /// Без flutter_timezone: подбираем зону по смещению устройства.
  static void _configureLocalTimeZone() {
    final offsetMin = DateTime.now().timeZoneOffset.inMinutes;
    const byOffset = <int, String>{
      120: 'Europe/Kaliningrad',
      180: 'Europe/Moscow',
      240: 'Europe/Samara',
      300: 'Asia/Yekaterinburg',
      360: 'Asia/Omsk',
      420: 'Asia/Krasnoyarsk',
      480: 'Asia/Irkutsk',
      540: 'Asia/Yakutsk',
      600: 'Asia/Vladivostok',
      660: 'Asia/Magadan',
      720: 'Asia/Kamchatka',
    };
    final name = byOffset[offsetMin] ?? 'Europe/Moscow';
    try {
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('Europe/Moscow'));
      } catch (_) {}
    }
  }

  static void _onTap(NotificationResponse response) {
    unawaited(handleNotificationResponse(response));
  }

  static Future<void> handleNotificationResponse(NotificationResponse response) async {
    final actionId = (response.actionId ?? '').trim();
    final payload = _decodePayload(response.payload);
    // Служебный бейдж на иконке — не навигация.
    if ((payload['kind'] ?? '').trim().toLowerCase() == 'badge') return;

    if (actionId == 'routine_later' || actionId == 'alert_later') {
      final title = (payload['title'] ?? '').trim();
      final body = (payload['body'] ?? '').trim();
      if (title.isEmpty || body.isEmpty) return;

      final subText = payload['subText']?.trim();
      final summary = payload['summary']?.trim();
      final critical = payload['critical'] == '1';
      final topic = (payload['topic'] ?? 'chat').trim();
      await _scheduleOneShot(
        id: idAlertBase + (DateTime.now().millisecondsSinceEpoch % 1000),
        title: title,
        body: body,
        after: const Duration(hours: 1),
        highPriority: critical,
        subText: subText?.isEmpty == true ? null : subText,
        summary: summary?.isEmpty == true ? null : summary,
        topic: topic,
        carId: payload['car_id'],
        chatBody: payload['chat_body'] ?? body,
        type: payload['type'],
        actions: critical
            ? _alertActions()
            : _routineActions(topic.isEmpty ? 'chat' : topic),
      );
      return;
    }

    if (actionId.isEmpty ||
        actionId == 'alert_open' ||
        actionId == 'routine_open') {
      await requestOpenFromPayload(payload);
    }
  }

  /// Tap по push / FCM: открыть чат, сервис или карту (SOS).
  static Future<void> requestOpenFromPayload(Map<String, String> payload) async {
    final type = (payload['type'] ?? '').trim().toLowerCase();
    final topic = (payload['topic'] ?? payload['open_tab'] ?? 'chat')
        .trim()
        .toLowerCase();
    final route = routeFor(
      topic: (payload['route'] ?? topic).trim(),
      type: type,
    );
    final String tab;
    if (route == 'service') {
      tab = 'service';
    } else if (route == 'map') {
      tab = 'map';
    } else {
      tab = 'chat';
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.pushPendingOpenTabKey, tab);
    await prefs.setString(AppConstants.pushPendingRouteKey, route);
    final noticeTitle = (payload['title'] ?? '').trim();
    final noticeBody = (payload['body'] ?? '').trim();
    final notice = [
      if (noticeTitle.isNotEmpty) noticeTitle,
      if (noticeBody.isNotEmpty && noticeBody != noticeTitle) noticeBody,
    ].join('\n');
    if (notice.isNotEmpty) {
      await prefs.setString(AppConstants.pushPendingNoticeKey, notice);
    }

    var carId = int.tryParse(payload['car_id'] ?? '');
    if ((carId == null || carId <= 0) && type == 'sos') {
      carId = prefs.getInt(AppConstants.selectedCarIdKey);
    }
    if (carId != null && carId > 0) {
      await prefs.setInt(AppConstants.pushPendingCarIdKey, carId);
    }

    final sosId = int.tryParse(payload['sos_id'] ?? '') ?? 0;
    final lat = double.tryParse(payload['lat'] ?? '');
    final lon = double.tryParse(payload['lon'] ?? '');
    if (type == 'sos' && sosId > 0 && lat != null && lon != null) {
      await SosClient.storePendingFocus(sosId: sosId, lat: lat, lon: lon);
    }

    final chatBody = (payload['chat_body'] ?? payload['body'] ?? '').trim();
    if (chatBody.isNotEmpty && carId != null && carId > 0) {
      await prefs.setString(AppConstants.pushPendingChatBodyKey, chatBody);
      if (type == 'sos' && sosId > 0) {
        await SosClient.appendFriendSosChat(
          carId: carId,
          text: chatBody,
          sosId: sosId,
          lat: lat,
          lon: lon,
        );
      } else {
        await ChatPersistenceService.appendAiAlert(
          carId: carId,
          text: chatBody,
          emotion: payload['critical'] == '1'
              ? ChatMessageEmotion.alert
              : ChatMessageEmotion.care,
        );
      }
    }

    // Утреннее приветствие по тапу: больше не дублируем в слот.
    final summary = (payload['summary'] ?? '').trim();
    final kind = (payload['kind'] ?? '').trim();
    if (carId != null &&
        carId > 0 &&
        (summary == 'Доброе утро' || kind == 'morning')) {
      await CarRoutineEngagementService.markMorningShown(prefs, carId);
      await cancelMorningGreeting();
    }

    onNavigateTab?.call(tab);
  }

  /// Есть ли отложенный tap (без очистки) — чтобы не восстанавливать карту поверх пуша.
  static Future<bool> hasPendingPushOpen() async {
    final prefs = await SharedPreferences.getInstance();
    final tab = prefs.getString(AppConstants.pushPendingOpenTabKey)?.trim();
    final carId = prefs.getInt(AppConstants.pushPendingCarIdKey);
    final body = prefs.getString(AppConstants.pushPendingChatBodyKey)?.trim();
    final route = prefs.getString(AppConstants.pushPendingRouteKey)?.trim();
    return (tab != null && tab.isNotEmpty) ||
        (carId != null && carId > 0) ||
        (body != null && body.isNotEmpty) ||
        (route != null && route.isNotEmpty);
  }

  /// Прочитать отложенный tap: вкладка, машина, текст для чата.
  static Future<PushPendingOpen> consumePendingPushOpen() async {
    final prefs = await SharedPreferences.getInstance();
    final tabRaw = prefs.getString(AppConstants.pushPendingOpenTabKey)?.trim();
    final carId = prefs.getInt(AppConstants.pushPendingCarIdKey);
    final bodyRaw =
        prefs.getString(AppConstants.pushPendingChatBodyKey)?.trim();
    final routeRaw = prefs.getString(AppConstants.pushPendingRouteKey)?.trim();
    final noticeRaw = prefs.getString(AppConstants.pushPendingNoticeKey)?.trim();
    await prefs.remove(AppConstants.pushPendingOpenTabKey);
    await prefs.remove(AppConstants.pushPendingCarIdKey);
    await prefs.remove(AppConstants.pushPendingChatBodyKey);
    await prefs.remove(AppConstants.pushPendingRouteKey);
    await prefs.remove(AppConstants.pushPendingNoticeKey);
    return PushPendingOpen(
      tab: (tabRaw != null && tabRaw.isNotEmpty) ? tabRaw : null,
      carId: (carId != null && carId > 0) ? carId : null,
      chatBody: (bodyRaw != null && bodyRaw.isNotEmpty) ? bodyRaw : null,
      route: (routeRaw != null && routeRaw.isNotEmpty) ? routeRaw : null,
      notice: (noticeRaw != null && noticeRaw.isNotEmpty) ? noticeRaw : null,
    );
  }

  static Future<void> cancelMorningGreeting() async {
    try {
      await _plugin.cancel(idMorning);
    } catch (_) {}
  }

  static Future<void> _ensureChannels() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelIdRoutine,
        'Car Soul — приветствия',
        description: 'Доброе утро, статус дня, спокойной ночи',
        importance: Importance.defaultImportance,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelIdAlert,
        'Car Soul — важное',
        description: 'Предупреждения и критические события',
        importance: Importance.high,
      ),
    );
  }

  static Future<bool> requestPermissionIfNeeded() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final status = await Permission.notification.status;
      if (status.isGranted) return true;
      final req = await Permission.notification.request();
      return req.isGranted;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      final ok = await ios.requestPermissions(alert: true, badge: true, sound: true);
      return ok ?? false;
    }
    return true;
  }

  /// После разрешения: расписание + одноразовое подтверждение.
  static Future<void> scheduleDailyRoutine({
    required int carId,
    required String carDisplayName,
    bool showWelcome = true,
  }) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    if (!_allowAlertPush(prefs)) return;

    final title = carDisplayName.trim().isNotEmpty ? carDisplayName : 'Car Soul';
    await _cancelRoutinePlan();
    await _schedulePlannedRoutine(carId: carId, title: title);

    if (showWelcome) {
      final already = prefs.getBool('push_welcome_shown_v1') == true;
      if (!already) {
        await prefs.setBool('push_welcome_shown_v1', true);
        await showImmediate(
          title: title,
          body:
              'Уведомления включены. Буду ненавязчиво напоминать о себе раз в день '
              'и иногда присылать идеи, новости и недельные сводки.',
        );
      }
    }
  }

  static Future<void> showImmediate({
    required String title,
    required String body,
  }) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    if (!_allowRoutinePush(prefs)) return;
    final payload = _encodePayload({
      'kind': 'routine',
      'topic': 'chat',
      'open_tab': 'chat',
      'title': title,
      'body': body,
      'chat_body': body,
      'summary': 'Добро пожаловать',
      'subText': 'Car Soul',
    });
    final android = AndroidNotificationDetails(
      _channelIdRoutine,
      'Car Soul — приветствия',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_carsoul',
      subText: 'Car Soul',
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: 'Уведомления включены',
        summaryText: title,
      ),
      actions: _routineActions('chat'),
    );
    final details = NotificationDetails(android: android);
    await _plugin.show(
      idWelcome,
      'Уведомления включены',
      body,
      details,
      payload: payload,
    );
  }

  static Future<void> _cancelRoutinePlan() async {
    await _plugin.cancel(idMorning);
    await _plugin.cancel(idMidday);
    await _plugin.cancel(idEvening);
    for (var i = 0; i < plannedDaysAhead; i++) {
      await _plugin.cancel(idPlannedBase + i);
    }
  }

  static Future<void> _schedulePlannedRoutine({
    required int carId,
    required String title,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    for (var i = 0; i < plannedDaysAhead; i++) {
      final scheduled = _planTime(now, i);
      if (!scheduled.isAfter(now)) continue;
      final plan = _buildPlanMessage(carId: carId, scheduled: scheduled);
      final details = _buildRoutineDetails(plan);
      final openTab = plan.topic == 'service' ? 'service' : 'chat';
      final chatBody =
          plan.bigText.trim().isNotEmpty ? plan.bigText.trim() : plan.body;
      final payload = _encodePayload({
        'kind': 'routine',
        'topic': plan.topic,
        'route': routeFor(topic: plan.topic),
        'open_tab': openTab,
        'car_id': carId.toString(),
        'title': plan.summary,
        'body': plan.body,
        'chat_body': chatBody,
        'summary': plan.summary,
        'subText': plan.subText,
      });
      Future<void> schedule(AndroidScheduleMode mode) {
        return _plugin.zonedSchedule(
          idPlannedBase + i,
          plan.summary,
          plan.body,
          scheduled,
          details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: payload,
        );
      }

      try {
        await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      } catch (_) {
        try {
          await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
        } catch (_) {
          try {
            await schedule(AndroidScheduleMode.alarmClock);
          } catch (_) {}
        }
      }
    }
  }

  static tz.TZDateTime _planTime(tz.TZDateTime now, int dayOffset) {
    final date = now.add(Duration(days: dayOffset));
    final weekday = date.weekday;
    final hour = switch (weekday) {
      DateTime.friday => 18,
      DateTime.sunday => 19,
      _ => 13,
    };
    final minute = switch (weekday) {
      DateTime.friday => 30,
      DateTime.sunday => 0,
      _ => 0,
    };
    return tz.TZDateTime(
      tz.local,
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );
  }

  static ({
    String topic,
    String body,
    String bigText,
    String summary,
    String subText,
    bool highPriority,
  }) _buildPlanMessage({
    required int carId,
    required tz.TZDateTime scheduled,
  }) {
    final localDate = DateTime(scheduled.year, scheduled.month, scheduled.day);
    final anchor = DateTime(2026, 1, 5);
    final dayIndex = localDate.difference(anchor).inDays;
    final weekday = scheduled.weekday;

    if (weekday == DateTime.friday) {
      return (
        topic: 'travel',
        body:
            'Могу предложить маршрут и места рядом на эти выходные. Нажми — открою чат с этой идеей.',
        bigText:
            'Идея на выходные: подберу маршрут и интересные места поблизости. '
            'Нажатие откроет чат, где это сообщение уже будет ждать.',
        summary: 'Идея маршрута на выходные',
        subText: 'Откроется чат',
        highPriority: true,
      );
    }
    if (weekday == DateTime.sunday) {
      return (
        topic: 'weekly',
        body:
            'Сводка за неделю: пробег, состояние и что стоит проверить. Нажми — текст откроется в чате.',
        bigText:
            'Недельная сводка по машине: пробег, общее состояние и ближайшие сервисные ориентиры. '
            'Нажатие открывает чат с этим текстом.',
        summary: 'Сводка за неделю',
        subText: 'Откроется чат',
        highPriority: true,
      );
    }
    if (dayIndex.isEven) {
      return (
        topic: 'news',
        body:
            'Есть свежая автоновость. Нажми — расскажу коротко, без длинного пересказа.',
        bigText:
            'Коротко о свежей автоновости: рынок, новинка или обслуживание. '
            'Нажатие откроет чат, там можно попросить подробности.',
        summary: 'Автоновость',
        subText: 'Откроется чат',
        highPriority: false,
      );
    }
    return (
      topic: 'travel',
      body:
          'Подобрал место неподалёку. Нажми — покажу, куда можно съездить.',
      bigText:
          'Идея короткой поездки: место рядом и зачем туда ехать. '
          'Нажатие откроет чат с маршрутом.',
      summary: 'Идея поездки',
      subText: 'Откроется чат',
      highPriority: false,
    );
  }

  static NotificationDetails _buildRoutineDetails(
    ({
      String topic,
      String body,
      String bigText,
      String summary,
      String subText,
      bool highPriority,
    }) plan,
  ) {
    final android = AndroidNotificationDetails(
      _channelIdRoutine,
      'Car Soul — приветствия',
      importance: plan.highPriority ? Importance.high : Importance.defaultImportance,
      priority: plan.highPriority ? Priority.high : Priority.defaultPriority,
      icon: 'ic_stat_carsoul',
      subText: plan.subText,
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(
        plan.bigText,
        contentTitle: plan.summary,
        summaryText: plan.subText,
      ),
      actions: _routineActions(plan.topic),
    );
    return NotificationDetails(android: android);
  }

  static Future<void> _scheduleOneShot({
    required int id,
    required String title,
    required String body,
    required Duration after,
    required bool highPriority,
    String? subText,
    String? summary,
    String topic = 'chat',
    String? carId,
    String? chatBody,
    String? type,
    List<AndroidNotificationAction> actions = const [],
  }) async {
    await initialize();
    final scheduled = tz.TZDateTime.now(tz.local).add(after);
    final topicNorm = topic.trim().isEmpty ? 'chat' : topic.trim();
    final route = routeFor(topic: topicNorm, type: type);
    final openTab = route == 'service'
        ? 'service'
        : (route == 'map' ? 'map' : 'chat');
    final android = AndroidNotificationDetails(
      highPriority ? _channelIdAlert : _channelIdRoutine,
      highPriority ? 'Car Soul — важное' : 'Car Soul — приветствия',
      importance: highPriority ? Importance.high : Importance.defaultImportance,
      priority: highPriority ? Priority.high : Priority.defaultPriority,
      icon: 'ic_stat_carsoul',
      subText: subText,
      category: highPriority
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
        summaryText: summary,
      ),
      actions: actions,
    );
    final details = NotificationDetails(android: android);
    final payload = _encodePayload({
      'kind': 'alert',
      'type': type ?? '',
      'topic': topicNorm,
      'route': route,
      'open_tab': openTab,
      'car_id': (carId ?? '').trim(),
      'title': title,
      'body': body,
      'chat_body': (chatBody ?? body).trim(),
      'subText': subText ?? '',
      'summary': summary ?? '',
      'critical': highPriority ? '1' : '0',
    });
    Future<void> schedule(AndroidScheduleMode mode) {
      return _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduled,
        details,
        androidScheduleMode: mode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
    }

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      try {
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (_) {
        try {
          await schedule(AndroidScheduleMode.alarmClock);
        } catch (_) {}
      }
    }
  }

  static Future<void> showAlert({
    required int carId,
    required String title,
    required String body,
    bool critical = false,
    String? summary,
    String? subText,
    int? badgeNumber,
    String topic = 'chat',
    String? chatBody,
    String? type,
    int? sosId,
    double? lat,
    double? lon,
  }) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    if (!_allowAlertPush(prefs)) return;

    final id = idAlertBase + (DateTime.now().millisecondsSinceEpoch % 1000);
    final topicNorm = topic.trim().toLowerCase();
    final route = routeFor(topic: topicNorm, type: type);
    final openTab = route == 'service'
        ? 'service'
        : (route == 'map' ? 'map' : 'chat');
    final forChat = (chatBody ?? body).trim();
    final headline = shadeTitle(title: title, summary: summary);
    final detail = forChat.length > body.trim().length ? forChat : body.trim();
    final carLine = (subText != null && subText.trim().isNotEmpty)
        ? subText.trim()
        : (headline == title.trim() ? null : title.trim());

    final android = AndroidNotificationDetails(
      _channelIdAlert,
      'Car Soul — важное',
      importance: critical ? Importance.max : Importance.high,
      priority: critical ? Priority.max : Priority.high,
      icon: 'ic_stat_carsoul',
      subText: carLine,
      number: badgeNumber,
      category: critical
          ? AndroidNotificationCategory.alarm
          : AndroidNotificationCategory.status,
      styleInformation: BigTextStyleInformation(
        detail,
        contentTitle: headline,
        summaryText: carLine,
      ),
      actions: _alertActions(),
    );
    final details = NotificationDetails(android: android);
    final payload = _encodePayload({
      'kind': 'alert',
      'type': type ?? '',
      'topic': topicNorm.isEmpty ? openTab : topicNorm,
      'route': route,
      'open_tab': openTab,
      'car_id': carId.toString(),
      'sos_id': (sosId ?? 0).toString(),
      'lat': lat?.toString() ?? '',
      'lon': lon?.toString() ?? '',
      'title': headline,
      'body': body,
      'chat_body': forChat,
      'summary': summary ?? '',
      'subText': subText ?? '',
      'critical': critical ? '1' : '0',
    });

    await _plugin.show(
      id,
      headline,
      body,
      details,
      payload: payload,
    );
  }

  /// Утреннее приветствие пушем в случайный момент окна (будни 08:30–10:00 / выходные 09:30–11:00).
  static Future<void> scheduleMorningGreetingPush({
    required int carId,
    required String title,
    required String body,
    required DateTime when,
  }) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    if (!_allowRoutinePush(prefs)) return;

    var scheduled = when.toLocal();
    final now = DateTime.now();
    if (!scheduled.isAfter(now)) {
      // Уже прошло — завтра в том же смещении относительно окна дня.
      final tomorrow = now.add(const Duration(days: 1));
      final start = TimeAwareGreeting.scheduledMorningStartMinute(tomorrow);
      final span = TimeAwareGreeting.scheduledMorningSpanMinutes(tomorrow);
      final todayStart = TimeAwareGreeting.scheduledMorningStartMinute(now);
      final offset =
          (when.hour * 60 + when.minute - todayStart).clamp(0, span - 1);
      final total = start + offset;
      scheduled = DateTime(
        tomorrow.year,
        tomorrow.month,
        tomorrow.day,
        total ~/ 60,
        total % 60,
      );
    }

    final id = idMorning;
    await _plugin.cancel(id);
    final payload = _encodePayload({
      'kind': 'morning',
      'topic': 'chat',
      'route': 'chat',
      'open_tab': 'chat',
      'car_id': carId.toString(),
      'title': 'Доброе утро',
      'body': body,
      'chat_body': body,
      'summary': title,
    });
    final android = AndroidNotificationDetails(
      _channelIdRoutine,
      'Car Soul — приветствия',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_carsoul',
      subText: title,
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: 'Доброе утро',
        summaryText: title,
      ),
      actions: _routineActions('chat'),
    );
    await _plugin.zonedSchedule(
      id,
      'Доброе утро',
      body,
      tz.TZDateTime.from(scheduled, tz.local),
      NotificationDetails(android: android),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
    );
  }

  /// Сразу отправить утреннее приветствие (старт движения до слота).
  static Future<void> showMorningGreetingNow({
    required int carId,
    required String title,
    required String body,
  }) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    if (!_allowRoutinePush(prefs)) return;
    await _plugin.cancel(idMorning);
    final payload = _encodePayload({
      'kind': 'morning',
      'topic': 'chat',
      'route': 'chat',
      'open_tab': 'chat',
      'car_id': carId.toString(),
      'title': 'Доброе утро',
      'body': body,
      'chat_body': body,
      'summary': title,
    });
    final android = AndroidNotificationDetails(
      _channelIdRoutine,
      'Car Soul — приветствия',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_carsoul',
      subText: title,
      category: AndroidNotificationCategory.reminder,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: 'Доброе утро',
        summaryText: title,
      ),
      actions: _routineActions('chat'),
    );
    await _plugin.show(
      idMorning,
      'Доброе утро',
      body,
      NotificationDetails(android: android),
      payload: payload,
    );
  }

  static Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}
