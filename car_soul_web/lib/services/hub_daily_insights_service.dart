import '../local_store.dart';
import 'car_documents_expiry.dart';
import 'car_documents_store.dart';
import 'service_due_notices.dart';
import 'virtual_odometer_service.dart';

class HubInsights {
  const HubInsights({
    this.summaryText,
    this.docsHint,
    this.progressText,
    this.serviceLine,
    this.askTodayKm = false,
  });

  final String? summaryText;
  final String? docsHint;
  final String? progressText;
  final String? serviceLine;
  final bool askTodayKm;

  List<String> get extraTexts => [
        if ((summaryText ?? '').trim().isNotEmpty) summaryText!.trim(),
        if ((progressText ?? '').trim().isNotEmpty) progressText!.trim(),
        if ((serviceLine ?? '').trim().isNotEmpty) serviceLine!.trim(),
        if ((docsHint ?? '').trim().isNotEmpty) docsHint!.trim(),
      ];
}

class EconomyQuickStats {
  const EconomyQuickStats({this.rubPerKm, this.topCategory, this.totalRub});

  final String? rubPerKm;
  final String? topCategory;
  final int? totalRub;

  static Future<EconomyQuickStats> compute(int carId) async {
    final expenses = await LocalStore.loadExpenses(carId);
    final refuels = await LocalStore.loadRefuels(carId);
    var total = 0;
    final byCat = <String, int>{};
    for (final e in expenses) {
      final amount = (e['amount'] as num?)?.toInt() ??
          int.tryParse('${e['amount'] ?? ''}') ??
          0;
      if (amount <= 0) continue;
      total += amount;
      final cat = (e['category'] ?? 'прочее').toString();
      byCat[cat] = (byCat[cat] ?? 0) + amount;
    }
    for (final e in refuels) {
      final amount = (e['amount'] as num?)?.toInt() ??
          int.tryParse('${e['amount'] ?? ''}') ??
          0;
      if (amount <= 0) continue;
      total += amount;
      byCat['топливо'] = (byCat['топливо'] ?? 0) + amount;
    }
    String? top;
    var topVal = 0;
    for (final e in byCat.entries) {
      if (e.value > topVal) {
        topVal = e.value;
        top = e.key;
      }
    }
    String? rubKm;
    try {
      final km = await VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: 0,
      );
      if (km > 0 && total > 0) {
        rubKm = (total / km).toStringAsFixed(1);
      }
    } catch (_) {}
    return EconomyQuickStats(
      rubPerKm: rubKm,
      topCategory: top,
      totalRub: total > 0 ? total : null,
    );
  }
}

/// Локальные факты для карточки хаба (slim Android HubDailyInsightsService).
class HubDailyInsightsService {
  HubDailyInsightsService._();

  static Future<HubInsights> load({
    required int carId,
    required int mileage,
    required Map<String, String> lastDates,
    int? baselineInstallKm,
    int? oilIntervalKm,
    String? existingDocHint,
  }) async {
    if (carId <= 0) return const HubInsights();

    String? docsHint = existingDocHint;
    if (docsHint == null || docsHint.isEmpty) {
      try {
        final docs = await CarDocumentsStore.load(carId);
        docsHint = CarDocumentsExpiry.softHint(docs);
      } catch (_) {}
    }

    String? progress;
    try {
      final quick = await EconomyQuickStats.compute(carId);
      if ((quick.rubPerKm ?? '').isNotEmpty) {
        progress =
            'Километр обходится примерно в ${quick.rubPerKm} ₽.';
      } else if ((quick.topCategory ?? '').isNotEmpty &&
          (quick.totalRub ?? 0) > 0) {
        progress =
            'Больше всего уходит на «${quick.topCategory}»: ${quick.totalRub} ₽.';
      }
    } catch (_) {}

    String? serviceLine;
    try {
      final notices = ServiceDueNotices.collect(
        carId: carId,
        mileage: mileage,
        lastDates: lastDates,
        baselineInstallKm: baselineInstallKm,
        oilIntervalKm: oilIntervalKm,
      );
      serviceLine = ServiceDueNotices.stripLine(notices);
      await ServiceDueNotices.saveLine(carId, serviceLine);
    } catch (_) {}

    String? summary;
    try {
      final ledger =
          await VirtualOdometerService.readDailyKmLedger(carId);
      final today = DateTime.now();
      final key = DateTime(today.year, today.month, today.day);
      final km = ledger[key] ?? 0;
      final expenses = await LocalStore.loadExpenses(carId);
      var rub = 0;
      for (final e in expenses) {
        final d = DateTime.tryParse('${e['date'] ?? ''}');
        if (d == null) continue;
        if (d.year != today.year ||
            d.month != today.month ||
            d.day != today.day) {
          continue;
        }
        rub += (e['amount'] as num?)?.toInt() ??
            int.tryParse('${e['amount'] ?? ''}') ??
            0;
      }
      if (km > 0 || rub > 0) {
        summary = [
          if (km > 0) 'Сегодня ~$km км',
          if (rub > 0) '$rub ₽ расходов',
        ].join(' · ');
      }
    } catch (_) {}

    final now = DateTime.now();
    final evening = now.hour >= 19 && now.hour <= 22;
    final askTodayKm = evening && (summary == null || !summary.contains('км'));

    return HubInsights(
      summaryText: summary,
      docsHint: docsHint,
      progressText: progress,
      serviceLine: serviceLine,
      askTodayKm: askTodayKm,
    );
  }
}
