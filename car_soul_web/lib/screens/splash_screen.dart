import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      widget.onDone();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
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
              color: Color(0xFFB30000),
            ),
          ),
        ),
      ),
    );
  }
}
