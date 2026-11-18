import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../models/car.dart';
import '../providers/auth_provider.dart';
import 'constants.dart';

/// Флаги незавершённых / тестовых разделов и режима Free.
///
/// Без галки в админке («Белый список») скрыто:
/// — опрос тестировщиков и фазы разработки
/// — эвакуатор
/// — в «Давай экономить»: раздел «Экономия» и расчёт КБМ
///
/// Выбор карт (Яндекс / 2ГИС raster / OSM) снова доступен всем.
///
/// Всем доступно: «Заправки», «ОСАГО и страховки» (ОСАГО + заявка КАСКО).
/// «Мой гараж» доступен всем (см. [showMyGarage]).
///
/// Тариф Free: ежедневник без трекера — телематика автомобиля и дистанционные
/// команды скрыты / ведут на экран преимуществ трекера.
class FeatureFlags {
  FeatureFlags._();

  /// Полный UI для тестировщиков (preview_whitelist с сервера).
  static bool showIncompleteFeatures(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    return auth.previewWhitelist;
  }

  /// То же с подпиской на изменения.
  static bool showIncompleteFeaturesWatch(BuildContext context) {
    return context.watch<AuthProvider>().previewWhitelist;
  }

  /// Тариф Free (ежедневник без трекера).
  static bool isFreeTier(BuildContext context) {
    return Provider.of<AuthProvider>(context, listen: false).isFreeTier;
  }

  static bool isFreeTierWatch(BuildContext context) {
    return context.watch<AuthProvider>().isFreeTier;
  }

  /// Есть ли привязанный телематический трекер у автомобиля.
  static bool carHasTracker(Car car) {
    final d = car.deviceId.trim();
    if (d.isEmpty || d == '0') return false;
    final lower = d.toLowerCase();
    if (lower.startsWith('demo') || lower == 'none' || lower == 'null') {
      return false;
    }
    return true;
  }

  /// Аппаратные сценарии трекера (место авто, напряжение, команды).
  static bool showTrackerHardware(BuildContext context, Car car) {
    if (isFreeTier(context)) return false;
    return carHasTracker(car);
  }

  static bool showTrackerHardwareWatch(BuildContext context, Car car) {
    if (isFreeTierWatch(context)) return false;
    return carHasTracker(car);
  }

  /// «Мой гараж» — в общем доступе (в т.ч. Free).
  static bool showMyGarage(BuildContext context) => true;

  /// «Заправки» в панели экономики — доступны всем.
  static bool showEconomyFuelDeals(BuildContext context) {
    return AppConstants.showEconomyFuelDeals;
  }

  /// «ОСАГО и страховки» — доступны всем.
  static bool showEconomyInsurance(BuildContext context) => true;

  /// Раздел «Экономия» (аналитика) — только тестировщики.
  static bool showEconomySavings(BuildContext context) {
    return showIncompleteFeaturesWatch(context);
  }

  /// Расчёт КБМ — только тестировщики.
  static bool showKbmCheck(BuildContext context) {
    return showIncompleteFeaturesWatch(context);
  }

  /// @deprecated Используйте [showEconomyInsurance] / [showEconomySavings].
  static bool showEconomyExtraActions(BuildContext context) {
    return showEconomyInsurance(context) || showEconomySavings(context);
  }
}
