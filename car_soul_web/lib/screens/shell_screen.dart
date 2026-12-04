import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';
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
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final page = HubTheme.pageOf(context);
    final panel = HubTheme.panelOf(context);
    final frame = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF0A0A0C)
        : const Color(0xFFE8E8EC);
    return Scaffold(
      backgroundColor: wide ? frame : page,
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            // Десктоп: колонка как телефон, без растягивания mobile UI.
            constraints: BoxConstraints(maxWidth: wide ? 480 : double.infinity),
            child: Material(
              color: panel,
              elevation: wide ? 2 : 0,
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
          ),
        ),
      ),
    );
  }
}
