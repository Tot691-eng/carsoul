import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'hub_action_sheet.dart';
import 'tab_circle_action_button.dart';
import '../utils/feature_flags.dart';

/// Нижняя кнопка «Сервис» — меню в bottom sheet (как «Всё под рукой»).
class ServiceActionsBar extends StatelessWidget {
  final VoidCallback onBookSto;
  final VoidCallback onFindParts;
  final VoidCallback onTechInspection;
  final VoidCallback onEvacuator;

  const ServiceActionsBar({
    super.key,
    required this.onBookSto,
    required this.onFindParts,
    required this.onTechInspection,
    required this.onEvacuator,
  });

  Future<void> _openSheet(BuildContext context) {
    return showHubActionSheet(
      context: context,
      title: 'Сервис',
      items: [
        HubActionSheetItem(
          icon: Icons.calendar_today,
          label: 'Записаться на СТО',
          onTap: onBookSto,
        ),
        HubActionSheetItem(
          icon: Icons.build_circle_outlined,
          label: 'Подобрать запчасть',
          onTap: onFindParts,
        ),
        HubActionSheetItem(
          icon: Icons.fact_check_outlined,
          label: 'Пройти техосмотр',
          onTap: onTechInspection,
        ),
        if (FeatureFlags.showIncompleteFeaturesWatch(context))
          HubActionSheetItem(
            icon: Icons.local_shipping_outlined,
            label: 'Вызвать эвакуатор',
            onTap: onEvacuator,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return TabCircleActionAnchor(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TabCircleActionButton(
            icon: Icons.vpn_key_outlined,
            label: 'Сервис',
            onTap: () => unawaited(_openSheet(context)),
          ),
        ],
      ),
    );
  }
}

/// Диалог / карта: найти эвакуатор рядом.
Future<void> showEvacuatorOptions(BuildContext context) async {
  await showHubActionSheet(
    context: context,
    title: 'Вызвать эвакуатор',
    items: [
      HubActionSheetItem(
        icon: Icons.map_outlined,
        label: 'Найти на карте',
        subtitle: 'Яндекс.Карты — эвакуатор',
        onTap: () async {
          final uri = Uri.parse(
            'https://yandex.ru/maps/?text=${Uri.encodeComponent('эвакуатор')}',
          );
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        },
      ),
      HubActionSheetItem(
        icon: Icons.phone_in_talk,
        label: 'Экстренные службы',
        subtitle: '112',
        onTap: () async {
          final uri = Uri.parse('tel:112');
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri);
          }
        },
      ),
    ],
  );
}
