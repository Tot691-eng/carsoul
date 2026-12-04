import '../local_store.dart';
import '../services/service_due_notices.dart';
import '../services/service_interval_store.dart';
import '../services/service_wear_calculator.dart';
import '../services/virtual_odometer_service.dart';
import 'parts_vocab.dart';

/// Локальный ответ про износ / регламент (slim Android ServiceComponentMatcher).
class HubWearChatReply {
  HubWearChatReply._();

  static bool isWearOrMaintenanceQuery(String text) {
    final t = text.trim().toLowerCase().replaceAll('ё', 'е');
    if (t.isEmpty) return false;
    if (RegExp(
      r'когда.{0,28}(масл|колодк|шин|фильтр|свеч|менять|замен)',
    ).hasMatch(t)) {
      return true;
    }
    const cues = [
      'износ',
      'изношен',
      'осталось',
      'когда менять',
      'пора менять',
      'сколько осталось',
      'до замены',
      'ресурс',
      'интервал замен',
      'по сервису',
      'регламент',
      'техобслуж',
    ];
    for (final c in cues) {
      if (t.contains(c)) return true;
    }
    const parts = [
      'масл',
      'колодк',
      'шин',
      'фильтр',
      'свеч',
      'тормоз',
      'дворник',
      'акб',
      'антифриз',
    ];
    for (final p in parts) {
      if (t.contains(p) && (t.contains('?') || t.contains('когда'))) return true;
    }
    return false;
  }

  static List<String> _matchIds(String text) {
    final t = text.toLowerCase().replaceAll('ё', 'е');
    final ids = <String>{};
    if (t.contains('масл') && !t.contains('акпп') && !t.contains('кпп')) {
      ids.add('oil');
    }
    if (t.contains('колодк')) {
      if (t.contains('зад')) {
        ids.add('brakes_rear');
      } else {
        ids.add('brakes_front');
      }
    }
    if (t.contains('шин') || t.contains('резин')) ids.add('tires');
    if (t.contains('воздушн') && t.contains('фильтр')) ids.add('air_filter');
    if (t.contains('салонн') && t.contains('фильтр')) ids.add('cabin_filter');
    if (t.contains('свеч')) ids.add('spark_plugs');
    if (t.contains('дворник') || t.contains('щетк')) ids.add('wipers');
    final pv = PartsVocab.match(text);
    if (pv != null && ServiceWearCalculator.intervalKm.containsKey(pv.$1)) {
      ids.add(pv.$1);
    }
    if (ids.isEmpty) {
      return ServiceWearCalculator.intervalKm.keys.toList();
    }
    return ids.toList();
  }

  static const _names = <String, String>{
    'oil': 'масло',
    'brakes_front': 'передние колодки',
    'brakes_rear': 'задние колодки',
    'tires': 'шины',
    'air_filter': 'воздушный фильтр',
    'cabin_filter': 'салонный фильтр',
    'fuel_filter': 'топливный фильтр',
    'spark_plugs': 'свечи',
    'atf': 'масло КПП',
    'coolant': 'антифриз',
    'battery': 'АКБ',
    'brake_fluid': 'тормозную жидкость',
    'wipers': 'дворники',
    'water_pump': 'помпу',
  };

  static Future<String> buildReply({
    required int carId,
    required String userText,
    required Map<String, dynamic>? car,
  }) async {
    if (carId <= 0) {
      return 'Выбери машину — тогда скажу по износу из локального сервиса.';
    }
    final dates = await LocalStore.loadComponentDates(carId);
    final mileages = await LocalStore.loadComponentMileages(carId);
    final mileageRaw =
        car?['mileage'] ?? car?['odometer_km'] ?? car?['current_mileage'] ?? 0;
    final fallback = mileageRaw is num
        ? mileageRaw.round()
        : int.tryParse('$mileageRaw') ?? 0;
    final km = await VirtualOdometerService.getEffectiveMileage(
      carId: carId,
      fallbackBaseMileage: fallback,
    );
    final oilRaw = car?['oil_change_interval'];
    final oilInterval = oilRaw is num ? oilRaw.round() : int.tryParse('$oilRaw');
    final kmOverrides = await ServiceIntervalStore.loadIntervalKm(carId);
    final ids = _matchIds(userText);
    final lines = <String>[];

    for (final id in ids.take(4)) {
      final interval = ServiceIntervalStore.resolveIntervalKm(
        id,
        overrides: kmOverrides,
        oilIntervalKm: oilInterval,
      );
      final lastKm = mileages[id] ?? (dates[id] == null ? fallback : null);
      final wear = ServiceWearCalculator.wearProgress(
        componentId: id,
        currentMileage: km,
        lastDates: dates,
        lastMileageAtReplace: mileages[id],
        baselineInstallKm: fallback > 0 ? fallback : null,
        oilIntervalKm: oilInterval,
      );
      final name = _names[id] ?? id;
      if (wear == null && dates[id] == null) {
        lines.add(
          '$name: нет даты замены — отметь в «Сервис», тогда посчитаю остаток.',
        );
        continue;
      }
      if (wear != null) {
        final pct = (wear * 100).round();
        if (lastKm != null && interval > 0) {
          final left = interval - (km - lastKm);
          if (left <= 0) {
            lines.add(
              '$name: интервал ~$interval км пройден (износ ~$pct%). Пора в сервис.',
            );
          } else {
            lines.add('$name: осталось ~$left км (износ ~$pct%).');
          }
        } else {
          lines.add('$name: износ ~$pct% по локальным данным.');
        }
      }
    }

    if (lines.isEmpty) {
      final notices = ServiceDueNotices.collect(
        carId: carId,
        mileage: km,
        lastDates: dates,
        lastMileageById: mileages,
        baselineInstallKm: fallback > 0 ? fallback : null,
        oilIntervalKm: oilInterval,
      );
      final strip = ServiceDueNotices.stripLine(notices);
      if (strip != null) return 'По сервису: $strip. Подробнее — вкладка «Сервис».';
      return 'По локальным данным всё в пределах интервалов. Детали — в «Сервис».';
    }

    if (ids.length > 4) {
      lines.add('Ещё узлы — во вкладке «Сервис».');
    }
    return lines.join('\n');
  }
}