import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Компактные «+» / «−» масштаба (как в Яндекс.Навигаторе) — не путать с FAB «+» меню.
class MapZoomControls extends StatelessWidget {
  const MapZoomControls({
    super.key,
    required this.onZoomIn,
    required this.onZoomOut,
    this.visible = true,
  });

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        opacity: visible ? 1 : 0,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          offset: visible ? Offset.zero : const Offset(0.35, 0),
          child: Material(
            color: HubTheme.panelOf(context).withValues(alpha: 0.94),
            elevation: 3,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 44,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ZoomBtn(
                    icon: Icons.add,
                    tooltip: 'Приблизить',
                    onTap: onZoomIn,
                    top: true,
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: HubTheme.hairlineOf(context),
                  ),
                  _ZoomBtn(
                    icon: Icons.remove,
                    tooltip: 'Отдалить',
                    onTap: onZoomOut,
                    top: false,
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

class _ZoomBtn extends StatelessWidget {
  const _ZoomBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.top,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool top;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.vertical(
          top: top ? const Radius.circular(14) : Radius.zero,
          bottom: top ? Radius.zero : const Radius.circular(14),
        ),
        child: SizedBox(
          height: 44,
          child: Icon(icon, size: 22, color: HubTheme.primary),
        ),
      ),
    );
  }
}
