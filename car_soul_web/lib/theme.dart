import 'package:flutter/material.dart';

import 'ui/hub_theme.dart';

ThemeData buildCarSoulTheme({Brightness brightness = Brightness.light}) {
  const primaryRed = HubTheme.primary;
  final dark = brightness == Brightness.dark;
  final colorScheme = ColorScheme.fromSeed(
    seedColor: primaryRed,
    brightness: brightness,
    primary: primaryRed,
    onPrimary: Colors.white,
  ).copyWith(
    surface: dark ? const Color(0xFF121214) : HubTheme.pageBg,
    surfaceContainerHighest:
        dark ? const Color(0xFF2A2A2E) : const Color(0xFFEEEEF0),
  );

  final baseText = dark ? ThemeData.dark().textTheme : ThemeData.light().textTheme;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: colorScheme.surface,
    canvasColor: colorScheme.surface,
    textTheme: HubTheme.airyTextTheme(baseText),
    iconTheme: IconThemeData(
      color: dark ? Colors.white70 : HubTheme.primaryText,
      size: 22,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colorScheme.surface,
      foregroundColor: dark ? Colors.white : HubTheme.primaryText,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: HubTheme.airyTextTheme(baseText)
          .titleLarge
          ?.copyWith(fontWeight: FontWeight.w500),
    ),
    cardTheme: CardThemeData(
      color: dark ? const Color(0xFF1C1C1F) : HubTheme.softPanel,
      elevation: HubTheme.cardElevation,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: dark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1C1C1F) : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: dark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: dark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.08),
        ),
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

ThemeData buildCarSoulDarkTheme() =>
    buildCarSoulTheme(brightness: Brightness.dark);
