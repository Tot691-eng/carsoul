import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'screens/login_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/splash_screen.dart';
import 'session.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session();
  // Не ждём сеть: prefs с таймаутом, UI сразу.
  try {
    await session.bootstrap().timeout(const Duration(seconds: 4));
  } catch (_) {
    session.ready = true;
  }
  runApp(CarSoulWebApp(session: session));
}

class CarSoulWebApp extends StatefulWidget {
  const CarSoulWebApp({super.key, required this.session});

  final Session session;

  @override
  State<CarSoulWebApp> createState() => _CarSoulWebAppState();
}

class _CarSoulWebAppState extends State<CarSoulWebApp> {
  bool _splash = true;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: widget.session,
      child: MaterialApp(
        title: 'Car Soul',
        debugShowCheckedModeBanner: false,
        theme: buildCarSoulTheme(),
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
                    return const Scaffold(
                      backgroundColor: Colors.white,
                      body: Center(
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
      ),
    );
  }
}
