import 'package:flutter/material.dart';

/// Общая метка на карте (все пользователи).
class CommunityMapPoint {
  final int id;
  final String category;
  final String? title;
  final double latitude;
  final double longitude;
  final int yesCount;
  final int noCount;
  final String trustLevel; // yellow | red
  final String? userVote; // yes | no

  const CommunityMapPoint({
    required this.id,
    required this.category,
    this.title,
    required this.latitude,
    required this.longitude,
    required this.yesCount,
    required this.noCount,
    required this.trustLevel,
    this.userVote,
  });

  factory CommunityMapPoint.fromJson(Map<String, dynamic> json) {
    final rawTrust = json['trust_level'];
    var trust = (rawTrust ?? 'yellow').toString();
    if (trust.isEmpty || trust == 'null') trust = 'yellow';
    return CommunityMapPoint(
      id: (json['id'] as num).toInt(),
      category: (json['category'] ?? '').toString(),
      title: json['title']?.toString(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      yesCount: (json['yes_count'] as num?)?.toInt() ?? 0,
      noCount: (json['no_count'] as num?)?.toInt() ?? 0,
      trustLevel: trust,
      userVote: json['user_vote']?.toString(),
    );
  }

  String get displayTitle {
    final t = title?.trim();
    if (t != null && t.isNotEmpty) return t;
    return CommunityMapCategories.labelFor(category);
  }

  bool get isRed => trustLevel == 'red';
}

/// Категории общих меток (синхрон с бэкендом).
class CommunityMapCategories {
  static const String pothole = 'pothole';
  static const String dpsPost = 'dps_post';
  static const String mobileCamera = 'mobile_camera';
  static const String roadWork = 'road_work';
  static const String landmark = 'landmark';
  static const String accident = 'accident';
  static const String trafficJam = 'traffic_jam';
  static const String hazard = 'hazard';
  static const String ice = 'ice';
  static const String flooding = 'flooding';
  static const String animal = 'animal';
  static const String cheapFuel = 'cheap_fuel';
  static const String parking = 'parking';
  static const String custom = 'custom';

  static const List<Map<String, String>> list = [
    {'id': pothole, 'label': 'Яма'},
    {'id': dpsPost, 'label': 'Пост ДПС'},
    {'id': mobileCamera, 'label': 'Мобильная камера'},
    {'id': roadWork, 'label': 'Ремонт дороги'},
    {'id': landmark, 'label': 'Достопримечательность'},
    {'id': accident, 'label': 'ДТП / авария'},
    {'id': trafficJam, 'label': 'Пробка'},
    {'id': hazard, 'label': 'Опасный участок'},
    {'id': ice, 'label': 'Гололёд'},
    {'id': flooding, 'label': 'Затопление'},
    {'id': animal, 'label': 'Животные на дороге'},
    {'id': cheapFuel, 'label': 'Выгодная заправка'},
    {'id': parking, 'label': 'Парковка'},
    {'id': custom, 'label': 'Другое'},
  ];

  static String labelFor(String id) {
    for (final e in list) {
      if (e['id'] == id) return e['label'] ?? id;
    }
    return id;
  }

  static IconData iconFor(String id) {
    switch (id) {
      case pothole:
        return Icons.construction;
      case dpsPost:
        return Icons.local_police;
      case mobileCamera:
        return Icons.videocam;
      case roadWork:
        return Icons.traffic;
      case landmark:
        return Icons.account_balance;
      case accident:
        return Icons.car_crash;
      case trafficJam:
        return Icons.traffic_outlined;
      case hazard:
        return Icons.warning_amber;
      case ice:
        return Icons.ac_unit;
      case flooding:
        return Icons.water;
      case animal:
        return Icons.pets;
      case cheapFuel:
        return Icons.local_gas_station;
      case parking:
        return Icons.local_parking;
      default:
        return Icons.place;
    }
  }
}
