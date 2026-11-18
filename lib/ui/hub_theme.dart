import 'package:flutter/material.dart';

/// Токены Home Hub / глобальный редизайн (референс P4).
abstract final class HubTheme {
  static const Color primary = Color(0xFFB30000);
  /// Единый фон приложения (картинка, dock START, Сервис/Эконом…).
  static const Color pageBg = Color(0xFFF6F6F8);
  static const Color softFill = Color(0xFFEEEEF3);
  static const Color softPanel = Color(0xFFFFFFFF);
  static const Color secondaryText = Color(0xFF6B6B73);
  static const Color primaryText = Color(0xFF232326);
  /// Спокойные статусы телематики/износа, чтобы не красить всё в красный.
  static const Color statusOk = Color(0xFF1F8A5B);
  static const Color statusWarn = Color(0xFFD97706);

  /// Мягкая подложка под чипы, иконки и инпуты с учётом темы.
  static Color subtleFillOf(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme.of(context).brightness == Brightness.dark
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.72)
        : softFill;
  }

  /// Тонкая нейтральная рамка карточек и пузырей чата.
  static Color hairlineOf(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
  }

  /// Фон страницы с учётом тёмной темы (как у Экономики).
  static Color pageOf(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;

  /// Панель/карточка с учётом тёмной темы (как у Экономики).
  static Color panelOf(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme.of(context).brightness == Brightness.dark
        ? scheme.surfaceContainerHighest
        : softPanel;
  }

  /// Основной текст на панелях — всегда контрастный к фону.
  static Color textOf(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme.of(context).brightness == Brightness.dark
        ? scheme.onSurface
        : primaryText;
  }

  /// Вторичный текст на панелях.
  static Color mutedTextOf(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Theme.of(context).brightness == Brightness.dark
        ? scheme.onSurfaceVariant
        : secondaryText;
  }

  /// Совместимость: вторичный текст с учётом темы.
  static Color secondaryTextOf(BuildContext context) => mutedTextOf(context);

  static List<BoxShadow> softShadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.05),
      blurRadius: 14,
      offset: const Offset(0, 5),
    ),
  ];

  static List<BoxShadow> softShadowOf(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? 0.28 : 0.05),
        blurRadius: 14,
        offset: const Offset(0, 5),
      ),
    ];
  }

  static BorderRadius panelRadius = BorderRadius.circular(20);
  static BorderRadius cellRadius = BorderRadius.circular(14);

  /// Единая тень карточек (как у «Данные по топливу» / elevation: 2).
  static const double cardElevation = 2;

  /// Лёгкая типографика для MaterialApp (светлая тема).
  static TextTheme airyTextTheme(TextTheme base) {
    return base.copyWith(
      displayLarge: base.displayLarge?.copyWith(
        fontWeight: FontWeight.w300,
        letterSpacing: -0.5,
        color: primaryText,
      ),
      displayMedium: base.displayMedium?.copyWith(
        fontWeight: FontWeight.w300,
        letterSpacing: -0.3,
        color: primaryText,
      ),
      headlineMedium: base.headlineMedium?.copyWith(
        fontWeight: FontWeight.w400,
        letterSpacing: -0.2,
        color: primaryText,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        fontWeight: FontWeight.w400,
        color: primaryText,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: -0.15,
        color: primaryText,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0.05,
        color: primaryText,
      ),
      titleSmall: base.titleSmall?.copyWith(
        fontWeight: FontWeight.w500,
        color: primaryText,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: primaryText,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: primaryText,
      ),
      bodySmall: base.bodySmall?.copyWith(
        fontWeight: FontWeight.w400,
        color: secondaryText,
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: primaryText,
      ),
      labelMedium: base.labelMedium?.copyWith(
        fontWeight: FontWeight.w400,
        letterSpacing: 0.15,
        color: secondaryText,
      ),
    );
  }

  /// Контрастная типографика для тёмной темы (светлый текст на сером).
  static TextTheme darkAiryTextTheme(TextTheme base) {
    const on = Color(0xFFF2F2F2);
    const muted = Color(0xFFC8C8C8);
    return base.copyWith(
      displayLarge: base.displayLarge?.copyWith(
        fontWeight: FontWeight.w300,
        letterSpacing: -0.5,
        color: on,
      ),
      displayMedium: base.displayMedium?.copyWith(
        fontWeight: FontWeight.w300,
        letterSpacing: -0.3,
        color: on,
      ),
      headlineMedium: base.headlineMedium?.copyWith(
        fontWeight: FontWeight.w400,
        letterSpacing: -0.2,
        color: on,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        fontWeight: FontWeight.w400,
        color: on,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: -0.15,
        color: on,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0.05,
        color: on,
      ),
      titleSmall: base.titleSmall?.copyWith(
        fontWeight: FontWeight.w500,
        color: on,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: on,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: on,
      ),
      bodySmall: base.bodySmall?.copyWith(
        fontWeight: FontWeight.w400,
        color: muted,
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: on,
      ),
      labelMedium: base.labelMedium?.copyWith(
        fontWeight: FontWeight.w400,
        letterSpacing: 0.15,
        color: muted,
      ),
    );
  }
}
