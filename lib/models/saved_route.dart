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
    /// true — библиотека «Маршруты» (GPX / явное сохранение).
    /// false — только «История поездок».
    this.isLibraryRoute = true,
  });

  final int id;
  final String title;
  final double distanceKm;
  final RouteDifficulty difficulty;
  final String notes;
  final List<GeoPoint> track;
  final List<int> trackTimesMs;
  final int createdMs;
  final bool isLibraryRoute;

  SavedRoute copyWith({
    int? id,
    String? title,
    double? distanceKm,
    RouteDifficulty? difficulty,
    String? notes,
    List<GeoPoint>? track,
    List<int>? trackTimesMs,
    int? createdMs,
    bool? isLibraryRoute,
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
      isLibraryRoute: isLibraryRoute ?? this.isLibraryRoute,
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
        'isLibraryRoute': isLibraryRoute,
      };

  /// Старые записи без флага: поездки трекера/телефона — не в «Маршруты».
  static bool inferLibraryRoute({
    required String title,
    required String notes,
    bool? explicit,
  }) {
    if (explicit != null) return explicit;
    final n = notes.trim().toLowerCase();
    if (n.startsWith('telemetry:') || n.startsWith('phone:')) return false;
    final t = title.trim().toLowerCase();
    if (t.startsWith('поездка')) return false;
    return true;
  }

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
    final title = (json['title'] ?? 'Маршрут').toString();
    final notes = (json['notes'] ?? '').toString();
    final explicit = json.containsKey('isLibraryRoute')
        ? json['isLibraryRoute'] == true
        : null;
    return SavedRoute(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: title,
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
      difficulty: RouteDifficulty.fromString(json['difficulty']?.toString()),
      notes: notes,
      track: points,
      trackTimesMs: times,
      createdMs: (json['createdMs'] as num?)?.toInt() ?? 0,
      isLibraryRoute: inferLibraryRoute(
        title: title,
        notes: notes,
        explicit: explicit,
      ),
    );
  }
}
