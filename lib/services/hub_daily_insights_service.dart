import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/car_document.dart';
import '../models/refuel_entry.dart';
import '../utils/constants.dart';
import 'car_day_close_service.dart';
import 'car_documents_store.dart';
import 'car_routine_engagement_service.dart';
import 'plausible_drive_forecast.dart';
import 'saved_routes_store.dart';
import 'service_interval_store.dart';
import 'virtual_odometer_service.dart';
import '../utils/service_component_matcher.dart';

/// Короткие тексты для карточки на главной: итог дня, документы, редкие события.
/// Всё — только из уже известных фактов; ничего не выдумываем.
class HubInsights {
  const HubInsights({
    this.summaryText,
    this.docsHint,
    this.eventText,
    this.progressText,
    this.forecastText,
    this.weeklyText,
    this.morningText,
    this.careText,
    this.sceneLine,
    this.daySketch = const [],
    this.askTodayKm = false,
    this.showCloseDay = false,
  });

  /// Живое описание дня («Как прошёл день: …»).
  final String? summaryText;

  /// «ОСАГО заканчивается через 7 дн.» — за 14/7/1 день до срока.
  final String? docsHint;

  /// Юбилей пути / сезон / год — редкое событие (один раз).
  final String? eventText;

  /// Живая польза: ₽/км или «до масла ~X км».
  final String? progressText;

  /// Прогноз: «до замены масла ~12 дн.» и т.п.
  final String? forecastText;

  /// Итог недели (вс / пн утром) — один раз.
  final String? weeklyText;

  /// Утренний слот: приветствие + «сегодня важно».
  final String? morningText;

  /// Память отношений: мягкая реакция на neglect / overdue.
  final String? careText;

  /// Крупная строка сцены, если пробег дня уже известен.
  final String? sceneLine;

  /// Мини-трек сегодняшней поездки для карточки ленты.
  final List<({double lat, double lon})> daySketch;

  /// Вечер без трекера и без километров за день — спросить число.
  final bool askTodayKm;

  /// Вечернее окно и день ещё не закрыт — показать кнопку «Закрыть день».
  final bool showCloseDay;

  List<String> get extraTexts => [
        if ((morningText ?? '').trim().isNotEmpty) morningText!.trim(),
        if ((summaryText ?? '').trim().isNotEmpty) summaryText!.trim(),
        if ((forecastText ?? '').trim().isNotEmpty) forecastText!.trim(),
        if ((progressText ?? '').trim().isNotEmpty) progressText!.trim(),
        if ((careText ?? '').trim().isNotEmpty) careText!.trim(),
        if ((weeklyText ?? '').trim().isNotEmpty) weeklyText!.trim(),
        if ((docsHint ?? '').trim().isNotEmpty) docsHint!.trim(),
        if ((eventText ?? '').trim().isNotEmpty) eventText!.trim(),
      ];
}

class HubDailyInsightsService {
  HubDailyInsightsService._();

  static String _eventShownKey(int carId, String key) =>
      'car_${carId}_hub_event_shown_$key';

