import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';
import '../models/sos_alert.dart';
import 'api_service.dart';
import 'chat_persistence_service.dart';
import 'car_push_notification_service.dart';

/// Клиент SOS + локальные prefs (фокус на карте / отключение пушей).
class SosClient {
  SosClient._();

  /// UI (MainScreen): обновить чат после SOS от друга в foreground.
  static VoidCallback? onFriendSosReceived;

  static const notificationsEnabledKey = 'sos_friend_notifications_enabled_v1';
  static const pendingFocusSosIdKey = 'sos_pending_focus_id_v1';
  static const pendingFocusLatKey = 'sos_pending_focus_lat_v1';
  static const pendingFocusLonKey = 'sos_pending_focus_lon_v1';
  static const seenFriendSosIdsKey = 'sos_seen_friend_ids_v1';

  /// true = первый раз видим этот SOS (можно пуш/чат).
  static Future<bool> markFriendSosSeen(int sosId) async {
    if (sosId <= 0) return false;
    final prefs = await SharedPreferences.getInstance();
    final raw = List<String>.from(prefs.getStringList(seenFriendSosIdsKey) ?? const []);
    final key = '$sosId';
    if (raw.contains(key)) return false;
    raw.add(key);
    while (raw.length > 40) {
      raw.removeAt(0);
    }
    await prefs.setStringList(seenFriendSosIdsKey, raw);
    return true;
  }

  /// Опрос активных SOS друзей: чат машины + локальный пуш (без FCM).
  static Future<List<SosAlert>> pollFriendSosAlerts({
    required ApiService api,
    required int myUserId,
    required int carId,
  }) async {
    final items = await listActive(api);
    final friends = items
        .where((a) => a.requesterUserId != myUserId && a.isActive)
        .toList();
    for (final a in friends) {
      final first = await markFriendSosSeen(a.id);
      if (!first) continue;
      final text = a.message?.trim().isNotEmpty == true
          ? '⚠️ ${a.requesterName} подал сигнал SOS.\n${a.message}\n'
              'Координаты: ${a.latitude.toStringAsFixed(5)}, ${a.longitude.toStringAsFixed(5)}'
          : '⚠️ ${a.requesterName} подал сигнал SOS.\n'
              'Координаты: ${a.latitude.toStringAsFixed(5)}, ${a.longitude.toStringAsFixed(5)}';
      await appendFriendSosChat(
        carId: carId,
        text: text,
        sosId: a.id,
        lat: a.latitude,
        lon: a.longitude,
      );
      await storePendingFocus(sosId: a.id, lat: a.latitude, lon: a.longitude);
      onFriendSosReceived?.call();
      final notify = await notificationsEnabled();
      if (!notify) continue;
      try {
        await CarPushNotificationService.showAlert(
          carId: carId,
          title: 'SOS · ${a.requesterName}',
          body: (a.message ?? 'Нужна помощь. Открой карту.').trim(),
          critical: true,
          topic: 'map',
          type: 'sos',
          sosId: a.id,
          lat: a.latitude,
          lon: a.longitude,
          chatBody: text,
        );
      } catch (_) {}
    }
    return items;
  }

  static Future<bool> notificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(notificationsEnabledKey) ?? true;
  }

  static Future<void> setNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(notificationsEnabledKey, enabled);
  }

  static Future<void> storePendingFocus({
    required int sosId,
    double? lat,
    double? lon,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(pendingFocusSosIdKey, sosId);
    if (lat != null) await prefs.setDouble(pendingFocusLatKey, lat);
    if (lon != null) await prefs.setDouble(pendingFocusLonKey, lon);
  }

  static Future<({int sosId, double? lat, double? lon})?> peekPendingFocus() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt(pendingFocusSosIdKey);
    final lat = prefs.getDouble(pendingFocusLatKey);
    final lon = prefs.getDouble(pendingFocusLonKey);
    if (id == null || id <= 0) return null;
    return (sosId: id, lat: lat, lon: lon);
  }

  static Future<void> clearPendingFocus() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(pendingFocusSosIdKey);
    await prefs.remove(pendingFocusLatKey);
    await prefs.remove(pendingFocusLonKey);
  }

  static Future<({int sosId, double? lat, double? lon})?> consumePendingFocus() async {
    final pending = await peekPendingFocus();
    if (pending != null) {
      await clearPendingFocus();
    }
    return pending;
  }

  static Future<Map<String, dynamic>> create({
    required ApiService api,
    required double latitude,
    required double longitude,
    String? message,
    int? carId,
  }) async {
    final data = await api.postSos(
      latitude: latitude,
      longitude: longitude,
      message: message,
      carId: carId,
    );
    return Map<String, dynamic>.from(data);
  }

  static Future<List<SosAlert>> listActive(ApiService api) async {
    final data = await api.getActiveSos();
    final items = data['items'] as List<dynamic>? ?? const [];
    return items
        .whereType<Map>()
        .map((e) => SosAlert.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.id > 0)
        .toList();
  }

  static Future<void> cancel(ApiService api, {int? sosId}) async {
    await api.cancelSos(sosId: sosId);
  }

  /// Записать в чат машины сообщение о SOS друга + кнопка «на карту».
  static Future<void> appendFriendSosChat({
    required int carId,
    required String text,
    required int sosId,
    double? lat,
    double? lon,
  }) async {
    if (carId <= 0 || sosId <= 0) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = ChatPersistenceService.storageKeyForCar(carId);
    final list = await ChatPersistenceService.load(prefs, key) ?? <ChatMessage>[];
    final now = DateTime.now();
    final actionUrl = (lat != null && lon != null)
        ? '$sosId;${lat.toStringAsFixed(6)};${lon.toStringAsFixed(6)}'
        : '$sosId';
    for (final m in list.reversed.take(8)) {
      if (!m.isUserMessage &&
          m.actionType == 'open_sos_map' &&
          (m.actionUrl == '$sosId' ||
              (m.actionUrl?.startsWith('$sosId;') ?? false)) &&
          now.difference(m.timestamp) < const Duration(minutes: 30)) {
        return;
      }
    }
    list.add(
      ChatMessage.ai(
        trimmed,
        emotion: ChatMessageEmotion.alert,
        actionLabel: 'Открыть на карте',
        actionType: 'open_sos_map',
        actionUrl: actionUrl,
      ),
    );
    await ChatPersistenceService.save(prefs, key, list);
  }
}
