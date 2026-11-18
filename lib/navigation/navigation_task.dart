import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'route_plan.dart';

enum NavigationTaskPhase {
  /// Задание без координат / ещё не строили.
  waiting,

  /// Идёт запрос к Backend.
  building,

  /// Маршрут получен и готов к отрисовке.
  ready,

  /// Ошибка или нет сети / GPS.
  error,
}

/// Активное задание навигации. Не журнал поездки.
class NavigationTask {
  const NavigationTask({
    required this.title,
    required this.createdAt,
    this.points = const [],
    this.routerReady = false,
    this.phase = NavigationTaskPhase.waiting,
    this.errorMessage,
    this.destinationLat,
    this.destinationLon,
    this.destinationLabel,
    this.originLat,
    this.originLon,
    this.routes = const [],
    this.selectedRouteIndex = 0,
  });

  final String title;
  final DateTime createdAt;
  final List<({double lat, double lon})> points;

  /// Пока false — основную дорожную линию не рисуем как «готовую».
  final bool routerReady;

  final NavigationTaskPhase phase;
  final String? errorMessage;

  final double? destinationLat;
  final double? destinationLon;
  final String? destinationLabel;

  final double? originLat;
  final double? originLon;

  final List<RoutePlan> routes;
  final int selectedRouteIndex;

  RoutePlan? get selectedRoute {
    if (routes.isEmpty) return null;
    final i = selectedRouteIndex.clamp(0, routes.length - 1);
    return routes[i];
  }

  bool get hasDestination =>
      destinationLat != null &&
      destinationLon != null &&
      destinationLat!.isFinite &&
      destinationLon!.isFinite;

  NavigationTask copyWith({
    String? title,
    DateTime? createdAt,
    List<({double lat, double lon})>? points,
    bool? routerReady,
    NavigationTaskPhase? phase,
    String? errorMessage,
    bool clearError = false,
    double? destinationLat,
    double? destinationLon,
    String? destinationLabel,
    double? originLat,
    double? originLon,
    List<RoutePlan>? routes,
    int? selectedRouteIndex,
  }) {
    return NavigationTask(
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      points: points ?? this.points,
      routerReady: routerReady ?? this.routerReady,
      phase: phase ?? this.phase,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      destinationLat: destinationLat ?? this.destinationLat,
      destinationLon: destinationLon ?? this.destinationLon,
      destinationLabel: destinationLabel ?? this.destinationLabel,
      originLat: originLat ?? this.originLat,
      originLon: originLon ?? this.originLon,
      routes: routes ?? this.routes,
      selectedRouteIndex: selectedRouteIndex ?? this.selectedRouteIndex,
    );
  }

  Map<String, Object?> toJson() => {
        'title': title,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'routerReady': routerReady,
        'phase': phase.name,
        if (errorMessage != null) 'errorMessage': errorMessage,
        if (destinationLat != null) 'destinationLat': destinationLat,
        if (destinationLon != null) 'destinationLon': destinationLon,
        if (destinationLabel != null) 'destinationLabel': destinationLabel,
        if (originLat != null) 'originLat': originLat,
        if (originLon != null) 'originLon': originLon,
        'selectedRouteIndex': selectedRouteIndex,
        'points': [
          for (final p in points) {'lat': p.lat, 'lon': p.lon},
        ],
        'routes': [for (final r in routes) r.toJson()],
      };

  factory NavigationTask.fromJson(Map<String, Object?> json) {
    final raw = json['points'];
    final points = <({double lat, double lon})>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final lat = item['lat'];
          final lon = item['lon'];
          if (lat is num && lon is num) {
            points.add((lat: lat.toDouble(), lon: lon.toDouble()));
          }
        }
      }
    }
    final created =
        DateTime.tryParse('${json['createdAt']}') ?? DateTime.now().toUtc();
    final routes = <RoutePlan>[];
    final rawRoutes = json['routes'];
    if (rawRoutes is List) {
      for (final item in rawRoutes) {
        if (item is Map) {
          routes.add(RoutePlan.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final phaseName = '${json['phase'] ?? ''}';
    var phase = NavigationTaskPhase.waiting;
    for (final p in NavigationTaskPhase.values) {
      if (p.name == phaseName) {
        phase = p;
        break;
      }
    }
    // Совместимость со старыми записями без phase.
    final routerReady = json['routerReady'] == true;
    if (phaseName.isEmpty) {
      phase = routerReady && routes.isNotEmpty
          ? NavigationTaskPhase.ready
          : NavigationTaskPhase.waiting;
    }
    // building не восстанавливаем после рестарта.
    if (phase == NavigationTaskPhase.building) {
      phase = routes.isNotEmpty
          ? NavigationTaskPhase.ready
          : NavigationTaskPhase.waiting;
    }

    return NavigationTask(
      title: json['title'] is String ? json['title']! as String : '',
      createdAt: created,
      points: points,
      routerReady: routerReady && routes.isNotEmpty,
      phase: phase,
      errorMessage:
          json['errorMessage'] is String ? json['errorMessage'] as String : null,
      destinationLat: (json['destinationLat'] as num?)?.toDouble(),
      destinationLon: (json['destinationLon'] as num?)?.toDouble(),
      destinationLabel: json['destinationLabel'] is String
          ? json['destinationLabel'] as String
          : null,
      originLat: (json['originLat'] as num?)?.toDouble(),
      originLon: (json['originLon'] as num?)?.toDouble(),
      routes: routes,
      selectedRouteIndex: (json['selectedRouteIndex'] as num?)?.toInt() ?? 0,
    );
  }

  static NavigationTask waiting(String title) {
    final clean = title.trim();
    return NavigationTask(
      title: clean.isEmpty ? 'Навигация' : clean,
      createdAt: DateTime.now().toUtc(),
    );
  }

  static NavigationTask forDestination({
    required String title,
    required double lat,
    required double lon,
    String? label,
  }) {
    final clean = title.trim();
    return NavigationTask(
      title: clean.isEmpty ? (label ?? 'Маршрут') : clean,
      createdAt: DateTime.now().toUtc(),
      destinationLat: lat,
      destinationLon: lon,
      destinationLabel: label,
      phase: NavigationTaskPhase.waiting,
      points: [(lat: lat, lon: lon)],
    );
  }
}

class NavigationTaskStore {
  NavigationTaskStore._();

  static const key = 'carsoul_navigation_task_v1';

  static Future<NavigationTask?> load(SharedPreferences prefs) async {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return NavigationTask.fromJson(Map<String, Object?>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(SharedPreferences prefs, NavigationTask task) {
    return prefs.setString(key, jsonEncode(task.toJson()));
  }

  static Future<void> clear(SharedPreferences prefs) => prefs.remove(key);
}
