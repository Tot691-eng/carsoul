import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Честный баннер Free (slim Android free_tier_ui).
class FreeTierBanner extends StatelessWidget {
  const FreeTierBanner({
    super.key,
    required this.onOpenBenefits,
    this.onOpenSettings,
  });

  final VoidCallback onOpenBenefits;
  final VoidCallback? onOpenSettings;

  static bool isFreeMe(Map<String, dynamic>? me) {
    if (me == null) return false;
    final sub = '${me['subscription'] ?? me['tariff'] ?? me['plan'] ?? ''}'
        .toLowerCase();
    if (sub.contains('free') || sub.contains('бесплат')) return true;
    final free = me['is_free'] ?? me['free_tier'] ?? me['isFree'];
    return free == true || free == 1 || '$free' == 'true';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpenBenefits,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.workspace_premium_outlined,
                  color: HubTheme.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Тариф Free: часть функций ограничена. Смотрите возможности трекера.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    color: HubTheme.textOf(context),
                  ),
                ),
              ),
              if (onOpenSettings != null)
                TextButton(
                  onPressed: onOpenSettings,
                  child: const Text('Настройки'),
                )
              else
                Icon(Icons.chevron_right, color: HubTheme.mutedTextOf(context)),
            ],
          ),
        ),
      ),
    );
  }
}
