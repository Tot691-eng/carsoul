import 'geo_point.dart';
import 'route_difficulty.dart';

class SavedRoute {
  SavedRoute({
    required this.id,
    required this.title,
    this.distanceKm = 0,
    this.difficulty = RouteDifficulty.medium,
    this.notes = '',
    this.track = const [],
    this.trackTimesMs = const [],
    this.createdMs = 0,
  });

  final int id;
  final String title;
  final double distanceKm;
  final RouteDifficulty difficulty;
  final String notes;
  final List<GeoPoint> track;
  final List<int> trackTimesMs;
  final int createdMs;

  SavedRoute copyWith({
    int? id,
    String? title,
    double? distanceKm,
    RouteDifficulty? difficulty,
    String? notes,
    List<GeoPoint>? track,
    List<int>? trackTimesMs,
    int? createdMs,
  }) {
    return SavedRoute(
      id: id ?? this.id,
      title: title ?? this.title,
      distanceKm: distanceKm ?? this.distanceKm,
      difficulty: difficulty ?? this.difficulty,
      notes: notes ?? this.notes,
      track: track ?? this.track,
      trackTimesMs: trackTimesMs ?? this.trackTimesMs,
      createdMs: createdMs ?? this.createdMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'distanceKm': distanceKm,
        'difficulty': difficulty.apiName,
        'notes': notes,
        'track': track.map((p) => [p.lat, p.lon]).toList(),
        'trackTimesMs': trackTimesMs,
        'createdMs': createdMs,
      };

  factory SavedRoute.fromJson(Map<String, dynamic> json) {
    final rawTrack = (json['track'] as List?) ?? const [];
    final points = <GeoPoint>[];
    for (final e in rawTrack) {
      try {
        points.add(GeoPoint.fromJson(e));
      } catch (_) {}
    }
    final timesRaw = (json['trackTimesMs'] as List?) ?? const [];
    final times = timesRaw
        .map((e) => e is int ? e : int.tryParse('$e'))
        .whereType<int>()
        .toList();
    return SavedRoute(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? 'Маршрут').toString(),
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
      difficulty: RouteDifficulty.fromString(json['difficulty']?.toString()),
      notes: (json['notes'] ?? '').toString(),
      track: points,
      trackTimesMs: times,
      createdMs: (json['createdMs'] as num?)?.toInt() ?? 0,
    );
  }
}
