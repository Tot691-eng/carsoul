import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/avatar_manager.dart';
import '../services/now_playing_media_service.dart';
import '../ui/hub_theme.dart';
import '../utils/constants.dart';
import '../widgets/map_music_mini_player.dart';
import 'navigation_task.dart';
import 'route_plan.dart';

/// Диалог маршрута — та же карточка, что сообщение машины на главной:
/// аватар, красное имя, текст предложения и действия внизу.
class MapNavDialog extends StatelessWidget {
  const MapNavDialog({
    super.key,
    required this.task,
    required this.carName,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onEndRoute,
    this.carId,
    this.moodKey = 'calm',
    this.onSelectRoute,
    this.suggestions = const [],
    this.onPickSuggestion,
    this.onDismissSearch,
    this.routeConfirmed = false,
    this.armedRouteIndex,
    this.divergenceWarning,
    this.music,
    this.onMusicPlayPause,
    this.onMusicNext,
    this.onMusicPrev,
    this.onMusicSeek,
    this.liveRemainingDistanceM,
    this.liveRemainingEtaSeconds,
    this.fillAvailableHeight = false,
    this.awaitingPhoneJoin = false,
    this.arrived = false,
  });

  final NavigationTask task;
  final String carName;
  final int? carId;
  final String moodKey;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onEndRoute;
  final ValueChanged<int>? onSelectRoute;
  final List<String> suggestions;
  final ValueChanged<String>? onPickSuggestion;

  /// Закрыть список найденных объектов без выбора (не стоп маршрута).
  final VoidCallback? onDismissSearch;

  /// Маршрут подтверждён — навигация активна; альты остаются в списке.
  final bool routeConfirmed;

  /// Индекс чипа, по которому ждём второе нажатие.
  final int? armedRouteIndex;

  /// Телефон и трекер сильно разошлись.
  final String? divergenceWarning;

  /// Мини-плеер системной музыки (MediaSession).
  final NowPlayingSnapshot? music;
  final VoidCallback? onMusicPlayPause;
  final VoidCallback? onMusicNext;
  final VoidCallback? onMusicPrev;
  final ValueChanged<int>? onMusicSeek;

  /// Живой остаток пути (м) / ETA (с) из NavigationMotion — не замороженный plan.
  final double? liveRemainingDistanceM;
  final int? liveRemainingEtaSeconds;

  /// Растянуть панель на всю высоту родителя: список адресов занимает остаток вверх.
  final bool fillAvailableHeight;

  /// Маршрут от точки на карте: телефон ещё не на линии.
  final bool awaitingPhoneJoin;

  /// Доехали до конца маршрута — текст «приехали», не «едем к…».
  final bool arrived;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = task.selectedRoute;
    final name = carName.trim().isEmpty ? 'CarSoul' : carName.trim();
    final body = _message(
      task,
      awaitingPhoneJoin: awaitingPhoneJoin,
      arrived: arrived,
    );
    final radius = HubTheme.panelRadius;

    final collapsedHint = suggestions.isNotEmpty
        ? 'Выбери адрес · ${suggestions.length}'
        : _collapsedLine(
            task,
            selected,
            divergenceWarning: divergenceWarning,
            liveRemainingDistanceM: liveRemainingDistanceM,
            liveRemainingEtaSeconds: liveRemainingEtaSeconds,
            awaitingPhoneJoin: awaitingPhoneJoin,
            arrived: arrived,
          );

