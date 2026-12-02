import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../navigation/vehicle_position_settings.dart';
import '../providers/distance_unit_provider.dart';
import '../providers/map_provider_settings.dart';
import '../providers/theme_mode_provider.dart';
import '../screens/economy_fuel_deals_screen.dart';
import '../screens/economy_insurance_deals_screen.dart';
import '../screens/economy_savings_screen.dart';
import '../screens/economy_screen.dart';
import '../screens/family_access_screen.dart';
import '../screens/fuel_detail_screen.dart';
import '../screens/garage_chat_list_screen.dart';
import '../screens/garage_friends_screen.dart';
import '../screens/maintenance_expenses_screen.dart';
import '../screens/nearest_inspection_stations_screen.dart';
import '../screens/nearest_service_stations_screen.dart';
import '../screens/osago_calculator_screen.dart';
import '../screens/our_path_screen.dart';
import '../screens/phases_screen.dart';
import '../screens/privacy_policy_screen.dart';
import '../screens/tracker_benefits_screen.dart';
import '../screens/user_account_screen.dart';
import '../utils/constants.dart';
import '../utils/feature_flags.dart';
import '../widgets/service_actions_panel.dart';
import 'carsoul_command_registry.dart';
import 'sos_client.dart';

/// Голосовой запуск экранов и переключателей, у которых раньше была только кнопка.
/// Экраны и методы те же, что вызывают кнопки: своего состояния здесь нет.
class VoiceScreenLauncher {
  VoiceScreenLauncher._();

