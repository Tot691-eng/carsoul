import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/garage_post.dart';
import 'api_service.dart';
import 'app_icon_badge_service.dart';
import 'car_push_notification_service.dart';

class MyGarageActivityService {
  MyGarageActivityService._();

  static final ValueNotifier<int> badgeCount = ValueNotifier<int>(0);

  static String _lastSeenKey(int userId) => 'my_garage_last_seen_posts_user_$userId';
  static String _lastNotifiedSignatureKey(int userId) =>
      'my_garage_last_notified_sig_user_$userId';
  static String _lastNotifiedAtKey(int userId) =>
      'my_garage_last_notified_at_user_$userId';

  static Future<void> markSeenFromPosts(
    List<GaragePost> posts, {
    required int currentUserId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    DateTime latest = DateTime.now().toUtc();
    for (final post in posts) {
      if (post.userId == null || post.userId == currentUserId) continue;
      if (post.createdAt.isAfter(latest)) latest = post.createdAt.toUtc();
    }
    await prefs.setString(_lastSeenKey(currentUserId), latest.toIso8601String());
  }

  static Future<int> refresh(
    ApiService api, {
    required int currentUserId,
    int? carId,
    bool notify = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final lastSeen = DateTime.tryParse(prefs.getString(_lastSeenKey(currentUserId)) ?? '');
    final unread = await api.getSocialMessagesUnread();
    final posts = await api.getSocialPosts(pageSize: 50);
    final newPosts = posts.where((post) {
      final ownerId = (post['user_id'] as num?)?.toInt() ??
          int.tryParse('${post['user_id'] ?? ''}');
      if (ownerId == null || ownerId == currentUserId) return false;
      final createdAt = DateTime.tryParse('${post['created_at'] ?? ''}');
      if (createdAt == null) return false;
      return lastSeen == null || createdAt.isAfter(lastSeen);
    }).length;

    final total = unread + newPosts;
    badgeCount.value = total;
    await AppIconBadgeService.update(total);

    if (notify && total > 0 && carId != null && carId > 0) {
      final signature = '$unread:$newPosts';
      final lastSignature = prefs.getString(_lastNotifiedSignatureKey(currentUserId));
      final lastNotifiedAt = DateTime.tryParse(
        prefs.getString(_lastNotifiedAtKey(currentUserId)) ?? '',
      );
      final cooledDown = lastNotifiedAt == null ||
          DateTime.now().difference(lastNotifiedAt) >= const Duration(hours: 2);
      if (signature != lastSignature && cooledDown) {
        final parts = <String>[];
        if (unread > 0) parts.add('сообщений: $unread');
        if (newPosts > 0) parts.add('новых публикаций: $newPosts');
        final headline = unread > 0
            ? 'Новые сообщения: $unread'
            : 'Новые публикации: $newPosts';
        await CarPushNotificationService.showAlert(
          carId: carId,
          title: 'Мой гараж',
          body: parts.isEmpty
              ? 'В «Моём гараже» есть новое. Нажми — откроется раздел.'
              : '${parts.join(', ')}. Нажми — откроется «Мой гараж».',
          summary: headline,
          subText: 'Мой гараж',
          badgeNumber: total,
          topic: 'garage',
        );
        await prefs.setString(_lastNotifiedSignatureKey(currentUserId), signature);
        await prefs.setString(
          _lastNotifiedAtKey(currentUserId),
          DateTime.now().toIso8601String(),
        );
      }
    }

    return total;
  }
}
