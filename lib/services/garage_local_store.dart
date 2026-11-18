import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/garage_post.dart';
import '../models/local_comment.dart';

class GarageLocalStore {
  static const String _postsKey = 'my_garage_posts_v1';
  static String _commentsKeyV1(String postId) => 'my_garage_comments_v1_$postId';
  static String _commentsKeyV2(String postId) => 'my_garage_comments_v2_$postId';

  static Future<List<GaragePost>> loadPosts() async {
    final sp = await SharedPreferences.getInstance();
    final list = sp.getStringList(_postsKey) ?? const <String>[];
    final out = <GaragePost>[];
    for (final s in list) {
      try {
        out.add(GaragePost.fromJsonString(s));
      } catch (_) {}
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  static Future<void> savePosts(List<GaragePost> posts) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList(_postsKey, posts.map((e) => e.toJsonString()).toList());
  }

  static Future<void> addPost(GaragePost post) async {
    final posts = await loadPosts();
    await savePosts([post, ...posts]);
  }

  static Future<void> toggleLike(String postId) async {
    final posts = await loadPosts();
    final updated = posts.map((p) {
      if (p.id != postId) return p;
      final nextLiked = !p.isLiked;
      final nextCount = (p.likeCount + (nextLiked ? 1 : -1)).clamp(0, 1 << 30);
      return p.copyWith(isLiked: nextLiked, likeCount: nextCount);
    }).toList();
    await savePosts(updated);
  }

  static Future<void> updatePostDescription(String postId, String description) async {
    final posts = await loadPosts();
    final updated = posts.map((p) => p.id == postId ? p.copyWith(description: description) : p).toList();
    await savePosts(updated);
  }

  /// Полное обновление поста (текст/фото), сохраняет лайки и счётчик комментариев.
  static Future<void> updatePost(GaragePost next) async {
    final posts = await loadPosts();
    final idx = posts.indexWhere((p) => p.id == next.id);
    if (idx < 0) return;
    final old = posts[idx];
    final merged = next.copyWith(
      likeCount: old.likeCount,
      isLiked: old.isLiked,
      commentCount: old.commentCount,
      createdAtIso: old.createdAtIso,
    );
    final updated = [...posts]..[idx] = merged;
    await savePosts(updated);
  }

  static Future<List<LocalComment>> loadComments(String postId) async {
    final sp = await SharedPreferences.getInstance();
    final k2 = _commentsKeyV2(postId);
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

    final legacy = sp.getStringList(_commentsKeyV1(postId)) ?? const <String>[];
    if (legacy.isEmpty) return [];

    final migrated = <LocalComment>[];
    for (var i = 0; i < legacy.length; i++) {
      final line = legacy[i].trim();
      if (line.isEmpty) continue;
      migrated.add(
        LocalComment(
          id: '${DateTime.now().microsecondsSinceEpoch}_m$i',
          text: line,
          authorName: 'Пользователь',
          parentId: null,
          createdAtIso: DateTime.now().toUtc().toIso8601String(),
        ),
      );
    }
    await sp.setStringList(k2, migrated.map((e) => e.toJsonString()).toList());
    await sp.remove(_commentsKeyV1(postId));
    return migrated;
  }

  static Future<void> addComment(
    String postId,
    String text, {
    String? parentId,
    required String authorName,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final sp = await SharedPreferences.getInstance();
    final key = _commentsKeyV2(postId);
    final existing = sp.getStringList(key) ?? const <String>[];
    final c = LocalComment.create(text: trimmed, authorName: authorName, parentId: parentId);
    final next = [...existing, c.toJsonString()];
    await sp.setStringList(key, next);

    final posts = await loadPosts();
    final updated = posts.map((p) {
      if (p.id != postId) return p;
      return p.copyWith(commentCount: (p.commentCount + 1).clamp(0, 1 << 30));
    }).toList();
    await savePosts(updated);
  }

  static Future<void> deletePost(String postId) async {
    final posts = await loadPosts();
    final victim = posts.firstWhere((p) => p.id == postId, orElse: () => const GaragePost(id: '', createdAtIso: '', description: '', imagePaths: []));
    final remaining = posts.where((p) => p.id != postId).toList();
    await savePosts(remaining);

    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_commentsKeyV1(postId));
      await sp.remove(_commentsKeyV2(postId));
    } catch (_) {}

    // best-effort: удалить файлы изображений, если это локальные пути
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

