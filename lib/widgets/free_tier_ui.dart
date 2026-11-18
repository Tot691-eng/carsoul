import 'package:flutter/material.dart';

import '../screens/tracker_benefits_screen.dart';
import '../utils/feature_flags.dart';

/// Элементы, недоступные в тарифе Free: полупрозрачные и без нажатия.
class FreeTierLock extends StatelessWidget {
  final bool locked;
  final Widget child;
  final String? lockedTooltip;
  final VoidCallback? onLockedTap;

  const FreeTierLock({
    super.key,
    required this.locked,
    required this.child,
    this.lockedTooltip,
    this.onLockedTap,
  });

  static const double lockedOpacity = 0.38;

  static void showLockedHint(BuildContext context, {String? message}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message ??
              'Функция доступна после подключения телематического трекера.',
        ),
        action: SnackBarAction(
          label: 'Подробнее',
          onPressed: () => TrackerBenefitsScreen.open(context),
        ),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!locked) return child;
    return Tooltip(
      message: lockedTooltip ?? 'Доступно с трекером',
      child: GestureDetector(
        onTap: () {
          if (onLockedTap != null) {
            onLockedTap!();
          } else {
            showLockedHint(context);
          }
        },
        child: Opacity(
          opacity: lockedOpacity,
          child: IgnorePointer(child: child),
        ),
      ),
    );
  }
}

/// Обёртка для пунктов меню / кнопок с проверкой тарифа Free.
class FreeTierTrackerLock extends StatelessWidget {
  final Widget child;
  final String? lockedTooltip;

  const FreeTierTrackerLock({
    super.key,
    required this.child,
    this.lockedTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final locked = FeatureFlags.isFreeTierWatch(context);
    return FreeTierLock(
      locked: locked,
      lockedTooltip: lockedTooltip,
      child: child,
    );
  }
}
