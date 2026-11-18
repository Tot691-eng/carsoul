import 'dart:convert';

/// Локальное объявление «как на Авито» (запчасти и не только).
class ShopListing {
  static const String kindSale = 'sale';
  static const String kindWanted = 'wanted';

  /// Устарело: раньше «услуга» была типом. Теперь это [categoryService].
  static const String kindService = 'service';

  static const String categoryPart = 'part';
  static const String categoryAccessory = 'accessory';
  static const String categoryCar = 'car';
  static const String categoryService = 'service';

  final String id;
  final String createdAtIso;
  final String title;
  final String description;
  /// Произвольная строка цены: "15 000 руб.", "Договорная", "Бесплатно".
  final String priceLabel;
  /// `sale` | `wanted`
  final String kind;
  /// `part` | `accessory` | `car` | `service`
  final String category;
  final List<String> imagePaths;
  final int likeCount;
  final int commentCount;
  final bool isLiked;
  final int favoriteCount;
  final bool isFavorite;
  final int? ownerUserId;
  final String? ownerName;
  final String? ownerAvatarUrl;
  final String? feedPostId;

  const ShopListing({
    required this.id,
    required this.createdAtIso,
    required this.title,
    required this.description,
    required this.priceLabel,
    this.kind = kindSale,
    this.category = categoryPart,
    required this.imagePaths,
    this.likeCount = 0,
    this.commentCount = 0,
    this.isLiked = false,
    this.favoriteCount = 0,
    this.isFavorite = false,
    this.ownerUserId,
    this.ownerName,
    this.ownerAvatarUrl,
    this.feedPostId,
  });

  DateTime get createdAt => DateTime.tryParse(createdAtIso) ?? DateTime.now();

  static String kindTitleRu(String k) {
    switch (k) {
      case kindWanted:
        return 'Куплю';
      case kindSale:
      default:
        return 'Продаю';
    }
  }

  static String categoryTitleRu(String c) {
    switch (c) {
      case categoryAccessory:
        return 'Аксессуар';
      case categoryCar:
        return 'Автомобиль';
      case categoryService:
        return 'Услуга';
      case categoryPart:
      default:
        return 'Запчасть';
    }
  }

  /// Нормализация старых объявлений, где kind=service.
  static ({String kind, String category}) normalizeKindCategory({
    required String rawKind,
    String? rawCategory,
  }) {
    final k = rawKind.trim().toLowerCase();
    final c = (rawCategory ?? '').trim().toLowerCase();
    if (k == kindService || c == categoryService && k != kindWanted) {
      return (
        kind: k == kindWanted ? kindWanted : kindSale,
        category: categoryService,
      );
    }
    final kind = (k == kindWanted) ? kindWanted : kindSale;
    const cats = {
      categoryPart,
      categoryAccessory,
      categoryCar,
      categoryService,
    };
    final category = cats.contains(c) ? c : categoryPart;
    return (kind: kind, category: category);
  }

