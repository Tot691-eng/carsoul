import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/map_provider_settings.dart';
import '../ui/hub_theme.dart';
import 'outline_voice_button.dart';

/// Полупрозрачный фон раскрывающихся панелей (карта / сервис / экономика).
Color tabActionPanelBackground(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final base = isDark ? cs.surfaceContainerHigh : Colors.grey.shade300;
  return base.withValues(alpha: 0.92);
}

/// Заголовок раскрывающейся панели (Сервис / Мои места / Давай экономить).
TextStyle tabActionPanelTitleStyle(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return (Theme.of(context).textTheme.titleSmall ?? const TextStyle()).copyWith(
    fontWeight: FontWeight.bold,
    color: cs.primary,
  );
}

/// Пункты меню в раскрывающихся панелях — одинаковый размер и жирность.
TextStyle tabActionPanelMenuItemStyle(BuildContext context) {
  return (Theme.of(context).textTheme.bodyLarge ?? const TextStyle()).copyWith(
    fontWeight: FontWeight.bold,
  );
}

/// Круглая кнопка: иконка и подпись внутри круга (как на карте, но крупнее).
class TabCircleActionButton extends StatelessWidget {
  /// Чуть меньше прежних 84 — читаемый текст с зазором от края.
  static const double fabSize = 70;

  const TabCircleActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final String? tooltip;

  double _iconSize(String text) {
    if (text.length > 14) return 18;
    if (text.length > 8) return 20;
    return 22;
  }

  double _fontSize(String text) {
    if (text.length > 16) return 8.5;
    if (text.length > 10) return 9.5;
    return 10.5;
  }

  @override
  Widget build(BuildContext context) {
    final iconSize = _iconSize(label);
    final fontSize = _fontSize(label);

    final button = OutlineCircleButton(
      size: fabSize,
      onTap: onTap,
      active: active,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: HubTheme.primary, size: iconSize),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.1,
                height: 1.05,
                color: HubTheme.primary,
              ),
            ),
          ],
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Выравнивание круглой кнопки: справа или слева (настройка «для левшей» — как на карте).
class TabCircleActionAnchor extends StatelessWidget {
  /// Ближе к низу пропорционально уменьшению диаметра (−7 от прежних 20).
  static const double bottomInset = 13;

  /// Ближе к краю экрана (−7 от прежних 32).
  static const double cornerSideInset = 25;

  static const double oppositeSideInset = 12;

  static EdgeInsets positioningPadding(bool onRight) {
    return EdgeInsets.fromLTRB(
      onRight ? oppositeSideInset : cornerSideInset,
      0,
      onRight ? cornerSideInset : oppositeSideInset,
      bottomInset,
    );
  }

  static double listBottomClearance(BuildContext context) {
    return TabCircleActionButton.fabSize +
        bottomInset +
        8 +
        MediaQuery.paddingOf(context).bottom;
  }

  /// С учётом внутренней `NavigationBar` (экран «Мой гараж»).
  static double listBottomClearanceWithNavBar(BuildContext context) {
    return listBottomClearance(context) + 56;
  }

  const TabCircleActionAnchor({super.key, required this.child, this.alignRight});

  final Widget child;

  /// `null` — как на карте (настройка «для левшей»); иначе фиксированная сторона.
  final bool? alignRight;

  @override
  Widget build(BuildContext context) {
    final onRight =
        alignRight ?? context.watch<MapProviderSettings>().mapCarMeFabOnRight;
    return Padding(
      padding: positioningPadding(onRight),
      child: Align(
        alignment: onRight ? Alignment.centerRight : Alignment.centerLeft,
        child: child,
      ),
    );
  }
}
