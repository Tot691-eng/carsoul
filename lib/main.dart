import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'dart:async';
import 'screens/splash_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_mode_provider.dart';
import 'providers/map_provider_settings.dart';
import 'providers/distance_unit_provider.dart';
import 'services/api_service.dart';
import 'services/mileage_sync_service.dart';
import 'services/car_push_notification_service.dart';
import 'services/car_background_alert_service.dart';
import 'services/car_fcm_service.dart';
import 'services/app_icon_badge_service.dart';
import 'services/osago_calculation_job_service.dart';
import 'services/app_update_service.dart';
import 'utils/app_locale.dart';
import 'utils/constants.dart';
import 'utils/prefs_parsing.dart';
import 'ui/hub_theme.dart';

const String _odometerSyncTask = 'odometer_sync_task';
const String _telemetryAlertTask = 'telemetry_alert_task';

/// Стабильный ключ навигатора: при пересборке [MaterialApp] (смена темы и т.п.)
/// стек маршрутов не должен сбрасываться — иначе снова показывается [SplashScreen] и возможен уход на логин.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    // Оба фоновых задания: одометр и критические алерты.
    if (taskName == _telemetryAlertTask ||
        taskName == _odometerSyncTask ||
        taskName == Workmanager.iOSBackgroundTask) {
      try {
        await CarPushNotificationService.initialize();
        await CarBackgroundAlertService.checkAndNotify();
      } catch (_) {}
    }

    if (taskName != _odometerSyncTask &&
        taskName != Workmanager.iOSBackgroundTask) {
      return true;
    }

    final prefs = await SharedPreferences.getInstance();
    final runUtc = DateTime.now().toUtc().toIso8601String();
    await prefs.setString('odometer_bg_last_run_utc', runUtc);
    try {
      final token = prefs.getString(AppConstants.tokenKey);
      if (token == null || token.isEmpty || token == 'demo_token' || token == 'test2_token') {
        await prefs.setString('odometer_bg_status', 'skip_auth');
        return true;
      }

      final carId = prefs.getInt(AppConstants.selectedCarIdKey);
      if (carId == null || carId <= 0) {
        await prefs.setString('odometer_bg_status', 'skip_no_car');
        return true;
      }

      final api = ApiService();
      api.setToken(token);
      api.setRefreshToken(prefs.getString(AppConstants.refreshTokenKey));
      api.onSessionTokensUpdated = (access, refresh) async {
        final p = await SharedPreferences.getInstance();
        await p.setString(AppConstants.tokenKey, access);
        if (refresh != null && refresh.isNotEmpty) {
          await p.setString(AppConstants.refreshTokenKey, refresh);
        }
      };

      final nowUtc = DateTime.now().toUtc();
      final syncKey = 'car_${carId}_odometer_bg_last_sync_utc';
      final baseFallback = prefsTryGetInt(prefs, 'car_${carId}_mileage_base') ??
          prefsTryGetInt(prefs, 'car_${carId}_mileage') ??
          0;
      await MileageSyncService.syncVirtualOdometerCatchupWithApi(
        api: api,
        carId: carId,
        fallbackBaseMileage: baseFallback,
      );
      await prefs.setString(syncKey, nowUtc.toIso8601String());
      await prefs.setString('car_${carId}_odometer_bg_last_success_utc', nowUtc.toIso8601String());
      await prefs.setString('car_${carId}_odometer_bg_status', 'ok');
      await prefs.remove('car_${carId}_odometer_bg_last_error');
      await prefs.setString('odometer_bg_status', 'ok');
      return true;
    } catch (e) {
      final carId = prefs.getInt(AppConstants.selectedCarIdKey);
      if (carId != null && carId > 0) {
        await prefs.setString('car_${carId}_odometer_bg_status', 'error');
        await prefs.setString('car_${carId}_odometer_bg_last_error', e.toString());
      }
      await prefs.setString('odometer_bg_status', 'error');
      return true;
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Ошибки старта (FCM/Workmanager/пуш) не должны ронять процесс до UI.
  try {
    await CarPushNotificationService.initialize();
  } catch (e, st) {
    debugPrint('push init soft-fail: $e\n$st');
  }
  // Бейдж только после пуш-init (без второго initialize плагина).
  unawaited(AppIconBadgeService.setup());
  unawaited(AppUpdateService.ensureLocalResolved());
  unawaited(OsagoCalculationJobService.instance.restore());
  try {
    // FCM open/getInitialMessage до UI — иначе MainScreen съест пустой pending.
    await CarFcmService.setupHandlers();
  } catch (e, st) {
    debugPrint('FCM setup soft-fail: $e\n$st');
  }
  try {
    await Workmanager().initialize(
      callbackDispatcher,
      isInDebugMode: false,
    );
    await Workmanager().registerPeriodicTask(
      'odometer-sync-periodic',
      _odometerSyncTask,
      frequency: const Duration(minutes: 15),
      initialDelay: const Duration(minutes: 15),
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
    );
    // Отдельный цикл критических алертов (эвакуатор / АКБ) при закрытом приложении.
    await Workmanager().registerPeriodicTask(
      'telemetry-alert-periodic',
      _telemetryAlertTask,
      frequency: const Duration(minutes: 15),
      initialDelay: const Duration(minutes: 5),
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  } catch (e, st) {
    debugPrint('Workmanager soft-fail: $e\n$st');
  }
  runApp(const CarSoulApp());
}

class CarSoulApp extends StatelessWidget {
  const CarSoulApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Основной красный — rgb(179, 0, 0), как в логотипе CarSoul
    const primaryRed = Color(0xFFB30000);

    // Создаём ColorScheme с явным указанием primary цвета (не через fromSeed)
    final lightColorScheme = ColorScheme.light(
      primary: primaryRed,
      onPrimary: Colors.white,
      secondary: primaryRed,
      onSecondary: Colors.white,
      error: primaryRed,
      onError: Colors.white,
    );

    // Тёмная тема — более тёмный фон и почти белый текст для читаемости.
    const darkScaffold = Color(0xFF1E1E1E);
    const darkSurface = Color(0xFF2A2A2A);
    const darkSurfaceVariant = Color(0xFF383838);
    const darkOnSurface = Color(0xFFF2F2F2);
    const darkOnSurfaceVariant = Color(0xFFC8C8C8);
    final darkColorScheme = ColorScheme.dark(
      primary: primaryRed,
      onPrimary: Colors.white,
      secondary: primaryRed,
      onSecondary: Colors.white,
      error: primaryRed,
      onError: Colors.white,
      surface: darkSurface,
      onSurface: darkOnSurface,
      surfaceContainerHighest: darkSurfaceVariant,
      onSurfaceVariant: darkOnSurfaceVariant,
    );

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ThemeModeProvider()),
        ChangeNotifierProvider(create: (_) => MapProviderSettings()),
        ChangeNotifierProvider(create: (_) => DistanceUnitProvider()),
      ],
      child: Consumer<ThemeModeProvider>(
        builder: (context, themeProvider, _) => MaterialApp(
          navigatorKey: rootNavigatorKey,
          title: 'Car Soul',
          debugShowCheckedModeBanner: false,
          locale: kAppLocale,
          supportedLocales: kAppSupportedLocales,
          localizationsDelegates: kAppLocalizationsDelegates,
          themeMode: themeProvider.themeMode,
          builder: (context, child) {
            // Крупный системный шрифт на Xiaomi/Samsung ломал ListTile в одну букву.
            final mq = MediaQuery.of(context);
            final clamped = mq.textScaler.clamp(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.15,
            );
            return MediaQuery(
              data: mq.copyWith(textScaler: clamped),
              child: child ?? const SizedBox.shrink(),
            );
          },
        theme: ThemeData(
          colorScheme: lightColorScheme.copyWith(
            surface: HubTheme.pageBg,
            surfaceContainerHighest: const Color(0xFFEEEEF0),
          ),
          scaffoldBackgroundColor: HubTheme.pageBg,
          canvasColor: HubTheme.pageBg,
          textTheme: HubTheme.airyTextTheme(ThemeData.light().textTheme),
          iconTheme: const IconThemeData(
            color: HubTheme.primaryText,
            size: 22,
          ),
          primaryIconTheme: const IconThemeData(
            color: HubTheme.primary,
            size: 22,
          ),
          appBarTheme: AppBarTheme(
            backgroundColor: HubTheme.pageBg,
            foregroundColor: HubTheme.primaryText,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleTextStyle: HubTheme.airyTextTheme(ThemeData.light().textTheme)
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w500),
            iconTheme: const IconThemeData(
              color: HubTheme.primaryText,
              size: 22,
            ),
          ),
          bottomNavigationBarTheme: BottomNavigationBarThemeData(
            backgroundColor: HubTheme.pageBg,
            selectedItemColor: lightColorScheme.primary,
            unselectedItemColor: Colors.grey,
            type: BottomNavigationBarType.fixed,
          ),
          cardTheme: CardThemeData(
            color: HubTheme.softPanel,
            elevation: 0,
            shadowColor: Colors.black.withValues(alpha: 0.08),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: Colors.black.withValues(alpha: 0.05)),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: HubTheme.primary, width: 1.4),
            ),
          ),
          listTileTheme: const ListTileThemeData(
            iconColor: HubTheme.secondaryText,
            textColor: HubTheme.primaryText,
            titleTextStyle: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 16,
              letterSpacing: -0.1,
              color: HubTheme.primaryText,
            ),
            subtitleTextStyle: TextStyle(
              fontWeight: FontWeight.w400,
              fontSize: 13,
              color: HubTheme.secondaryText,
            ),
          ),
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorScheme: darkColorScheme,
          scaffoldBackgroundColor: darkScaffold,
          canvasColor: darkScaffold,
          textTheme: HubTheme.darkAiryTextTheme(ThemeData.dark().textTheme),
          primaryTextTheme:
              HubTheme.darkAiryTextTheme(ThemeData.dark().primaryTextTheme),
          iconTheme: const IconThemeData(
            color: darkOnSurface,
            size: 22,
          ),
          primaryIconTheme: const IconThemeData(
            color: HubTheme.primary,
            size: 22,
          ),
          appBarTheme: AppBarTheme(
            backgroundColor: darkSurface,
            foregroundColor: darkOnSurface,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleTextStyle: HubTheme.darkAiryTextTheme(ThemeData.dark().textTheme)
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w500),
            iconTheme: const IconThemeData(
              color: darkOnSurface,
              size: 22,
            ),
          ),
          bottomNavigationBarTheme: BottomNavigationBarThemeData(
            backgroundColor: darkSurface,
            selectedItemColor: darkColorScheme.primary,
            unselectedItemColor: darkOnSurfaceVariant,
            type: BottomNavigationBarType.fixed,
          ),
          cardTheme: CardThemeData(
            color: darkSurfaceVariant,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
            ),
          ),
          listTileTheme: const ListTileThemeData(
            iconColor: darkOnSurfaceVariant,
            textColor: darkOnSurface,
            titleTextStyle: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 16,
              letterSpacing: -0.1,
              color: darkOnSurface,
            ),
            subtitleTextStyle: TextStyle(
              fontWeight: FontWeight.w400,
              fontSize: 13,
              color: darkOnSurfaceVariant,
            ),
          ),
          dialogTheme: const DialogThemeData(
            backgroundColor: darkSurface,
            titleTextStyle: TextStyle(
              color: darkOnSurface,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
            contentTextStyle: TextStyle(
              color: darkOnSurface,
              fontSize: 15,
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            labelStyle: const TextStyle(color: darkOnSurfaceVariant),
            hintStyle: TextStyle(color: darkOnSurfaceVariant.withValues(alpha: 0.85)),
            filled: true,
            fillColor: darkSurfaceVariant,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.09)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.09)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: HubTheme.primary, width: 1.4),
            ),
          ),
          dividerColor: darkOnSurfaceVariant.withValues(alpha: 0.28),
          useMaterial3: true,
        ),
          home: const SplashScreen(),
        ),
      ),
    );
  }
}