  static Future<HubInsights> load({
    required Car car,
    required SharedPreferences prefs,
    required int kmTogether,
    required int daysTogether,
    int neglectedDays = 0,
    int overdueCount = 0,
    bool batteryAlert = false,
    bool hasTracker = true,
  }) async {
    if (car.id <= 0) return const HubInsights();

    String? summary;
    String? progress;
    String? forecast;
    String? serviceRaw;
    try {
      final snap = await CarDayCloseService.load(car: car, prefs: prefs);
      final km = snap.todayKm ?? 0;
      final rub = snap.spendRub;
      if (km > 0 || rub > 0) {
        summary = _humanDaySummary(snap);
      }
      serviceRaw = (snap.serviceHint ?? '').trim();
      if ((serviceRaw ?? '').isNotEmpty) {
        progress = _softenServiceLine(serviceRaw!);
      }
    } catch (_) {}

    // ₽/км — живой «счётчик владения», если сервисной подсказки нет.
    EconomyQuickStats? quick;
    try {
      quick = await EconomyQuickStats.compute(car);
    } catch (_) {}
    if ((progress ?? '').isEmpty && quick != null) {
      if ((quick.rubPerKm ?? '').isNotEmpty) {
        progress =
            'Километр обходится примерно в ${quick.rubPerKm} ₽'
            '${(quick.basisCost ?? '').isNotEmpty ? ' (${quick.basisCost})' : ''}.';
      } else if ((quick.litersPer100 ?? '').isNotEmpty) {
        progress =
            'В среднем жгу около ${quick.litersPer100} л на сотню.';
      }
    }

    int todayKm = 0;
    String? sceneLine;
    try {
      final plausible = await PlausibleForecast.load(car: car, prefs: prefs);
      if ((plausible.line ?? '').isNotEmpty) forecast = plausible.line;
      todayKm = plausible.sceneKm ?? 0;
      if (todayKm >= 1) {
        sceneLine = todayKm < 5
            ? 'Сегодня почти не ездили — около $todayKm км.'
            : todayKm < 30
                ? 'Сегодня проехали около $todayKm км — спокойный день.'
                : todayKm < 80
                    ? 'Сегодня уже около $todayKm км по дорогам.'
                    : 'Сегодня длинный путь: около $todayKm км.';
      }
    } catch (_) {}
    // Если строгий прогноз молчит — мягкая сервисная оценка, тоже с порогами.
    if ((forecast ?? '').isEmpty) {
      try {
        forecast = await _serviceForecast(car: car, prefs: prefs);
      } catch (_) {}
    }

    String? docsHint;
    try {
      docsHint = await documentsExpiryHint(car.id);
    } catch (_) {}

    String? event;
    try {
      event = await _anniversaryOnce(
        prefs: prefs,
        carId: car.id,
        kmTogether: kmTogether,
        daysTogether: daysTogether,
      );
      event ??= await _seasonOnce(prefs: prefs, carId: car.id, car: car);
      event ??= await _yearWrappedOnce(
        prefs: prefs,
        car: car,
        kmTogether: kmTogether,
        daysTogether: daysTogether,
      );
    } catch (_) {}

    String? weekly;
    try {
      weekly = await _weeklyOnce(prefs: prefs, carId: car.id);
    } catch (_) {}

    final now = DateTime.now();
    final closedToday = _eveningCompletedToday(prefs, car.id, now);
    final showClose =
        CarRoutineEngagementService.inEveningPromptWindow(now) && !closedToday;

    // Утро: приветствие + «сегодня важно» из уже известных фактов.
    String? morning;
    try {
      if (CarRoutineEngagementService.inMorningWindow(now) &&
          !CarRoutineEngagementService.morningAlreadyDone(prefs, car.id)) {
        final important = <String>[];
        if ((docsHint ?? '').isNotEmpty) important.add(docsHint!);
        if ((forecast ?? '').isNotEmpty) {
          important.add(forecast!);
        } else if ((serviceRaw ?? '').isNotEmpty) {
          important.add(serviceRaw!);
        }
        if (batteryAlert) important.add('проверь напряжение АКБ');
        if (important.isEmpty) {
          morning =
              'Доброе утро. Я рядом — открой чат, расскажу, как у нас сегодня.';
        } else {
          morning =
              'Доброе утро. Сегодня важно: ${important.take(2).join('; ')}.';
        }
      }
    } catch (_) {}

    // Память отношений: сначала поступок, потом тишина или просрочка.
    String? care = PlausibleForecast.deedLine(
      prefs: prefs,
      carId: car.id,
      todayKm: todayKm,
    );
    if (care == null && neglectedDays >= 3) {
      care = neglectedDays >= 7
          ? 'Давно не виделись ($neglectedDays дн.). Я всё помню — загляни, когда сможешь.'
          : 'Скучаю: $neglectedDays ${_daysRu(neglectedDays)} без нас. Просто скажи «привет».';
    } else if (care == null && overdueCount > 0) {
      care =
          'Есть $overdueCount ${_overdueRu(overdueCount)} по сервису — после ТО мне станет спокойнее.';
    }

    List<({double lat, double lon})> daySketch = const [];
    try {
      daySketch = await _todayTripSketch();
    } catch (_) {}

    // Утро уже сказало про ТО/масло — не дублируем softened forecast / progress.
    final morningLow = (morning ?? '').toLowerCase();
    final morningHasService = morningLow.isNotEmpty &&
        (morningLow.contains('до замены') ||
            morningLow.contains('масло') ||
            morningLow.contains('прогноз') ||
            morningLow.contains('обслужив') ||
            ((serviceRaw ?? '').isNotEmpty && morning!.contains(serviceRaw!)));
    final forecastOut = forecast == null || morningHasService
        ? null
        : _softenServiceLine(forecast!);
    String? progressOut = progress;
    if (morningHasService && (serviceRaw ?? '').isNotEmpty) {
      final softened = _softenServiceLine(serviceRaw!);
      if (progressOut == softened ||
          (progressOut ?? '').toLowerCase().contains('на горизонте обслужив')) {
        progressOut = null;
      }
    }

    return HubInsights(
      summaryText: summary,
      docsHint: docsHint,
      eventText: event,
      progressText: progressOut,
      forecastText: forecastOut,
      weeklyText: weekly,
      morningText: morning,
      careText: care,
      sceneLine: sceneLine,
      daySketch: daySketch,
      askTodayKm: !hasTracker &&
          todayKm < 1 &&
          CarRoutineEngagementService.inEveningPromptWindow(now) &&
          !closedToday,
      showCloseDay: showClose,
    );
  }

