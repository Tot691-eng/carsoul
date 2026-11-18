import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/garage_post.dart';
import '../models/shop_listing.dart';

/// Локальное избранное для постов и объявлений (снимки карточек).
/// Ключи scoped по [userId], чтобы аккаунты на одном устройстве не делили список.
class GarageFavoritesStore {
  static const _legacyPostsKey = 'my_garage_favorite_posts_v1';
  static const _legacyListingsKey = 'my_garage_favorite_listings_v1';

  static String _postsKey(int userId) => 'my_garage_favorite_posts_v1_u$userId';
  static String _listingsKey(int userId) =>
      'my_garage_favorite_listings_v1_u$userId';

  static int? _normalizeUserId(int? userId) {
    if (userId == null || userId <= 0) return null;
    return userId;
  }

  /// Один раз переносит старое общее избранное в ключ текущего пользователя.
  static Future<void> _migrateLegacyIfNeeded(
    SharedPreferences sp,
    int userId,
  ) async {
    final migratedFlag = 'my_garage_favorites_migrated_u$userId';
    if (sp.getBool(migratedFlag) == true) return;

    final userPosts = sp.getStringList(_postsKey(userId));
    final userListings = sp.getStringList(_listingsKey(userId));
    final legacyPosts = sp.getStringList(_legacyPostsKey);
    final legacyListings = sp.getStringList(_legacyListingsKey);

    final postsEmpty = userPosts == null || userPosts.isEmpty;
    final listingsEmpty = userListings == null || userListings.isEmpty;

    if (postsEmpty && legacyPosts != null && legacyPosts.isNotEmpty) {
      await sp.setStringList(_postsKey(userId), legacyPosts);
    }
    if (listingsEmpty && legacyListings != null && legacyListings.isNotEmpty) {
      await sp.setStringList(_listingsKey(userId), legacyListings);
    }

    // После миграции первому вошедшему — убираем общие ключи, чтобы другие
    // аккаунты не подхватили чужое избранное.
    if ((legacyPosts != null && legacyPosts.isNotEmpty) ||
        (legacyListings != null && legacyListings.isNotEmpty)) {
      await sp.remove(_legacyPostsKey);
      await sp.remove(_legacyListingsKey);
    }
    await sp.setBool(migratedFlag, true);
  }

  static Future<List<GaragePost>> loadFavoritePosts(int? userId) async {
    final uid = _normalizeUserId(userId);
    if (uid == null) return const [];
    final sp = await SharedPreferences.getInstance();
    await _migrateLegacyIfNeeded(sp, uid);
    final raw = sp.getStringList(_postsKey(uid)) ?? const <String>[];
    final out = <GaragePost>[];
    for (final s in raw) {
      try {
        final p = GaragePost.fromJsonString(s);
        out.add(p.copyWith(isFavorite: true));
      } catch (_) {}
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  static Future<List<ShopListing>> loadFavoriteListings(int? userId) async {
    final uid = _normalizeUserId(userId);
    if (uid == null) return const [];
    final sp = await SharedPreferences.getInstance();
    await _migrateLegacyIfNeeded(sp, uid);
    final raw = sp.getStringList(_listingsKey(uid)) ?? const <String>[];
    final out = <ShopListing>[];
    for (final s in raw) {
      try {
        final item = ShopListing.fromJsonString(s);
        out.add(item.copyWith(isFavorite: true));
      } catch (_) {}
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  static Future<Set<String>> favoritePostIds(int? userId) async {
    final items = await loadFavoritePosts(userId);
    return items.map((e) => e.id).toSet();
  }

  static Future<Map<String, ShopListing>> favoriteListingsById(
    int? userId,
  ) async {
    final items = await loadFavoriteListings(userId);
    return {for (final e in items) e.id: e};
  }

  static Future<void> setPostFavorite(
    int? userId,
    GaragePost post,
    bool favorite,
  ) async {
    final uid = _normalizeUserId(userId);
    if (uid == null) return;
    final sp = await SharedPreferences.getInstance();
    await _migrateLegacyIfNeeded(sp, uid);
    final current = await loadFavoritePosts(uid);
    final without = current.where((p) => p.id != post.id).toList();
    final next = favorite
        ? [
            post.copyWith(
              isFavorite: true,
              favoriteCount: post.isFavorite
                  ? post.favoriteCount
                  : (post.favoriteCount + 1).clamp(0, 1 << 30),
            ),
            ...without,
          ]
        : without;
    await sp.setStringList(
      _postsKey(uid),
      next.map((e) => e.toJsonString()).toList(),
    );
  }

  static Future<void> setListingFavorite(
    int? userId,
    ShopListing listing,
    bool favorite,
  ) async {
    final uid = _normalizeUserId(userId);
    if (uid == null) return;
    final sp = await SharedPreferences.getInstance();
    await _migrateLegacyIfNeeded(sp, uid);
    final current = await loadFavoriteListings(uid);
    final without = current.where((p) => p.id != listing.id).toList();
    final next = favorite
        ? [
            listing.copyWith(
              isFavorite: true,
              favoriteCount: listing.isFavorite
                  ? listing.favoriteCount
                  : (listing.favoriteCount + 1).clamp(0, 1 << 30),
            ),
            ...without,
          ]
        : without;
    await sp.setStringList(
      _listingsKey(uid),
      next.map((e) => e.toJsonString()).toList(),
    );
  }

  static Future<GaragePost> applyPostFavoriteState(
    int? userId,
    GaragePost post,
  ) async {
    final ids = await favoritePostIds(userId);
    if (!ids.contains(post.id)) {
      return post.copyWith(isFavorite: false);
    }
    return post.copyWith(
      isFavorite: true,
      favoriteCount: post.favoriteCount > 0 ? post.favoriteCount : 1,
    );
  }

  static Future<ShopListing> applyListingFavoriteState(
    int? userId,
    ShopListing item,
  ) async {
    final map = await favoriteListingsById(userId);
    final fav = map[item.id];
    if (fav == null) {
      return item.copyWith(isFavorite: false);
    }
    return item.copyWith(
      isFavorite: true,
      likeCount: fav.likeCount > item.likeCount ? fav.likeCount : item.likeCount,
      isLiked: fav.isLiked || item.isLiked,
      commentCount: fav.commentCount > item.commentCount
          ? fav.commentCount
          : item.commentCount,
      favoriteCount: fav.favoriteCount > 0 ? fav.favoriteCount : 1,
    );
  }

  /// Debug / cleanup helper.
  static Future<void> clearAll(int? userId) async {
    final uid = _normalizeUserId(userId);
    final sp = await SharedPreferences.getInstance();
    if (uid != null) {
      await sp.remove(_postsKey(uid));
      await sp.remove(_listingsKey(uid));
      await sp.remove('my_garage_favorites_migrated_u$uid');
    }
    await sp.remove(_legacyPostsKey);
    await sp.remove(_legacyListingsKey);
  }

  static String encodeList(List<String> items) => jsonEncode(items);
}
