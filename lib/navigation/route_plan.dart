// DTO маршрутизации — зеркало Backend RoutePlanOut / RouteRequestIn.
// Источник контракта: car_soul_backend/.../schemas/route_models.py

class RouteLatLon {
  const RouteLatLon({required this.lat, required this.lon});

  final double lat;
  final double lon;

  Map<String, dynamic> toJson() => {'lat': lat, 'lon': lon};

  factory RouteLatLon.fromJson(Map<String, dynamic> json) {
    return RouteLatLon(
      lat: (json['lat'] as num).toDouble(),
      lon: (json['lon'] as num).toDouble(),
    );
  }

  bool get isValid =>
      lat.isFinite &&
      lon.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lon >= -180 &&
      lon <= 180 &&
      !(lat.abs() < 1e-6 && lon.abs() < 1e-6);
}

class RouteManeuverDto {
  const RouteManeuverDto({
    required this.instruction,
    required this.distanceM,
    this.beginIndex = 0,
    this.durationS,
  });

  final String instruction;
  final double distanceM;
  final int beginIndex;

  /// Длительность манёвра (сек).
  final double? durationS;

  factory RouteManeuverDto.fromJson(Map<String, dynamic> json) {
    return RouteManeuverDto(
      instruction: '${json['instruction'] ?? ''}',
      distanceM: (json['distance_m'] as num?)?.toDouble() ?? 0,
      beginIndex: (json['begin_index'] as num?)?.toInt() ?? 0,
      durationS: (json['duration_s'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'instruction': instruction,
        'distance_m': distanceM,
        'begin_index': beginIndex,
        if (durationS != null) 'duration_s': durationS,
      };
}

/// Сегмент маршрута с уровнем пробок от провайдера.
class RouteTrafficSegmentDto {
  const RouteTrafficSegmentDto({
    required this.geometry,
    this.level = 'unknown',
    this.dataKind = 'unknown',
    this.providerColor,
    this.lengthM,
  });

  final List<RouteLatLon> geometry;
  final String level;
  final String dataKind;
  final String? providerColor;
  final double? lengthM;

  bool get hasProviderLevel =>
      dataKind == 'provider_traffic_level' ||
      dataKind == 'provider_measured';

  factory RouteTrafficSegmentDto.fromJson(Map<String, dynamic> json) {
    final raw = json['geometry'];
    final geometry = <RouteLatLon>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          geometry.add(RouteLatLon.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return RouteTrafficSegmentDto(
      geometry: geometry,
      level: '${json['level'] ?? 'unknown'}',
      dataKind: '${json['data_kind'] ?? 'unknown'}',
      providerColor: json['provider_color']?.toString(),
      lengthM: (json['length_m'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'geometry': [for (final p in geometry) p.toJson()],
        'level': level,
        'data_kind': dataKind,
        if (providerColor != null) 'provider_color': providerColor,
        if (lengthM != null) 'length_m': lengthM,
      };
}

class RoutePlan {
  const RoutePlan({
    required this.profile,
    required this.geometry,
    required this.distanceM,
    required this.durationS,
    this.durationWithTrafficS,
    this.maneuvers = const [],
    this.trafficSegments = const [],
    this.provider = 'none',
    this.trafficConfidence = 'NO_DATA',
    this.matchedSegmentCount = 0,
    this.score,
    this.explanation,
    this.extra = const {},
  });

  final String profile;
  final List<RouteLatLon> geometry;
  final double distanceM;
  final double durationS;
  final double? durationWithTrafficS;
  final List<RouteManeuverDto> maneuvers;
  final List<RouteTrafficSegmentDto> trafficSegments;
  final String provider;
  final String trafficConfidence;
  final int matchedSegmentCount;
  final double? score;
  final String? explanation;
  final Map<String, dynamic> extra;

  /// ETA для UI: с пробками, если Backend отдал, иначе базовое.
  double get etaSeconds => durationWithTrafficS ?? durationS;

  String? get trafficMode {
    final v = extra['traffic_mode'];
    return v is String ? v : null;
  }

  String? get etaSource {
    final v = extra['eta_source'];
    return v is String ? v : null;
  }

  String? get dataTimestamp {
    final v = extra['data_timestamp'] ?? extra['served_at'];
    return v?.toString();
  }

  bool get hasUsableGeometry => geometry.length >= 2;

  bool get hasProviderTrafficColors =>
      trafficSegments.any((s) => s.hasProviderLevel && s.geometry.length >= 2);

  factory RoutePlan.fromJson(Map<String, dynamic> json) {
    final rawGeom = json['geometry'];
    final geometry = <RouteLatLon>[];
    if (rawGeom is List) {
      for (final item in rawGeom) {
        if (item is Map) {
          geometry.add(
            RouteLatLon.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final rawMan = json['maneuvers'];
    final maneuvers = <RouteManeuverDto>[];
    if (rawMan is List) {
      for (final item in rawMan) {
        if (item is Map) {
          maneuvers.add(
            RouteManeuverDto.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final rawSeg = json['traffic_segments'];
    final trafficSegments = <RouteTrafficSegmentDto>[];
    if (rawSeg is List) {
      for (final item in rawSeg) {
        if (item is Map) {
          trafficSegments.add(
            RouteTrafficSegmentDto.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final extraRaw = json['extra'];
    return RoutePlan(
      profile: '${json['profile'] ?? 'car'}',
      geometry: geometry,
      distanceM: (json['distance_m'] as num?)?.toDouble() ?? 0,
      durationS: (json['duration_s'] as num?)?.toDouble() ?? 0,
      durationWithTrafficS:
          (json['duration_with_traffic_s'] as num?)?.toDouble(),
      maneuvers: maneuvers,
      trafficSegments: trafficSegments,
      provider: '${json['provider'] ?? 'none'}',
      trafficConfidence: '${json['traffic_confidence'] ?? 'NO_DATA'}',
      matchedSegmentCount: (json['matched_segment_count'] as num?)?.toInt() ?? 0,
      score: (json['score'] as num?)?.toDouble(),
      explanation: json['explanation']?.toString(),
      extra: extraRaw is Map
          ? Map<String, dynamic>.from(extraRaw)
          : const <String, dynamic>{},
    );
  }

  Map<String, dynamic> toJson() => {
        'profile': profile,
        'geometry': [for (final p in geometry) p.toJson()],
        'distance_m': distanceM,
        'duration_s': durationS,
        if (durationWithTrafficS != null)
          'duration_with_traffic_s': durationWithTrafficS,
        'maneuvers': [for (final m in maneuvers) m.toJson()],
        'traffic_segments': [for (final s in trafficSegments) s.toJson()],
        'provider': provider,
        'traffic_confidence': trafficConfidence,
        'matched_segment_count': matchedSegmentCount,
        if (score != null) 'score': score,
        if (explanation != null) 'explanation': explanation,
        'extra': extra,
      };
}

class RouteRequest {
  const RouteRequest({
    required this.waypoints,
    this.profile = 'car',
    this.alternatives = true,
    this.language = 'ru-RU',
  });

  final List<RouteLatLon> waypoints;
  final String profile;
  final bool alternatives;
  final String language;

  Map<String, dynamic> toJson() => {
        'profile': profile,
        'waypoints': [for (final w in waypoints) w.toJson()],
        'alternatives': alternatives,
        'language': language,
      };
}

class RoutePlansResponse {
  const RoutePlansResponse({
    required this.routes,
    this.failure,
  });

  final List<RoutePlan> routes;
  final String? failure;

  factory RoutePlansResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['routes'];
    final routes = <RoutePlan>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final plan = RoutePlan.fromJson(Map<String, dynamic>.from(item));
          if (plan.hasUsableGeometry) routes.add(plan);
        }
      }
    }
    return RoutePlansResponse(
      routes: routes,
      failure: json['failure']?.toString(),
    );
  }
}