  /// Последний сохранённый трек за сегодня — для миниатюры в ленте.
  static Future<List<({double lat, double lon})>> _todayTripSketch() async {
    final routes = await SavedRoutesStore.load();
    if (routes.isEmpty) return const [];
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    for (final r in routes) {
      if (r.createdMs < start) continue;
      if (r.track.length < 2) continue;
      final thin = SavedRoutesStore.thin(r.track, 48);
      return [for (final p in thin) (lat: p.lat, lon: p.lon)];
    }
    // Нет «сегодня» — покажем самый свежий короткий скетч, если он свежий.
    final last = routes.first;
    final age = now.millisecondsSinceEpoch - last.createdMs;
    if (age > const Duration(hours: 36).inMilliseconds) return const [];
    if (last.track.length < 2) return const [];
    final thin = SavedRoutesStore.thin(last.track, 48);
    return [for (final p in thin) (lat: p.lat, lon: p.lon)];
  }

  static bool _eveningCompletedToday(
    SharedPreferences prefs,
    int carId,
    DateTime now,
  ) {
    final raw = prefs.getString('car_${carId}_evening_wish_ymd') ?? '';
    final l = now.toLocal();
    return raw == '${l.year}-${l.month}-${l.day}';
  }

  /// Воскресенье (или понедельник до 11:00) — мягкий итог прошлой недели, один раз.
  static Future<String?> _weeklyOnce({
    required SharedPreferences prefs,
    required int carId,
  }) async {
    final now = DateTime.now().toLocal();
    final isSunday = now.weekday == DateTime.sunday;
    final isMondayMorning =
        now.weekday == DateTime.monday && now.hour < 11;
    if (!isSunday && !isMondayMorning) return null;

    // Ключ недели: ISO-подобно по воскресенью этой/прошлой недели.
    final weekAnchor = isSunday
        ? DateTime(now.year, now.month, now.day)
        : DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: now.weekday)); // прошлое воскресенье
    final weekKey =
        'week_${weekAnchor.year}_${weekAnchor.month}_${weekAnchor.day}';
    if (prefs.getBool(_eventShownKey(carId, weekKey)) == true) return null;

    final ledger = await VirtualOdometerService.readDailyKmLedger(carId);
    final from = weekAnchor.subtract(const Duration(days: 6));
    final to = weekAnchor.add(const Duration(days: 1));
    var km = 0;
    var daysDriven = 0;
    for (final e in ledger.entries) {
      if (!e.key.isBefore(from) && e.key.isBefore(to)) {
        km += e.value;
        if (e.value > 0) daysDriven += 1;
      }
    }

    var rub = 0;
    for (final cat in AppConstants.expenseCategoryIds) {
      final k = '${AppConstants.expensesPrefix}${carId}_$cat';
      for (final s in prefs.getStringList(k) ?? const <String>[]) {
        try {
          final m = Map<String, dynamic>.from(jsonDecode(s) as Map);
          final d = _parseDdMmYyyy(m['date']?.toString());
          if (d == null || d.isBefore(from) || !d.isBefore(to)) continue;
          final a = m['amountRub'];
          final amount = a is int ? a : int.tryParse('$a') ?? 0;
          if (amount > 0) rub += amount;
        } catch (_) {}
      }
    }

    if (km <= 0 && rub <= 0) return null;

    // Сравнение с прошлой неделей (если есть данные).
    final prevFrom = from.subtract(const Duration(days: 7));
    final prevTo = from;
    var prevKm = 0;
    var prevRub = 0;
    for (final e in ledger.entries) {
      if (!e.key.isBefore(prevFrom) && e.key.isBefore(prevTo)) {
        prevKm += e.value;
      }
    }
    for (final cat in AppConstants.expenseCategoryIds) {
      final k = '${AppConstants.expensesPrefix}${carId}_$cat';
      for (final s in prefs.getStringList(k) ?? const <String>[]) {
        try {
          final m = Map<String, dynamic>.from(jsonDecode(s) as Map);
          final d = _parseDdMmYyyy(m['date']?.toString());
          if (d == null || d.isBefore(prevFrom) || !d.isBefore(prevTo)) continue;
          final a = m['amountRub'];
          final amount = a is int ? a : int.tryParse('$a') ?? 0;
          if (amount > 0) prevRub += amount;
        } catch (_) {}
      }
    }

    await prefs.setBool(_eventShownKey(carId, weekKey), true);
    final bits = <String>[];
    if (km > 0) bits.add('$km км');
    if (daysDriven > 0) bits.add('$daysDriven ${_daysRu(daysDriven)} в дороге');
    if (rub > 0) bits.add('${_rub(rub)} ₽');
    var cmp = '';
    if (prevKm > 0 && km > 0) {
      final dKm = km - prevKm;
      if (dKm > 0) {
        cmp = ' Пробег на $dKm км больше прошлой недели.';
      } else if (dKm < 0) {
        cmp = ' Пробег на ${-dKm} км меньше прошлой недели.';
      } else {
        cmp = ' Пробег как на прошлой неделе.';
      }
    } else if (prevRub > 0 && rub > 0) {
      final dRub = rub - prevRub;
      if (dRub.abs() >= 50) {
        cmp = dRub > 0
            ? ' Трат на ${_rub(dRub)} ₽ больше прошлой недели.'
            : ' Трат на ${_rub(-dRub)} ₽ меньше прошлой недели.';
      }
    }
    return 'Итог недели: ${bits.join(' · ')}.$cmp Спасибо, что мы вместе.';
  }

  /// Прогноз: оставшиеся км до ближайшего ТО ÷ средний дневной пробег.
  static Future<String?> _serviceForecast({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    final mileageJson =
        prefs.getString('car_${car.id}_${AppConstants.componentMileageSuffix}');
    if (mileageJson == null || mileageJson.isEmpty) return null;
    Map<String, dynamic> lastBy;
    try {
      lastBy = Map<String, dynamic>.from(jsonDecode(mileageJson) as Map);
    } catch (_) {
      return null;
    }
    final current = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );
    final overrides = ServiceIntervalStore.readIntervalKm(prefs, car.id);
    int? bestRemain;
    String? bestId;
    for (final id in AppConstants.serviceComponentIds) {
      final raw = lastBy[id];
      final last = raw is int ? raw : int.tryParse(raw?.toString() ?? '');
      if (last == null) continue;
      final iv = ServiceIntervalStore.resolveIntervalKm(car, id, overrides);
      if (iv <= 0) continue;
      final remain = (last + iv) - current;
      if (bestRemain == null || remain < bestRemain) {
        bestRemain = remain;
        bestId = id;
      }
    }
    if (bestRemain == null || bestId == null) return null;
    if (bestRemain < 0) {
      final name = ServiceComponentMatcher.displayName(bestId).toLowerCase();
      return 'Прогноз: $name уже просрочен на ${-bestRemain} км — лучше не тянуть.';
    }
    if (bestRemain > 8000) return null;

    final ledger = await VirtualOdometerService.readDailyKmLedger(car.id);
    final today = DateTime.now();
    final from = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 13));
    var km14 = 0;
    var daysWith = 0;
    for (final e in ledger.entries) {
      if (!e.key.isBefore(from)) {
        km14 += e.value;
        if (e.value > 0) daysWith += 1;
      }
    }
    final avgDay = daysWith > 0 ? km14 / daysWith : (km14 > 0 ? km14 / 14.0 : 0.0);
    final name = ServiceComponentMatcher.displayName(bestId).toLowerCase();
    if (avgDay < 5) {
      return 'Прогноз: до замены ($name) ещё ~$bestRemain км.';
    }
    final days = (bestRemain / avgDay).ceil().clamp(1, 365);
    if (days <= 21) {
      return 'Прогноз: до замены ($name) примерно $days ${_daysRu(days)} '
          '(~$bestRemain км при текущем темпе).';
    }
    return 'Прогноз: до замены ($name) ещё ~$bestRemain км (~$days ${_daysRu(days)}).';
  }

  /// Годовой «Wrapped» — раз в год в окне 28 дек – 10 янв.
  static Future<String?> _yearWrappedOnce({
    required SharedPreferences prefs,
    required Car car,
    required int kmTogether,
    required int daysTogether,
  }) async {
    final now = DateTime.now().toLocal();
    final inWindow = (now.month == 12 && now.day >= 28) ||
        (now.month == 1 && now.day <= 10);
    if (!inWindow) return null;
    final year = now.month == 1 ? now.year - 1 : now.year;
    final key = 'year_wrapped_$year';
    if (prefs.getBool(_eventShownKey(car.id, key)) == true) return null;

    final months = await OurPathService.load(car);
    final ofYear = months.where((m) => m.year == year).toList();
    var km = 0;
    var rub = 0;
    var refuels = 0;
    var daysDriven = 0;
    for (final m in ofYear) {
      km += m.km;
      rub += m.spendRub;
      refuels += m.refuels;
      daysDriven += m.daysDriven;
    }
    // Если помесячных нет — опираемся на общий путь.
    if (km <= 0 && rub <= 0 && kmTogether <= 0) return null;
    await prefs.setBool(_eventShownKey(car.id, key), true);
    final bits = <String>[];
    if (km > 0) {
      bits.add('${_rub(km)} км');
    } else if (kmTogether > 0) {
      bits.add('уже ${_rub(kmTogether)} км вместе');
    }
    if (daysDriven > 0) bits.add('$daysDriven ${_daysRu(daysDriven)} в дороге');
    if (refuels > 0) bits.add('$refuels заправок');
    if (rub > 0) bits.add('${_rub(rub)} ₽');
    if (daysTogether > 0) bits.add('$daysTogether ${_daysRu(daysTogether)} вместе');
    return 'Итог $year: ${bits.join(' · ')}. Я это храню — спасибо, что ты со мной.';
  }

  static String _overdueRu(int n) {
    final n10 = n % 10;
    final n100 = n % 100;
    if (n100 >= 11 && n100 <= 14) return 'просрочек';
    if (n10 == 1) return 'просрочка';
    if (n10 >= 2 && n10 <= 4) return 'просрочки';
    return 'просрочек';
  }

  /// Ближайший истекающий документ (ОСАГО / КАСКО / права), если ≤ 14 дней.
  static Future<String?> documentsExpiryHint(int carId) async {
    final docs = await CarDocumentsStore.load(carId);
    final today = DateTime.now();
    final day0 = DateTime(today.year, today.month, today.day);
    ({CarDocumentKind kind, int days})? best;
    for (final e in docs.entries) {
      final until = _parseDdMmYyyy(e.value.fields['validTo']);
      if (until == null) continue;
      final days = until.difference(day0).inDays;
      if (days > 14) continue;
      if (best == null || days < best.days) {
        best = (kind: e.key, days: days);
      }
    }
    if (best == null) return null;
    final title = best.kind.title;
    final d = best.days;
    if (d < 0) return '$title: срок уже истёк — стоит продлить.';
    if (d == 0) return '$title заканчивается сегодня.';
    if (d == 1) return '$title заканчивается завтра.';
    if (d <= 7) return '$title заканчивается через $d ${_daysRu(d)}.';
    return '$title: осталось $d ${_daysRu(d)} — можно продлить заранее.';
  }

  static Future<String?> _anniversaryOnce({
    required SharedPreferences prefs,
    required int carId,
    required int kmTogether,
    required int daysTogether,
  }) async {
    const kmSteps = [1000, 5000, 10000, 25000, 50000, 100000];
    for (final step in kmSteps.reversed) {
      if (kmTogether < step) continue;
      final key = 'km_$step';
      if (prefs.getBool(_eventShownKey(carId, key)) == true) break;
      await prefs.setBool(_eventShownKey(carId, key), true);
      return 'Мы вместе проехали уже ${_rub(step)} км. Я это помню.';
    }
    const daySteps = [100, 200, 500, 1000];
    for (final step in daySteps.reversed) {
      if (daysTogether < step) continue;
      final key = 'days_$step';
      if (prefs.getBool(_eventShownKey(carId, key)) == true) break;
      await prefs.setBool(_eventShownKey(carId, key), true);
      return 'Сегодня $step ${_daysRu(step)}, как мы вместе. Спасибо, что ты рядом.';
    }
    return null;
  }

  /// Тихие сезонные события: начало сезона и его середина, по разу в год.
  static Future<String?> _seasonOnce({
    required SharedPreferences prefs,
    required int carId,
    required Car car,
  }) async {
    final now = DateTime.now();
    final female =
        (prefs.getString('car_${carId}_car_gender') ?? '').trim().toLowerCase() !=
            'male';
    final md = (now.month, now.day);
    String? key;
    String? text;
    switch (md) {
      case (12, 1):
        key = 'winter_start';
        text = 'Зима началась. Буду ${female ? 'бережнее' : 'бережнее'} к тебе на скользкой дороге — '
            'а ты не забудь про резину и незамерзайку.';
      case (1, 15):
        key = 'winter_mid';
        text = 'Середина зимы. Спасибо, что заводишь меня в морозы — я это ценю.';
      case (3, 1):
        key = 'spring_start';
        text = 'Весна. Скоро можно смыть с меня зиму — и снова ездить с открытыми окнами.';
      case (4, 15):
        key = 'spring_mid';
        text = 'Середина весны. Хороший момент проверить дворники и кондиционер перед теплом.';
      case (6, 1):
        key = 'summer_start';
        text = 'Лето началось. Давай запланируем хоть одну дальнюю дорогу вместе?';
      case (7, 15):
        key = 'summer_mid';
        text = 'Середина лета. Следи за охлаждением — в жару мне это важно.';
      case (9, 1):
        key = 'autumn_start';
        text = 'Осень. Дороги мокрые — буду внимательнее, и ты тоже.';
      case (10, 15):
        key = 'autumn_mid';
        text = 'Середина осени. Пора думать о зимней резине — я напомню ближе к делу.';
      default:
        return null;
    }
    final yearKey = '${key}_${now.year}';
    if (prefs.getBool(_eventShownKey(carId, yearKey)) == true) return null;
    await prefs.setBool(_eventShownKey(carId, yearKey), true);
    return text;
  }

  static DateTime? _parseDdMmYyyy(String? s) {
    if (s == null) return null;
    final parts = s.trim().split('.');
    if (parts.length != 3) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return null;
    return DateTime(y, m, d);
  }

  /// Живое описание дня вместо сухого «Сегодня: 22 км».
  static String _humanDaySummary(CarDayCloseSnapshot snap) {
    final km = snap.todayKm ?? 0;
    final rub = snap.spendRub;
    final bits = <String>[];
    if (km > 0) {
      if (km < 5) {
        bits.add('почти не трогались с места — около $km км');
      } else if (km < 30) {
        bits.add('проехали около $km км, день спокойный');
      } else if (km < 80) {
        bits.add('накатали около $km км');
      } else {
        bits.add('длинный день: около $km км пути');
      }
    }
    if (rub > 0) {
      final fuel = snap.refuelLiters != null && snap.refuelLiters! > 0
          ? 'заправились и потратили ${_rub(rub)} ₽'
          : 'по расходам вышло ${_rub(rub)} ₽';
      bits.add(fuel);
    }
    final addr = (snap.lastAddress ?? '').trim();
    if (addr.isNotEmpty) {
      bits.add('сейчас я у «$addr»');
    }
    if (bits.isEmpty) return 'Сегодня пока тихо — можно просто поздороваться.';
    return 'Как прошёл день: ${bits.join('; ')}.';
  }

  static String _softenServiceLine(String raw) {
    var t = raw.trim();
    if (t.isEmpty) return t;
    t = t
        .replaceFirst(RegExp(r'^Прогноз:\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^Стоимость км:\s*', caseSensitive: false),
            'Километр обходится примерно в ')
        .replaceFirst(RegExp(r'^Средний расход:\s*', caseSensitive: false),
            'В среднем жгу около ');
    if (t.contains('просроч')) {
      return 'Мне пора на сервис: $t';
    }
    if (t.toLowerCase().contains('до замены')) {
      return 'На горизонте обслуживание: $t';
    }
    return t.endsWith('.') ? t : '$t.';
  }

  static String _daysRu(int n) {
    final n10 = n % 10;
    final n100 = n % 100;
    if (n100 >= 11 && n100 <= 14) return 'дней';
    if (n10 == 1) return 'день';
    if (n10 >= 2 && n10 <= 4) return 'дня';
    return 'дней';
  }

  static String _rub(int n) {
    final s = n.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final left = s.length - i;
      buf.write(s[i]);
      if (left > 1 && left % 3 == 1) buf.write(' ');
    }
    return (n < 0 ? '-' : '') + buf.toString();
  }
}

