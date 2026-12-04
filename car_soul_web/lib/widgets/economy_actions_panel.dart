import 'package:flutter/material.dart';

import '../screens/economy_save_sheet.dart';
import '../screens/scan_screen.dart';
import '../ui/hub_theme.dart';
import '../widgets/car_documents_sheet.dart';

/// Нижняя панель действий экономики (Android EconomyActionsBar, slim).
class EconomyActionsBar extends StatelessWidget {
  const EconomyActionsBar({super.key, this.onScan});

  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _CircleAction(
          icon: Icons.document_scanner_outlined,
          label: 'Скан\nчека',
          onTap: onScan ??
              () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ScanScreen()),
                );
              },
        ),
        const SizedBox(width: 14),
        _CircleAction(
          icon: Icons.folder_outlined,
          label: 'Всё под\nрукой',
          onTap: () => showCarDocumentsSheet(context),
        ),
        const SizedBox(width: 14),
        _CircleAction(
          icon: Icons.savings_outlined,
          label: 'Давай\nэкономить',
          onTap: () => showEconomySaveSheet(context),
        ),
      ],
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HubTheme.panelOf(context),
      shape: const CircleBorder(),
      elevation: 2,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 74,
          height: 74,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: HubTheme.primary, width: 1.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: HubTheme.primary, size: 20),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 9.5,
                  height: 1.05,
                  fontWeight: FontWeight.w700,
                  color: HubTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}