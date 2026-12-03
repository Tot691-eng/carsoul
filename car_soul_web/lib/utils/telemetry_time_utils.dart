/// Разбор timestamp телематики: naive строки без TZ трактуем как UTC
/// (паритет Android `TelemetryTimeUtils`).
class TelemetryTimeUtils {
  TelemetryTimeUtils._();

  static DateTime? parseUtc(dynamic v) {
    if (v == null) return null;
    if (v is int) {
      return DateTime.fromMillisecondsSinceEpoch(v, isUtc: true);
    }
    if (v is num) {
      return DateTime.fromMillisecondsSinceEpoch(v.round(), isUtc: true);
    }
    if (v is! String) return null;
    final s = v.trim();
    if (s.isEmpty) return null;

    DateTime? parsed = DateTime.tryParse(s);
    if (parsed == null) return null;

    final hasTz = s.contains('Z') ||
        s.contains('+') ||
        RegExp(r'-\d{2}:\d{2}$').hasMatch(s);
    if (!hasTz && !parsed.isUtc) {
      parsed = DateTime.tryParse('${s}Z') ?? parsed;
    }
    return parsed.isUtc ? parsed : parsed.toUtc();
  }
}
