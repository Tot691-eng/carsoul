/// Откуда взята точка. Источники не усредняются.
enum PositionSourceKind { phone, tracker }

enum PositionMode { auto, phone, tracker }

class GeoFix {
  const GeoFix({
    required this.lat,
    required this.lon,
    required this.at,
    required this.source,
    this.accuracyM,
    this.speedMps,
    this.courseDeg,
  });

  final double lat;
  final double lon;
  final DateTime at;
  final PositionSourceKind source;
  final double? accuracyM;
  final double? speedMps;
  final double? courseDeg;

  Duration age(DateTime now) => now.difference(at);
}

/// Четыре разных ответа. Это не одна точка.
class VehiclePositionChoice {
  const VehiclePositionChoice({
    this.car,
    this.phone,
    this.guidance,
    required this.recordSource,
  });

  final GeoFix? car;
  final GeoFix? phone;
  final GeoFix? guidance;

  /// phone-recorder, tracker-telemetry или none. Навигация это не включает.
  final String recordSource;
}

class GuidanceHold {
  PositionSourceKind? source;
  DateTime? since;
}

class VehiclePositionSelector {
  VehiclePositionSelector._();

  static const trackerCarMax = Duration(seconds: 90);
  static const guidanceMax = Duration(seconds: 8);
  static const holdFor = Duration(seconds: 12);
  static const holdStale = Duration(seconds: 20);

  static VehiclePositionChoice select({
    required PositionMode mode,
    required DateTime now,
    GeoFix? phone,
    GeoFix? tracker,
    required bool phoneRecording,
    GuidanceHold? hold,
    /// Активная навигация: guidance только с телефона, трекер не подменяет стрелку.
    bool navigationActive = false,
  }) {
    final car = _car(mode, now, phone, tracker);
    final guidance = _guidance(
      mode,
      now,
      phone,
      tracker,
      hold,
      phoneRecording: phoneRecording,
      navigationActive: navigationActive,
    );
    final record = phoneRecording
        ? 'phone-recorder'
        : (tracker != null ? 'tracker-telemetry' : 'none');
    return VehiclePositionChoice(
      car: car,
      phone: phone,
      guidance: guidance,
      recordSource: record,
    );
  }

  static GeoFix? _car(
    PositionMode mode,
    DateTime now,
    GeoFix? phone,
    GeoFix? tracker,
  ) {
    switch (mode) {
      case PositionMode.phone:
        return phone;
      case PositionMode.tracker:
        return tracker;
      case PositionMode.auto:
        if (_fresh(tracker, now, trackerCarMax)) return tracker;
        return phone;
    }
  }

  static GeoFix? _guidance(
    PositionMode mode,
    DateTime now,
    GeoFix? phone,
    GeoFix? tracker,
    GuidanceHold? hold, {
    bool phoneRecording = false,
    bool navigationActive = false,
  }) {
    // Навигация: исключительно телефон (даже слегка просроченный — motion сгладит).
    if (navigationActive) {
      if (phone != null && _fresh(phone, now, const Duration(seconds: 30))) {
        if (hold != null) {
          hold.source = PositionSourceKind.phone;
          hold.since = now;
        }
        return phone;
      }
      return null;
    }
    final trackerGood = _trackerGuides(tracker, now);
    final phoneGood = _fresh(phone, now, guidanceMax);
    final GeoFix? preferred;
    switch (mode) {
      case PositionMode.phone:
        preferred = phoneGood ? phone : null;
      case PositionMode.tracker:
        preferred = trackerGood ? tracker : null;
      case PositionMode.auto:
        // Вне маршрута: телефон, иначе трекер для ведения камеры.
        preferred = phoneGood
            ? phone
            : (trackerGood ? tracker : null);
    }
    if (hold == null) return preferred;
    final held = _held(hold, phone, tracker, now);
    if (held != null &&
        preferred != null &&
        preferred.source != held.source) {
      return held;
    }
    if (preferred != null && hold.source != preferred.source) {
      hold.source = preferred.source;
      hold.since = now;
    }
    return preferred ?? held;
  }

  static GeoFix? _held(
    GuidanceHold hold,
    GeoFix? phone,
    GeoFix? tracker,
    DateTime now,
  ) {
    if (hold.source == null || hold.since == null) return null;
    if (now.difference(hold.since!) >= holdFor) return null;
    final current = hold.source == PositionSourceKind.phone ? phone : tracker;
    if (!_fresh(current, now, holdStale)) return null;
    return current;
  }

  static bool _trackerGuides(GeoFix? fix, DateTime now) {
    if (!_fresh(fix, now, guidanceMax)) return false;
    if (fix!.courseDeg == null) return false;
    final accuracy = fix.accuracyM;
    if (accuracy != null && accuracy > 50) return false;
    return true;
  }

  static bool _fresh(GeoFix? fix, DateTime now, Duration max) {
    if (fix == null) return false;
    return !fix.at.isAfter(now) && fix.age(now) <= max;
  }
}
