import 'telemetry_time_utils.dart';

/// Связь с трекером по времени последней точки (паритет Android `TelemetryLink`).
enum TelemetryLinkKind { fresh, quiet, unknown }

class TelemetryLink {
  TelemetryLink._();

  /// XS на стоянке ночью шлёт раз в ~20–30 мин — порог 45 мин.
  static const Duration freshFor = Duration(minutes: 45);

  static DateTime? parsePointTime(dynamic raw) =>
      TelemetryTimeUtils.parseUtc(raw);

  static TelemetryLinkKind classify(
    DateTime? pointAt, {
    required DateTime now,
    Duration freshFor = freshFor,
  }) {
    if (pointAt == null) return TelemetryLinkKind.unknown;
    final age = now.difference(pointAt.toLocal());
    if (age.isNegative) return TelemetryLinkKind.fresh;
    if (age <= freshFor) return TelemetryLinkKind.fresh;
    return TelemetryLinkKind.quiet;
  }

  static String homeStatus({
    required String movement,
    required TelemetryLinkKind kind,
    DateTime? pointAt,
    required DateTime now,
  }) {
    switch (kind) {
      case TelemetryLinkKind.fresh:
        final move = movement.trim();
        return move.isEmpty ? 'на связи' : move;
      case TelemetryLinkKind.unknown:
        return 'нет данных';
      case TelemetryLinkKind.quiet:
        return quietLabel(pointAt, now);
    }
  }

  static String mapLabel({
    required TelemetryLinkKind kind,
    DateTime? pointAt,
    required DateTime now,
  }) {
    switch (kind) {
      case TelemetryLinkKind.fresh:
        return 'на связи';
      case TelemetryLinkKind.unknown:
        return 'нет данных трекера';
      case TelemetryLinkKind.quiet:
        return quietLabel(pointAt, now);
    }
  }

  static String quietLabel(DateTime? pointAt, DateTime now) {
    if (pointAt == null) return 'нет связи';
    final age = now.difference(pointAt.toLocal());
    if (age.inMinutes < 60) {
      final mins = age.inMinutes < 1 ? 1 : age.inMinutes;
      return 'нет связи $mins мин';
    }
    if (age.inHours < 48) return 'нет связи ${age.inHours} ч';
    return 'нет связи ${age.inDays} дн';
  }

  /// Упрощённый статус движения для Hub strip (без полного CarTelemetryCache).
  /// Порог «едет» как Android `kMovingSpeedKmh` = 5.
  static String movementLabel({
    required double? speedKmh,
    required bool ignitionOn,
  }) {
    if (speedKmh != null && speedKmh >= 5.0) return 'Едет';
    if (ignitionOn) return 'На холостых';
    return 'Припаркован';
  }
}
