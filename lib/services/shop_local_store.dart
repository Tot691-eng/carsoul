import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/shop_listing.dart';
import '../models/local_comment.dart';

class ShopLocalStore {
  static const String _listingsKey = 'my_garage_shop_v1';
  static String _commentsKeyV1(String id) => 'my_garage_shop_comments_v1_$id';
  static String _commentsKeyV2(String id) => 'my_garage_shop_comments_v2_$id';

  static List<ShopListing> _decodeListings(List<String> raw) {
    final out = <ShopListing>[];
    for (final s in raw) {
      try {
        out.add(ShopListing.fromJsonString(s));
      } catch (_) {}
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  static Future<List<ShopListing>> loadListings() async {
    final sp = await SharedPreferences.getInstance();
    final list = sp.getStringList(_listingsKey) ?? const <String>[];
    return _decodeListings(list);
  }

  static Future<void> saveListings(List<ShopListing> items) async {
    final sp = await SharedPreferences.getInstance();
    final existing = _decodeListings(sp.getStringList(_listingsKey) ?? const <String>[]);
    final existingById = {for (final item in existing) item.id: item};
    final merged = items.map((item) {
      final prev = existingById[item.id];
      if (prev == null) return item;
      return item.copyWith(
        likeCount: prev.likeCount,
        commentCount: prev.commentCount,
        isLiked: prev.isLiked,
        // isFavorite хранится в GarageFavoritesStore (по userId), не здесь.
      );
    }).toList();
    await sp.setStringList(_listingsKey, merged.map((e) => e.toJsonString()).toList());
  }

  static Future<void> addListing(ShopListing item) async {
    final items = await loadListings();
    await saveListings([item, ...items]);
  }

  static Future<List<ShopListing>> loadListingsForUser(int userId) async {
    final items = await loadListings();
    return items.where((p) => p.ownerUserId == userId).toList(growable: false);
  }

  static Future<void> toggleLike(String id) async {
    final items = await loadListings();
    final updated = items.map((p) {
      if (p.id != id) return p;
      final nextLiked = !p.isLiked;
      final nextCount = (p.likeCount + (nextLiked ? 1 : -1)).clamp(0, 1 << 30);
      return p.copyWith(isLiked: nextLiked, likeCount: nextCount);
    }).toList();
    await saveListings(updated);
  }

  static Future<void> toggleFavorite(String id) async {
    final items = await loadListings();
    final updated = items.map((p) {
      if (p.id != id) return p;
      final next = !p.isFavorite;
      final nextCount = (p.favoriteCount + (next ? 1 : -1)).clamp(0, 1 << 30);
      return p.copyWith(isFavorite: next, favoriteCount: nextCount);
    }).toList();
    await saveListings(updated);
  }

  /// Лайк/избранное для объявления, даже если его ещё нет в локальном кэше
  /// (чужой магазин / лента).
  static Future<ShopListing> toggleLikeListing(ShopListing item) async {
    final items = await loadListings();
    final idx = items.indexWhere((p) => p.id == item.id);
    final base = idx >= 0 ? items[idx] : item;
    final nextLiked = !base.isLiked;
    final next = base.copyWith(
      title: item.title,
      description: item.description,
      priceLabel: item.priceLabel,
      kind: item.kind,
      imagePaths: item.imagePaths,
      ownerUserId: item.ownerUserId ?? base.ownerUserId,
      ownerName: item.ownerName ?? base.ownerName,
      ownerAvatarUrl: item.ownerAvatarUrl ?? base.ownerAvatarUrl,
      createdAtIso: item.createdAtIso.isNotEmpty ? item.createdAtIso : base.createdAtIso,
      isLiked: nextLiked,
      likeCount: (base.likeCount + (nextLiked ? 1 : -1)).clamp(0, 1 << 30),
    );
    if (idx >= 0) {
      final updated = [...items]..[idx] = next;
      await saveListings(updated);
    } else {
      await saveListings([next, ...items]);
    }
    return next;
  }

  static Future<ShopListing> toggleFavoriteListing(ShopListing item) async {
    // Направление берём из текущего UI-состояния (уже scoped через
    // GarageFavoritesStore), а не из общего локального кэша объявлений.
    final nextFav = !item.isFavorite;
    return item.copyWith(
      isFavorite: nextFav,
      favoriteCount: (item.favoriteCount + (nextFav ? 1 : -1)).clamp(0, 1 << 30),
    );
  }

  static Future<ShopListing> mergeLocalEngagement(ShopListing item) async {
    final items = await loadListings();
    final idx = items.indexWhere((p) => p.id == item.id);
    if (idx < 0) return item;
    final local = items[idx];
    return item.copyWith(
      likeCount: local.likeCount > item.likeCount ? local.likeCount : item.likeCount,
      isLiked: local.isLiked,
      commentCount:
          local.commentCount > item.commentCount ? local.commentCount : item.commentCount,
      // Избранное — только через GarageFavoritesStore по userId.
    );
  }

  static Future<void> updateListing(ShopListing next) async {
    final items = await loadListings();
    final idx = items.indexWhere((p) => p.id == next.id);
    if (idx < 0) return;
    final old = items[idx];
    final merged = next.copyWith(
      likeCount: old.likeCount,
      isLiked: old.isLiked,
      commentCount: old.commentCount,
      createdAtIso: old.createdAtIso,
    );
    final updated = [...items]..[idx] = merged;
    await saveListings(updated);
  }

  static Future<List<LocalComment>> loadComments(String listingId) async {
    final sp = await SharedPreferences.getInstance();
    final k2 = _commentsKeyV2(listingId);
    final v2 = sp.getStringList(k2);
    if (v2 != null && v2.isNotEmpty) {
      final out = <LocalComment>[];
      for (final s in v2) {
        try {
          out.add(LocalComment.fromJsonString(s));
        } catch (_) {}
      }
      out.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return out;
    }

    final legacy = sp.getStringList(_commentsKeyV1(listingId)) ?? const <String>[];
    if (legacy.isEmpty) return [];

    final migrated = <LocalComment>[];
    for (var i = 0; i < legacy.length; i++) {
      final line = legacy[i].trim();
      if (line.isEmpty) continue;
      migrated.add(
        LocalComment(
          id: '${DateTime.now().microsecondsSinceEpoch}_s$i',
          text: line,
          authorName: 'Пользователь',
          parentId: null,
          createdAtIso: DateTime.now().toUtc().toIso8601String(),
        ),
      );
    }
    await sp.setStringList(k2, migrated.map((e) => e.toJsonString()).toList());
    await sp.remove(_commentsKeyV1(listingId));
    return migrated;
  }

  static Future<void> addComment(
    String listingId,
    String text, {
    String? parentId,
    required String authorName,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final sp = await SharedPreferences.getInstance();
    final key = _commentsKeyV2(listingId);
    final existing = sp.getStringList(key) ?? const <String>[];
    final c = LocalComment.create(text: trimmed, authorName: authorName, parentId: parentId);
    await sp.setStringList(key, [...existing, c.toJsonString()]);

    final items = await loadListings();
    final updated = items.map((p) {
      if (p.id != listingId) return p;
      return p.copyWith(commentCount: (p.commentCount + 1).clamp(0, 1 << 30));
    }).toList();
    await saveListings(updated);
  }

  static Future<void> deleteListing(String id) async {
    final items = await loadListings();
    final victim = items.firstWhere(
      (p) => p.id == id,
      orElse: () => ShopListing(
        id: '',
        createdAtIso: '',
        title: '',
        description: '',
        priceLabel: '',
        imagePaths: const [],
      ),
    );
    await saveListings(items.where((p) => p.id != id).toList());
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_commentsKeyV1(id));
      await sp.remove(_commentsKeyV2(id));
    } catch (_) {}
    if (victim.id.isNotEmpty) {
      for (final path in victim.imagePaths) {
        try {
          final f = File(path);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }
}
