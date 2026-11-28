import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'navigation_task.dart';
import 'route_plan.dart';

/// Активная навигация вне жизненного цикла MapScreen.
///
/// Разделение:
/// - [originalTask] / [selectedRoute] — полная исходная геометрия (A);
/// - [progressMeters] — прогресс вдоль ribbon/motion (C);
/// - remaining рисуется из original + progress, не мутируя original (B);
/// - история поездки (D) — отдельно в PhoneRouteRecorder / телематике.
class ActiveRouteSession {
  ActiveRouteSession._();
  static final ActiveRouteSession instance = ActiveRouteSession._();

  static const _prefsKey = 'carsoul_active_route_session_v1';

  NavigationTask? _task;
  bool _confirmed = false;
  double _progressMeters = 0;
  DateTime? _routeFetchedAt;
  int _routeEpoch = 0;
  String? _lastEvent;

  NavigationTask? get task => _task;
  RoutePlan? get selectedRoute => _task?.selectedRoute;
  bool get confirmed => _confirmed;
  double get progressMeters => _progressMeters;
  DateTime? get routeFetchedAt => _routeFetchedAt;
  int get routeEpoch => _routeEpoch;
  String? get lastEvent => _lastEvent;
  bool get hasReadyRoute =>
      _task != null &&
      _task!.phase == NavigationTaskPhase.ready &&
      (_task!.selectedRoute?.geometry.length ?? 0) >= 2;

  void note(String event) {
    _lastEvent = event;
  }

  /// Принять / обновить задание с валидной геометрией.
  bool adoptTask(
    NavigationTask task, {
    bool? confirmed,
    bool resetProgress = false,
  }) {
    final sel = task.selectedRoute;
    if (task.phase == NavigationTaskPhase.ready &&
        (sel == null || sel.geometry.length < 2)) {
      note('ROUTE_GEOMETRY_EMPTY');
      return false;
    }
    final sameDest = _task != null &&
        _task!.destinationLat == task.destinationLat &&
        _task!.destinationLon == task.destinationLon &&
        _task!.selectedRouteIndex == task.selectedRouteIndex;
    _task = task;
    if (confirmed != null) _confirmed = confirmed;
    if (task.phase == NavigationTaskPhase.ready &&
        sel != null &&
        sel.geometry.length >= 2) {
      _routeFetchedAt = DateTime.now().toUtc();
      _routeEpoch++;
      note(resetProgress || !sameDest ? 'ROUTE_CREATED' : 'ROUTE_REPLACED');
      if (resetProgress || !sameDest) {
        _progressMeters = 0;
      }
    }
    return true;
  }

  /// Не затирать хороший маршрут пустым/битым ответом.
  bool tryReplaceRoutes(
    List<RoutePlan> routes, {
    int selectedIndex = 0,
    required double originLat,
    required double originLon,
  }) {
    if (routes.isEmpty) {
      note('ROUTE_GEOMETRY_EMPTY');
      return false;
    }
    final i = selectedIndex.clamp(0, routes.length - 1);
    if (routes[i].geometry.length < 2) {
      note('ROUTE_GEOMETRY_EMPTY');
      return false;
    }
    final cur = _task;
    if (cur == null) return false;
    final next = cur.copyWith(
      phase: NavigationTaskPhase.ready,
      routerReady: true,
      clearError: true,
      originLat: originLat,
      originLon: originLon,
      routes: routes,
      selectedRouteIndex: i,
      points: [
        for (final p in routes[i].geometry) (lat: p.lat, lon: p.lon),
      ],
    );
    return adoptTask(next, confirmed: _confirmed, resetProgress: true);
  }

  void updateProgress(double meters) {
    if (!meters.isFinite || meters < 0) return;
    // Монотонно в рамках текущего маршрута (откат только при замене).
    if (meters + 0.5 < _progressMeters && meters < _progressMeters - 25) {
      note('ROUTE_PROGRESS_REGRESSION_BLOCKED');
      return;
    }
    if (meters > _progressMeters) {
      _progressMeters = meters;
      note('ROUTE_PROGRESS_UPDATED');
    } else if ((_progressMeters - meters).abs() < 8) {
      _progressMeters = meters;
    }
  }

  void setConfirmed(bool value) {
    _confirmed = value;
  }

  void clear() {
    _task = null;
    _confirmed = false;
    _progressMeters = 0;
    _routeFetchedAt = null;
    _routeEpoch++;
    note('ROUTE_CLEARED');
  }

  Future<void> persist(SharedPreferences prefs) async {
    final t = _task;
    if (t == null) {
      await prefs.remove(_prefsKey);
      return;
    }
    final payload = <String, Object?>{
      'task': t.toJson(),
      'confirmed': _confirmed,
      'progressMeters': _progressMeters,
      'routeFetchedAt': _routeFetchedAt?.toIso8601String(),
      'routeEpoch': _routeEpoch,
      'lastEvent': _lastEvent,
    };
    await prefs.setString(_prefsKey, jsonEncode(payload));
    note('ROUTE_CACHED');
  }

  Future<bool> restore(SharedPreferences prefs) async {
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      // Fallback на старый NavigationTaskStore.
      final legacy = await NavigationTaskStore.load(prefs);
      if (legacy != null &&
          legacy.phase == NavigationTaskPhase.ready &&
          (legacy.selectedRoute?.geometry.length ?? 0) >= 2) {
        _task = legacy;
        _confirmed = true;
        _progressMeters = 0;
        note('ROUTE_RESTORED');
        return true;
      }
      return false;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      final taskRaw = decoded['task'];
      if (taskRaw is! Map) return false;
      final task =
          NavigationTask.fromJson(Map<String, Object?>.from(taskRaw));
      if (task.phase != NavigationTaskPhase.ready ||
          (task.selectedRoute?.geometry.length ?? 0) < 2) {
        return false;
      }
      _task = task;
      _confirmed = decoded['confirmed'] == true;
      _progressMeters =
          (decoded['progressMeters'] as num?)?.toDouble() ?? 0;
      _routeFetchedAt =
          DateTime.tryParse('${decoded['routeFetchedAt'] ?? ''}');
      _routeEpoch = (decoded['routeEpoch'] as num?)?.toInt() ?? 0;
      _lastEvent = decoded['lastEvent']?.toString();
      note('ROUTE_RESTORED');
      return true;
    } catch (_) {
      return false;
    }
  }
}
