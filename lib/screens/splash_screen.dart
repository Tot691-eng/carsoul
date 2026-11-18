import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../providers/auth_provider.dart';
import '../utils/cars_cache.dart';
import '../utils/constants.dart';
import 'app_intro_screen.dart';
import 'car_selection_screen.dart';
import 'login_screen.dart';
import 'main_screen.dart';

/// Стартовый экран: логотип, затем переход на главный экран или логин по сохранённой сессии.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeOut;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeOut = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _runSplashSequence());
  }

  Future<void> _runSplashSequence() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    await auth.loadStoredSession();
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    SystemSound.play(SystemSoundType.click);
    await _controller.forward();
    if (!mounted) return;
    await _navigateAfterSplash(auth);
  }

  Future<void> _navigateAfterSplash(AuthProvider auth) async {
    final prefs = await SharedPreferences.getInstance();
    final introDone = prefs.getBool(AppConstants.appIntroCompletedKey) ?? false;
    if (!introDone) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (routeContext) => AppIntroScreen(
            onFinished: () {
              unawaited(_openAppHome(auth, routeContext));
            },
          ),
        ),
      );
      return;
    }

    await _openAppHome(auth, context);
  }

  Future<void> _openAppHome(AuthProvider auth, BuildContext navigationContext) async {
    if (!navigationContext.mounted) return;
    if (!auth.isAuthenticated) {
      Navigator.of(navigationContext).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      return;
    }

    final token = auth.apiService.token;
    if (token == 'demo_token' || token == 'test2_token') {
      Navigator.of(navigationContext).pushReplacement(
        MaterialPageRoute(builder: (_) => const CarSelectionScreen()),
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    var carId = prefs.getInt(AppConstants.selectedCarIdKey);
    final pushCarId = prefs.getInt(AppConstants.pushPendingCarIdKey);
    if (pushCarId != null && pushCarId > 0) {
      carId = pushCarId;
    }
    if (carId == null || carId <= 0) {
      if (!navigationContext.mounted) return;
      Navigator.of(navigationContext).pushReplacement(
        MaterialPageRoute(builder: (_) => const CarSelectionScreen()),
      );
      return;
    }

    final raw = prefs.getString(
      carsCacheStorageKey(auth.email, auth.apiService.token),
    );
    if (raw == null || raw.isEmpty) {
      if (!navigationContext.mounted) return;
      Navigator.of(navigationContext).pushReplacement(
        MaterialPageRoute(builder: (_) => const CarSelectionScreen()),
      );
      return;
    }

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      Car? picked;
      for (final e in decoded) {
        final c = Car.fromJson(Map<String, dynamic>.from(e as Map));
        if (c.id == carId) {
          picked = c;
          break;
        }
      }
      if (!navigationContext.mounted) return;
      final carToOpen = picked;
      if (carToOpen != null) {
        Navigator.of(navigationContext).pushReplacement(
          MaterialPageRoute(builder: (_) => MainScreen(car: carToOpen)),
        );
      } else {
        Navigator.of(navigationContext).pushReplacement(
          MaterialPageRoute(builder: (_) => const CarSelectionScreen()),
        );
      }
    } catch (_) {
      if (!navigationContext.mounted) return;
      Navigator.of(navigationContext).pushReplacement(
        MaterialPageRoute(builder: (_) => const CarSelectionScreen()),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: AnimatedBuilder(
        animation: _fadeOut,
        builder: (context, child) {
          return Opacity(
            opacity: _fadeOut.value,
            child: child,
          );
        },
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Image.asset(
              'assets/splash_carsoul.png',
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Image.asset(
                'assets/logo_carsoul.png',
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
