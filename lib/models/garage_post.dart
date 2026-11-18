import 'dart:convert';

import 'garage_route_attachment.dart';

class GaragePost {
  final String id;
  final String createdAtIso;
  final String description;
  final List<String> imagePaths;
  final int likeCount;
  final int commentCount;
  final bool isLiked;
  final int? userId;
  /// Имя автора с сервера (для чужих постов в ленте).
  final String? authorName;
  /// URL аватара автора (если есть).
  final String? authorAvatarUrl;
  /// Пост с бэкенда (S3 URL в imagePaths).
  final bool isRemote;
  final bool isFavorite;
  final int favoriteCount;
  final GarageRouteAttachment? routeAttachment;

  const GaragePost({
    required this.id,
    required this.createdAtIso,
    required this.description,
    required this.imagePaths,
    this.likeCount = 0,
    this.commentCount = 0,
    this.isLiked = false,
    this.userId,
    this.authorName,
    this.authorAvatarUrl,
    this.isRemote = false,
    this.isFavorite = false,
    this.favoriteCount = 0,
    this.routeAttachment,
  });

  DateTime get createdAt => DateTime.tryParse(createdAtIso) ?? DateTime.now();

  bool get hasNetworkImages =>
      imagePaths.any((p) => p.startsWith('http://') || p.startsWith('https://'));

  /// Пост-объявление из магазина (автопубликация с `#объявление`).
  bool get isMarketplaceListing {
    final t = description.trimLeft().toLowerCase();
    return t.startsWith('#объявление') || t.contains('#объявление');
  }

  bool isOwnedBy(int? myUserId) {
    if (!isRemote) return true;
    if (myUserId == null || userId == null) return false;
    return userId == myUserId;
  }

  GaragePost copyWith({
    String? id,
    String? createdAtIso,
    String? description,
    List<String>? imagePaths,
    int? likeCount,
    int? commentCount,
    bool? isLiked,
    int? userId,
    String? authorName,
    String? authorAvatarUrl,
    bool? isRemote,
    bool? isFavorite,
    int? favoriteCount,
    GarageRouteAttachment? routeAttachment,
  }) {
    return GaragePost(
      id: id ?? this.id,
      createdAtIso: createdAtIso ?? this.createdAtIso,
      description: description ?? this.description,
      imagePaths: imagePaths ?? this.imagePaths,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      isLiked: isLiked ?? this.isLiked,
      userId: userId ?? this.userId,
      authorName: authorName ?? this.authorName,
      authorAvatarUrl: authorAvatarUrl ?? this.authorAvatarUrl,
      isRemote: isRemote ?? this.isRemote,
      isFavorite: isFavorite ?? this.isFavorite,
      favoriteCount: favoriteCount ?? this.favoriteCount,
      routeAttachment: routeAttachment ?? this.routeAttachment,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'createdAtIso': createdAtIso,
      'description': description,
      'imagePaths': imagePaths,
      'likeCount': likeCount,
      'commentCount': commentCount,
      'isLiked': isLiked,
      'userId': userId,
      'authorName': authorName,
      'authorAvatarUrl': authorAvatarUrl,
      'isRemote': isRemote,
      'isFavorite': isFavorite,
      'favoriteCount': favoriteCount,
    };
  }

  factory GaragePost.fromJson(Map<String, dynamic> json) {
    final raw = (json['imagePaths'] as List?) ?? const [];
    final uid = json['userId'];
    return GaragePost(
      id: (json['id'] ?? '').toString(),
      createdAtIso: (json['createdAtIso'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      imagePaths: raw.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList(),
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      commentCount: (json['commentCount'] as num?)?.toInt() ?? 0,
      isLiked: json['isLiked'] == true,
      userId: uid is int ? uid : int.tryParse('$uid'),
      authorName: json['authorName']?.toString(),
      authorAvatarUrl: json['authorAvatarUrl']?.toString(),
      isRemote: json['isRemote'] == true,
      isFavorite: json['isFavorite'] == true,
      favoriteCount: (json['favoriteCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// Ответ `GET/POST /api/v1/social/posts`.
  factory GaragePost.fromApi(Map<String, dynamic> json) {
    final photos = (json['photos'] as List?) ?? const [];
    final createdRaw = json['created_at'];
    String createdAtIso;
    if (createdRaw is String && createdRaw.isNotEmpty) {
      createdAtIso = createdRaw;
    } else {
      createdAtIso = DateTime.now().toUtc().toIso8601String();
    }
    final uid = json['user_id'];
    final loc = json['location'];
    final route = loc is Map
        ? GarageRouteAttachment.parseFromLocation(loc)
        : null;
    return GaragePost(
      id: (json['id'] ?? '').toString(),
      createdAtIso: createdAtIso,
      description: (json['content'] ?? '').toString(),
      imagePaths: photos.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList(),
      likeCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      commentCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      isLiked: json['is_liked'] == true,
      userId: uid is int ? uid : int.tryParse('$uid'),
      authorName: json['author_name']?.toString(),
      authorAvatarUrl: json['author_avatar']?.toString(),
      isRemote: true,
      isFavorite: json['is_favorite'] == true || json['isFavorite'] == true,
      favoriteCount: (json['favorites_count'] as num?)?.toInt() ??
          (json['favoriteCount'] as num?)?.toInt() ??
          0,
      routeAttachment: route,
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory GaragePost.fromJsonString(String s) =>
      GaragePost.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
}
