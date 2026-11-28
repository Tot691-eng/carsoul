import 'telemetry_time_utils.dart';

/// Связь с трекером по времени последней точки, отдельно от алармов.
enum TelemetryLinkKind { fresh, quiet, unknown }

class TelemetryLink {
  TelemetryLink._();

  /// Дольше этого порога точка считается устаревшей.
  /// XS на стоянке ночью шлёт раз в ~20–30 мин (deep sleep) — 15 мин давало ложное
  /// «нет связи» через пару часов парковки между пингами.
  static const Duration freshFor = Duration(minutes: 45);

  static DateTime? parsePointTime(dynamic raw) => TelemetryTimeUtils.parseUtc(raw);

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

  /// Строка полоски на главном экране. Алармы сюда не попадают.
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
}
