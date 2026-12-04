import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  final baseText =
      dark ? ThemeData.dark().textTheme : ThemeData.light().textTheme;
  final textTheme = dark
      ? HubTheme.darkAiryTextTheme(baseText)
      : HubTheme.airyTextTheme(baseText);
  final onSurface = dark ? const Color(0xFFF2F2F2) : HubTheme.primaryText;
  final panel = dark ? const Color(0xFF1C1C1F) : HubTheme.softPanel;
  final hairline = dark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.06);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: colorScheme.surface,
    canvasColor: colorScheme.surface,
    cardColor: panel,
    dividerColor: hairline,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    iconTheme: IconThemeData(
      color: dark ? Colors.white70 : HubTheme.primaryText,
      size: 22,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colorScheme.surface,
      foregroundColor: onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle:
          dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      titleTextStyle: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w500,
        color: onSurface,
      ),
      iconTheme: IconThemeData(color: onSurface),
    ),
    cardTheme: CardThemeData(
      color: panel,
      elevation: HubTheme.cardElevation,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: hairline),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: panel,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: panel,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: panel,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: dark ? Colors.white70 : HubTheme.primaryText,
      textColor: onSurface,
    ),
    dividerTheme: DividerThemeData(color: hairline, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return dark ? const Color(0xFFB0B0B5) : null;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return HubTheme.primary.withValues(alpha: 0.55);
        }
        return dark ? const Color(0xFF3A3A40) : null;
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? const Color(0xFF2A2A2E) : HubTheme.primaryText,
      contentTextStyle: TextStyle(color: dark ? onSurface : Colors.white),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: panel,
      hintStyle: TextStyle(
        color: dark ? const Color(0xFFC8C8C8) : HubTheme.secondaryText,
      ),
      labelStyle: TextStyle(
        color: dark ? const Color(0xFFC8C8C8) : HubTheme.secondaryText,
      ),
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
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: onSurface,
        side: BorderSide(color: hairline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: HubTheme.primary),
    ),
  );
}

ThemeData buildCarSoulDarkTheme() =>
    buildCarSoulTheme(brightness: Brightness.dark);
