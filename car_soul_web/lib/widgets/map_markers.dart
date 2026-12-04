import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Маркер авто: белый круг, красная обводка, иконка машины + подпись (как Android).
class MapCarMarker extends StatelessWidget {
  const MapCarMarker({
    super.key,
    required this.label,
  });

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: HubTheme.primary, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: const Icon(
            Icons.directions_car_rounded,
            color: HubTheme.primary,
            size: 26,
          ),
        ),
        const SizedBox(height: 3),
        Container(
          constraints: const BoxConstraints(maxWidth: 140),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: HubTheme.panelOf(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: HubTheme.primary, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: HubTheme.textOf(context),
            ),
          ),
        ),
      ],
    );
  }
}

/// Маркер «я»: синий круг с человеком + подпись (без glow, как Android).
class MapMeMarker extends StatelessWidget {
  const MapMeMarker({super.key, this.label = 'Я'});

  final String label;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF1E88E5);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: accent, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(Icons.person_rounded, color: accent, size: 24),
        ),
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: HubTheme.panelOf(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: accent, width: 0.9),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: HubTheme.textOf(context),
            ),
          ),
        ),
      ],
    );
  }
}

/// Круглая FAB карты с красной обводкой.
class MapSideFab extends StatelessWidget {
  const MapSideFab({
    super.key,
    required this.onTap,
    this.icon,
    this.child,
    this.tooltip,
    this.active = false,
  }) : assert(icon != null || child != null);

  final VoidCallback onTap;
  final IconData? icon;
  final Widget? child;
  final String? tooltip;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: active
          ? (Theme.of(context).brightness == Brightness.dark
              ? HubTheme.primary.withValues(alpha: 0.22)
              : const Color(0xFFFFF0F0))
          : HubTheme.panelOf(context),
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: HubTheme.primary,
              width: active ? 2.2 : 1.35,
            ),
          ),
          child: child ?? Icon(icon, color: HubTheme.primary, size: 22),
        ),
      ),
    );
    if (tooltip == null) return btn;
    return Tooltip(message: tooltip!, child: btn);
  }
}
