import '../models/garage_post.dart';
import '../models/local_comment.dart';
import 'api_service.dart';

/// Синхронизация «Мой гараж» с бэкендом (S3 + /social).
class GarageRemoteStore {
  GarageRemoteStore._();

  static bool _isNetwork(String path) =>
      path.startsWith('http://') || path.startsWith('https://');

  /// Загрузить ленту постов.
  static Future<List<GaragePost>> loadPosts(ApiService api) async {
    final raw = await api.getSocialPosts();
    return raw.map(GaragePost.fromApi).toList();
  }

  /// Загрузить фото в S3 и создать пост.
  static Future<GaragePost> publish(
    ApiService api, {
    required String description,
    required List<String> localImagePaths,
    int? carId,
  }) async {
    if (localImagePaths.isEmpty) {
      throw Exception('Добавьте хотя бы одно фото');
    }
    final urls = <String>[];
    for (final path in localImagePaths.take(5)) {
      final url = await api.uploadGarageMedia(path);
      urls.add(url);
    }
    final created = await api.createSocialPost(
      content: description.trim().isEmpty ? ' ' : description.trim(),
      photos: urls,
      carId: carId,
    );
    return GaragePost.fromApi(created);
  }

  /// Обновить пост: локальные пути загружаются, http(s) оставляются.
  static Future<GaragePost> update(
    ApiService api, {
    required String postId,
    required String description,
    required List<String> imagePaths,
    List<String> previousRemoteUrls = const [],
  }) async {
    final id = int.tryParse(postId);
    if (id == null) throw Exception('Некорректный id поста');

    final urls = <String>[];
    for (final path in imagePaths.take(5)) {
      if (_isNetwork(path)) {
        urls.add(path);
      } else {
        urls.add(await api.uploadGarageMedia(path));
      }
    }
    if (urls.isEmpty) throw Exception('Добавьте хотя бы одно фото');

    final kept = urls.toSet();
    for (final old in previousRemoteUrls) {
      if (!kept.contains(old) && _isNetwork(old)) {
        try {
          await api.deleteGarageMedia(old);
        } catch (_) {}
      }
    }

    final updated = await api.updateSocialPost(
      id,
      content: description.trim().isEmpty ? ' ' : description.trim(),
      photos: urls,
    );
    return GaragePost.fromApi(updated);
  }

  static Future<void> delete(ApiService api, String postId) async {
    final id = int.tryParse(postId);
    if (id == null) throw Exception('Некорректный id поста');
    await api.deleteSocialPost(id);
  }

  static Future<void> toggleLike(ApiService api, GaragePost post) async {
    final id = int.tryParse(post.id);
    if (id == null) throw Exception('Некорректный id поста');
    if (post.isLiked) {
      await api.unlikeSocialPost(id);
    } else {
      await api.likeSocialPost(id);
    }
  }

  static Future<List<LocalComment>> loadComments(ApiService api, String postId) async {
    final id = int.tryParse(postId);
    if (id == null) return const [];
    final raw = await api.getSocialComments(id);
    return raw.map(_commentFromApi).toList();
  }

  static Future<void> addComment(
    ApiService api,
    String postId,
    String text, {
    String? parentId,
  }) async {
    final id = int.tryParse(postId);
    if (id == null) throw Exception('Некорректный id поста');
    await api.createSocialComment(id, text.trim());
  }

  static LocalComment _commentFromApi(Map<String, dynamic> j) {
    final createdRaw = j['created_at'];
    final createdAtIso = createdRaw is String && createdRaw.isNotEmpty
        ? createdRaw
        : DateTime.now().toUtc().toIso8601String();
    return LocalComment(
      id: (j['id'] ?? '').toString(),
      text: (j['content'] ?? '').toString(),
      authorName: (j['author_name'] ?? 'Пользователь').toString(),
      parentId: null,
      createdAtIso: createdAtIso,
    );
  }
}
