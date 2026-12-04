import 'package:flutter/material.dart';

import '../api_client.dart';

/// Точка слоя сообщества (поля с `/community-map/points`).
class CommunityMapPoint {
  const CommunityMapPoint({
    required this.id,
    required this.category,
    required this.title,
    required this.lat,
    required this.lon,
    this.yesCount = 0,
    this.noCount = 0,
    this.trustLevel = 'yellow',
    this.userVote,
  });

  final int id;
  final String category;
  final String title;
  final double lat;
  final double lon;
  final int yesCount;
  final int noCount;

  /// `yellow` | `red` — как Android.
  final String trustLevel;
  final String? userVote;

  bool get isRed => trustLevel == 'red';

  String get displayTitle {
    final t = title.trim();
    if (t.isNotEmpty) return t;
    return CommunityMapCategories.labelFor(category);
  }

  static CommunityMapPoint? tryParse(Map<String, dynamic> raw) {
    final (lat, lon) = ApiClient.parseLatLon(raw);
    if (lat == null || lon == null) return null;
    final rawId = raw['id'] ?? raw['point_id'];
    final id = rawId is num
        ? rawId.toInt()
        : int.tryParse('${rawId ?? ''}');
    if (id == null) return null;
    final category = (raw['category'] ?? raw['type'] ?? 'custom')
        .toString()
        .trim();
    final title = (raw['title'] ?? raw['name'] ?? raw['label'] ?? '')
        .toString()
        .trim();
    var trust = (raw['trust_level'] ?? 'yellow').toString().trim();
    if (trust.isEmpty || trust == 'null') trust = 'yellow';
    return CommunityMapPoint(
      id: id,
      category: category.isEmpty ? CommunityMapCategories.custom : category,
      title: title.isEmpty
          ? CommunityMapCategories.labelFor(
              category.isEmpty ? CommunityMapCategories.custom : category,
            )
          : title,
      lat: lat,
      lon: lon,
      yesCount: (raw['yes_count'] as num?)?.toInt() ?? 0,
      noCount: (raw['no_count'] as num?)?.toInt() ?? 0,
      trustLevel: trust,
      userVote: raw['user_vote']?.toString(),
    );
  }
}

/// Категории общих меток — паритет Android `CommunityMapCategories`.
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

  static Set<String> get allIds => {
        for (final e in list) e['id']!,
      };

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

  /// Как Android: точка видна, если category в enabled; пустой set = скрыть все.
  static List<CommunityMapPoint> filter(
    List<CommunityMapPoint> points,
    Set<String> enabled,
  ) {
    if (enabled.isEmpty) return const [];
    return [
      for (final p in points)
        if (enabled.contains(p.category)) p,
    ];
  }
}
