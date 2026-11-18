import 'dart:async';

import 'package:flutter/material.dart';

import '../models/car_document.dart';
import 'hub_action_sheet.dart';
import 'tab_circle_action_button.dart';
import '../utils/feature_flags.dart';

Future<void> showEconomySaveSheet({
  required BuildContext context,
  required VoidCallback onFuelDeals,
  required VoidCallback onInsuranceDeals,
  required VoidCallback onSavingsAnalytics,
}) {
  return showHubActionSheet(
    context: context,
    title: 'Давай экономить',
    items: [
      if (FeatureFlags.showEconomyFuelDeals(context))
        HubActionSheetItem(
          icon: Icons.local_gas_station_outlined,
          label: 'Заправки',
          onTap: onFuelDeals,
        ),
      if (FeatureFlags.showEconomyInsurance(context))
        HubActionSheetItem(
          icon: Icons.shield_outlined,
          label: 'ОСАГО и страховки',
          onTap: onInsuranceDeals,
        ),
      if (FeatureFlags.showEconomySavings(context))
        HubActionSheetItem(
          icon: Icons.savings_outlined,
          label: 'Экономия',
          onTap: onSavingsAnalytics,
        ),
    ],
  );
}

Future<void> showEconomyDocumentsSheet({
  required BuildContext context,
  required Map<CarDocumentKind, String> documentSubtitles,
  required ValueChanged<CarDocumentKind> onOpenDocument,
}) {
  return showHubActionSheet(
    context: context,
    title: 'Всё под рукой',
    items: [
      for (final kind in CarDocumentKind.values)
        HubActionSheetItem(
          icon: _iconFor(kind),
          label: kind.title,
          subtitle: documentSubtitles[kind],
          onTap: () => onOpenDocument(kind),
        ),
    ],
  );
}

IconData _iconFor(CarDocumentKind kind) {
  switch (kind) {
    case CarDocumentKind.osago:
      return Icons.policy_outlined;
    case CarDocumentKind.kasko:
      return Icons.security_outlined;
    case CarDocumentKind.license:
      return Icons.badge_outlined;
    case CarDocumentKind.sts:
      return Icons.assignment_outlined;
    case CarDocumentKind.pts:
      return Icons.article_outlined;
  }
}

/// Нижняя панель экономики: круги открывают единые bottom sheet.
class EconomyActionsBar extends StatelessWidget {
  final VoidCallback onFuelDeals;
  final VoidCallback onInsuranceDeals;
  final VoidCallback onSavingsAnalytics;
  final VoidCallback? onScanReceipt;
  final ValueChanged<CarDocumentKind> onOpenDocument;
  final Map<CarDocumentKind, String> documentSubtitles;
  /// false — вход документов на Home Hub.
  final bool showDocumentsEntry;

  const EconomyActionsBar({
    super.key,
    required this.onFuelDeals,
    required this.onInsuranceDeals,
    required this.onSavingsAnalytics,
    required this.onOpenDocument,
    this.onScanReceipt,
    this.documentSubtitles = const {},
    this.showDocumentsEntry = true,
  });

  @override
  Widget build(BuildContext context) {
    return TabCircleActionAnchor(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onScanReceipt != null) ...[
            TabCircleActionButton(
              icon: Icons.document_scanner_outlined,
              label: 'Скан чека',
              onTap: onScanReceipt!,
            ),
            const SizedBox(width: 10),
          ],
          if (showDocumentsEntry) ...[
            TabCircleActionButton(
              icon: Icons.folder_outlined,
              label: 'Всё под\nрукой',
              onTap: () => unawaited(
                showEconomyDocumentsSheet(
                  context: context,
                  documentSubtitles: documentSubtitles,
                  onOpenDocument: onOpenDocument,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          TabCircleActionButton(
            icon: Icons.savings_outlined,
            label: 'Давай экономить',
            onTap: () => unawaited(
              showEconomySaveSheet(
                context: context,
                onFuelDeals: onFuelDeals,
                onInsuranceDeals: onInsuranceDeals,
                onSavingsAnalytics: onSavingsAnalytics,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
