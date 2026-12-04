import 'package:flutter/material.dart';

import '../screens/app_settings_screen.dart';
import '../screens/tracker_benefits_screen.dart';
import 'free_tier_banner.dart';

/// Паритет Android `free_tier_ui.dart`: баннер Free + блокировка трекер-фич.
class FreeTierUi {
  FreeTierUi._();

  static bool isFreeMe(Map<String, dynamic>? me) =>
      isFreeTierMe(me) || FreeTierBanner.isFreeMe(me);

  static Widget hubBanner(BuildContext context) {
    return FreeTierBanner(
      onOpenBenefits: () => TrackerBenefitsScreen.open(context),
      onOpenSettings: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AppSettingsScreen()),
        );
      },
    );
  }
}

class FreeTierLock extends StatelessWidget {
  const FreeTierLock({
    super.key,
    required this.locked,
    required this.child,
    this.onLockedTap,
  });

  final bool locked;
  final Widget child;
  final VoidCallback? onLockedTap;

  static const double lockedOpacity = 0.38;

  static void showLockedHint(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'На тарифе Free эта функция трекера ограничена. '
          'Смотрите возможности трекера — без fake unlock.',
        ),
      ),
    );
    TrackerBenefitsScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    if (!locked) return child;
    return GestureDetector(
      onTap: onLockedTap ?? () => showLockedHint(context),
      child: Opacity(
        opacity: lockedOpacity,
        child: IgnorePointer(child: child),
      ),
    );
  }
}