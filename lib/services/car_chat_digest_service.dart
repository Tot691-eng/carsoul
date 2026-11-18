import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import '../utils/constants.dart';
import '../utils/time_aware_greeting.dart';
import 'car_life_engagement_service.dart';
import 'service_interval_store.dart';
import 'virtual_odometer_service.dart';

/// Ежедневные и недельные сообщения в чат от машины (польза + удержание).
class CarChatDigestService {
  CarChatDigestService._();

  static String _todayKeyLocal() {
    final d = DateTime.now().toLocal();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static String _yesterdayDdMmYyyy() {
    final y = DateTime.now().subtract(const Duration(days: 1));
    return '${y.day.toString().padLeft(2, '0')}.${y.month.toString().padLeft(2, '0')}.${y.year}';
  }

  static Future<int?> _minKmToService(Car car, int currentMileage, SharedPreferences prefs) async {
    final mileageKey = 'car_${car.id}_${AppConstants.componentMileageSuffix}';
    final mileageJson = prefs.getString(mileageKey);
    final lastMileageByComponent = mileageJson != null
        ? Map<String, dynamic>.from(jsonDecode(mileageJson) as Map)
        : <String, dynamic>{};
    int? minRemaining;
    final intervalKmOverrides = ServiceIntervalStore.readIntervalKm(prefs, car.id);
    final oilInterval = ServiceIntervalStore.resolveIntervalKm(
      car,
      'oil',
      intervalKmOverrides,
    );
    for (final id in AppConstants.serviceComponentIds) {
      final lastKmAny = lastMileageByComponent[id];
      final lastKm = lastKmAny is int ? lastKmAny : int.tryParse(lastKmAny?.toString() ?? '');
      final intervalKm = ServiceIntervalStore.resolveIntervalKm(
        car,
        id,
        intervalKmOverrides,
      );
      if (lastKm == null) continue;
      final nextAt = lastKm + intervalKm;
      final remaining = nextAt - currentMileage;
      if (minRemaining == null || remaining < minRemaining) {
        minRemaining = remaining;
      }
    }
    if (minRemaining == null) {
      return oilInterval - (currentMileage % oilInterval);
    }
    return minRemaining;
  }

  /// Одно сообщение «день с машиной»: пробег, вчерашние траты, погода, до ТО.
  static Future<CarEngagementMessage?> maybeDailyCarMessage({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    final day = _todayKeyLocal();
    final flag = 'car_${car.id}_daily_car_digest_$day';
    if (prefs.getBool(flag) == true) return null;

    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );

    final yKey = _yesterdayDdMmYyyy();
    int totalRub = 0;
    int count = 0;
    for (final cat in AppConstants.expenseCategoryIds) {
      final k = '${AppConstants.expensesPrefix}${car.id}_$cat';
      final raw = prefs.getStringList(k) ?? const <String>[];
      for (final s in raw) {
        try {
          final m = jsonDecode(s);
          if (m is! Map) continue;
          if ((m['date'] ?? '').toString() != yKey) continue;
          final amountAny = m['amountRub'];
          final amount = amountAny is int ? amountAny : int.tryParse(amountAny?.toString() ?? '') ?? 0;
          if (amount > 0) {
            totalRub += amount;
            count++;
          }
        } catch (_) {}
      }
    }

    final lastAddr = (prefs.getString('car_${car.id}_last_address') ?? '').trim();
    String? wxLine;
    final wxRaw = prefs.getString('car_${car.id}_weather_snapshot');
    if (wxRaw != null && wxRaw.isNotEmpty) {
      try {
        final m = Map<String, dynamic>.from(jsonDecode(wxRaw) as Map);
        final at = DateTime.tryParse(m['fetched_at']?.toString() ?? '');
        if (at != null && DateTime.now().difference(at) < const Duration(hours: 4)) {
          final t = (m['temperature_c'] as num?)?.round();
          final icon = (m['icon_key'] ?? '').toString();
          if (t != null) {
            wxLine = 'У меня на улице по прогнозу ~$t°C ($icon).';
          }
        }
      } catch (_) {}
    }

    final kmTo = await _minKmToService(car, effective, prefs);
    String? toLine;
    if (kmTo != null) {
      if (kmTo < 0) {
        toLine = 'По плану обслуживания есть просрочка (~${-kmTo} км до «нормы»).';
      } else if (kmTo < 4000) {
        toLine = 'До ближайшего ориентира по обслуживанию примерно $kmTo км.';
      }
    }

    final isFemale =
        (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase() == 'female';
    final noticed = isFemale ? 'заметила' : 'заметил';
    final greet = TimeAwareGreeting.shortGreeting(DateTime.now());

    final parts = <String>[
      greet,
      'Сегодня мой пробег в приложении — $effective км.',
    ];
    if (totalRub > 0) {
      parts.add('Вчера я $noticed $count ${count == 1 ? 'трату' : count < 5 ? 'траты' : 'трат'} на $totalRub ₽.');
    }
    if (lastAddr.isNotEmpty) {
      parts.add('Последний адрес по телематике: $lastAddr.');
    }
    if (wxLine != null) parts.add(wxLine);
    if (toLine != null) parts.add(toLine);
    parts.add('Если нужно — загляни в сервис или экономику, или просто напиши мне.');

    final displayName = car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();

    return CarEngagementMessage(
      text: '${parts.join(' ')}\n\n— $displayName',
      emotion: ChatMessageEmotion.joy,
      actionLabel: totalRub > 0 ? 'Открыть экономику' : null,
      actionType: totalRub > 0 ? 'open_economy' : null,
    );
  }

  static Future<void> markDailyDelivered(SharedPreferences prefs, int carId) async {
    if (carId <= 0) return;
    await prefs.setBool('car_${carId}_daily_car_digest_${_todayKeyLocal()}', true);
  }

  /// Раз в 7+ дней: топливо, напоминание о ТО.
  static Future<CarEngagementMessage?> maybeWeeklySnapshotMessage({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    final lastS = prefs.getString('car_${car.id}_weekly_snapshot_last');
    final last = lastS != null ? DateTime.tryParse(lastS) : null;
    if (last != null && DateTime.now().difference(last) < const Duration(days: 3)) {
      return null;
    }

    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );

    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    int fuelRub = 0;
    double liters = 0;

    final refKey = '${AppConstants.refuelsPrefix}${car.id}';
    final refList = prefs.getStringList(refKey) ?? const <String>[];
    for (final s in refList) {
      try {
        final m = jsonDecode(s) as Map<String, dynamic>;
        final ds = (m['date'] ?? '').toString().trim();
        final parts = ds.split('.');
        if (parts.length != 3) continue;
        final d = int.tryParse(parts[0]);
        final mo = int.tryParse(parts[1]);
        final y = int.tryParse(parts[2]);
        if (d == null || mo == null || y == null) continue;
        final dt = DateTime(y, mo, d);
        if (dt.isBefore(cutoff)) continue;
        final cost = (m['costRub'] as num?)?.toInt() ?? int.tryParse('${m['costRub']}') ?? 0;
        final vol = (m['volumeLiters'] as num?)?.toDouble() ?? double.tryParse('${m['volumeLiters']}') ?? 0;
        fuelRub += cost;
        liters += vol;
      } catch (_) {}
    }

    final fuelExpKey = '${AppConstants.expensesPrefix}${car.id}_fuel';
    final expList = prefs.getStringList(fuelExpKey) ?? const <String>[];
    for (final s in expList) {
      try {
        final m = jsonDecode(s) as Map<String, dynamic>;
        if ((m['date'] ?? '').toString().trim().length < 8) continue;
        final parts = (m['date'] ?? '').toString().split('.');
        if (parts.length != 3) continue;
        final d = int.tryParse(parts[0]);
        final mo = int.tryParse(parts[1]);
        final y = int.tryParse(parts[2]);
        if (d == null || mo == null || y == null) continue;
        final dt = DateTime(y, mo, d);
        if (dt.isBefore(cutoff)) continue;
        final amountAny = m['amountRub'];
        final amount = amountAny is int ? amountAny : int.tryParse(amountAny?.toString() ?? '') ?? 0;
        fuelRub += amount;
      } catch (_) {}
    }

    final kmTo = await _minKmToService(car, effective, prefs);
    final kmLine = kmTo == null
        ? ''
        : kmTo < 0
            ? 'Обслуживание по плану с отставанием ~${-kmTo} км.'
            : 'До ориентира по обслуживанию порядка $kmTo км.';

    final litLine = liters > 0 ? ' Заправок на ~${liters.toStringAsFixed(0)} л по записям.' : '';
    final fuelLine = fuelRub > 0
        ? 'За неделю по топливу (заправки + расходы «Топливо») вышло примерно $fuelRub ₽.$litLine'
        : 'За неделю записей по топливу мало — если заправлялся, можно внести в чат или экономику.$litLine';

    final displayName = car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    await prefs.setString('car_${car.id}_weekly_snapshot_last', DateTime.now().toIso8601String());

    return CarEngagementMessage(
      text: 'Недельный снимок: $fuelLine ${kmLine.isNotEmpty ? kmLine : ''}\n\n— $displayName',
      emotion: ChatMessageEmotion.care,
      actionLabel: 'Открыть экономику',
      actionType: 'open_economy',
    );
  }
}