  static void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  /// Ответ машины или null, если действию нужно состояние главного экрана.
  static Future<String?> run(
    BuildContext context,
    CarsoulAppAction action, {
    required Car car,
    int daysTogether = 0,
    int kmTogether = 0,
    VoidCallback? onShowStoOnMap,
  }) async {
    switch (action) {
      // —— Экономика ——
      case CarsoulAppAction.fuelDeals:
        if (!FeatureFlags.showEconomyFuelDeals(context)) return null;
        _push(context, EconomyFuelDealsScreen(car: car));
        return 'Открываю заправки и цены на топливо.';
      case CarsoulAppAction.insuranceDeals:
        _push(context, EconomyInsuranceDealsScreen(car: car));
        return 'Открываю ОСАГО и страховки.';
      case CarsoulAppAction.osagoCalculator:
        _push(context, OsagoCalculatorScreen(car: car));
        return 'Открываю калькулятор ОСАГО.';
      case CarsoulAppAction.savings:
        // Раздел открыт не всем аккаунтам — голосом так же, как кнопкой.
        if (!FeatureFlags.showIncompleteFeatures(context)) return null;
        _push(context, EconomySavingsScreen(car: car));
        return 'Открываю экономию.';
      case CarsoulAppAction.fuelDetail:
        _push(context, FuelDetailScreen(car: car));
        return 'Открываю заправки и расход топлива.';
      case CarsoulAppAction.maintenanceExpenses:
        _push(context, MaintenanceExpensesScreen(car: car));
        return 'Открываю расходы на обслуживание и ремонт.';
      case CarsoulAppAction.expenseInsurance:
        return _category(
            context, car, 'insurance', 'Страховка', Icons.shield_outlined);
      case CarsoulAppAction.expenseParking:
        return _category(
            context, car, 'parking', 'Парковка', Icons.local_parking_outlined);
      case CarsoulAppAction.expenseTollRoads:
        return _category(
            context, car, 'toll_roads', 'Платные дороги', Icons.toll_outlined);
      case CarsoulAppAction.expenseTaxes:
        return _category(
            context, car, 'taxes', 'Налоги', Icons.receipt_long_outlined);
      case CarsoulAppAction.expenseWash:
        return _category(
            context, car, 'wash', 'Мойка', Icons.local_car_wash_outlined);
      case CarsoulAppAction.expenseFines:
        return _category(context, car, 'fines', 'Штрафы', Icons.gavel_outlined);

      // —— Сервис ——
      case CarsoulAppAction.serviceStations:
        _push(context, NearestServiceStationsScreen(onShowOnMap: onShowStoOnMap));
        return 'Открываю запись на СТО: выбери сервис рядом.';
      case CarsoulAppAction.inspectionStations:
        _push(context, const NearestInspectionStationsScreen());
        return 'Открываю пункты техосмотра рядом.';
      case CarsoulAppAction.evacuator:
        // Кнопка эвакуатора есть не у всех аккаунтов — голосом так же.
        if (!FeatureFlags.showIncompleteFeatures(context)) return null;
        showEvacuatorOptions(context);
        return 'Открываю вызов эвакуатора.';

      // —— Машина и гараж ——
      case CarsoulAppAction.familyAccess:
        _push(context, FamilyAccessScreen(car: car));
        return 'Открываю семейный доступ.';
      case CarsoulAppAction.ourPath:
        _push(
          context,
          OurPathScreen(
            car: car,
            daysTogether: daysTogether,
            kmTogether: kmTogether,
          ),
        );
        return 'Открываю «Наш путь».';
      case CarsoulAppAction.trackerBenefits:
        TrackerBenefitsScreen.open(context);
        return 'Показываю, что даёт трекер.';
      case CarsoulAppAction.garageFriends:
        _push(context, const GarageFriendsScreen());
        return 'Открываю друзей.';
      case CarsoulAppAction.garageChats:
        _push(context, const GarageChatListScreen());
        return 'Открываю чаты гаража.';
      case CarsoulAppAction.userAccount:
        _push(context, const UserAccountScreen());
        return 'Открываю твой аккаунт.';

      // —— Голос навигатора ——
      case CarsoulAppAction.navVoiceOn:
      case CarsoulAppAction.navVoiceOff:
        final on = action == CarsoulAppAction.navVoiceOn;
        final prefs = await SharedPreferences.getInstance();
        await VehiclePositionSettings.instance.setVoice(prefs, on);
        return on
            ? 'Голос навигатора включён.'
            : 'Голос навигатора выключен.';

      // —— Настройки ——
      case CarsoulAppAction.themeDark:
        await context.read<ThemeModeProvider>().setThemeMode(ThemeMode.dark);
        return 'Включила тёмную тему.';
      case CarsoulAppAction.themeLight:
        await context.read<ThemeModeProvider>().setThemeMode(ThemeMode.light);
        return 'Включила светлую тему.';
      case CarsoulAppAction.themeSystem:
        await context.read<ThemeModeProvider>().setThemeMode(ThemeMode.system);
        return 'Тема теперь как в системе.';
      case CarsoulAppAction.unitsMiles:
        await context.read<DistanceUnitProvider>().setUseMilesFor(car.id, true);
        return 'Показываю пробег в милях.';
      case CarsoulAppAction.unitsKm:
        await context.read<DistanceUnitProvider>().setUseMilesFor(car.id, false);
        return 'Показываю пробег в километрах.';
      case CarsoulAppAction.notificationsAll:
        return _notifications(
            AppConstants.notificationLevelAll, 'Уведомления включены: все.');
      case CarsoulAppAction.notificationsMedium:
        return _notifications(AppConstants.notificationLevelMedium,
            'Оставила только важные уведомления.');
      case CarsoulAppAction.notificationsOff:
        return _notifications(
            AppConstants.notificationLevelOff, 'Уведомления выключены.');
      case CarsoulAppAction.sosNotifyOn:
        await SosClient.setNotificationsEnabled(true);
        return 'Уведомления SOS от друзей включены.';
      case CarsoulAppAction.sosNotifyOff:
        await SosClient.setNotificationsEnabled(false);
        return 'Уведомления SOS от друзей выключены.';
      case CarsoulAppAction.buttonsRight:
        await context.read<MapProviderSettings>().setMapCarMeFabOnRight(true);
        return 'Кнопки карты теперь под правую руку.';
      case CarsoulAppAction.buttonsLeft:
        await context.read<MapProviderSettings>().setMapCarMeFabOnRight(false);
        return 'Кнопки карты теперь под левую руку.';
      case CarsoulAppAction.mapYandex:
        await context
            .read<MapProviderSettings>()
            .setMapProvider(AppConstants.mapProviderYandex);
        return 'Карта переключена на Яндекс.';
      case CarsoulAppAction.map2gis:
        await context
            .read<MapProviderSettings>()
            .setMapProvider(AppConstants.mapProviderTwoGis);
        return 'Карта переключена на 2ГИС.';
      case CarsoulAppAction.mapOsm:
        await context
            .read<MapProviderSettings>()
            .setMapProvider(AppConstants.mapProviderOsm);
        return 'Карта переключена на OSM.';
      case CarsoulAppAction.map3dOn:
        await context.read<MapProviderSettings>().setShow3d(true);
        return 'Включила объёмную карту.';
      case CarsoulAppAction.map3dOff:
        await context.read<MapProviderSettings>().setShow3d(false);
        return 'Карта снова плоская.';
      case CarsoulAppAction.enhancedControlOn:
      case CarsoulAppAction.enhancedControlOff:
        final on = action == CarsoulAppAction.enhancedControlOn;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(AppConstants.enhancedTelemetryControlKey, on);
        return on
            ? 'Усиленный контроль включён.'
            : 'Усиленный контроль выключен.';
      case CarsoulAppAction.shareApp:
        try {
          await Share.share(
            AppConstants.appSharePromoText(),
            subject: 'Car Soul',
            sharePositionOrigin: Rect.zero,
          );
          return 'Открываю «Поделиться».';
        } catch (_) {
          return 'Не получилось открыть «Поделиться».';
        }
      case CarsoulAppAction.privacyPolicy:
        _push(context, const PrivacyPolicyScreen());
        return 'Открываю политику конфиденциальности.';
      case CarsoulAppAction.phases:
        if (!FeatureFlags.showIncompleteFeatures(context)) return null;
        _push(context, const PhasesScreen());
        return 'Открываю фазы разработки.';

      default:
        return null;
    }
  }

  static String _category(
    BuildContext context,
    Car car,
    String id,
    String title,
    IconData icon,
  ) {
    _push(
      context,
      ExpenseCategoryDetailScreen(
        car: car,
        categoryId: id,
        title: title,
        icon: icon,
      ),
    );
    return 'Открываю расходы: ${title.toLowerCase()}.';
  }

  static Future<String> _notifications(String level, String reply) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.notificationLevelKey, level);
    return reply;
  }
}
