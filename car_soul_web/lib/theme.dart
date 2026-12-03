import 'package:flutter/material.dart';

import 'ui/hub_theme.dart';

ThemeData buildCarSoulTheme() {
  const primaryRed = HubTheme.primary;
  final lightColorScheme = ColorScheme.light(
    primary: primaryRed,
    onPrimary: Colors.white,
    secondary: primaryRed,
    onSecondary: Colors.white,
    error: primaryRed,
    onError: Colors.white,
  ).copyWith(
    surface: HubTheme.pageBg,
    surfaceContainerHighest: const Color(0xFFEEEEF0),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: lightColorScheme,
    scaffoldBackgroundColor: HubTheme.pageBg,
    canvasColor: HubTheme.pageBg,
    textTheme: HubTheme.airyTextTheme(ThemeData.light().textTheme),
    iconTheme: const IconThemeData(color: HubTheme.primaryText, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: HubTheme.pageBg,
      foregroundColor: HubTheme.primaryText,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: HubTheme.airyTextTheme(ThemeData.light().textTheme)
          .titleLarge
          ?.copyWith(fontWeight: FontWeight.w500),
    ),
    cardTheme: CardThemeData(
      color: HubTheme.softPanel,
      elevation: HubTheme.cardElevation,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: HubTheme.primary,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
