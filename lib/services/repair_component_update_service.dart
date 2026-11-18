import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/repair_entry.dart';
import '../utils/constants.dart';

/// Распознавание работ из истории ремонтов и аккуратное обновление «Состояние компонентов»
/// (не перезаписываем данные, если в сервисе уже указана более поздняя замена).
class RepairComponentUpdateService {
  RepairComponentUpdateService._();

  /// Короткие названия для диалога (как на экране сервиса).
  static const Map<String, String> componentTitles = {
    'oil': 'Масло двигателя',
    'brakes': 'Тормозные колодки',
    'brake_discs': 'Тормозные диски',
    'brake_fluid': 'Тормозная жидкость',
    'tires': 'Шины',
    'air_filter': 'Воздушный фильтр',
    'cabin_filter': 'Салонный фильтр',
    'fuel_filter': 'Топливный фильтр',
    'spark_plugs': 'Свечи зажигания / накала',
    'atf': 'Масло коробки передач',
    'timing_belt': 'Ремни/цепи и ролики',
    'accessory_belt': 'Ремень навесного оборудования',
    'coolant': 'Охлаждающая жидкость',
    'power_steering': 'Жидкость ГУР',
    'wipers': 'Щётки стеклоочистителей',
    'battery': 'Аккумулятор',
  };

  /// Подстроки (нормализованный текст работы). Достаточно одного совпадения.
  static final Map<String, List<String>> _synonyms = {
    'oil': [
      'масло мотор',
      'масло двигател',
      'моторн масл',
      'замен масл',
      'замена масла',
      'масла двигат',
      'масло двиг',
      'маслом двиг',
      'engine oil',
      'motor oil',
      'смена масл',
      'масло и фильтр',
      'масло+фильтр',
    ],
    'brakes': [
      'колодк',
      'тормозн колод',
      'колодки',
      'brake pad',
    ],
    'brake_discs': [
      'тормозн диск',
      'тормоз диск',
      'диск тормоз',
      'ротор',
      'brake disc',
      'brake rotor',
      'замена диск',
    ],
    'brake_fluid': [
      'тормозн жидк',
      'тормозная жидк',
      'brake fluid',
      'dot 4',
      'dot4',
    ],
    'tires': [
      'шин',
      'резин',
      'покрыш',
      'tire',
      'tyre',
      'колес',
    ],
    'air_filter': [
      'воздушн фильтр',
      'возд фильтр',
      'air filter',
    ],
    'cabin_filter': [
      'салонн фильтр',
      'салон фильтр',
      'кабин фильтр',
      'cabin filter',
      'фильтр салон',
    ],
    'fuel_filter': [
      'топливн фильтр',
      'топл фильтр',
      'fuel filter',
    ],
    'spark_plugs': [
      'свеч',
      'spark plug',
      'зажиган',
    ],
    'atf': [
      'акпп',
      'atf',
      'коробк',
      'вариатор',
      'трансмис',
      'масло кпп',
    ],
    'timing_belt': [
      'грм',
      'timing belt',
      'ремень грм',
      'цепь грм',
      'цепь',
      'ролики грм',
    ],
    'accessory_belt': [
      'ремень навес',
      'ремень генератор',
      'поликлин',
      'accessory belt',
    ],
    'coolant': [
      'антифриз',
      'охлаждающ',
      'тосол',
      'coolant',
    ],
    'power_steering': [
      'гур',
      'эур',
      'жидкость гидроусил',
      'power steering',
    ],
    'wipers': [
      'дворник',
      'щетк',
      'щётк',
      'стеклоочист',
      'wiper',
    ],
    'battery': [
      'аккумулятор',
      'акб',
      'battery',
      'батаре',
    ],
  };

  static String _normalize(String s) {
    var t = s.toLowerCase().trim();
    t = t.replaceAll('ё', 'е');
    t = t.replaceAll(RegExp(r'\s+'), ' ');
    return t;
  }

