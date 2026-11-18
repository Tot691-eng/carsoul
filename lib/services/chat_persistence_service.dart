import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';
import '../utils/constants.dart';

/// Локальное сохранение диалога с авто: переживает сворачивание и перезапуск приложения.
/// Очистка — при выходе из аккаунта ([clearAllChatHistories]) и обрезка по числу сообщений при сохранении.
class ChatPersistenceService {
  /// Основной ключ — только по машине (не теряется при смене email в prefs).
  static String storageKeyForCar(int carId) {
    return '${AppConstants.chatHistoryPrefix}car_$carId';
  }

  static String storageKey(String? userEmail, int carId) {
    final raw = (userEmail ?? 'anon').trim();
    final safe = raw.isEmpty
        ? 'anon'
        : raw.replaceAll(RegExp(r'[^\w\-@.+]'), '_');
    return '${AppConstants.chatHistoryPrefix}${safe}_$carId';
  }

  static Future<List<ChatMessage>?> loadForCar(
    SharedPreferences prefs,
    int carId, {
    String? userEmail,
  }) async {
    final primary = storageKeyForCar(carId);
    var list = await load(prefs, primary);
    if (list != null && list.isNotEmpty) return list;
    if (userEmail != null) {
      final legacy = storageKey(userEmail, carId);
      list = await load(prefs, legacy);
      if (list != null && list.isNotEmpty) {
        await save(prefs, primary, list);
        return list;
      }
    }
    return null;
  }

  static Future<void> clearForCar(
    SharedPreferences prefs,
    int carId, {
    String? userEmail,
  }) async {
    await prefs.remove(storageKeyForCar(carId));
    if (userEmail != null) {
      await prefs.remove(storageKey(userEmail, carId));
    }
  }

  static List<ChatMessage> trimForStorage(List<ChatMessage> list) {
    final max = AppConstants.chatHistoryMaxMessages;
    if (list.length <= max) return List<ChatMessage>.from(list);
    return list.sublist(list.length - max);
  }

  static Map<String, dynamic> _toMap(ChatMessage m) {
    return {
      'id': m.id,
      't': m.text,
      'u': m.isUserMessage,
      'ts': m.timestamp.toIso8601String(),
      if (!m.isUserMessage && m.emotion != null) 'e': m.emotion!.name,
      if (m.geoContext != null && m.geoContext!.isNotEmpty) 'g': m.geoContext,
      if (m.actionLabel != null && m.actionLabel!.isNotEmpty) 'al': m.actionLabel,
      if (m.actionType != null && m.actionType!.isNotEmpty) 'at': m.actionType,
      if (m.actionUrl != null && m.actionUrl!.isNotEmpty) 'au': m.actionUrl,
      if (m.actionLabel2 != null && m.actionLabel2!.isNotEmpty) 'al2': m.actionLabel2,
      if (m.actionType2 != null && m.actionType2!.isNotEmpty) 'at2': m.actionType2,
      if (m.actionUrl2 != null && m.actionUrl2!.isNotEmpty) 'au2': m.actionUrl2,
      if (m.actionLabel3 != null && m.actionLabel3!.isNotEmpty) 'al3': m.actionLabel3,
      if (m.actionType3 != null && m.actionType3!.isNotEmpty) 'at3': m.actionType3,
      if (m.actionUrl3 != null && m.actionUrl3!.isNotEmpty) 'au3': m.actionUrl3,
      if (m.replyToId != null && m.replyToId!.isNotEmpty) 'rid': m.replyToId,
      if (m.replyPreviewText != null && m.replyPreviewText!.isNotEmpty)
        'rpt': m.replyPreviewText,
    };
  }

  static ChatMessageEmotion? _parseEmotion(dynamic v) {
    if (v == null) return null;
    switch (v.toString()) {
      case 'care':
        return ChatMessageEmotion.care;
      case 'warning':
        return ChatMessageEmotion.warning;
      case 'alert':
        return ChatMessageEmotion.alert;
      case 'joy':
        return ChatMessageEmotion.joy;
      case 'neutral':
        return ChatMessageEmotion.neutral;
      default:
        return ChatMessageEmotion.neutral;
    }
  }

  static ChatMessage _fromMap(Map<String, dynamic> it) {
    final isUser = it['u'] == true;
    final text = it['t']?.toString() ?? '';
    final ts = DateTime.tryParse(it['ts']?.toString() ?? '') ?? DateTime.now();
    final id = it['id']?.toString();
    final replyToId = it['rid']?.toString();
    final replyPreview = it['rpt']?.toString();
    if (isUser) {
      return ChatMessage(
        id: id,
        text: text,
        isUserMessage: true,
        timestamp: ts,
        replyToId: replyToId,
        replyPreviewText: replyPreview,
      );
    }
    final emotion = _parseEmotion(it['e']);
    return ChatMessage(
      id: id,
      text: text,
      isUserMessage: false,
      timestamp: ts,
      emotion: emotion ?? ChatMessageEmotion.neutral,
      geoContext: it['g']?.toString(),
      actionLabel: it['al']?.toString(),
      actionType: it['at']?.toString(),
      actionUrl: it['au']?.toString(),
      actionLabel2: it['al2']?.toString(),
      actionType2: it['at2']?.toString(),
      actionUrl2: it['au2']?.toString(),
      actionLabel3: it['al3']?.toString(),
      actionType3: it['at3']?.toString(),
      actionUrl3: it['au3']?.toString(),
      replyToId: replyToId,
      replyPreviewText: replyPreview,
    );
  }

  static Future<List<ChatMessage>?> load(SharedPreferences prefs, String key) async {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final out = <ChatMessage>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final it = Map<String, dynamic>.from(item);
        out.add(_fromMap(it));
      }
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(SharedPreferences prefs, String key, List<ChatMessage> messages) async {
    final trimmed = trimForStorage(messages);
    await prefs.setString(key, jsonEncode(trimmed.map(_toMap).toList()));
  }

  /// Добавить алерт в историю чата (фон / FCM), чтобы он появился и в UI.
  static Future<ChatMessage?> appendAiAlert({
    required int carId,
    required String text,
    ChatMessageEmotion emotion = ChatMessageEmotion.warning,
    String? alertKey,
  }) async {
    if (carId <= 0) return null;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final key = storageKeyForCar(carId);
    final list = await load(prefs, key) ?? <ChatMessage>[];
    final now = DateTime.now();
    for (final m in list.reversed.take(12)) {
      if (!m.isUserMessage &&
          m.text == trimmed &&
          now.difference(m.timestamp) < const Duration(minutes: 20)) {
        return null;
      }
    }
    final msg = ChatMessage.ai(
      trimmed,
      emotion: emotion,
      actionLabel: alertKey != null &&
              (emotion == ChatMessageEmotion.alert ||
                  emotion == ChatMessageEmotion.warning)
          ? 'Понятно, не напоминать'
          : null,
      actionType: alertKey != null &&
              (emotion == ChatMessageEmotion.alert ||
                  emotion == ChatMessageEmotion.warning)
          ? 'dismiss_telemetry_alert'
          : null,
      actionUrl: alertKey,
    );
    list.add(msg);
    await save(prefs, key, list);
    return msg;
  }

  static Future<void> clearAllChatHistories(SharedPreferences prefs) async {
    final keys = prefs.getKeys().where((k) => k.startsWith(AppConstants.chatHistoryPrefix)).toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }
}
