import 'dart:convert';
import 'dart:math';

/// Локальный комментарий (Мой гараж / магазин) с поддержкой ответов.
class LocalComment {
  final String id;
  final String text;
  final String authorName;
  final String? parentId;
  final String createdAtIso;

  const LocalComment({
    required this.id,
    required this.text,
    required this.authorName,
    this.parentId,
    required this.createdAtIso,
  });

  DateTime get createdAt => DateTime.tryParse(createdAtIso)?.toLocal() ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'authorName': authorName,
        'parentId': parentId,
        'createdAtIso': createdAtIso,
      };

  factory LocalComment.fromJson(Map<String, dynamic> j) {
    return LocalComment(
      id: j['id']?.toString() ?? '',
      text: j['text']?.toString() ?? '',
      authorName: j['authorName']?.toString() ?? 'Пользователь',
      parentId: j['parentId']?.toString(),
      createdAtIso: j['createdAtIso']?.toString() ?? DateTime.now().toUtc().toIso8601String(),
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory LocalComment.fromJsonString(String s) {
    return LocalComment.fromJson(jsonDecode(s) as Map<String, dynamic>);
  }

  static String newId() {
    final r = Random();
    return '${DateTime.now().microsecondsSinceEpoch}_${r.nextInt(1 << 20)}';
  }

  static LocalComment create({
    required String text,
    required String authorName,
    String? parentId,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    return LocalComment(
      id: newId(),
      text: text,
      authorName: authorName.trim().isEmpty ? 'Пользователь' : authorName.trim(),
      parentId: parentId,
      createdAtIso: now,
    );
  }
}
