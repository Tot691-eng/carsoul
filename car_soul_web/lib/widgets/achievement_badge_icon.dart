import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Иконки достижений (Web: Material fallback; PNG — как Android при наличии assets/badges/).
class AchievementBadgeIcon extends StatelessWidget {
  const AchievementBadgeIcon({
    super.key,
    required this.badgeKey,
    this.size = 52,
    this.unlocked = true,
  });

  final String badgeKey;
  final double size;
  final bool unlocked;

  static IconData iconForKey(String key) {
    if (key == 'first_km' || key.startsWith('km_')) {
      return Icons.explore_rounded;
    }
    if (key.startsWith('days_')) return Icons.favorite_rounded;
    if (key.startsWith('refuels_')) return Icons.local_gas_station_rounded;
    if (key.startsWith('repairs_')) return Icons.build_rounded;
    if (key.startsWith('chat_')) return Icons.chat_bubble_rounded;
    return Icons.emoji_events_rounded;
  }

  static String assetForKey(String key) {
    if (key == 'first_km') return 'assets/badges/badge_km_explore.png';
    if (key.startsWith('km_')) {
      final step = int.tryParse(key.replaceFirst('km_', '')) ?? 0;
      if (step >= 50000) return 'assets/badges/badge_km_diamond.png';
      if (step >= 5000) return 'assets/badges/badge_km_gold.png';
      if (step >= 1000) return 'assets/badges/badge_km_silver.png';
      if (step >= 100) return 'assets/badges/badge_km_bronze.png';
    }
    if (key.startsWith('days_')) return 'assets/badges/badge_days.png';
    if (key.startsWith('refuels_')) return 'assets/badges/badge_refuels.png';
    if (key.startsWith('repairs_')) return 'assets/badges/badge_repairs.png';
    if (key.startsWith('chat_')) return 'assets/badges/badge_chat.png';
    return 'assets/badges/badge_km_explore.png';
  }

  @override
  Widget build(BuildContext context) {
    final asset = assetForKey(badgeKey);
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(
          iconForKey(badgeKey),
          size: size * 0.55,
          color: unlocked
              ? HubTheme.primary
              : HubTheme.mutedTextOf(context),
        ),
      ),
    );
  }
}