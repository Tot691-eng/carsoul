import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Локальное избранное постов и объявлений (паритет Android `GarageFavoritesStore`).
/// Ключи scoped по [userId]; снимки карточек в prefs (без серверного favorite API).
class GarageFavoritesStore {
  GarageFavoritesStore._();

  static const _legacyPostsKey = 'my_garage_favorite_posts_v1';
  static const _legacyListingsKey = 'my_garage_favorite_listings_v1';

  static String postsKey(int userId) => 'my_garage_favorite_posts_v1_u$userId';
  static String listingsKey(int userId) =>
      'my_garage_favorite_listings_v1_u$userId';

  static int? _normalizeUserId(int? userId) {
    if (userId == null || userId <= 0) return null;
    return userId;
  }

  static int _asInt(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  static Future<void> _migrateLegacyIfNeeded(
    SharedPreferences sp,
    int userId,
  ) async {
    final migratedFlag = 'my_garage_favorites_migrated_u$userId';
    if (sp.getBool(migratedFlag) == true) return;

    final userPosts = sp.getStringList(postsKey(userId));
    final userListings = sp.getStringList(listingsKey(userId));
    final legacyPosts = sp.getStringList(_legacyPostsKey);
    final legacyListings = sp.getStringList(_legacyListingsKey);

    final postsEmpty = userPosts == null || userPosts.isEmpty;
    final listingsEmpty = userListings == null || userListings.isEmpty;

    if (postsEmpty && legacyPosts != null && legacyPosts.isNotEmpty) {
      await sp.setStringList(postsKey(userId), legacyPosts);
    }
    if (listingsEmpty && legacyListings != null && legacyListings.isNotEmpty) {
      await sp.setStringList(listingsKey(userId), legacyListings);
    }

    if ((legacyPosts != null && legacyPosts.isNotEmpty) ||
        (legacyListings != null && legacyListings.isNotEmpty)) {
      await sp.remove(_legacyPostsKey);
      await sp.remove(_legacyListingsKey);
    }
    await sp.setBool(migratedFlag, true);
  }

  /// Снимок поста в формате, совместимом с Android `GaragePost.toJson`.
  static Map<String, dynamic> snapshotFromApiPost(Map<String, dynamic> raw) {
    final photos = raw['photos'] ?? raw['images'] ?? raw['media'] ?? raw['imagePaths'];
    final imagePaths = <String>[];
    if (photos is List) {
      for (final e in photos) {
        final s = '$e'.trim();
        if (s.isNotEmpty) imagePaths.add(s);
      }
    }
    final uid = raw['user_id'] ?? raw['author_id'] ?? raw['userId'];
    final created = (raw['created_at'] ??
            raw['createdAt'] ??
            raw['createdAtIso'] ??
            '')
        .toString();
    return {
      'id': '${raw['id'] ?? ''}',
      'createdAtIso': created.isNotEmpty
          ? created
          : DateTime.now().toUtc().toIso8601String(),
      'description': (raw['content'] ?? raw['text'] ?? raw['description'] ?? '')
          .toString(),
      'imagePaths': imagePaths,
      'likeCount': _asInt(
        raw['like_count'] ??
            raw['likes_count'] ??
            raw['likes'] ??
            raw['likeCount'],
      ),
      'commentCount': _asInt(
        raw['comment_count'] ?? raw['comments_count'] ?? raw['commentCount'],
      ),
      'isLiked': raw['is_liked'] == true || raw['isLiked'] == true,
      'userId': uid is int ? uid : int.tryParse('$uid'),
      'authorName': (raw['author_name'] ??
              raw['display_name'] ??
              raw['username'] ??
              raw['authorName'])
          ?.toString(),
      'authorAvatarUrl':
          (raw['author_avatar'] ?? raw['authorAvatarUrl'])?.toString(),
      'isRemote': true,
      'isFavorite': true,
      'favoriteCount': _asInt(
            raw['favorites_count'] ?? raw['favoriteCount'],
          ) ==
          0
          ? 1
          : _asInt(raw['favorites_count'] ?? raw['favoriteCount']),
      // Web feed fields for re-display without remapping:
      'content': (raw['content'] ?? raw['text'] ?? raw['description'] ?? '')
          .toString(),
      'photos': imagePaths,
      'created_at': created,
      'user_id': uid is int ? uid : int.tryParse('$uid'),
      'author_name': (raw['author_name'] ??
              raw['display_name'] ??
              raw['username'] ??
              raw['authorName'])
          ?.toString(),
    };
  }

  /// Снимок объявления, совместимый с Android `ShopListing.toJson` + Web fields.
  static Map<String, dynamic> snapshotFromApiListing(Map<String, dynamic> raw) {
    final photos = raw['photos'] ?? raw['imagePaths'];
    final imagePaths = <String>[];
    if (photos is List) {
      for (final e in photos) {
        final s = '$e'.trim();
        if (s.isNotEmpty) imagePaths.add(s);
      }
    }
    final owner = raw['owner_user_id'] ?? raw['user_id'] ?? raw['ownerUserId'];
    final created = (raw['created_at'] ??
            raw['createdAt'] ??
            raw['createdAtIso'] ??
            '')
        .toString();
    final kind = (raw['kind'] ?? 'sale').toString();
    final category = (raw['category'] ?? 'part').toString();
    final price =
        (raw['price_label'] ?? raw['priceLabel'] ?? raw['price'] ?? '')
            .toString();
    return {
      'id': '${raw['id'] ?? ''}',
      'createdAtIso': created.isNotEmpty
          ? created
          : DateTime.now().toUtc().toIso8601String(),
      'title': (raw['title'] ?? raw['name'] ?? 'Объявление').toString(),
      'description': (raw['description'] ?? '').toString(),
      'priceLabel': price,
      'kind': kind,
      'category': category,
      'imagePaths': imagePaths,
      'likeCount': _asInt(raw['like_count'] ?? raw['likeCount']),
      'commentCount': _asInt(raw['comment_count'] ?? raw['commentCount']),
      'isLiked': raw['is_liked'] == true || raw['isLiked'] == true,
      'favoriteCount': () {
        final n = _asInt(raw['favorite_count'] ?? raw['favoriteCount']);
        return n == 0 ? 1 : n;
      }(),
      'isFavorite': true,
      'ownerUserId': owner is int ? owner : int.tryParse('$owner'),
      'ownerName': (raw['owner_name'] ?? raw['ownerName'])?.toString(),
      'ownerAvatarUrl':
          (raw['owner_avatar'] ?? raw['ownerAvatarUrl'])?.toString(),
      'feedPostId': (raw['feed_post_id'] ?? raw['feedPostId'])?.toString(),
      // Web shop fields:
      'photos': imagePaths,
      'price_label': price,
      'created_at': created,
      'owner_user_id': owner is int ? owner : int.tryParse('$owner'),
      'user_id': owner is int ? owner : int.tryParse('$owner'),
    };
  }

  static Map<String, dynamic>? _parseMap(String s) {
    try {
      final decoded = jsonDecode(s);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  static String _idOf(Map<String, dynamic> m) => '${m['id'] ?? ''}'.trim();

  static DateTime _createdOf(Map<String, dynamic> m) {
    final raw = (m['createdAtIso'] ?? m['created_at'] ?? m['createdAt'] ?? '')
        .toString();
    return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  static Future<List<Map<String, dynamic>>> loadFavoritePosts(
    int? userId,
  ) async {
    final uid = _normalizeUserId(userId);
    if (uid == null) return const [];
    final sp = await SharedPreferences.getInstance();
    await _migrateLegacyIfNeeded(sp, uid);
    final raw = sp.getStringList(postsKey(uid)) ?? const <String>[];
    final out = <Map<String, dynamic>>[];
    for (final s in raw) {
      final m = _parseMap(s);
      if (m == null || _idOf(m).isEmpty) continue;
      m['isFavorite'] = true;
      out.add(m);
    }
    out.sort((a, b) => _createdOf(b).compareTo(_createdOf(a)));
    return out;
  }

  static Future<List<Map<String, dynamic>>> loadFavoriteListings(
    int? userId,
  ) async {
    final uid = _normalizeUserId(userId);
    if (uid == null) return const [];
    final sp = await SharedPreferences.getInstance();
    await _migrateLegacyIfNeeded(sp, uid);
    final raw = sp.getStringList(listingsKey(uid)) ?? const <String>[];
    final out = <Map<String, dynamic>>[];
    for (final s in raw) {
      final m = _parseMap(s);
      if (m == null || _idOf(m).isEmpty) continue;
      m['isFavorite'] = true;
      out.add(m);
    }
    out.sort((a, b) => _createdOf(b).compareTo(_createdOf(a)));
    return out;
  }

  static Future<Set<String>> favoritePostIds(int? userId) async {
    final items = await loadFavoritePosts(userId);
    return {for (final e in items) _idOf(e)};
  }

  static Future<Set<String>> favoriteListingIds(int? userId) async {
    final items = await loadFavoriteListings(userId);
    return {for (final e in items) _idOf(e)};
  }

  static Future<void> setPostFavorite(
    int? userId,
    Map<String, dynamic> post,
    bool favorite,
  ) async {
    final uid = _normalizeUserId(userId);
    if (uid == null) return;
    final snap = snapshotFromApiPost(post);
    final id = _idOf(snap);
    if (id.isEmpty) return;
    final sp = await SharedPreferences.getInstance();
    await _migrateLegacyIfNeeded(sp, uid);
    final current = await loadFavoritePosts(uid);
    final without = current.where((p) => _idOf(p) != id).toList();
    final next = favorite ? [snap, ...without] : without;
    await sp.setStringList(
      postsKey(uid),
      next.map(jsonEncode).toList(),
    );
  }

  static Future<void> setListingFavorite(
    int? userId,
    Map<String, dynamic> listing,
    bool favorite,
  ) async {
    final uid = _normalizeUserId(userId);
    if (uid == null) return;
    final snap = snapshotFromApiListing(listing);
    final id = _idOf(snap);
    if (id.isEmpty) return;
    final sp = await SharedPreferences.getInstance();
    await _migrateLegacyIfNeeded(sp, uid);
    final current = await loadFavoriteListings(uid);
    final without = current.where((p) => _idOf(p) != id).toList();
    final next = favorite ? [snap, ...without] : without;
    await sp.setStringList(
      listingsKey(uid),
      next.map(jsonEncode).toList(),
    );
  }

  static Future<List<Map<String, dynamic>>> applyPostFavoriteFlags(
    int? userId,
    List<Map<String, dynamic>> posts,
  ) async {
    final ids = await favoritePostIds(userId);
    return [
      for (final p in posts)
        {...p, 'isFavorite': ids.contains('${p['id'] ?? ''}')},
    ];
  }

  static Future<List<Map<String, dynamic>>> applyListingFavoriteFlags(
    int? userId,
    List<Map<String, dynamic>> listings,
  ) async {
    final ids = await favoriteListingIds(userId);
    return [
      for (final p in listings)
        {...p, 'isFavorite': ids.contains('${p['id'] ?? ''}')},
    ];
  }
}
