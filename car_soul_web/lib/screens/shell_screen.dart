import 'package:flutter/material.dart';

import 'hub_screen.dart';
import 'map_screen.dart';

/// Главный экран: хаб + свайп вправо на карту (как в Android).
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  final _pages = PageController();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: PageView(
          controller: _pages,
          children: [
            const HubScreen(),
            MapScreen(
              embedInShell: true,
              onBackToHub: () => _pages.animateToPage(
                0,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOut,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