  /// Все id компонентов, на которые указывают названия работ (по синонимам).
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
    }
    return found;
  }

  static DateTime? _parseDdMmYyyy(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    final parts = s.trim().split('.');
    if (parts.length != 3) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return null;
    return DateTime(y, m, d);
  }

  /// Сравнение только календарных дней.
  static int _compareDateOnly(DateTime a, DateTime b) {
    final da = DateTime(a.year, a.month, a.day);
    final db = DateTime(b.year, b.month, b.day);
    return da.compareTo(db);
  }

  /// Можно ли обновить компонент данными из ремонта: не перезаписываем, если в сервисе уже более поздняя замена.
  static bool shouldApplyRepairToComponent({
    required DateTime repairDate,
    required int repairMileage,
    required int? lastMileage,
    required String? lastDateStr,
  }) {
    final lastDt = _parseDdMmYyyy(lastDateStr);
    if (lastDt != null) {
      if (_compareDateOnly(lastDt, repairDate) > 0) {
        return false;
      }
      return true;
    }
    if (lastMileage != null && repairMileage < lastMileage) {
      return false;
    }
    return true;
  }

  /// Компоненты из [matchedIds], которые реально можно обновить этой записью ремонта.
  static Future<List<({String id, String title})>> listEligibleUpdates({
    required Car car,
    required RepairEntry repair,
    required Set<String> matchedIds,
  }) async {
    if (matchedIds.isEmpty) return [];
    final prefs = await SharedPreferences.getInstance();
    final mileageKey = 'car_${car.id}_${AppConstants.componentMileageSuffix}';
    final dateKey = 'car_${car.id}_${AppConstants.componentDateSuffix}';

    Map<String, dynamic> mileageMap = {};
    Map<String, dynamic> dateMap = {};
    final mj = prefs.getString(mileageKey);
    if (mj != null && mj.isNotEmpty) {
      try {
        mileageMap = Map<String, dynamic>.from(jsonDecode(mj) as Map);
      } catch (_) {}
    }
    final dj = prefs.getString(dateKey);
    if (dj != null && dj.isNotEmpty) {
      try {
        dateMap = Map<String, dynamic>.from(jsonDecode(dj) as Map);
      } catch (_) {}
    }

    final repairDate = _parseDdMmYyyy(repair.date);
    if (repairDate == null) return [];

    final out = <({String id, String title})>[];
    for (final id in matchedIds) {
      if (!AppConstants.serviceComponentIds.contains(id)) continue;
      final lm = mileageMap[id];
      final int? lastMileage = lm == null
          ? null
          : (lm is int
              ? lm
              : lm is num
                  ? lm.round()
                  : int.tryParse(lm.toString()));
      final lastDateStr = dateMap[id]?.toString();

      if (shouldApplyRepairToComponent(
        repairDate: repairDate,
        repairMileage: repair.mileage,
        lastMileage: lastMileage,
        lastDateStr: lastDateStr,
      )) {
        out.add((id: id, title: componentTitles[id] ?? id));
      }
    }
    return out;
  }

  /// Записать пробег и дату замены для выбранных компонентов (как ручной ввод в «Сервисе»).
  static Future<void> applyRepairToComponents({
    required Car car,
    required RepairEntry repair,
    required Iterable<String> componentIds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final mileageKey = 'car_${car.id}_${AppConstants.componentMileageSuffix}';
    final dateKey = 'car_${car.id}_${AppConstants.componentDateSuffix}';

    final mj = prefs.getString(mileageKey);
    final mileageMap = mj != null && mj.isNotEmpty
        ? Map<String, dynamic>.from(jsonDecode(mj) as Map)
        : <String, dynamic>{};
    final dj = prefs.getString(dateKey);
    final dateMap = dj != null && dj.isNotEmpty
        ? Map<String, dynamic>.from(jsonDecode(dj) as Map)
        : <String, dynamic>{};

    final rd = _parseDdMmYyyy(repair.date);
    if (rd == null) return;

    final dateFormatted =
        '${rd.day.toString().padLeft(2, '0')}.${rd.month.toString().padLeft(2, '0')}.${rd.year}';

    for (final id in componentIds) {
      if (!AppConstants.serviceComponentIds.contains(id)) continue;
      mileageMap[id] = repair.mileage;
      dateMap[id] = dateFormatted;
    }

    await prefs.setString(mileageKey, jsonEncode(mileageMap));
    await prefs.setString(dateKey, jsonEncode(dateMap));
  }
}
