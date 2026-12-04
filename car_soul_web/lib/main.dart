import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'screens/login_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/splash_screen.dart';
import 'services/osago_calculation_job_service.dart';
import 'session.dart';
import 'theme.dart';
import 'theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session();
  final theme = ThemeController();
  // Не ждём сеть: prefs с таймаутом, UI сразу.
  try {
    await Future.wait([
      session.bootstrap().timeout(const Duration(seconds: 4)),
      theme.load().timeout(const Duration(seconds: 3)),
    ]);
  } catch (_) {
    session.ready = true;
  }
  // Restore OSAGO poll from prefs (osago_bg_job_v1) — не Service Worker.
  unawaited(
    OsagoCalculationJobService.instance.restore(api: session.api),
  );
  runApp(CarSoulWebApp(session: session, theme: theme));
}

class CarSoulWebApp extends StatefulWidget {
  const CarSoulWebApp({
    super.key,
    required this.session,
    required this.theme,
  });

  final Session session;
  final ThemeController theme;

  @override
  State<CarSoulWebApp> createState() => _CarSoulWebAppState();
}

class _CarSoulWebAppState extends State<CarSoulWebApp> {
  bool _splash = true;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.session),
        ChangeNotifierProvider.value(value: widget.theme),
      ],
      child: Consumer<ThemeController>(
        builder: (context, themeCtrl, _) {
          return MaterialApp(
            title: 'Car Soul',
            debugShowCheckedModeBanner: false,
            theme: buildCarSoulTheme(),
            darkTheme: buildCarSoulDarkTheme(),
            themeMode: themeCtrl.mode,
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: _splash
                ? SplashScreen(
                    onDone: () => setState(() => _splash = false),
                  )
                : Consumer<Session>(
                    builder: (context, s, _) {
                      if (!s.ready) {
                        return Scaffold(
                          backgroundColor:
                              Theme.of(context).scaffoldBackgroundColor,
                          body: const Center(
                            child: Image(
                              image: AssetImage('assets/splash_carsoul.png'),
                              height: 140,
                            ),
                          ),
                        );
                      }
                      return s.isLoggedIn
                          ? const ShellScreen()
                          : const LoginScreen();
                    },
                  ),
          );
        },
      ),
    );
  }
}