/// Честная быстрая экономика для экрана достижений: л/100 км и ₽/км.
class EconomyQuickStats {
  const EconomyQuickStats({
    this.litersPer100,
    this.rubPerKm,
    this.basisFuel,
    this.basisCost,
  });

  final String? litersPer100;
  final String? rubPerKm;
  final String? basisFuel;
  final String? basisCost;

  static Future<EconomyQuickStats> compute(Car car) async {
    if (car.id <= 0) return const EconomyQuickStats();
    final prefs = await SharedPreferences.getInstance();
    final refuels = _readRefuels(prefs, car.id)
      ..sort((a, b) => _cmpDate(a.date, b.date));

    // Расход: только пары заправок с одометром (литры текущей / км с прошлой).
    var liters = 0.0;
    var km = 0.0;
    var pairs = 0;
    for (var i = 1; i < refuels.length; i++) {
      final prev = refuels[i - 1].mileageKm;
      final cur = refuels[i].mileageKm;
      if (prev == null || cur == null || cur <= prev) continue;
      liters += refuels[i].volumeLiters;
      km += cur - prev;
      pairs++;
    }
    String? per100;
    String? basisFuel;
    if (liters > 0 && km >= 50) {
      final v = liters * 100 / km;
      if (v >= 1.5 && v <= 50) {
        per100 = v.toStringAsFixed(1);
        basisFuel = 'по $pairs ${_pairsRu(pairs)} заправок';
      }
    }

    // ₽/км: расходы за 30 дней ÷ пробег за 30 дней (GPS‑ledger).
    final ledger = await VirtualOdometerService.readDailyKmLedger(car.id);
    final today = DateTime.now();
    final from = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 29));
    var km30 = 0;
    for (final e in ledger.entries) {
      if (!e.key.isBefore(from)) km30 += e.value;
    }
    var rub30 = 0;
    for (final cat in AppConstants.expenseCategoryIds) {
      final k = '${AppConstants.expensesPrefix}${car.id}_$cat';
      for (final s in prefs.getStringList(k) ?? const <String>[]) {
        try {
          final m = Map<String, dynamic>.from(jsonDecode(s) as Map);
          final d = _parse(m['date']?.toString());
          if (d == null || d.isBefore(from)) continue;
          final a = m['amountRub'];
          final amount = a is int ? a : int.tryParse('$a') ?? 0;
          if (amount > 0) rub30 += amount;
        } catch (_) {}
      }
    }
    for (final r in refuels) {
      final d = _parse(r.date);
      if (d == null || d.isBefore(from)) continue;
      rub30 += r.costRub;
    }
    String? perKm;
    String? basisCost;
    if (rub30 > 0 && km30 >= 30) {
      perKm = (rub30 / km30).toStringAsFixed(1);
      basisCost = 'за 30 дней · $km30 км';
    }

    return EconomyQuickStats(
      litersPer100: per100,
      rubPerKm: perKm,
      basisFuel: basisFuel,
      basisCost: basisCost,
    );
  }

  static List<RefuelEntry> _readRefuels(SharedPreferences prefs, int carId) {
    final out = <RefuelEntry>[];
    final key = '${AppConstants.refuelsPrefix}$carId';
    for (final s in prefs.getStringList(key) ?? const <String>[]) {
      try {
        out.add(RefuelEntry.fromJson(
          Map<String, dynamic>.from(jsonDecode(s) as Map),
        ));
      } catch (_) {}
    }
    return out;
  }

  static int _cmpDate(String a, String b) {
    final da = _parse(a);
    final db = _parse(b);
    if (da == null || db == null) return 0;
    return da.compareTo(db);
  }

  static DateTime? _parse(String? s) =>
      HubDailyInsightsService._parseDdMmYyyy(s);

  static String _pairsRu(int n) {
    final n10 = n % 10;
    final n100 = n % 100;
    if (n100 >= 11 && n100 <= 14) return 'парам';
    if (n10 == 1) return 'паре';
    return 'парам';
  }
}

