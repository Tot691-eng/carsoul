import 'package:flutter/material.dart';

import '../local_store.dart';
import '../ui/hub_theme.dart';
import 'app_intro_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _showIntro = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 900), _afterSplash);
  }

  Future<void> _afterSplash() async {
    if (!mounted) return;
    final done = await LocalStore.loadAppIntroCompleted();
    if (!mounted) return;
    if (done) {
      widget.onDone();
      return;
    }
    setState(() => _showIntro = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_showIntro) {
      return AppIntroScreen(onFinished: widget.onDone);
    }
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      body: Center(
        child: Image.asset(
          'assets/splash_carsoul.png',
          height: 160,
          errorBuilder: (_, __, ___) => Image.asset(
            'assets/logo_carsoul.png',
            height: 120,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.directions_car_filled_rounded,
              size: 88,
              color: HubTheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}
