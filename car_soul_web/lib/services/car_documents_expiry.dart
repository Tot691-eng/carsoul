import '../models/car_document.dart';
import '../utils/dd_mm_yyyy.dart';

/// Мягкие подсказки по срокам (Android `HubDailyInsightsService.documentsExpiryHint`: ≤14 дней).
class CarDocumentsExpiry {
  CarDocumentsExpiry._();

  static const softDays = 14;

  static int _kindPriority(CarDocumentKind k) => switch (k) {
        CarDocumentKind.osago => 0,
        CarDocumentKind.kasko => 1,
        CarDocumentKind.license => 2,
        CarDocumentKind.sts => 3,
        CarDocumentKind.pts => 4,
      };

  /// Ближайший истекающий документ с `validTo` (дд.мм.гггг), если ≤14 дней.
  static String? softHint(Map<CarDocumentKind, CarDocument> docs) {
    final today = DateTime.now();
    final day0 = DateTime(today.year, today.month, today.day);
    ({CarDocumentKind kind, int days})? best;

    for (final e in docs.entries) {
      final until = parseDdMmYyyy(e.value.fields['validTo']);
      if (until == null) continue;
      final days = until.difference(day0).inDays;
      if (days > softDays) continue;
      if (best == null) {
        best = (kind: e.key, days: days);
        continue;
      }
      if (days < best.days) {
        best = (kind: e.key, days: days);
      } else if (days == best.days &&
          _kindPriority(e.key) < _kindPriority(best.kind)) {
        best = (kind: e.key, days: days);
      }
    }

    if (best == null) return null;
    final title = best.kind.title;
    final d = best.days;
    if (d < 0) return '$title: срок уже истёк — стоит продлить.';
    if (d == 0) return '$title заканчивается сегодня.';
    if (d == 1) return '$title заканчивается завтра.';
    if (d <= 7) return '$title заканчивается через $d ${daysRu(d)}.';
    return '$title: осталось $d ${daysRu(d)} — можно продлить заранее.';
  }
}