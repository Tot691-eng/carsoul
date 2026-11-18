import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../providers/distance_unit_provider.dart';
import '../utils/constants.dart';
import '../utils/distance_format.dart';
import '../utils/service_component_matcher.dart';
import 'service_interval_store.dart';
import 'virtual_odometer_service.dart';

/// Факты дня для вечернего «закроем день вместе».
/// Только то, что уже заполнено: пробег по GPS, траты, ориентир по сервису.
class CarDayCloseSnapshot {
  const CarDayCloseSnapshot({
    this.todayKm,
    this.spendRub = 0,
    this.spendCount = 0,
    this.refuelLiters,
    this.serviceHint,
    this.lastAddress,
    this.movementStatus,
    this.moodNote,
    required this.useMiles,
  });

  final int? todayKm;
  final int spendRub;
  final int spendCount;
  final double? refuelLiters;
  final String? serviceHint;
  final String? lastAddress;
  final String? movementStatus;
  final String? moodNote;
  final bool useMiles;

  bool get hasAnyFact =>
      (todayKm != null && todayKm! > 0) ||
      spendRub > 0 ||
      (serviceHint != null && serviceHint!.isNotEmpty) ||
      (lastAddress != null && lastAddress!.isNotEmpty) ||
      (moodNote != null && moodNote!.isNotEmpty);

  String get recapBlock {
    if (!hasAnyFact) return '';
    final lines = <String>['Итог дня:'];
    final fmt = DistanceFormat(useMiles: useMiles);
    if (todayKm != null && todayKm! > 0) {
      lines.add('• ${fmt.mileage(todayKm!)}');
    } else {
      lines.add('• почти не ездили');
    }
    if (spendRub > 0) {
      final fuel = refuelLiters != null && refuelLiters! > 0
          ? 'заправка ${_trimNum(refuelLiters!)} л, '
          : '';
      lines.add('• $fuel${_rub(spendRub)}'
          '${spendCount > 1 ? ' ($spendCount записей)' : ''}');
    }
    if (serviceHint != null && serviceHint!.isNotEmpty) {
      lines.add('• $serviceHint');
    }
    if (lastAddress != null && lastAddress!.isNotEmpty) {
      lines.add('• финиш дня: $lastAddress');
    }
    if (moodNote != null && moodNote!.isNotEmpty) {
      lines.add('• настроение: $moodNote');
    }
    return lines.join('\n');
  }

  String get factsForPolish {
    final parts = <String>[
      'Не включай цифры пробега, трат и сервиса — они добавятся отдельным блоком.',
    ];
    if (todayKm != null && todayKm! > 0) {
      parts.add('сегодня проехали $todayKm км');
    }
    if (spendRub > 0) parts.add('сегодняшние траты $spendRub руб');
    if (serviceHint != null) parts.add(serviceHint!);
    if (lastAddress != null && lastAddress!.isNotEmpty) {
      parts.add('день закончился у точки "$lastAddress"');
    }
    if (moodNote != null && moodNote!.isNotEmpty) parts.add(moodNote!);
    return parts.join('; ');
  }

  String get goodNightRecap {
    if (!hasAnyFact) return '';
    final fmt = DistanceFormat(useMiles: useMiles);
    final bits = <String>[];
    if (todayKm != null && todayKm! > 0) {
      bits.add('за день прошли ${fmt.mileage(todayKm!)}');
    } else if ((movementStatus ?? '').isNotEmpty) {
      bits.add('день был спокойным, без заметного пробега');
    }
    if (spendRub > 0) {
      final spendLine = refuelLiters != null && refuelLiters! > 0
          ? 'на топливо и другие траты ушло ${_rub(spendRub)}'
          : 'по расходам вышло ${_rub(spendRub)}';
      bits.add(spendLine);
    }
    if (serviceHint != null && serviceHint!.isNotEmpty) {
      bits.add(serviceHint!);
    }
    if (lastAddress != null && lastAddress!.isNotEmpty) {
      bits.add('сейчас стою у $lastAddress');
    }
    if (moodNote != null && moodNote!.isNotEmpty) {
      bits.add(moodNote!);
    }
    if (bits.isEmpty) return '';
    return 'Сегодня: ${bits.join('. ')}.';
  }