  ShopListing copyWith({
    String? id,
    String? createdAtIso,
    String? title,
    String? description,
    String? priceLabel,
    String? kind,
    String? category,
    List<String>? imagePaths,
    int? likeCount,
    int? commentCount,
    bool? isLiked,
    int? favoriteCount,
    bool? isFavorite,
    int? ownerUserId,
    String? ownerName,
    String? ownerAvatarUrl,
    String? feedPostId,
  }) {
    return ShopListing(
      id: id ?? this.id,
      createdAtIso: createdAtIso ?? this.createdAtIso,
      title: title ?? this.title,
      description: description ?? this.description,
      priceLabel: priceLabel ?? this.priceLabel,
      kind: kind ?? this.kind,
      category: category ?? this.category,
      imagePaths: imagePaths ?? this.imagePaths,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      isLiked: isLiked ?? this.isLiked,
      favoriteCount: favoriteCount ?? this.favoriteCount,
      isFavorite: isFavorite ?? this.isFavorite,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      ownerName: ownerName ?? this.ownerName,
      ownerAvatarUrl: ownerAvatarUrl ?? this.ownerAvatarUrl,
      feedPostId: feedPostId ?? this.feedPostId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAtIso': createdAtIso,
        'title': title,
        'description': description,
        'priceLabel': priceLabel,
        'kind': kind,
        'category': category,
        'imagePaths': imagePaths,
        'likeCount': likeCount,
        'commentCount': commentCount,
        'isLiked': isLiked,
        'favoriteCount': favoriteCount,
        'isFavorite': isFavorite,
        'ownerUserId': ownerUserId,
        'ownerName': ownerName,
        'ownerAvatarUrl': ownerAvatarUrl,
        'feedPostId': feedPostId,
      };

  factory ShopListing.fromJson(Map<String, dynamic> json) {
    final raw = (json['imagePaths'] as List?) ?? const [];
    final norm = normalizeKindCategory(
      rawKind: (json['kind'] ?? kindSale).toString(),
      rawCategory: json['category']?.toString(),
    );
    return ShopListing(
      id: (json['id'] ?? '').toString(),
      createdAtIso: (json['createdAtIso'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      priceLabel: (json['priceLabel'] ?? '').toString(),
      kind: norm.kind,
      category: norm.category,
      imagePaths: raw.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList(),
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      commentCount: (json['commentCount'] as num?)?.toInt() ?? 0,
      isLiked: json['isLiked'] == true,
      favoriteCount: (json['favoriteCount'] as num?)?.toInt() ?? 0,
      isFavorite: json['isFavorite'] == true,
      ownerUserId: (json['ownerUserId'] as num?)?.toInt() ??
          int.tryParse('${json['ownerUserId'] ?? ''}'),
      ownerName: json['ownerName']?.toString(),
      ownerAvatarUrl: json['ownerAvatarUrl']?.toString(),
      feedPostId: json['feedPostId']?.toString(),
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory ShopListing.fromJsonString(String s) =>
      ShopListing.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));

  factory ShopListing.fromApi(Map<String, dynamic> json) {
    final rawPhotos = (json['photos'] as List?) ?? json['imagePaths'] as List? ?? const [];
    final createdRaw = (json['created_at'] ?? json['createdAtIso'] ?? '').toString();
    final updatedRaw = (json['feed_post_id'] ?? json['feedPostId']);
    final norm = normalizeKindCategory(
      rawKind: (json['kind'] ?? kindSale).toString(),
      rawCategory: (json['category'] ?? '').toString(),
    );
    return ShopListing(
      id: (json['id'] ?? '').toString(),
      createdAtIso: createdRaw.isNotEmpty
          ? createdRaw
          : DateTime.now().toUtc().toIso8601String(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      priceLabel: (json['price_label'] ?? json['priceLabel'] ?? '').toString(),
      kind: norm.kind,
      category: norm.category,
      imagePaths: rawPhotos
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      likeCount: (json['likes_count'] as num?)?.toInt() ??
          (json['likeCount'] as num?)?.toInt() ??
          0,
      commentCount: (json['comments_count'] as num?)?.toInt() ??
          (json['commentCount'] as num?)?.toInt() ??
          0,
      isLiked: json['is_liked'] == true || json['isLiked'] == true,
      favoriteCount: (json['favorites_count'] as num?)?.toInt() ??
          (json['favoriteCount'] as num?)?.toInt() ??
          0,
      isFavorite: json['is_favorite'] == true || json['isFavorite'] == true,
      ownerUserId: (json['user_id'] as num?)?.toInt() ??
          (json['ownerUserId'] as num?)?.toInt() ??
          int.tryParse('${json['user_id'] ?? json['ownerUserId'] ?? ''}'),
      ownerName: json['author_name']?.toString() ?? json['ownerName']?.toString(),
      ownerAvatarUrl:
          json['author_avatar']?.toString() ?? json['ownerAvatarUrl']?.toString(),
      feedPostId: updatedRaw?.toString(),
    );
  }
}
