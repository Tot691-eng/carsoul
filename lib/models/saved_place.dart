import 'package:flutter/material.dart';

/// Пользовательское место на карте (дом, работа и т.д.). Хранится на устройстве.
class SavedPlace {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  /// Иконка: home, work, cottage, star, favorite, car, other
  final String iconId;

  SavedPlace({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.iconId = 'other',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'icon_id': iconId,
      };

  factory SavedPlace.fromJson(Map<String, dynamic> json) => SavedPlace(
        id: json['id'] as String,
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        iconId: json['icon_id'] as String? ?? 'other',
      );
}

/// Доступные иконки для пользовательских мест
class SavedPlaceIcons {
  static const String home = 'home';
  static const String work = 'work';
  static const String cottage = 'cottage';
  static const String star = 'star';
  static const String favorite = 'favorite';
  static const String car = 'car';
  static const String other = 'other';

  static const List<Map<String, String>> list = [
    {'id': home, 'label': 'Дом'},
    {'id': work, 'label': 'Работа'},
    {'id': cottage, 'label': 'Дача'},
    {'id': star, 'label': 'Избранное'},
    {'id': favorite, 'label': 'Любимое'},
    {'id': car, 'label': 'Авто'},
    {'id': other, 'label': 'Другое'},
  ];

  /// Иконка Flutter по id для списка и пикера
  static IconData iconData(String iconId) {
    switch (iconId) {
      case home:
        return Icons.home;
      case work:
        return Icons.work;
      case cottage:
        return Icons.cottage_outlined;
      case star:
        return Icons.star;
      case favorite:
        return Icons.favorite;
      case car:
        return Icons.directions_car;
      default:
        return Icons.place;
    }
  }
}
