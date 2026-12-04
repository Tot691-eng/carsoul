import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/car_document.dart';
import '../screens/car_document_editor_screen.dart';
import '../services/car_documents_cloud_sync.dart';
import '../services/car_documents_expiry.dart';
import '../services/car_documents_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// «Всё под рукой» — список слотов документов выбранного авто.
Future<void> showCarDocumentsSheet(BuildContext context) async {
  final session = context.read<Session>();
  final carId = session.selectedCarId ?? 0;
  if (carId <= 0) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Сначала выберите автомобиль')),
    );
    return;
  }

  if (session.isLoggedIn) {
    await CarDocumentsCloudSync.pullDocumentsIfNewer(session.api, carId);
  }

  final docs = await CarDocumentsStore.load(carId);
  final expiryHint = CarDocumentsExpiry.softHint(docs);
  if (!context.mounted) return;

  const kinds = <(CarDocumentKind, IconData)>[
    (CarDocumentKind.osago, Icons.shield_outlined),
    (CarDocumentKind.kasko, Icons.verified_user_outlined),
    (CarDocumentKind.license, Icons.badge_outlined),
    (CarDocumentKind.sts, Icons.directions_car_outlined),
    (CarDocumentKind.pts, Icons.description_outlined),
  ];

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 16, 8),
              child: Text(
                'Всё под рукой',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
              ),
            ),
            if (expiryHint != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Material(
                  color: HubTheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      expiryHint,
                      style: TextStyle(
                        color: HubTheme.textOf(ctx),
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ),
            for (final k in kinds)
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                leading: Icon(k.$2, color: HubTheme.primary, size: 26),
                title: Text(
                  k.$1.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: HubTheme.textOf(ctx),
                  ),
                ),
                subtitle: Text(
                  docs[k.$1]?.subtitle ?? 'Не заполнено',
                  style: TextStyle(
                    color: HubTheme.mutedTextOf(ctx),
                    fontSize: 13,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right,
                  color: HubTheme.mutedTextOf(ctx),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!context.mounted) return;
                  await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => CarDocumentEditorScreen(
                        carId: carId,
                        kind: k.$1,
                        initial: docs[k.$1],
                      ),
                    ),
                  );
                },
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Text(
                'Подсказки по срокам — только в приложении. '
                'Push-напоминания: включите Web Push в Настройках (VAPID).',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: HubTheme.mutedTextOf(ctx),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
