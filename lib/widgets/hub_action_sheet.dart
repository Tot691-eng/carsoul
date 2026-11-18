import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Унифицированный bottom sheet («Всё под рукой», скан, сервис, экономия).
Future<void> showHubActionSheet({
  required BuildContext context,
  required String title,
  required List<HubActionSheetItem> items,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    builder: (ctx) {
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                  color: HubTheme.primary,
                ),
              ),
            ),
            for (final item in items)
              ListTile(
                leading: Icon(item.icon, color: HubTheme.primary),
                title: Text(
                  item.label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: (item.subtitle ?? '').trim().isEmpty
                    ? null
                    : Text(item.subtitle!.trim()),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(ctx).pop();
                  item.onTap();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

class HubActionSheetItem {
  const HubActionSheetItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
}