/// Месяц пути для альбома «Наш путь».
class OurPathMonth {
  const OurPathMonth({
    required this.year,
    required this.month,
    required this.km,
    required this.refuels,
    required this.liters,
    required this.spendRub,
    required this.daysDriven,
  });

  final int year;
  final int month;
  final int km;
  final int refuels;
  final double liters;
  final int spendRub;
  final int daysDriven;

  bool get isEmpty => km == 0 && refuels == 0 && spendRub == 0;

  String get title {
    const names = [
      'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
      'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
    ];
    return '${names[month - 1]} $year';
  }
}

class OurPathService {
  OurPathService._();

  static Future<List<OurPathMonth>> load(Car car) async {
    if (car.id <= 0) return const [];
    final prefs = await SharedPreferences.getInstance();
    final ledger = await VirtualOdometerService.readDailyKmLedger(car.id);
    final refuels = EconomyQuickStats._readRefuels(prefs, car.id);

    final byMonth = <(int, int), _Acc>{};
    _Acc acc((int, int) k) => byMonth.putIfAbsent(k, _Acc.new);

    for (final e in ledger.entries) {
      final a = acc((e.key.year, e.key.month));
      a.km += e.value;
      if (e.value > 0) a.daysDriven += 1;
    }
    for (final r in refuels) {
      final d = HubDailyInsightsService._parseDdMmYyyy(r.date);
      if (d == null) continue;
      final a = acc((d.year, d.month));
      a.refuels += 1;
      a.liters += r.volumeLiters;
      a.spendRub += r.costRub;
    }
    final refuelIds = refuels.map((r) => r.id).toSet();
    for (final cat in AppConstants.expenseCategoryIds) {
      final k = '${AppConstants.expensesPrefix}${car.id}_$cat';
      for (final s in prefs.getStringList(k) ?? const <String>[]) {
        try {
          final m = Map<String, dynamic>.from(jsonDecode(s) as Map);
          final id = (m['id'] ?? '').toString();
          // Топливо, уже учтённое как заправка, не дублируем.
          if (cat == 'fuel' && refuelIds.contains('fuel_$id')) continue;
          final d = HubDailyInsightsService._parseDdMmYyyy(m['date']?.toString());
          if (d == null) continue;
          final a = m['amountRub'];
          final amount = a is int ? a : int.tryParse('$a') ?? 0;
          if (amount > 0) acc((d.year, d.month)).spendRub += amount;
        } catch (_) {}
      }
    }

    final keys = byMonth.keys.toList()
      ..sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : b.$2.compareTo(a.$2));
    return [
      for (final k in keys)
        OurPathMonth(
          year: k.$1,
          month: k.$2,
          km: byMonth[k]!.km,
          refuels: byMonth[k]!.refuels,
          liters: byMonth[k]!.liters,
          spendRub: byMonth[k]!.spendRub,
          daysDriven: byMonth[k]!.daysDriven,
        ),
    ].where((m) => !m.isEmpty).toList();
  }
}

class _Acc {
  int km = 0;
  int refuels = 0;
  double liters = 0;
  int spendRub = 0;
  int daysDriven = 0;
}
