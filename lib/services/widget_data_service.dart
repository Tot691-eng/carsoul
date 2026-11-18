import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/car.dart';
import '../models/chat_message.dart';
import '../utils/constants.dart';
import '../utils/service_component_matcher.dart';
import 'service_interval_store.dart';
import 'virtual_odometer_service.dart';

/// Канал для записи данных домашнего виджета (Android: SharedPreferences, iOS: UserDefaults в App Group).
const String _channelName = 'com.example.car_soul_flutter/widget';

/// Ключ имени авто в общем хранилище (для виджета и EmotionalSlogan).
const String kCarNameKey = 'car_name';

/// Сервис подготовки и записи данных для виджета CarSoul на домашний экран.
/// Вызывать при входе в MainScreen и после обновления данных авто (например, в CarDetailsScreen).
class WidgetDataService {
  static const _channel = MethodChannel(_channelName);

  /// Текст плашки критического события без дублирования «Критично».
  static String criticalBannerText(String raw) {
    var t = raw.trim();
    if (t.startsWith('Сообщение:')) {
      t = t.substring('Сообщение:'.length).trim();
    }
    while (t.isNotEmpty) {
      final lower = t.toLowerCase();
      if (lower.startsWith('критично:') || lower.startsWith('критично ')) {
        final idx = t.indexOf(':');
        t = (idx >= 0 ? t.substring(idx + 1) : t.substring(8)).trim();
        continue;
      }
      if (t.startsWith('⚠')) {
        t = t.replaceFirst(RegExp(r'^⚠\s*'), '').trim();
        continue;
      }
      break;
    }
    if (t.isEmpty) return '⚠ Требуется внимание';
    return '⚠ $t';
  }

  /// Уровень последнего сообщения ассистента для виджета: normal | warning | critical.
  static String messageLevel(ChatMessageEmotion? emotion) {
    switch (emotion) {
      case ChatMessageEmotion.alert:
        return 'critical';
      case ChatMessageEmotion.warning:
        return 'warning';
      default:
        return 'normal';
    }
  }

  /// Снять критическую плашку виджета, если алерт по напряжению больше не актуален.
  static Future<void> clearVoltageCriticalBanner(int carId) async {
    final prefs = await SharedPreferences.getInstance();
    final critical =
        (prefs.getString('car_${carId}_widget_critical_line') ?? '').trim();
    if (critical.isEmpty) return;
    final lower = critical.toLowerCase();
    final aboutVoltage = lower.contains('акб') ||
        lower.contains('напряжен') ||
        lower.contains('разряж') ||
        lower.contains('зарядк') ||
        lower.contains('генератор');
    if (!aboutVoltage) return;
    await prefs.remove('car_${carId}_widget_critical_line');
    await prefs.setString('car_${carId}_widget_last_message_level', 'normal');
    try {
      await _channel.invokeMethod<void>('patchWidgetMessage', <String, String>{
        'lastMessageLevel': 'normal',
        'lastMessageCritical': 'false',
        'criticalBanner': '',
      });
    } catch (_) {}
  }

