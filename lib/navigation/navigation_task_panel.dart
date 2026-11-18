import 'package:flutter/material.dart';

import 'navigation_task.dart';
import 'route_plan.dart';
import 'vehicle_position.dart';

/// Компактная панель задания навигации / маршрута.
class NavigationTaskPanel extends StatelessWidget {
  const NavigationTaskPanel({
    super.key,
    required this.task,
    required this.choice,
    required this.mode,
    required this.voiceOn,
    required this.onMode,
    required this.onVoice,
    required this.onClose,
    this.onSelectRoute,
    this.onRebuild,
  });

  final NavigationTask task;
  final VehiclePositionChoice choice;
  final PositionMode mode;
  final bool voiceOn;
  final VoidCallback onMode;
  final VoidCallback onVoice;
  final VoidCallback onClose;
  final ValueChanged<int>? onSelectRoute;
  final VoidCallback? onRebuild;

  @override
  Widget build(BuildContext context) {
    final guide = choice.guidance;
    final where = guide == null
        ? 'Для поворотов нет свежей точки'
        : 'Ведение: ${guide.source == PositionSourceKind.phone ? 'телефон' : 'трекер'}';
    final selected = task.selectedRoute;

    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(16),
      color: const Color(0xF7FFFcf7),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _headline(task),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Закрыть задание',
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              _subtitle(task),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            if (task.phase == NavigationTaskPhase.building) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(minHeight: 2),
            ],
            if (selected != null && task.phase == NavigationTaskPhase.ready) ...[
              const SizedBox(height: 8),
              Text(
                _etaLine(selected),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _distanceLine(selected),
                style: TextStyle(color: Colors.grey.shade800),
              ),
              if (selected.explanation != null &&
                  selected.explanation!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  selected.explanation!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
              if (task.routes.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < task.routes.length; i++)
                      ChoiceChip(
                        label: Text(
                          i == 0 ? 'Основной' : 'Альт. $i',
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: i == task.selectedRouteIndex,
                        onSelected: onSelectRoute == null
                            ? null
                            : (_) => onSelectRoute!(i),
                      ),
                  ],
                ),
              ],
            ],
            const SizedBox(height: 4),
            Text(
              '$where · запись: ${choice.recordSource} · ${_modeLabel(mode)}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
            Row(
              children: [
                TextButton(onPressed: onMode, child: const Text('Источник')),
                TextButton(
                  onPressed: onVoice,
                  child: Text(voiceOn ? 'Голос вкл' : 'Голос выкл'),
                ),
                if (onRebuild != null && task.hasDestination)
                  TextButton(
                    onPressed: onRebuild,
                    child: const Text('Обновить'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _headline(NavigationTask task) {
    switch (task.phase) {
      case NavigationTaskPhase.building:
        return 'Строим маршрут…';
      case NavigationTaskPhase.ready:
        return 'До назначения';
      case NavigationTaskPhase.error:
        return 'Маршрут не построен';
      case NavigationTaskPhase.waiting:
        return 'Маршрут не построен';
    }
  }

  static String _subtitle(NavigationTask task) {
    switch (task.phase) {
      case NavigationTaskPhase.building:
        return task.destinationLabel ?? task.title;
      case NavigationTaskPhase.ready:
        return task.destinationLabel ?? task.title;
      case NavigationTaskPhase.error:
        return task.errorMessage ??
            'Не удалось построить маршрут. Попробуйте ещё раз.';
      case NavigationTaskPhase.waiting:
        if (task.hasDestination) {
          return 'Точка выбрана. Нажмите «Обновить» или подождите расчёт.';
        }
        return 'Укажите точку на карте: «Построить маршрут сюда».';
    }
  }

  static String _etaLine(RoutePlan plan) {
    final sec = plan.etaSeconds;
    final mins = (sec / 60).round().clamp(1, 9999);
    final traffic = plan.durationWithTrafficS != null;
    if (mins < 60) {
      return traffic ? '$mins мин с учётом дорог' : '$mins мин';
    }
    final h = mins ~/ 60;
    final m = mins % 60;
    final body = m == 0 ? '$h ч' : '$h ч $m мин';
    return traffic ? '$body с учётом дорог' : body;
  }

  static String _distanceLine(RoutePlan plan) {
    final km = plan.distanceM / 1000.0;
    final kmStr = km >= 100
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1).replaceAll('.', ',');
    final provider = plan.provider;
    final conf = plan.trafficConfidence;
    final bits = <String>['$kmStr км'];
    if (provider.isNotEmpty && provider != 'none') {
      bits.add(provider);
    }
    if (conf.isNotEmpty && conf != 'NO_DATA') {
      bits.add(conf);
    }
    return bits.join(' · ');
  }

  static String _modeLabel(PositionMode mode) {
    switch (mode) {
      case PositionMode.auto:
        return 'AUTO';
      case PositionMode.phone:
        return 'PHONE';
      case PositionMode.tracker:
        return 'TRACKER';
    }
  }
}
