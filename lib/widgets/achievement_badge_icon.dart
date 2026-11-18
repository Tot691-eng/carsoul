import 'package:flutter/material.dart';

/// Яркие PNG-медали достижений (assets/badges/).
class AchievementBadgeIcon extends StatelessWidget {
  const AchievementBadgeIcon({
    super.key,
    required this.badgeKey,
    this.size = 52,
    this.celebrate = false,
  });

  final String badgeKey;
  final double size;
  final bool celebrate;

  static String assetForKey(String key) {
    if (key == 'first_km') return 'assets/badges/badge_km_explore.png';
    if (key.startsWith('km_')) {
      final step = int.tryParse(key.replaceFirst('km_', '')) ?? 0;
      if (step >= 50000) return 'assets/badges/badge_km_diamond.png';
      if (step >= 5000) return 'assets/badges/badge_km_gold.png';
      if (step >= 1000) return 'assets/badges/badge_km_silver.png';
      if (step >= 100) return 'assets/badges/badge_km_bronze.png';
      return 'assets/badges/badge_km_explore.png';
    }
    if (key.startsWith('days_')) return 'assets/badges/badge_days.png';
    if (key.startsWith('refuels_')) return 'assets/badges/badge_refuels.png';
    if (key.startsWith('repairs_')) return 'assets/badges/badge_repairs.png';
    if (key.startsWith('chat_')) return 'assets/badges/badge_chat.png';
    return 'assets/badges/badge_km_explore.png';
  }

  @override
  Widget build(BuildContext context) {
    final medal = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: celebrate ? 0.28 : 0.14),
            blurRadius: celebrate ? 16 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Image.asset(
        assetForKey(badgeKey),
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => Icon(
          Icons.emoji_events_rounded,
          size: size * 0.55,
          color: Colors.amber.shade700,
        ),
      ),
    );

    if (!celebrate) return medal;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.88, end: 1.08),
      duration: const Duration(milliseconds: 900),
      curve: Curves.elasticOut,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: medal,
    );
  }
}