  /// Сохранить строку в виджет (с уровнем важности для окраски).
  static Future<void> publishAssistantLine(
    int carId, {
    required String text,
    ChatMessageEmotion? emotion,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final level = messageLevel(emotion);
    final line = text.trim();
    if (line.isEmpty) return;
    await prefs.setString('car_${carId}_widget_last_message', line);
    await prefs.setString('car_${carId}_widget_last_message_level', level);
    if (level == 'critical') {
      await prefs.setString('car_${carId}_widget_critical_line', line);
    }

    final displayLine =
        line.startsWith('Сообщение:') ? line : 'Сообщение: $line';
    final displayCritical = level == 'critical';
    try {
      await _channel.invokeMethod<void>('patchWidgetMessage', <String, String>{
        'lastMessage': displayLine,
        'lastMessageLevel': level,
        'lastMessageCritical': displayCritical ? 'true' : 'false',
        'criticalBanner':
            displayCritical ? criticalBannerText(line) : '',
      });
    } catch (_) {}
  }

  /// Построить данные виджета из [car] и записать на нативную сторону.
  /// Статус: 🟢 всё ок, 🟡 скоро ТО, 🔴 просрочено. Метрика: «До ТО: X км» или «Пробег: X км».
  static Future<void> updateWidgetData(Car car) async {
    final prefs = await SharedPreferences.getInstance();
    final carId = car.id;

    // Сохраняем имя авто для EmotionalSlogan и виджета
    final displayName = car.getDisplayName();
    await prefs.setString(kCarNameKey, displayName);

    // Пробег до ближайшего ТО (масло или компоненты)
    final mileageKey = 'car_${carId}_${AppConstants.componentMileageSuffix}';
    final mileageJson = prefs.getString(mileageKey);
    final lastMileageByComponent = mileageJson != null
        ? Map<String, dynamic>.from(jsonDecode(mileageJson) as Map)
        : <String, dynamic>{};
    final dateKey = 'car_${carId}_${AppConstants.componentDateSuffix}';
    final dateJson = prefs.getString(dateKey);
    final lastDateByComponent = dateJson != null
        ? Map<String, dynamic>.from(jsonDecode(dateJson) as Map)
        : <String, dynamic>{};
    final currentMileage = car.currentMileage;
    final intervalKmOverrides = ServiceIntervalStore.readIntervalKm(prefs, carId);
    final intervalDaysOverrides =
        ServiceIntervalStore.readIntervalDays(prefs, carId);
    final oilInterval = ServiceIntervalStore.resolveIntervalKm(
      car,
      'oil',
      intervalKmOverrides,
    );

    int? minKmToService;
    for (final id in AppConstants.serviceComponentIds) {
      final lastKm = lastMileageByComponent[id];
      final intervalKm = ServiceIntervalStore.resolveIntervalKm(
        car,
        id,
        intervalKmOverrides,
      );
      final nextAt = (lastKm is int ? lastKm : 0) + intervalKm;
      final remaining = nextAt - currentMileage;
      if (minKmToService == null || remaining < minKmToService) {
        minKmToService = remaining;
      }
    }
    final int kmToService = minKmToService ?? (oilInterval - (currentMileage % oilInterval));

    String statusEmoji;
    String statusText;
    String metricLabel;
    String metricValue;
    if (kmToService < 0) {
      statusEmoji = '🔴';
      statusText = 'Требуется обслуживание';
      metricLabel = 'Просрочено';
      metricValue = '${-kmToService} км';
    } else if (kmToService < 3000) {
      statusEmoji = '🟡';
      statusText = 'Скоро ТО';
      metricLabel = 'До ТО';
      metricValue = '$kmToService км';
    } else {
      statusEmoji = '🟢';
      statusText = 'Всё в порядке';
      metricLabel = 'До ТО';
      metricValue = '$kmToService км';
    }

    final avatarKey = 'car_${carId}_${AppConstants.avatarSuffix}';
    final avatarIconName = prefs.getString(avatarKey) ?? AppConstants.avatarDefault;

    final avatarPhotoPathKey = 'car_${carId}_${AppConstants.avatarPhotoPathSuffix}';
    final avatarPhotoPath = prefs.getString(avatarPhotoPathKey);

    // Рекомендации: покажем 2 самых актуальных (по пробегу/времени).
    bool isTimeBased(String id) =>
        id == 'brake_fluid' || id == 'coolant' || id == 'wipers' || id == 'battery' || id == 'cabin_filter';

    DateTime? parseDdMmYyyy(String? s) {
      if (s == null) return null;
      final parts = s.trim().split('.');
      if (parts.length != 3) return null;
      final d = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final y = int.tryParse(parts[2]);
      if (d == null || m == null || y == null) return null;
      return DateTime(y, m, d);
    }

    final due = <({String id, int score})>[];
    for (final id in AppConstants.serviceComponentIds) {
      // km overdue score
      final lastKmAny = lastMileageByComponent[id];
      final lastKm = lastKmAny is int ? lastKmAny : int.tryParse(lastKmAny?.toString() ?? '');
      final intervalKm = ServiceIntervalStore.resolveIntervalKm(
        car,
        id,
        intervalKmOverrides,
      );
      int score = 0;
      if (lastKm != null) {
        score = (currentMileage - lastKm) - intervalKm;
      }
      // time overdue adds weight
      if (isTimeBased(id)) {
        final lastDate = parseDdMmYyyy(lastDateByComponent[id]?.toString());
        if (lastDate != null) {
          final idays = ServiceIntervalStore.resolveIntervalDays(
            id,
            intervalDaysOverrides,
          );
          final od = DateTime.now().difference(lastDate).inDays - idays;
          if (od > 0) score += od; // days overdue as score
        }
      }
      if (score > 0) due.add((id: id, score: score));
    }
    due.sort((a, b) => b.score.compareTo(a.score));
    final recLines = due
        .take(2)
        .map((e) => '• ${ServiceComponentMatcher.displayName(e.id)}')
        .toList();
    final recsText = recLines.isEmpty ? 'Рекомендации: —' : 'Рекомендации:\n${recLines.join('\n')}';

    final lastMessageRaw =
        prefs.getString('car_${carId}_widget_last_message') ?? '';
    final lastMessageLevel =
        prefs.getString('car_${carId}_widget_last_message_level') ?? 'normal';
    final criticalLine =
        prefs.getString('car_${carId}_widget_critical_line') ?? '';
    // Фраза настроения (та же, что на главной) — живой fallback вместо «—».
    final moodPhrase =
        (prefs.getString('car_${carId}_hub_mood_phrase') ?? '').trim();
    final lastMessage = lastMessageRaw.isEmpty
        ? (moodPhrase.isNotEmpty ? 'Сообщение: $moodPhrase' : 'Сообщение: —')
        : (lastMessageRaw.startsWith('Сообщение:')
            ? lastMessageRaw
            : 'Сообщение: $lastMessageRaw');
    // Пробег за сегодня по GPS‑ledger (если есть).
    var kmToday = 0;
    try {
      final ledger = await VirtualOdometerService.readDailyKmLedger(carId);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      kmToday = ledger[today] ?? 0;
    } catch (_) {}
    final displayCritical = lastMessageLevel == 'critical' ||
        (criticalLine.isNotEmpty && lastMessageRaw == criticalLine);

    final oilLastRaw = lastMileageByComponent['oil'];
    final oilLast = oilLastRaw is int
        ? oilLastRaw
        : int.tryParse(oilLastRaw?.toString() ?? '');
    final oilIv = ServiceIntervalStore.resolveIntervalKm(
      car,
      'oil',
      intervalKmOverrides,
    );
    String oilStatus;
    if (oilLast == null) {
      oilStatus = 'Масло: нет данных о замене';
    } else {
      final kmToOil = (oilLast + oilIv) - currentMileage;
      if (kmToOil < 0) {
        oilStatus = 'Масло: замена просрочена на ${-kmToOil} км';
      } else {
        oilStatus = 'Масло: до замены ~$kmToOil км';
      }
    }

    // Статус движения (для виджета): берём из кеша телематики (MapScreen), если есть.
    final movementStatus = prefs.getString('car_${carId}_movement_status') ?? 'Статус: —';

    // Адрес/напряжение для виджета: берём из кэша карты (MapScreen пишет их при открытии панели авто).
    final lastAddress = prefs.getString('car_${carId}_last_address') ?? '';
    final lastVoltage = prefs.getString('car_${carId}_last_voltage_v') ?? '';

    final map = <String, String>{
      'carName': displayName,
      'mileage': 'Пробег: $currentMileage км',
      'carModel': '${car.brand} ${car.model}'.trim(),
      'statusEmoji': statusEmoji,
      'statusText': statusText,
      'metricLabel': metricLabel,
      'metricValue': metricValue,
      'avatarIconName': avatarIconName,
      'avatarPath': avatarPhotoPath ?? '',
      'recs': recsText,
      // Для Android-виджета используем более “живой” статус.
      'movementStatus': movementStatus,
      'lastMessage': lastMessage,
      'lastMessageLevel': lastMessageLevel,
      'lastMessageCritical': displayCritical ? 'true' : 'false',
      'criticalBanner': displayCritical
          ? criticalBannerText(
              criticalLine.isNotEmpty ? criticalLine : lastMessageRaw,
            )
          : '',
      'oilStatus': oilStatus,
      'address': lastAddress,
      'voltage': lastVoltage,
      'moodPhrase': moodPhrase,
      'kmToday': kmToday > 0 ? 'Сегодня: $kmToday км' : '',
    };

    try {
      await _channel.invokeMethod<void>('saveWidgetData', map);
    } catch (_) {
      // Нативная часть может быть ещё не подключена (тесты, веб)
    }
  }
}