    final header = InkWell(
      onTap: onToggleExpanded,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _NavCarAvatar(
            carId: carId,
            moodKey: moodKey.isEmpty ? 'calm' : moodKey,
            size: 46,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: HubTheme.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: HubTheme.mutedTextOf(context),
                    ),
                  ],
                ),
                if (!expanded) ...[
                  const SizedBox(height: 4),
                  Text(
                    collapsedHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.25,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 6),
                  Text(
                    body,
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.35,
                      fontSize: 14.5,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final expandedRouteBody = <Widget>[
      if (task.phase == NavigationTaskPhase.building) ...[
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            minHeight: 3,
            color: HubTheme.primary,
            backgroundColor: HubTheme.subtleFillOf(context),
          ),
        ),
      ],
      if (selected != null && task.phase == NavigationTaskPhase.ready) ...[
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    arrived
                        ? 'На месте · 0 км'
                        : '${_etaLine(selected, liveSeconds: liveRemainingEtaSeconds)} · '
                            '${_distanceLine(selected, liveMeters: liveRemainingDistanceM)}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                  if ((divergenceWarning ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      divergenceWarning!.trim(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: HubTheme.statusWarn,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Выключить маршрут',
              onPressed: onEndRoute,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: 40,
                minHeight: 40,
              ),
              icon: Icon(
                Icons.close_rounded,
                color: HubTheme.primary,
                size: 26,
              ),
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          // Альтернативы остаются после подтверждения: confirmed ≠ «стереть варианты».
          child: task.routes.isEmpty
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (task.routes.length == 1)
                          _HubRouteChip(
                            label: routeConfirmed ? 'Маршрут' : 'Поехали',
                            selected: true,
                            armed: !routeConfirmed && armedRouteIndex == 0,
                            onTap: onSelectRoute == null
                                ? null
                                : () => onSelectRoute!(0),
                          )
                        else
                          for (var i = 0; i < task.routes.length; i++)
                            _HubRouteChip(
                              label: i == 0 ? 'Основной' : 'Альт. $i',
                              selected: i == task.selectedRouteIndex,
                              armed: !routeConfirmed &&
                                  armedRouteIndex == i,
                              onTap: onSelectRoute == null
                                  ? null
                                  : () => onSelectRoute!(i),
                            ),
                      ],
                    ),
                    if (!routeConfirmed && armedRouteIndex != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Нажми ещё раз, чтобы поехать этим путём.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (routeConfirmed && task.routes.length > 1) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Можно переключить маршрут чипом или нажатием на линию на карте.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ] else ...[
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            tooltip: 'Выключить маршрут',
            onPressed: onEndRoute,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.close_rounded,
              color: HubTheme.primary,
              size: 26,
            ),
          ),
        ),
      ],
    ];

    final suggestionHeader = suggestions.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Куда именно? · ${suggestions.length}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Закрыть список',
                  onPressed: onDismissSearch ?? onEndRoute,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    color: HubTheme.primary,
                    size: 26,
                  ),
                ),
              ],
            ),
          );

    final musicBlock = (music != null &&
            onMusicPlayPause != null &&
            onMusicNext != null &&
            onMusicPrev != null &&
            suggestions.isEmpty)
        ? AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: music!.showPlayer
                ? MapMusicMiniPlayer(
                    key: const ValueKey('music_on'),
                    snapshot: music!,
                    onPlayPause: onMusicPlayPause!,
                    onNext: onMusicNext!,
                    onPrev: onMusicPrev!,
                    onSeek: onMusicSeek,
                  )
                : const SizedBox.shrink(key: ValueKey('music_off')),
          )
        : const SizedBox.shrink();

    final columnChildren = <Widget>[
      header,
      if (expanded) ...expandedRouteBody,
      suggestionHeader,
      if (suggestions.isNotEmpty)
        if (fillAvailableHeight)
          Expanded(
            child: _AddressSuggestionList(
              suggestions: suggestions,
              onPick: onPickSuggestion,
              expand: true,
            ),
          )
        else
          _AddressSuggestionList(
            suggestions: suggestions,
            onPick: onPickSuggestion,
          ),
      musicBlock,
    ];

    final panel = Material(
      color: HubTheme.panelOf(context),
      borderRadius: radius,
      elevation: 0,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: HubTheme.softShadowOf(context),
          color: HubTheme.panelOf(context),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            12,
            10,
            (music?.showPlayer ?? false) ? 16 : 12,
          ),
          child: Column(
            mainAxisSize:
                fillAvailableHeight ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: columnChildren,
          ),
        ),
      ),
    );

    // Список объектов: свайп вниз = отказ от выбора (не стоп навигации).
    if (suggestions.isNotEmpty && onDismissSearch != null) {
      return Dismissible(
        key: ValueKey(
          'search_sug_${suggestions.length}_'
          '${suggestions.isEmpty ? 0 : suggestions.first.hashCode}',
        ),
        direction: DismissDirection.down,
        onDismissed: (_) => onDismissSearch!(),
        child: panel,
      );
    }
    return panel;
  }

  static String _message(
    NavigationTask task, {
    bool awaitingPhoneJoin = false,
    bool arrived = false,
  }) {
    if (awaitingPhoneJoin && task.phase == NavigationTaskPhase.ready) {
      return 'Вы не на маршруте. Когда окажетесь на нём — начну ведение.';
    }
    switch (task.phase) {
      case NavigationTaskPhase.building:
        return 'Строю маршрут к «${task.destinationLabel ?? task.title}»…';
      case NavigationTaskPhase.ready:
        if (arrived) {
          final dest = (task.destinationLabel ?? task.title).trim();
          if (dest.isEmpty) {
            return 'Хозяин, мы на месте. Маршрут пройден.';
          }
          return 'Хозяин, мы приехали к «$dest». Маршрут пройден.';
        }
        return 'Едем к «${task.destinationLabel ?? task.title}».';
      case NavigationTaskPhase.error:
        return task.errorMessage ??
            'Не получилось построить маршрут. Попробуем ещё раз?';
      case NavigationTaskPhase.waiting:
        if (task.hasDestination) {
          return 'Точка есть. Сейчас посчитаю дорогу.';
        }
        return 'Скажи «едем домой» или адрес — или долго нажми на карту.';
    }
  }

  /// Одна строка под именем в свёрнутой панели: ETA · км · куда.
  static String _collapsedLine(
    NavigationTask task,
    RoutePlan? selected, {
    String? divergenceWarning,
    double? liveRemainingDistanceM,
    int? liveRemainingEtaSeconds,
    bool awaitingPhoneJoin = false,
    bool arrived = false,
  }) {
    if (awaitingPhoneJoin && task.phase == NavigationTaskPhase.ready) {
      return 'Вы не на маршруте';
    }
    final warn = (divergenceWarning ?? '').trim();
    if (warn.isNotEmpty) return warn;
    final dest = (task.destinationLabel ?? task.title).trim();
    switch (task.phase) {
      case NavigationTaskPhase.building:
        return dest.isEmpty ? 'Считаю маршрут…' : 'Считаю · $dest';
      case NavigationTaskPhase.error:
        return task.errorMessage?.trim().isNotEmpty == true
            ? task.errorMessage!.trim()
            : 'Ошибка маршрута';
      case NavigationTaskPhase.waiting:
        return dest.isEmpty ? 'Куда едем?' : 'Жду старт · $dest';
      case NavigationTaskPhase.ready:
        if (arrived) {
          return dest.isEmpty ? 'На месте · маршрут пройден' : 'Приехали · $dest';
        }
        if (selected == null) {
          return dest.isEmpty ? 'Маршрут готов' : 'Едем к $dest';
        }
        final meta =
            '${_etaLine(selected, liveSeconds: liveRemainingEtaSeconds)} · '
            '${_distanceLine(selected, liveMeters: liveRemainingDistanceM)}';
        if (dest.isEmpty) return meta;
        return '$meta · $dest';
    }
  }

  static String _etaLine(RoutePlan plan, {int? liveSeconds}) {
    final raw = liveSeconds ?? plan.etaSeconds.round();
    if (raw <= 0) return 'на месте';
    final sec = raw.clamp(1, 99999);
    final mins = (sec / 60).round().clamp(1, 9999);
    if (mins < 60) return '$mins мин';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '$h ч' : '$h ч $m мин';
  }

  static String _distanceLine(RoutePlan plan, {double? liveMeters}) {
    final meters = liveMeters ?? plan.distanceM;
    if (meters < 5) return '0 км';
    final km = meters / 1000.0;
    final kmStr = km >= 100
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1).replaceAll('.', ',');
    return '$kmStr км';
  }
}

