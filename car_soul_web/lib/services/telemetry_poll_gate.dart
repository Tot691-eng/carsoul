/// Общий гейт опросов телематики (Stage 3.60).
class TelemetryPollGate {
  TelemetryPollGate._();

  static DateTime? _lastAt;
  static Map<String, dynamic>? lastLocation;
  static Map<String, dynamic>? lastSensors;
  static int? lastCarId;
  static final Map<String, DateTime> _scopeLast = {};

  static const minInterval = Duration(seconds: 12);

  static bool get canFetch {
    final last = _lastAt;
    if (last == null) return true;
    return DateTime.now().difference(last) >= minInterval;
  }

  /// По области (hub_strip_12, map_panel_12…) — общий last fetch + min interval.
  static bool shouldFetch(
    String scope, {
    Duration interval = minInterval,
  }) {
    final last = _scopeLast[scope];
    if (last == null) return true;
    return DateTime.now().difference(last) >= interval;
  }

  static void markFetched(
    String scope, {
    int? carId,
    Map<String, dynamic>? location,
    Map<String, dynamic>? sensors,
  }) {
    _scopeLast[scope] = DateTime.now();
    if (carId != null && location != null && sensors != null) {
      _lastAt = DateTime.now();
      lastCarId = carId;
      lastLocation = location;
      lastSensors = sensors;
    }
  }

  static void reset([String? scope]) {
    if (scope == null) {
      _scopeLast.clear();
      _lastAt = null;
      lastLocation = null;
      lastSensors = null;
      lastCarId = null;
    } else {
      _scopeLast.remove(scope);
    }
  }

  static bool hasFreshCache(int carId) =>
      lastCarId == carId &&
      lastLocation != null &&
      lastSensors != null &&
      !canFetch;
}