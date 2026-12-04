import 'package:flutter/material.dart';

import '../models/saved_place.dart';
import '../ui/hub_theme.dart';

/// Панель «Мои места» на карте — паритет Android `MapPlacesActionsPanel`.
class MapPlacesActionsPanel extends StatelessWidget {
  const MapPlacesActionsPanel({
    super.key,
    required this.savedPlaces,
    required this.onAddPlace,
    required this.onPlaceTap,
    required this.onEditPlace,
    required this.onDeletePlace,
    required this.onFuel,
    required this.onSto,
    required this.onParking,
    required this.onClose,
    this.onRouteToPlace,
    this.onOpenRoutes,
    this.formatPlaceName,
  });

  final List<SavedPlace> savedPlaces;
  final VoidCallback onAddPlace;
  final void Function(SavedPlace place) onPlaceTap;
  final void Function(SavedPlace place) onEditPlace;
  final void Function(SavedPlace place) onDeletePlace;
  final void Function(SavedPlace place)? onRouteToPlace;
  final VoidCallback onFuel;
  final VoidCallback onSto;
  final VoidCallback onParking;
  final VoidCallback onClose;
  final VoidCallback? onOpenRoutes;
  final String Function(String name)? formatPlaceName;

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    final nameFmt = formatPlaceName ?? (s) => s;

    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Мои места',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: HubTheme.primary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 22),
                  tooltip: 'Скрыть',
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          _ActionRow(
            icon: Icons.local_gas_station_outlined,
            label: 'Заправки рядом',
            onTap: onFuel,
          ),
          _ActionRow(
            icon: Icons.build_circle_outlined,
            label: 'СТО рядом',
            onTap: onSto,
          ),
          _ActionRow(
            icon: Icons.local_parking_outlined,
            label: 'Парковки рядом',
            onTap: onParking,
          ),
          if (onOpenRoutes != null)
            _ActionRow(
              icon: Icons.route_outlined,
              label: 'Сохранённые маршруты',
              onTap: onOpenRoutes!,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Сохранённые',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: muted,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: onAddPlace,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Добавить'),
                ),
              ],
            ),
          ),
          if (savedPlaces.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                'Долгое нажатие на карту — добавить место',
                style: TextStyle(fontSize: 13, color: muted),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: savedPlaces.length,
                itemBuilder: (context, index) {
                  final p = savedPlaces[index];
                  return _SavedPlaceRow(
                    icon: SavedPlaceIcons.iconData(p.iconId),
                    title: nameFmt(p.name),
                    subtitle:
                        '${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}',
                    onTap: () => onPlaceTap(p),
                    onEdit: () => onEditPlace(p),
                    onDelete: () => onDeletePlace(p),
                    onRoute: onRouteToPlace == null
                        ? null
                        : () => onRouteToPlace!(p),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: HubTheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: HubTheme.mutedTextOf(context),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedPlaceRow extends StatelessWidget {
  const _SavedPlaceRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    this.onRoute,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onRoute;

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: HubTheme.primary, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12.5, color: muted),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: muted, size: 20),
              onSelected: (v) {
                if (v == 'route') onRoute?.call();
                if (v == 'edit') onEdit();
                if (v == 'delete') onDelete();
              },
              itemBuilder: (context) => [
                if (onRoute != null)
                  const PopupMenuItem(
                    value: 'route',
                    child: Text('Построить маршрут'),
                  ),
                const PopupMenuItem(value: 'edit', child: Text('Редактировать')),
                const PopupMenuItem(value: 'delete', child: Text('Удалить')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