class _HubRouteChip extends StatelessWidget {
  const _HubRouteChip({
    required this.label,
    required this.selected,
    this.armed = false,
    this.onTap,
  });

  final String label;
  final bool selected;
  final bool armed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? HubTheme.primary
        : HubTheme.panelOf(context);
    final fg = selected ? Colors.white : HubTheme.textOf(context);
    final border = selected
        ? (armed ? Colors.white : Colors.transparent)
        : (armed ? HubTheme.primary : HubTheme.hairlineOf(context));
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border, width: armed ? 2 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(
                  armed ? Icons.done_all_rounded : Icons.check_rounded,
                  size: 16,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavCarAvatar extends StatefulWidget {
  const _NavCarAvatar({
    required this.carId,
    required this.moodKey,
    this.size = 46,
  });

  final int? carId;
  final String moodKey;
  final double size;

  @override
  State<_NavCarAvatar> createState() => _NavCarAvatarState();
}

class _NavCarAvatarState extends State<_NavCarAvatar> {
  String? _photoPath;
  String? _cartoonPath;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _NavCarAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.carId != widget.carId ||
        oldWidget.moodKey != widget.moodKey) {
      _load();
    }
  }

  Future<void> _load() async {
    final carId = widget.carId;
    if (carId == null || carId <= 0) {
      if (mounted) {
        setState(() {
          _photoPath = null;
          _cartoonPath = null;
        });
      }
      return;
    }
    final token = ++_loadToken;
    String? photo;
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${carId}_${AppConstants.avatarPhotoPathSuffix}';
    final path = prefs.getString(key);
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      photo = path;
    }
    final cartoon =
        await AvatarManager.getMoodAvatarPath(carId, widget.moodKey);
    if (!mounted || token != _loadToken) return;
    setState(() {
      _photoPath = photo;
      _cartoonPath = cartoon;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cache = (widget.size * dpr).round().clamp(64, 256);
    final path = _photoPath ?? _cartoonPath;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipOval(
          child: path != null
              ? Image.file(
                  File(path),
                  key: ValueKey(path),
                  fit: BoxFit.cover,
                  width: widget.size,
                  height: widget.size,
                  filterQuality: FilterQuality.medium,
                  cacheWidth: cache,
                  cacheHeight: cache,
                  errorBuilder: (_, __, ___) => _iconFallback(),
                )
              : _iconFallback(),
        ),
      ),
    );
  }

  Widget _iconFallback() {
    return ColoredBox(
      color: Colors.white,
      child: Center(
        child: Icon(
          Icons.directions_car_rounded,
          size: widget.size * 0.52,
          color: HubTheme.primary,
        ),
      ),
    );
  }
}

/// Вертикальный список адресов — без узких чипов; expand = на всю высоту панели.
class _AddressSuggestionList extends StatelessWidget {
  const _AddressSuggestionList({
    required this.suggestions,
    this.onPick,
    this.expand = false,
  });

  final List<String> suggestions;
  final ValueChanged<String>? onPick;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final list = ListView.separated(
      shrinkWrap: !expand,
      padding: EdgeInsets.zero,
      physics: const ClampingScrollPhysics(),
      itemCount: suggestions.length,
      separatorBuilder: (_, __) => Divider(
        height: 1,
        thickness: 1,
        color: HubTheme.hairlineOf(context),
      ),
      itemBuilder: (context, i) {
        final s = suggestions[i];
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPick == null ? null : () => onPick!(s),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    Icons.place_outlined,
                    size: 18,
                    color: HubTheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontSize: 14,
                            height: 1.25,
                            fontWeight: FontWeight.w500,
                            color: HubTheme.textOf(context),
                          ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: HubTheme.mutedTextOf(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (expand) return list;
    // Высота ровно по числу строк (потолок — 5 ближайших снаружи).
    final n = suggestions.length.clamp(1, 5);
    final maxH = (n * 52.0).clamp(52.0, 260.0);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: list,
    );
  }
}

