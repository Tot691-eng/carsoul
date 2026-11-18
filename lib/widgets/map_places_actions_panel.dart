import 'package:flutter/material.dart';

import '../models/saved_place.dart';
import 'tab_circle_action_button.dart';

/// Панель «Мои места» на карте — в стиле «Сервис» / «Давай экономить».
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
  final String Function(String name)? formatPlaceName;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final nameFmt = formatPlaceName ?? (s) => s;
    final panelBg = Colors.white;

    return Material(
      elevation: 3,
      shadowColor: Colors.black26,
      color: panelBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 4),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: Text(
                      'Мои места',
                      style: tabActionPanelTitleStyle(context),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Сохранённые',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'Долгое нажатие на карту — добавить место',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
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
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: cs.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: tabActionPanelMenuItemStyle(context),
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: cs.onSurfaceVariant,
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
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: cs.primary, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: cs.onSurfaceVariant, size: 20),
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
