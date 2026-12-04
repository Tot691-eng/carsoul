import '../local_store.dart';
import '../utils/service_component_map.dart';
import 'service_wear_calculator.dart';

/// Распознавание работ из ремонта → обновление дат компонентов (slim Android).
class RepairComponentUpdateService {
  RepairComponentUpdateService._();

  static const componentTitles = <String, String>{
    'oil': 'Масло двигателя',
    'brakes_front': 'Колодки передние',
    'brakes_rear': 'Колодки задние',
    'brake_fluid': 'Тормозная жидкость',
    'tires': 'Шины',
    'air_filter': 'Воздушный фильтр',
    'cabin_filter': 'Салонный фильтр',
    'fuel_filter': 'Топливный фильтр',
    'spark_plugs': 'Свечи',
    'atf': 'Масло КПП',
    'coolant': 'Охлаждающая жидкость',
    'wipers': 'Щётки',
    'battery': 'Аккумулятор',
    'water_pump': 'Помпа',
  };

  static final _synonyms = <String, List<String>>{
    'oil': [
      'масло мотор',
      'масло двигател',
      'моторн масл',
      'замен масл',
      'замена масла',
      'engine oil',
      'motor oil',
    ],
    'brakes_front': ['колодк перед', 'передн колод'],
    'brakes_rear': ['колодк зад', 'задн колод'],
    'brake_fluid': ['тормозн жидк', 'brake fluid', 'dot 4', 'dot4'],
    'tires': ['шин', 'резин', 'покрыш', 'tire', 'tyre', 'колес'],
    'air_filter': ['воздушн фильтр', 'air filter'],
    'cabin_filter': ['салонн фильтр', 'cabin filter', 'фильтр салон'],
    'fuel_filter': ['топливн фильтр', 'fuel filter'],
    'spark_plugs': ['свеч', 'spark plug', 'зажиган'],
    'atf': ['акпп', 'atf', 'коробк', 'вариатор', 'масло кпп'],
    'coolant': ['антифриз', 'охлаждающ', 'тосол', 'coolant'],
    'wipers': ['дворник', 'щетк', 'щётк', 'стеклоочист', 'wiper'],
    'battery': ['аккумулятор', 'акб', 'battery'],
    'water_pump': ['помп', 'water pump'],
  };

  static String _normalize(String s) {
    var t = s.toLowerCase().trim().replaceAll('ё', 'е');
    t = t.replaceAll(RegExp(r'\s+'), ' ');
    return t;
  }

  static Set<String> matchComponentsFromWorkNames(Iterable<String> workNames) {
    final found = <String>{};
    for (final raw in workNames) {
      final n = _normalize(raw);
      if (n.isEmpty) continue;
      for (final e in _synonyms.entries) {
        for (final key in e.value) {
          if (n.contains(key)) {
            found.add(e.key);
            break;
          }
        }
      }
      // Fallback to single-id heuristic.
      final guessed = ServiceComponentMap.guessId(raw);
      if (guessed != null) found.add(guessed);
      if (n.contains('колодк') &&
          !found.contains('brakes_front') &&
          !found.contains('brakes_rear')) {
        found.add('brakes_front');
      }
    }
    return found;
  }

  static bool shouldApplyRepairToComponent({
    required DateTime repairDate,
    required String? lastDateStr,
  }) {
    final lastDt = ServiceWearCalculator.parseDdMmYyyy(lastDateStr);
    if (lastDt == null) return true;
    final da = DateTime(repairDate.year, repairDate.month, repairDate.day);
    final db = DateTime(lastDt.year, lastDt.month, lastDt.day);
    return !db.isAfter(da);
  }

  static Future<List<({String id, String title})>> listEligibleUpdates({
    required Object? carId,
    required DateTime repairDate,
    required Set<String> matchedIds,
  }) async {
    if (matchedIds.isEmpty) return [];
    final dates = await LocalStore.loadComponentDates(carId);
    final out = <({String id, String title})>[];
    for (final id in matchedIds) {
      if (!componentTitles.containsKey(id) &&
          !ServiceComponentMap.ids.contains(id)) {
        continue;
      }
      if (shouldApplyRepairToComponent(
        repairDate: repairDate,
        lastDateStr: dates[id],
      )) {
        out.add((id: id, title: componentTitles[id] ?? id));
      }
    }
    return out;
  }

  static Future<void> applyRepairToComponents({
    required Object? carId,
    required DateTime repairDate,
    required Iterable<String> componentIds,
    int? repairMileage,
  }) async {
    final dates = await LocalStore.loadComponentDates(carId);
    final label =
        '${repairDate.day.toString().padLeft(2, '0')}.'
        '${repairDate.month.toString().padLeft(2, '0')}.'
        '${repairDate.year}';
    for (final id in componentIds) {
      dates[id] = label;
    }
    await LocalStore.saveComponentDates(carId, dates);
    if (repairMileage != null && repairMileage > 0) {
      final miles = await LocalStore.loadComponentMileages(carId);
      for (final id in componentIds) {
        miles[id] = repairMileage;
      }
      await LocalStore.saveComponentMileages(carId, miles);
    }
  }
}