  static String _trimNum(double v) {
    if (v == v.roundToDouble()) return v.round().toString();
    return v.toStringAsFixed(1);
  }

  static String _rub(int n) {
    final s = n.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('\u00a0');
      buf.write(s[i]);
    }
    return '${buf.toString()} ₽';
  }
}

class CarDayCloseService {
  CarDayCloseService._();

  static String _todayDdMmYyyy() {
    final d = DateTime.now().toLocal();
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  static DateTime _todayKey() {
    final d = DateTime.now().toLocal();
    return DateTime(d.year, d.month, d.day);
  }

  static Future<CarDayCloseSnapshot> load({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    final useMiles = prefs.getBool(DistanceUnitProvider.keyFor(car.id)) ??
        prefs.getBool(AppConstants.distanceUseMilesKey) ??
        false;
    if (car.id <= 0) {
      return CarDayCloseSnapshot(useMiles: useMiles);
    }

    final ledger = await VirtualOdometerService.readDailyKmLedger(car.id);
    final todayKm = ledger[_todayKey()];

    final yKey = _todayDdMmYyyy();
    var spendRub = 0;
    var spendCount = 0;
    double refuelLiters = 0;
    final linkedFuelExpenseIds = <String>{};
    final todayRefuels = <Map<String, dynamic>>[];

    final refKey = '${AppConstants.refuelsPrefix}${car.id}';
    for (final s in prefs.getStringList(refKey) ?? const <String>[]) {
      try {
        final m = jsonDecode(s);
        if (m is! Map) continue;
        if ((m['date'] ?? '').toString().trim() != yKey) continue;
        todayRefuels.add(Map<String, dynamic>.from(m));
        final refuelId = (m['id'] ?? '').toString().trim();
        if (refuelId.startsWith('fuel_') && refuelId.length > 5) {
          linkedFuelExpenseIds.add(refuelId.substring(5));
        }
        final vol = (m['volumeLiters'] as num?)?.toDouble() ??
            double.tryParse('${m['volumeLiters']}') ??
            0;
        if (vol > 0) refuelLiters += vol;
      } catch (_) {}
    }

    for (final cat in AppConstants.expenseCategoryIds) {
      final k = '${AppConstants.expensesPrefix}${car.id}_$cat';
      for (final s in prefs.getStringList(k) ?? const <String>[]) {
        try {
          final m = jsonDecode(s);
          if (m is! Map) continue;
          if ((m['date'] ?? '').toString() != yKey) continue;
          final amountAny = m['amountRub'];
          final amount = amountAny is int
              ? amountAny
              : int.tryParse(amountAny?.toString() ?? '') ?? 0;
          if (amount > 0) {
            spendRub += amount;
            spendCount += 1;
          }
        } catch (_) {}
      }
    }

    for (final m in todayRefuels) {
      final refuelId = (m['id'] ?? '').toString().trim();
      final linkedExpenseId =
          refuelId.startsWith('fuel_') && refuelId.length > 5
              ? refuelId.substring(5)
              : null;
      if (linkedExpenseId != null && linkedFuelExpenseIds.contains(linkedExpenseId)) {
        continue;
      }
      final cost = (m['costRub'] as num?)?.toInt() ??
          int.tryParse('${m['costRub']}') ??
          0;
      if (cost > 0) {
        spendRub += cost;
        spendCount += 1;
      }
    }

    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );
    final serviceHint = await _serviceHint(
      car: car,
      prefs: prefs,
      currentMileage: effective,
      useMiles: useMiles,
    );
    final lastAddress =
        (prefs.getString('car_${car.id}_last_address') ?? '').trim();
    final movementStatus =
        (prefs.getString('car_${car.id}_movement_status') ?? '').trim();
    final moodNote = _moodHint(
      todayKm: todayKm,
      spendRub: spendRub,
      serviceHint: serviceHint,
      isFemale: (prefs.getString('car_${car.id}_car_gender') ?? '')
              .trim()
              .toLowerCase() ==
          'female',
    );

    return CarDayCloseSnapshot(
      todayKm: todayKm,
      spendRub: spendRub,
      spendCount: spendCount,
      refuelLiters: refuelLiters > 0 ? refuelLiters : null,
      serviceHint: serviceHint,
      lastAddress: lastAddress.isNotEmpty ? lastAddress : null,
      movementStatus: movementStatus.isNotEmpty ? movementStatus : null,
      moodNote: moodNote,
      useMiles: useMiles,
    );
  }

  static String? _moodHint({
    required int? todayKm,
    required int spendRub,
    required String? serviceHint,
    required bool isFemale,
  }) {
    if (serviceHint != null && serviceHint.isNotEmpty) {
      return isFemale
          ? 'по самочувствию я бодрюсь, но про сервис всё же напоминаю'
          : 'по самочувствию я бодрюсь, но про сервис всё же напоминаю';
    }
    if (todayKm != null && todayKm > 40 && spendRub > 0) {
      return 'день был насыщенный: и дорога была, и забота тоже';
    }
    if (todayKm != null && todayKm > 20) {
      return isFemale
          ? 'день получился живой, я не скучала'
          : 'день получился живой, я не скучал';
    }
    if (spendRub > 0) {
      return 'спасибо за заботу: все траты дня теперь на месте';
    }
    if (todayKm != null && todayKm > 0) {
      return isFemale
          ? 'сегодня немного прокатились, и мне этого уже хватило для настроения'
          : 'сегодня немного прокатились, и мне этого уже хватило для настроения';
    }
    return isFemale
        ? 'день прошёл спокойно, я просто была рядом'
        : 'день прошёл спокойно, я просто был рядом';
  }

  /// Только если по компоненту реально внесена замена (пробег или дата).
  static Future<String?> _serviceHint({
    required Car car,
    required SharedPreferences prefs,
    required int currentMileage,
    required bool useMiles,
  }) async {
    final mileageJson =
        prefs.getString('car_${car.id}_${AppConstants.componentMileageSuffix}');
    final lastMileageByComponent = mileageJson != null
        ? Map<String, dynamic>.from(jsonDecode(mileageJson) as Map)
        : <String, dynamic>{};
    final dateJson =
        prefs.getString('car_${car.id}_${AppConstants.componentDateSuffix}');
    final lastDateByComponent = dateJson != null
        ? Map<String, dynamic>.from(jsonDecode(dateJson) as Map)
        : <String, dynamic>{};

    final intervalKmOverrides = ServiceIntervalStore.readIntervalKm(prefs, car.id);
    final fmt = DistanceFormat(useMiles: useMiles);

    String? bestId;
    int? bestRemaining;
    var overdue = false;

    for (final id in AppConstants.serviceComponentIds) {
      final lastKmAny = lastMileageByComponent[id];
      final lastKm =
          lastKmAny is int ? lastKmAny : int.tryParse(lastKmAny?.toString() ?? '');
      final lastDate = (lastDateByComponent[id] ?? '').toString().trim();
      if (lastKm == null && lastDate.isEmpty) continue;

      final intervalKm = ServiceIntervalStore.resolveIntervalKm(
        car,
        id,
        intervalKmOverrides,
      );
      if (lastKm == null || intervalKm <= 0) continue;
      final remaining = (lastKm + intervalKm) - currentMileage;
      if (bestRemaining == null || remaining < bestRemaining) {
        bestRemaining = remaining;
        bestId = id;
        overdue = remaining < 0;
      }
    }
    if (bestId == null || bestRemaining == null) return null;

    final name = ServiceComponentMatcher.displayName(bestId).toLowerCase();
    if (overdue) {
      return 'по сервису просрочка: $name (~${fmt.mileage(-bestRemaining)})';
    }
    if (bestRemaining < 4000) {
      return 'до замены ($name) примерно ${fmt.mileage(bestRemaining)}';
    }
    return null;
  }
}
