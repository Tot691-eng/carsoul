import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/car.dart';
import '../providers/auth_provider.dart';
import '../utils/constants.dart';
import '../utils/distance_format.dart';
import '../services/car_milestone_engagement_service.dart';
import '../widgets/achievement_badge_icon.dart';
import '../services/avatar_manager.dart';
import '../widgets/mood_car_illustration.dart';
import '../ui/hub_theme.dart';

/// Состояние аватара (характер из элементов авто)
enum AvatarState {
  neutral,
  happy,
  alert,
  tired,
  sleeping,
}

/// Статус автомобиля для отображения в заголовке (пока мок)
enum CarStatusKind {
  driving,
  parked,
  charging,
  sleeping,
}

enum CarMoodKind {
  joyful,
  calm,
  tired,
  alert,
  sleepy,
}

/// Три положения шторки души: закрыто / превью с машиной / полностью открыто.
enum SoulSheetSnap { closed, peek, open }

/// Динамический заголовок чата: живой аватар + строка статуса
class ChatHeader extends StatefulWidget {
  final Car car;
  /// Текущий статус (пока мок; позже из телематики)
  final CarStatusKind statusKind;
  final String statusText;
  /// Если задано — строка «Настроение» берётся из последнего проактивного сообщения (износ / smalltalk).
  final CarMoodKind? moodKindOverride;
  final String? moodTextOverride;
  final VoidCallback? onClearChat;
  /// 0–100, null — скрыть шкалу.
  final int? bondScore;
  final String? bondLabel;
  final int daysTogether;
  final int kmTogether;
  final bool drivenToday;
  final List<CarSoulBadge> badges;
  final int neglectedDays;
  final int overdueCount;
  final CarSoulRank? rank;
  /// Подсказка: что сейчас улучшит настроение.
  final String? moodTip;
  /// Настроение из шкалы связи (joyful/calm/tired/sleepy/alert).
  final String? bondMoodKey;
  final String? bondMoodLabel;
  final int? realAgeYears;
  final double? feltAgeYears;
  final String? feltAgeLabel;
  final String? feltAgeTip;
  /// Высота шторы до поля ввода (из родителя). 0 — 48% экрана.
  final double sheetMaxHeight;
  /// Открыть отдельный экран души (вместо шторки).
  final VoidCallback? onOpenSoulProfile;

  const ChatHeader({
    super.key,
    required this.car,
    this.statusKind = CarStatusKind.parked,
    this.statusText = 'Припаркован',
    this.moodKindOverride,
    this.moodTextOverride,
    this.onClearChat,
    this.bondScore,
    this.bondLabel,
    this.daysTogether = 0,
    this.kmTogether = 0,
    this.drivenToday = false,
    this.badges = const [],
    this.neglectedDays = 0,
    this.overdueCount = 0,
    this.rank,
    this.moodTip,
    this.bondMoodKey,
    this.bondMoodLabel,
    this.realAgeYears,
    this.feltAgeYears,
    this.feltAgeLabel,
    this.feltAgeTip,
    this.sheetMaxHeight = 0,
    this.onOpenSoulProfile,
  });

  @override
  State<ChatHeader> createState() => ChatHeaderState();
}

class ChatHeaderState extends State<ChatHeader> with TickerProviderStateMixin {
  AvatarState _avatarState = AvatarState.neutral;
  late AnimationController _tapController;
  late AnimationController _sheetController;
  late AnimationController _breathController;
  late AnimationController _fireworksController;
  String _avatarType = AppConstants.avatarDefault;
  String? _customAvatarPath;
  String? _cartoonAvatarPath;
  String _cartoonMoodLoaded = '';
  bool _sheetOpen = false;
  SoulSheetSnap _snap = SoulSheetSnap.peek;
  Set<String> _celebrateKeys = {};

  /// Базовая высота арта машины (до масштаба 0.8).
  double _carArtHeightBase(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 360;
    return compact ? 108.0 : 132.0;
  }

  /// Высота картинки машины (−20% от исходной).
  double _carArtHeight(BuildContext context) =>
      _carArtHeightBase(context) * 0.8;

  /// Подъём машины вверх (прежний lift + 20% от исходной высоты арта).
  double _carLiftPx(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 360;
    final baseLift = compact ? 22.0 : 28.0;
    return baseLift + _carArtHeightBase(context) * 0.20;
  }

  double _peekFraction(BuildContext context) => 0.0;

  double _snapValue(BuildContext context, SoulSheetSnap snap) {
    switch (snap) {
      case SoulSheetSnap.closed:
        return 0.0;
      case SoulSheetSnap.peek:
        return _peekFraction(context);
      case SoulSheetSnap.open:
        return 1.0;
    }
  }

  /// Полностью закрыть шторку (тап по сообщению в чате).
  void closeSheet() {}

  /// Вернуть превью с картинкой машины (вкладка чата / возврат в приложение).
  void restoreDefaultSheet() {}

  /// Открыть профиль души (отдельный экран вместо шторки).
  void openAchievementsSheet() => widget.onOpenSoulProfile?.call();

  @override
  void initState() {
    super.initState();
    _tapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _sheetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _fireworksController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _breathController = AnimationController(
      vsync: this,
      duration: _breathPeriod(),
    );
    _tapController.addStatusListener((status) {
      if (status == AnimationStatus.completed) _tapController.reset();
    });
    _fireworksController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _celebrateKeys = {});
      }
    });
    _breathController.repeat(reverse: true);
    _loadAvatarType();
    _loadCustomAvatarPath();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _snapTo(SoulSheetSnap.closed, animate: false);
    });
  }

  Future<void> _loadAvatarType() async {
    // Пока используем один общий аватар — игнорируем сохранённый тип
    if (!mounted) return;
    if (_avatarType != AppConstants.avatarDefault) {
      setState(() => _avatarType = AppConstants.avatarDefault);
    }
  }

  /// Перезагрузить фото / мультяшный аватар после сохранения в настройках.
  void reloadAvatars() {
    unawaited(_loadCustomAvatarPath());
    _cartoonMoodLoaded = '';
    unawaited(_loadCartoonAvatarForMood(_soulPanelMoodArtKey(
      bondMoodKey: widget.bondMoodKey,
      bondScore: widget.bondScore,
      neglectedDays: widget.neglectedDays,
      overdueCount: widget.overdueCount,
    )));
  }

  Future<void> _loadCartoonAvatarForMood(String moodKey) async {
    if (widget.car.id <= 0) {
      if (!mounted) return;
      setState(() {
        _cartoonAvatarPath = null;
        _cartoonMoodLoaded = moodKey;
      });
      return;
    }
    final path = await AvatarManager.getMoodAvatarPath(widget.car.id, moodKey);
    if (!mounted) return;
    setState(() {
      _cartoonAvatarPath = path;
      _cartoonMoodLoaded = moodKey;
    });
  }

  Future<void> _loadCustomAvatarPath() async {
    if (widget.car.id <= 0) {
      if (!mounted) return;
      setState(() => _customAvatarPath = null);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_${AppConstants.avatarPhotoPathSuffix}';
    final path = prefs.getString(key);
    if (!mounted) return;
    final ok = path != null && path.isNotEmpty && await File(path).exists();
    setState(() => _customAvatarPath = ok ? path : null);
  }

  @override
  void didUpdateWidget(covariant ChatHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.car.id != widget.car.id) {
      _snap = SoulSheetSnap.peek;
      _sheetOpen = false;
      _celebrateKeys = {};
      _fireworksController.reset();
      _loadAvatarType();
      _loadCustomAvatarPath();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _snapTo(SoulSheetSnap.peek, animate: false);
      });
    } else {
      _loadAvatarType();
      _loadCustomAvatarPath();
      if (_sheetOpen && oldWidget.badges.length != widget.badges.length) {
        unawaited(_startBadgeCelebration());
      }
    }
    if (oldWidget.statusKind != widget.statusKind ||
        oldWidget.moodKindOverride != widget.moodKindOverride ||
        oldWidget.bondScore != widget.bondScore ||
        oldWidget.neglectedDays != widget.neglectedDays ||
        oldWidget.overdueCount != widget.overdueCount ||
        oldWidget.car.id != widget.car.id) {
      _syncBreathRhythm();
    }
  }

  @override
  void dispose() {
    _tapController.dispose();
    _sheetController.dispose();
    _fireworksController.dispose();
    _breathController.dispose();
    super.dispose();
  }

  void _onAvatarTap() {
    HapticFeedback.mediumImpact();
    if (_tapController.isAnimating) return;
    _tapController.forward(from: 0.0);
  }

  void _snapTo(SoulSheetSnap snap, {bool animate = true}) {
    final peekF = _peekFraction(context);
    final target = switch (snap) {
      SoulSheetSnap.closed => 0.0,
      SoulSheetSnap.peek => peekF,
      SoulSheetSnap.open => 1.0,
    };
    final wasOpen = _sheetOpen;
    _snap = snap;
    _sheetOpen = snap == SoulSheetSnap.open;
    if (animate) {
      setState(() {});
      _sheetController.animateTo(
        target,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    } else {
      _sheetController.value = target;
      setState(() {});
    }
    if (_sheetOpen && !wasOpen) {
      unawaited(_startBadgeCelebration());
    } else if (!_sheetOpen) {
      _fireworksController.reset();
      _celebrateKeys = {};
    }
  }

  void _setSheetOpen(bool open) {
    _snapTo(open ? SoulSheetSnap.open : SoulSheetSnap.closed);
  }

  Future<void> _startBadgeCelebration() async {
    if (widget.badges.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final replayKey = 'car_${widget.car.id}_badge_fireworks_v1';
    final listKey = 'car_${widget.car.id}_badge_celebrated_keys';
    final celebrated = prefs.getStringList(listKey) ?? const <String>[];
    final replayAll = prefs.getBool(replayKey) != true;
    final keys = widget.badges.map((b) => b.key).toList();
    final fresh = replayAll
        ? keys
        : keys.where((k) => !celebrated.contains(k)).toList();
    if (fresh.isEmpty || !mounted || !_sheetOpen) return;
    setState(() => _celebrateKeys = fresh.toSet());
    HapticFeedback.mediumImpact();
    _fireworksController.forward(from: 0);
    await prefs.setStringList(
      listKey,
      <String>{...celebrated, ...keys}.toList(),
    );
    await prefs.setBool(replayKey, true);
  }

  void _onHandleTap() {
    HapticFeedback.mediumImpact();
    switch (_snap) {
      case SoulSheetSnap.closed:
        _snapTo(SoulSheetSnap.peek);
      case SoulSheetSnap.peek:
        _snapTo(SoulSheetSnap.open);
      case SoulSheetSnap.open:
        _snapTo(SoulSheetSnap.closed);
    }
  }

  void _onHandleDragUpdate(DragUpdateDetails details) {
    final span = widget.sheetMaxHeight > 80 ? widget.sheetMaxHeight : 520.0;
    final next = (_sheetController.value + details.delta.dy / span).clamp(0.0, 1.0);
    _sheetController.value = next;
    final peekF = _peekFraction(context);
    _snap = next <= 0.04
        ? SoulSheetSnap.closed
        : (next < (peekF + 1.0) / 2 ? SoulSheetSnap.peek : SoulSheetSnap.open);
    _sheetOpen = _snap == SoulSheetSnap.open;
  }

  void _onHandleDragEnd(DragEndDetails details) {
    final vy = details.velocity.pixelsPerSecond.dy;
    final v = _sheetController.value;
    final peekF = _peekFraction(context);
    SoulSheetSnap target;
    if (vy > 900) {
      target = SoulSheetSnap.open;
    } else if (vy < -900) {
      target = SoulSheetSnap.closed;
    } else {
      final candidates = <(SoulSheetSnap, double)>[
        (SoulSheetSnap.closed, 0.0),
        (SoulSheetSnap.peek, peekF),
        (SoulSheetSnap.open, 1.0),
      ];
      target = candidates
          .reduce((a, b) => (v - a.$2).abs() < (v - b.$2).abs() ? a : b)
          .$1;
    }
    if (target != _snap) {
      HapticFeedback.lightImpact();
    }
    _snapTo(target);
  }

  CarMoodKind _currentMoodKind() {
    if (widget.moodKindOverride == CarMoodKind.alert) {
      return CarMoodKind.alert;
    }
    final fromBond = _moodKindFromKey(widget.bondMoodKey);
    if (fromBond != null) return fromBond;
    return _moodFromBond(
      widget.bondScore,
      widget.neglectedDays,
      overdueCount: widget.overdueCount,
    );
  }

  static CarMoodKind? _moodKindFromKey(String? key) {
    switch ((key ?? '').trim().toLowerCase()) {
      case 'joyful':
        return CarMoodKind.joyful;
      case 'calm':
        return CarMoodKind.calm;
      case 'tired':
        return CarMoodKind.tired;
      case 'sleepy':
        return CarMoodKind.sleepy;
      case 'alert':
        return CarMoodKind.alert;
      default:
        return null;
    }
  }

  static CarMoodKind _moodFromBond(
    int? score,
    int neglectedDays, {
    int overdueCount = 0,
  }) {
    final s = score ?? 55;
    CarMoodKind kind;
    if (s >= 75) {
      kind = CarMoodKind.joyful;
    } else if (s >= 55) {
      kind = CarMoodKind.calm;
    } else if (s >= 40) {
      kind = CarMoodKind.tired;
    } else if (neglectedDays >= 5 || s < 22) {
      kind = CarMoodKind.alert;
    } else {
      kind = CarMoodKind.sleepy;
    }
    if (overdueCount >= 2 &&
        (kind == CarMoodKind.joyful || kind == CarMoodKind.calm)) {
      return CarMoodKind.tired;
    }
    if (overdueCount >= 1 && kind == CarMoodKind.joyful) {
      return CarMoodKind.calm;
    }
    return kind;
  }

  static String _moodLabel(CarMoodKind k) {
    switch (k) {
      case CarMoodKind.joyful:
        return 'Тёплое';
      case CarMoodKind.calm:
        return 'Спокойное';
      case CarMoodKind.tired:
        return 'Скучает';
      case CarMoodKind.alert:
        return 'Одинокое';
      case CarMoodKind.sleepy:
        return 'Тусклое';
    }
  }

  /// Полный цикл вдох–выдох: быстрее в тревоге, медленнее когда тускло.
  Duration _breathPeriod() {
    switch (_currentMoodKind()) {
      case CarMoodKind.alert:
        return const Duration(milliseconds: 1100);
      case CarMoodKind.joyful:
        return const Duration(milliseconds: 1600);
      case CarMoodKind.calm:
        return const Duration(milliseconds: 2800);
      case CarMoodKind.tired:
        return const Duration(milliseconds: 3800);
      case CarMoodKind.sleepy:
        return const Duration(milliseconds: 5200);
    }
  }

  void _syncBreathRhythm() {
    final next = _breathPeriod();
    if (_breathController.duration == next && _breathController.isAnimating) {
      return;
    }
    final t = _breathController.value;
    _breathController
      ..stop()
      ..duration = next
      ..value = t
      ..repeat(reverse: true);
  }

  Color _neonBase(BuildContext context) {
    switch (_currentMoodKind()) {
      case CarMoodKind.joyful:
        return const Color(0xFFFFE066);
      case CarMoodKind.calm:
        return const Color(0xFFFFC107);
      case CarMoodKind.tired:
        return const Color(0xFFFF7043);
      case CarMoodKind.sleepy:
        return const Color(0xFF6D1B1B);
      case CarMoodKind.alert:
        return const Color(0xFFB71C1C);
    }
  }

  static String _daysTogetherLabel(int days) {
    if (days <= 0) return 'Сегодня';
    final mod10 = days % 10;
    final mod100 = days % 100;
    if (mod10 == 1 && mod100 != 11) return '$days день';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return '$days дня';
    }
    return '$days дней';
  }

  static String _yearsRu(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod100 >= 11 && mod100 <= 14) return 'лет';
    if (mod10 == 1) return 'год';
    if (mod10 >= 2 && mod10 <= 4) return 'года';
    return 'лет';
  }

  static IconData _statusIcon(CarStatusKind kind) {
    switch (kind) {
      case CarStatusKind.driving:
        return Icons.circle;
      case CarStatusKind.parked:
        return Icons.local_parking;
      case CarStatusKind.charging:
        return Icons.battery_charging_full;
      case CarStatusKind.sleeping:
        return Icons.bedtime;
    }
  }

  static Color _statusColor(BuildContext context, CarStatusKind kind) {
    switch (kind) {
      case CarStatusKind.driving:
        return Colors.green;
      case CarStatusKind.parked:
        return Theme.of(context).colorScheme.primary;
      case CarStatusKind.charging:
        return Colors.amber.shade700;
      case CarStatusKind.sleeping:
        return Colors.blueGrey;
    }
  }

  static IconData _moodIcon(CarMoodKind k) {
    switch (k) {
      case CarMoodKind.joyful:
        return Icons.sentiment_very_satisfied;
      case CarMoodKind.calm:
        return Icons.sentiment_neutral;
      case CarMoodKind.tired:
        return Icons.sentiment_dissatisfied;
      case CarMoodKind.alert:
        return Icons.warning_amber_rounded;
      case CarMoodKind.sleepy:
        return Icons.bedtime;
    }
  }

  static (CarMoodKind kind, String text, IconData icon) _resolveMood({
    required Car car,
    required CarStatusKind statusKind,
  }) {
    final hour = DateTime.now().hour;
    final p = car.personalityType.toLowerCase().trim();

    // Ночь — «сонное» настроение почти всегда.
    if (hour >= 23 || hour <= 6) {
      return (CarMoodKind.sleepy, 'Сонное', Icons.bedtime);
    }

    if (statusKind == CarStatusKind.driving) {
      // В движении — более бодрое настроение.
      if (p.contains('sport') || p.contains('fast') || p.contains('wolf') || p.contains('dragon')) {
        return (CarMoodKind.joyful, 'Задорное', Icons.sentiment_very_satisfied);
      }
      return (CarMoodKind.joyful, 'Бодрое', Icons.sentiment_satisfied_alt);
    }

    if (statusKind == CarStatusKind.charging) {
      return (CarMoodKind.calm, 'Спокойное', Icons.sentiment_neutral);
    }

    // Фолбэки по «характеру» авто.
    if (p.contains('care') || p.contains('careful') || p.contains('calm')) {
      return (CarMoodKind.calm, 'Спокойное', Icons.sentiment_neutral);
    }
    if (p.contains('angry') || p.contains('alert')) {
      return (CarMoodKind.alert, 'Напряжённое', Icons.warning_amber_rounded);
    }
    return (CarMoodKind.calm, 'Спокойное', Icons.sentiment_neutral);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatarName = widget.car.nickname.isNotEmpty ? widget.car.nickname : widget.car.getDisplayName();
    final titleLine = '$avatarName • ${widget.car.brand}';
    final moodKind = (widget.moodKindOverride == CarMoodKind.alert)
        ? CarMoodKind.alert
        : (_moodKindFromKey(widget.bondMoodKey) ??
            _moodFromBond(
              widget.bondScore,
              widget.neglectedDays,
              overdueCount: widget.overdueCount,
            ));
    final moodText = widget.moodKindOverride == CarMoodKind.alert &&
            (widget.moodTextOverride ?? '').isNotEmpty
        ? widget.moodTextOverride!
        : ((widget.bondMoodLabel ?? '').trim().isNotEmpty
            ? widget.bondMoodLabel!.trim()
            : (widget.overdueCount > 0 &&
                    (moodKind == CarMoodKind.tired || moodKind == CarMoodKind.calm)
                ? (moodKind == CarMoodKind.tired ? 'Грустит' : 'Беспокоится')
                : _moodLabel(moodKind)));
    final mood = (moodKind, moodText, _moodIcon(moodKind));
    final moodKey = _soulPanelMoodArtKey(
      bondMoodKey: widget.bondMoodKey,
      bondScore: widget.bondScore,
      neglectedDays: widget.neglectedDays,
      overdueCount: widget.overdueCount,
    );
    if (_cartoonMoodLoaded != moodKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadCartoonAvatarForMood(moodKey));
      });
    }

    // Компактный заголовок чата без шторки достижений
    // (достижения/душа — отдельный экран по тапу на аватар).
    return Container(
      decoration: BoxDecoration(
        color: HubTheme.pageOf(context),
        border: Border(
          bottom: BorderSide(color: HubTheme.hairlineOf(context)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: () {
                _onAvatarTap();
                widget.onOpenSoulProfile?.call();
              },
              child: AnimatedBuilder(
                animation: _tapController,
                builder: (context, child) {
                  final t = _tapController.value;
                  final lightsOn = t > 0.05 && t < 0.7;
                  final scale =
                      t <= 0.5 ? 1.0 + 0.15 * 16 * t * (0.5 - t) : 1.0;
                  return Transform.scale(
                    scale: scale,
                    child: _customAvatarPath != null
                        ? _RoundPhotoAvatar(
                            path: _customAvatarPath!,
                            lightsOn: lightsOn,
                          )
                        : _cartoonAvatarPath != null
                            ? _RoundPhotoAvatar(
                                path: _cartoonAvatarPath!,
                                lightsOn: lightsOn,
                              )
                            : _RoundCarIconAvatar(lightsOn: lightsOn),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titleLine,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 15.5,
                      color: theme.colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        mood.$3,
                        size: 16,
                        color: mood.$1 == CarMoodKind.alert
                            ? HubTheme.primary
                            : HubTheme.mutedTextOf(context),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          mood.$2,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: HubTheme.mutedTextOf(context),
                            fontSize: 13,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.onClearChat != null)
                        TextButton(
                          onPressed: widget.onClearChat,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'Очистить',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: HubTheme.mutedTextOf(context),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _soulPanelMoodArtKey({
  String? bondMoodKey,
  int? bondScore,
  int neglectedDays = 0,
  int overdueCount = 0,
}) {
  final k = (bondMoodKey ?? '').trim().toLowerCase();
  if (k.isNotEmpty) return k;
  final kind = ChatHeaderState._moodFromBond(
    bondScore,
    neglectedDays,
    overdueCount: overdueCount,
  );
  return switch (kind) {
    CarMoodKind.joyful => 'joyful',
    CarMoodKind.calm => 'calm',
    CarMoodKind.tired => 'tired',
    CarMoodKind.alert => 'alert',
    CarMoodKind.sleepy => 'sleepy',
  };
}

class _SoulDetailPanel extends StatelessWidget {
  const _SoulDetailPanel({
    required this.carId,
    required this.daysTogether,
    required this.kmTogether,
    required this.drivenToday,
    required this.badges,
    this.celebrateKeys = const {},
    required this.bondScore,
    required this.bondLabel,
    required this.moodIcon,
    required this.moodText,
    this.bondMoodKey,
    required this.statusIcon,
    required this.statusColor,
    required this.statusText,
    required this.neglectedDays,
    this.overdueCount = 0,
    this.rank,
    this.moodTip,
    this.realAgeYears,
    this.feltAgeYears,
    this.feltAgeLabel,
    this.feltAgeTip,
    this.showMoodArt = true,
    this.moodArtHeight,
  });

  final int carId;
  final int daysTogether;
  final int kmTogether;
  final bool drivenToday;
  final List<CarSoulBadge> badges;
  final Set<String> celebrateKeys;
  final int? bondScore;
  final String? bondLabel;
  final IconData moodIcon;
  final String moodText;
  final String? bondMoodKey;
  final IconData statusIcon;
  final Color statusColor;
  final String statusText;
  final int neglectedDays;
  final int overdueCount;
  final CarSoulRank? rank;
  final String? moodTip;
  final int? realAgeYears;
  final double? feltAgeYears;
  final String? feltAgeLabel;
  final String? feltAgeTip;
  final bool showMoodArt;
  /// Высота картинки машины — должна совпадать с peek.
  final double? moodArtHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dist = DistanceFormat.of(context);
    final score = bondScore?.clamp(0, 100);
    final rank = this.rank;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final moodKey = _soulPanelMoodArtKey(
      bondMoodKey: bondMoodKey,
      bondScore: bondScore,
      neglectedDays: neglectedDays,
      overdueCount: overdueCount,
    );
    final carH = moodArtHeight ??
        ((MediaQuery.sizeOf(context).width < 360 ? 108.0 : 132.0) * 0.8);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showMoodArt) ...[
          Center(
            child: MoodCarIllustration(
              moodKey: moodKey,
              height: carH,
              carId: carId,
            ),
          ),
          const SizedBox(height: 10),
        ],
        // Связь — почти на всю ширину
        _SoulStatTile(
          icon: Icons.auto_awesome_rounded,
          label: bondLabel ?? 'Связь',
          value: score == null ? '—' : '$score',
          valueOnLabelRow: true,
          compact: compact,
          footer: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: ((score ?? 0) / 100).clamp(0.0, 1.0),
              minHeight: compact ? 5 : 6,
              backgroundColor: theme.colorScheme.onSurface.withOpacity(0.12),
            ),
          ),
          onTap: () => _showSoulInfo(
            context,
            title: bondLabel ?? 'Связь',
            body:
                'Шкала от 0 до 100. Растёт от поездок, сообщений, расходов в экономике '
                'и вечернего закрытия дня. Слабеет, если долго не писать, не ездить или тянуть '
                'с заменой узлов по пробегу.\n\n'
                'Это не наказание, а приглашение вернуться: одна поездка, расход '
                'или одно сообщение уже улучшают общение.',
            icon: Icons.auto_awesome_rounded,
          ),
        ),
        if ((moodTip ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          _MoodTipCard(moodTip: moodTip!.trim(), compact: compact),
        ],
        const SizedBox(height: 8),
        _SoulTelemetryPanel(carId: carId, compact: compact),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
            Expanded(
              child: _SoulStatTile(
                icon: Icons.favorite_rounded,
                label: 'Вместе',
                compact: compact,
                value: ChatHeaderState._daysTogetherLabel(daysTogether),
                onTap: () => _showSoulInfo(
                  context,
                  title: 'Вместе',
                  body:
                      'Столько дней вы с машиной в Car Soul. Счёт идёт с первого разговора '
                      'или с появления автомобиля в приложении — даже если обновление вышло позже.\n\n'
                      'Сейчас: ${ChatHeaderState._daysTogetherLabel(daysTogether)}.',
                  icon: Icons.favorite_rounded,
                ),
              ),
            ),
            SizedBox(width: compact ? 6 : 8),
            Expanded(
              child: _SoulStatTile(
                icon: Icons.route_rounded,
                label: 'Путь вместе',
                compact: compact,
                value: dist.mileage(kmTogether),
                onTap: () => _showSoulInfo(
                  context,
                  title: 'Путь вместе',
                  body:
                      'Сколько вы проехали вместе с момента знакомства. '
                      'Внутри хранится в километрах; на экране — в тех единицах, '
                      'которые выбраны для этой машины.\n\n'
                      'Сейчас: ${dist.mileage(kmTogether)}.',
                  icon: Icons.route_rounded,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (realAgeYears != null && realAgeYears! > 0)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SoulStatTile(
                  icon: Icons.calendar_month_outlined,
                  label: 'Реальный возраст',
                  compact: compact,
                  value: '$realAgeYears',
                  onTap: () => _showSoulInfo(
                    context,
                    title: 'Реальный возраст',
                    body:
                        'Сколько лет машине по году выпуска из карточки авто.\n\n'
                        'Сейчас: $realAgeYears ${ChatHeaderState._yearsRu(realAgeYears!)}.',
                    icon: Icons.calendar_month_outlined,
                  ),
                ),
              ),
              SizedBox(width: compact ? 6 : 8),
              Expanded(
                child: _SoulStatTile(
                  icon: Icons.self_improvement_outlined,
                  label: 'Как себя чувствует',
                  compact: compact,
                  value: feltAgeLabel ?? '—',
                  onTap: () => _showSoulInfo(
                    context,
                    title: 'Как себя чувствует',
                    body:
                        'Ощущаемый возраст зависит от пробега, записей о сервисе и просрочек по заменам. '
                        'Чем больше ухаживаете и вносите данные — тем «моложе» я себя чувствую.\n\n'
                        '${feltAgeTip ?? ''}',
                    icon: Icons.self_improvement_outlined,
                  ),
                ),
              ),
            ],
          ),
        if (realAgeYears != null && realAgeYears! > 0) const SizedBox(height: 8),
        if (rank != null) ...[
          _SoulStatTile(
            icon: Icons.military_tech_rounded,
            label: 'Статус',
            compact: compact,
            value: rank.title,
            onTap: () => _showSoulInfo(
              context,
              title: rank.title,
              body: '${rank.blurb}\n\n${rank.nextHint}',
              icon: Icons.military_tech_rounded,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _showSoulInfo(
              context,
              title: drivenToday ? 'Сегодня уже ездили' : 'Сегодня пока стояли',
              body: drivenToday
                  ? 'Сегодня была поездка. Для нас это главный знак, что день живой.'
                  : 'Сегодня машина ещё не ездила. Настроение от этого тускнеет, '
                      'если так несколько дней подряд.\n\n'
                      'Сейчас на линии: $statusText.',
              icon: drivenToday
                  ? Icons.directions_car_filled_rounded
                  : Icons.local_parking_rounded,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    drivenToday
                        ? Icons.directions_car_filled_rounded
                        : Icons.local_parking_rounded,
                    size: compact ? 14 : 16,
                    color: drivenToday
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface.withOpacity(0.5),
                  ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                      drivenToday ? 'Сегодня уже ездили' : 'Сегодня пока стояли',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.75),
                        fontSize: compact ? 11.5 : null,
                      ),
                    ),
                  ),
                  Icon(statusIcon, size: 14, color: statusColor),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      statusText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.55),
                        fontSize: compact ? 10 : null,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (neglectedDays >= 2) ...[
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _showSoulInfo(
                context,
                title: 'Пауза в общении',
                body: neglectedDays >= 5
                    ? 'Уже ${_daysRu(neglectedDays)} без поездки и разговора. '
                        'От этого настроение уходит в одиночество, но статус хозяина не пропадает — '
                        'он копится от достижений и общего пути.\n\n'
                        'Одно сообщение или одна поездка уже возвращают тепло общения.'
                    : '${_daysRu(neglectedDays)} без поездки и разговора. Машина уже скучает, '
                        'Напишите или прокатитесь — настроение станет лучше.',
                icon: Icons.hourglass_empty_rounded,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                  neglectedDays >= 5
                      ? 'Уже ${_daysRu(neglectedDays)} без поездки и чата — очень скучаю. Напишите или прокатитесь.'
                      : '${_daysRu(neglectedDays)} без общения — я уже скучаю.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontSize: compact ? 11.5 : null,
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _showSoulInfo(
              context,
              title: 'Достижения',
              body:
                  'Отметки общего пути: дорога, дни вместе, заправки, сервис и разговоры. '
                  'Они открываются сами, когда порог уже пройден.\n\n'
                  'Нажмите на медаль, чтобы прочитать, за что она.',
              icon: Icons.emoji_events_rounded,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                'Достижения',
                          style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface.withOpacity(0.7),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (badges.isEmpty)
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _showSoulInfo(
                context,
                title: 'Достижения',
                body:
                    'Медали появятся после первых километров и дней вместе. '
                    'Они открываются сами, даже если порог был пройден раньше обновления.\n\n'
                    'Когда откроются — нажмите на достижение, чтобы прочитать его историю.',
                icon: Icons.emoji_events_outlined,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Появятся после первых километров и дней вместе. Нажмите на медаль, когда откроется.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.5),
                    fontSize: compact ? 11 : null,
                  ),
                ),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final w = ((constraints.maxWidth - gap * 2) / 3)
                  .clamp(compact ? 64.0 : 72.0, 160.0);
              return Wrap(
                spacing: gap,
                runSpacing: 12,
                children: [
                  for (final badge in [
                    ...badges.where((b) => celebrateKeys.contains(b.key)),
                    ...badges.where((b) => !celebrateKeys.contains(b.key)),
                  ])
                    SizedBox(
                      width: w,
                      child: _SoulBadgeMedal(
                        badge: badge,
                        useMiles: dist.useMiles,
                        celebrate: celebrateKeys.contains(badge.key),
                        compact: compact,
                        onTap: () {
                          final title = badge.displayTitle(useMiles: dist.useMiles);
                          _showSoulInfo(
                            context,
                            title: title,
                            body: dist.rewriteKm(badge.description),
                            icon: _soulBadgeIcon(badge.key),
                            accent: _soulBadgeTint(badge.key, theme.colorScheme),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _MoodTipCard extends StatelessWidget {
  const _MoodTipCard({required this.moodTip, this.compact = false});

  final String moodTip;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showSoulInfo(
          context,
          title: 'Сейчас поможет',
          body: moodTip,
          icon: Icons.tips_and_updates_rounded,
        ),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(12, compact ? 8 : 10, 12, compact ? 8 : 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: theme.colorScheme.primary.withOpacity(0.08),
            border: Border.all(
              color: theme.colorScheme.primary.withOpacity(0.18),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.tips_and_updates_rounded,
                size: compact ? 16 : 18,
                            color: theme.colorScheme.primary,
                          ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Сейчас поможет',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                        fontSize: compact ? 12 : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      moodTip,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.82),
                        height: 1.35,
                        fontSize: compact ? 11.5 : null,
                        ),
                      ),
                  ],
                ),
                ),
              ],
            ),
          ),
      ),
    );
  }
}


void _showSoulInfo(
  BuildContext context, {
  required String title,
  required String body,
  IconData? icon,
  Color? accent,
}) {
  HapticFeedback.selectionClick();
  showDialog<void>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.46),
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final tint = accent ?? theme.colorScheme.primary;
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tint.withOpacity(0.14),
                  ),
                  child: Icon(icon, size: 30, color: tint),
                ),
                const SizedBox(height: 14),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                body,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.45,
                  color: theme.colorScheme.onSurface.withOpacity(0.82),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _daysRu(int n) {
  final n10 = n % 10;
  final n100 = n % 100;
  if (n10 == 1 && n100 != 11) return '$n день';
  if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return '$n дня';
  return '$n дней';
}

IconData _soulBadgeIcon(String key) {
  switch (key) {
    case 'first_km':
      return Icons.explore_rounded;
    case 'km_100':
      return Icons.military_tech_outlined;
    case 'km_500':
      return Icons.military_tech_rounded;
    case 'km_1000':
      return Icons.emoji_events_outlined;
    case 'km_3000':
      return Icons.emoji_events_rounded;
    case 'km_5000':
      return Icons.workspace_premium_outlined;
    case 'km_10000':
      return Icons.workspace_premium_rounded;
    case 'km_15000':
      return Icons.verified_outlined;
    case 'km_25000':
      return Icons.verified_rounded;
    case 'km_50000':
      return Icons.diamond_outlined;
    case 'km_100000':
      return Icons.diamond_rounded;
    case 'days_1':
      return Icons.wb_twilight_rounded;
    case 'days_7':
      return Icons.calendar_view_week_rounded;
    case 'days_14':
      return Icons.date_range_rounded;
    case 'days_30':
      return Icons.calendar_month_rounded;
    case 'days_90':
      return Icons.event_available_rounded;
    case 'days_180':
      return Icons.favorite_outline_rounded;
    case 'days_365':
      return Icons.cake_rounded;
    case 'refuels_1':
      return Icons.local_gas_station_outlined;
    case 'refuels_5':
      return Icons.local_gas_station_rounded;
    case 'refuels_10':
      return Icons.local_gas_station;
    case 'refuels_25':
      return Icons.local_gas_station;
    case 'repairs_1':
      return Icons.build_outlined;
    case 'repairs_5':
      return Icons.build_rounded;
    case 'repairs_10':
      return Icons.car_repair_rounded;
    case 'chat_1':
      return Icons.chat_bubble_outline_rounded;
    case 'chat_10':
      return Icons.forum_outlined;
    case 'chat_50':
      return Icons.forum_rounded;
    default:
      return Icons.military_tech_rounded;
  }
}

Color _soulBadgeTint(String key, ColorScheme scheme) {
  if (key == 'first_km' || key.startsWith('km_')) {
    return const Color(0xFFC9A227);
  }
  if (key.startsWith('days_')) return const Color(0xFFC45C7A);
  if (key.startsWith('refuels_')) return const Color(0xFF2A9D8F);
  if (key.startsWith('repairs_')) return const Color(0xFF6C7A89);
  if (key.startsWith('chat_')) return const Color(0xFF5B7CFA);
  return scheme.primary;
}

class _SoulBadgeMedal extends StatelessWidget {
  const _SoulBadgeMedal({
    required this.badge,
    required this.useMiles,
    required this.onTap,
    this.celebrate = false,
    this.compact = false,
  });

  final CarSoulBadge badge;
  final bool useMiles;
  final VoidCallback onTap;
  final bool celebrate;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = compact ? 46.0 : 52.0;
    final medal = AchievementBadgeIcon(
      badgeKey: badge.key,
      size: size,
      celebrate: celebrate,
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            children: [
              medal,
              const SizedBox(height: 6),
              Text(
                badge.displayTitle(useMiles: useMiles),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  fontSize: compact ? 10 : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoulFireworksOverlay extends StatelessWidget {
  const _SoulFireworksOverlay({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return CustomPaint(
          painter: _SoulFireworksPainter(progress: animation.value),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class _SoulFireworksPainter extends CustomPainter {
  _SoulFireworksPainter({required this.progress});

  final double progress;

  static const _palette = <Color>[
    Color(0xFFFFE066),
    Color(0xFFFF6B6B),
    Color(0xFF4ECDC4),
    Color(0xFFFF8C42),
    Color(0xFFC9A227),
    Color(0xFF5B7CFA),
    Color(0xFFFF4D9A),
    Color(0xFF7CFFB2),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || size.isEmpty) return;
    final rng = math.Random(42);
    final origin = Offset(size.width * 0.5, size.height * 0.28);
    final bursts = <Offset>[
      origin,
      Offset(size.width * 0.22, size.height * 0.42),
      Offset(size.width * 0.78, size.height * 0.38),
      Offset(size.width * 0.5, size.height * 0.58),
    ];
    final fade = progress < 0.7 ? 1.0 : (1.0 - (progress - 0.7) / 0.3).clamp(0.0, 1.0);
    final expand = Curves.easeOut.transform((progress / 0.55).clamp(0.0, 1.0));

    for (var b = 0; b < bursts.length; b++) {
      final center = bursts[b];
      final delay = b * 0.08;
      final localT = ((progress - delay) / 0.85).clamp(0.0, 1.0);
      if (localT <= 0) continue;
      final burstFade = localT < 0.65 ? 1.0 : (1.0 - (localT - 0.65) / 0.35);
      final n = 18;
      for (var i = 0; i < n; i++) {
        final angle = (i / n) * math.pi * 2 + b * 0.4;
        final speed = 0.55 + rng.nextDouble() * 0.7;
        final dist = 28 + expand * (70 + speed * 90);
        final p = Offset(
          center.dx + math.cos(angle) * dist,
          center.dy + math.sin(angle) * dist + localT * 18,
        );
        final color = _palette[(i + b * 3) % _palette.length]
            .withOpacity((0.25 + 0.75 * burstFade) * fade);
        final r = 2.2 + rng.nextDouble() * 3.4;
        canvas.drawCircle(p, r, Paint()..color = color);
        canvas.drawCircle(
          p,
          r * 2.4,
          Paint()
            ..color = color.withOpacity(((0.25 + 0.75 * burstFade) * fade) * 0.28)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
      }
      canvas.drawCircle(
        center,
        10 + expand * 36,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFE066).withOpacity(0.35 * burstFade * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SoulFireworksPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _SoulStatTile extends StatelessWidget {
  const _SoulStatTile({
    required this.icon,
    this.iconSize = 16,
    required this.label,
    required this.value,
    this.footer,
    this.onTap,
    this.valueOnLabelRow = false,
    this.compact = false,
  });

  final IconData icon;
  final double iconSize;
  final String label;
  final String value;
  final Widget? footer;
  final VoidCallback? onTap;
  final bool valueOnLabelRow;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: EdgeInsets.fromLTRB(
            compact ? 10 : 12,
            compact ? 8 : 10,
            compact ? 10 : 12,
            compact ? 8 : 10,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.colorScheme.onSurface.withOpacity(0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: iconSize, color: theme.colorScheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.6),
                        fontSize: compact ? 10.5 : null,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (valueOnLabelRow) ...[
                    const SizedBox(width: 6),
                    Text(
                      value,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1,
                        fontSize: compact ? 20 : null,
                      ),
                    ),
                  ],
                ],
              ),
              if (!valueOnLabelRow) ...[
                const SizedBox(height: 6),
                Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (footer != null) ...[
                const SizedBox(height: 8),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Аватар из картинки (assets). При нажатии — лёгкая анимация масштаба; при ошибке загрузки — fallback на рисованный аватар.
class _AvatarImage extends StatelessWidget {
  final String assetPath;
  final double animationValue;
  final String avatarType;

  const _AvatarImage({
    required this.assetPath,
    required this.animationValue,
    required this.avatarType,
  });

  Widget _buildPaintedFallback(BuildContext context) {
    final t = animationValue;
    switch (avatarType) {
      case AppConstants.avatarSwallow:
        return _AvatarSwallow(animationValue: t);
      case AppConstants.avatarHorse:
        return _AvatarHorse(animationValue: t);
      case AppConstants.avatarCheetah:
        return _AvatarCheetah(animationValue: t);
      case AppConstants.avatarEagle:
        return _AvatarEagle(animationValue: t);
      case AppConstants.avatarWolf:
        return _AvatarWolf(animationValue: t);
      case AppConstants.avatarDragon:
        return _AvatarDragon(animationValue: t);
      default:
        return _AvatarSwallow(animationValue: t);
    }
  }

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    final scale = animationValue <= 0.5
        ? 1.0 + 0.15 * 16 * animationValue * (0.5 - animationValue)
        : 1.0;
    return SizedBox(
      width: size,
      height: size,
      child: Transform.scale(
        scale: scale,
        child: Image.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _buildPaintedFallback(context),
        ),
      ),
    );
  }
}

/// Круглое фото из «Данные автомобиля»; лёгкое свечение по краю при тапе (как «фары»).
class _RoundPhotoAvatar extends StatelessWidget {
  final String path;
  final bool lightsOn;

  const _RoundPhotoAvatar({
    required this.path,
    required this.lightsOn,
  });

  @override
  Widget build(BuildContext context) {
    const size = 80.0;
    final ring = lightsOn ? Colors.amber.withOpacity(0.85) : Colors.white24;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          if (lightsOn)
            BoxShadow(
              color: Colors.amber.withOpacity(0.45),
              blurRadius: 12,
              spreadRadius: 1,
            ),
        ],
        border: Border.all(color: ring, width: lightsOn ? 3 : 2),
      ),
      child: ClipOval(
        child: Image.file(
          File(path),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Icon(
            Icons.directions_car,
            size: 40,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

/// Аватар авто по умолчанию в чате: как на карте (иконка авто), с кольцом при тапе.
class _RoundCarIconAvatar extends StatelessWidget {
  final bool lightsOn;

  const _RoundCarIconAvatar({required this.lightsOn});

  @override
  Widget build(BuildContext context) {
    const size = 80.0;
    final ring = lightsOn ? Colors.amber.withOpacity(0.85) : Colors.white24;
    final stroke = lightsOn ? 3.0 : 2.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          if (lightsOn)
            BoxShadow(
              color: Colors.amber.withOpacity(0.45),
              blurRadius: 12,
              spreadRadius: 1,
            ),
        ],
        border: Border.all(color: ring, width: stroke),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.directions_car_rounded,
        size: 44,
        color: Color(0xFFB30000),
      ),
    );
  }
}

/// Аватар «Ласточка» — силуэт птицы с вильчатым хвостом, при нажатии машет крыльями
class _AvatarSwallow extends StatelessWidget {
  final double animationValue;

  const _AvatarSwallow({required this.animationValue});

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    final flap = (animationValue * 3 * 2 * 3.14159).clamp(0.0, 6.28);
    final wingAngle = 0.5 * (1 - (flap - 3.14159).abs() / 3.14159);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SwallowPainter(wingAngle: wingAngle),
        size: Size(size, size),
      ),
    );
  }
}

class _SwallowPainter extends CustomPainter {
  final double wingAngle;

  _SwallowPainter({required this.wingAngle});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    canvas.save();
    canvas.translate(cx, cy);

    final bodyColor = Color(0xFF4A3728);
    final wingColor = Color(0xFF5D4A3A);
    final shadowColor = Colors.black26;

    // Тень под птицей
    final shadowPath = Path()
      ..moveTo(-size.width * 0.18, size.height * 0.08)
      ..quadraticBezierTo(0, size.height * 0.14, size.width * 0.2, size.height * 0.06)
      ..quadraticBezierTo(size.width * 0.12, size.height * 0.12, -size.width * 0.1, size.height * 0.1)
      ..close();
    canvas.drawPath(shadowPath, Paint()..color = shadowColor..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));

    // Тело ласточки (овал, сужающийся к хвосту)
    final bodyPath = Path();
    final bodyW = size.width * 0.22;
    final bodyH = size.height * 0.2;
    bodyPath.moveTo(-bodyW * 0.9, 0);
    bodyPath.cubicTo(-bodyW * 1.0, -bodyH * 0.6, -bodyW * 0.4, -bodyH, bodyW * 0.2, -bodyH * 0.85);
    bodyPath.cubicTo(bodyW * 0.9, -bodyH * 0.5, bodyW * 0.95, bodyH * 0.3, bodyW * 0.5, bodyH * 0.9);
    bodyPath.cubicTo(0, bodyH, -bodyW * 0.7, bodyH * 0.7, -bodyW * 0.9, 0);
    bodyPath.close();
    canvas.drawPath(bodyPath, Paint()..color = bodyColor);

    // Вильчатый хвост (две ленты)
    final tailPath = Path();
    tailPath.moveTo(bodyW * 0.5, bodyH * 0.5);
    tailPath.lineTo(bodyW * 1.4, -bodyH * 0.2);
    tailPath.lineTo(bodyW * 1.25, bodyH * 0.1);
    tailPath.lineTo(bodyW * 1.5, bodyH * 0.6);
    tailPath.close();
    canvas.drawPath(tailPath, Paint()..color = wingColor);
    final tailPath2 = Path();
    tailPath2.moveTo(bodyW * 0.45, bodyH * 0.6);
    tailPath2.lineTo(bodyW * 1.35, bodyH * 0.3);
    tailPath2.lineTo(bodyW * 1.2, bodyH * 0.5);
    tailPath2.lineTo(bodyW * 1.45, bodyH * 0.85);
    tailPath2.close();
    canvas.drawPath(tailPath2, Paint()..color = wingColor);

    // Крыло левое (изогнутое, машущее)
    canvas.save();
    canvas.translate(-size.width * 0.12, -size.height * 0.08);
    canvas.rotate(-wingAngle);
    final leftWing = Path();
    leftWing.moveTo(0, 0);
    leftWing.quadraticBezierTo(-size.width * 0.28, -size.height * 0.06, -size.width * 0.32, size.height * 0.08);
    leftWing.quadraticBezierTo(-size.width * 0.2, size.height * 0.12, -size.width * 0.06, size.height * 0.04);
    leftWing.close();
    canvas.drawPath(leftWing, Paint()..color = wingColor);
    canvas.restore();

    // Крыло правое
    canvas.save();
    canvas.translate(size.width * 0.08, -size.height * 0.08);
    canvas.rotate(wingAngle);
    final rightWing = Path();
    rightWing.moveTo(0, 0);
    rightWing.quadraticBezierTo(size.width * 0.28, -size.height * 0.06, size.width * 0.32, size.height * 0.08);
    rightWing.quadraticBezierTo(size.width * 0.2, size.height * 0.12, size.width * 0.06, size.height * 0.04);
    rightWing.close();
    canvas.drawPath(rightWing, Paint()..color = wingColor);
    canvas.restore();

    // Голова и клюв
    canvas.drawCircle(Offset(-size.width * 0.2, -size.height * 0.12), size.width * 0.08, Paint()..color = bodyColor);
    final beakPath = Path();
    beakPath.moveTo(-size.width * 0.28, -size.height * 0.12);
    beakPath.lineTo(-size.width * 0.38, -size.height * 0.14);
    beakPath.lineTo(-size.width * 0.28, -size.height * 0.1);
    beakPath.close();
    canvas.drawPath(beakPath, Paint()..color = Color(0xFF3D2E22));

    // Глаз
    canvas.drawCircle(Offset(-size.width * 0.22, -size.height * 0.14), size.width * 0.02, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(-size.width * 0.22, -size.height * 0.14), size.width * 0.01, Paint()..color = Colors.black87);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SwallowPainter oldDelegate) => oldDelegate.wingAngle != wingAngle;
}

/// Аватар «Лошадь» — при нажатии машет головой
class _AvatarHorse extends StatelessWidget {
  final double animationValue;

  const _AvatarHorse({required this.animationValue});

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    final headShake = animationValue < 0.5
        ? 0.25 * (animationValue * 4)
        : 0.25 * (4 - animationValue * 4);
    final angle = (headShake - 0.5) * 0.8;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.55,
            height: size * 0.4,
            decoration: BoxDecoration(
              color: Colors.brown.shade800,
              borderRadius: BorderRadius.circular(size * 0.15),
              boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4, offset: const Offset(0, 2))],
            ),
          ),
          Positioned(
            right: size * 0.05,
            top: size * 0.15,
            child: Transform.rotate(
              angle: angle,
              child: Container(
                width: size * 0.28,
                height: size * 0.22,
                decoration: BoxDecoration(
                  color: Colors.brown.shade700,
                  borderRadius: BorderRadius.circular(size * 0.08),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -2,
                      top: size * 0.06,
                      child: Container(
                        width: 8,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Colors.brown.shade600,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: size * 0.04,
                      top: size * 0.04,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Colors.black87,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Аватар «Гепард» — при нажатии начинает бежать
class _AvatarCheetah extends StatelessWidget {
  final double animationValue;

  const _AvatarCheetah({required this.animationValue});

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    final runOffset = 18 * (1 - (animationValue * 2 - 1).abs());
    return SizedBox(
      width: size,
      height: size,
      child: Transform.translate(
        offset: Offset(runOffset, 0),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size * 0.7,
              height: size * 0.3,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.orange.shade800, Colors.orange.shade600],
                ),
                borderRadius: BorderRadius.circular(size * 0.12),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4, offset: const Offset(0, 2))],
              ),
            ),
            Positioned(
              left: size * 0.05,
              top: size * 0.08,
              child: Container(
                width: size * 0.25,
                height: size * 0.2,
                decoration: BoxDecoration(
                  color: Colors.orange.shade700,
                  borderRadius: BorderRadius.circular(size * 0.08),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 4,
                      top: 6,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Colors.black87,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 2,
                      top: 4,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Colors.black87,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: size * 0.02,
              bottom: size * 0.05,
              child: Container(
                width: 14,
                height: 8,
                decoration: BoxDecoration(
                  color: Colors.orange.shade900,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Аватар «Орёл» — при нажатии парит, крылья раскрываются
class _AvatarEagle extends StatelessWidget {
  final double animationValue;

  const _AvatarEagle({required this.animationValue});

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    final wingSpread = 0.3 + 0.5 * (1 - (animationValue * 2 - 1).abs());
    final lift = -6 * (1 - (animationValue * 2 - 1).abs());
    return SizedBox(
      width: size,
      height: size,
      child: Transform.translate(
        offset: Offset(0, lift),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size * 0.45,
              height: size * 0.35,
              decoration: BoxDecoration(
                color: Colors.brown.shade800,
                borderRadius: BorderRadius.circular(size * 0.1),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4, offset: const Offset(0, 2))],
              ),
            ),
            Positioned(
              left: size * 0.02,
              top: size * 0.18,
              child: Transform.rotate(
                angle: -wingSpread,
                child: Container(
                  width: size * 0.4,
                  height: size * 0.06,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.brown.shade700, Colors.brown.shade600],
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
            Positioned(
              right: size * 0.02,
              top: size * 0.18,
              child: Transform.rotate(
                angle: wingSpread,
                child: Container(
                  width: size * 0.4,
                  height: size * 0.06,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.brown.shade700, Colors.brown.shade600],
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
            Positioned(
              left: size * 0.18,
              top: size * 0.12,
              child: Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Colors.amber,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Аватар «Волк» — при нажатии поднимает голову (воет)
class _AvatarWolf extends StatelessWidget {
  final double animationValue;

  const _AvatarWolf({required this.animationValue});

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    final headTilt = -0.5 * (1 - (animationValue * 2 - 1).abs());
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.6,
            height: size * 0.38,
            decoration: BoxDecoration(
              color: Colors.grey.shade700,
              borderRadius: BorderRadius.circular(size * 0.12),
              boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4, offset: const Offset(0, 2))],
            ),
          ),
          Positioned(
            left: size * 0.12,
            top: size * 0.05,
            child: Transform.rotate(
              angle: headTilt,
              child: Container(
                width: size * 0.35,
                height: size * 0.28,
                decoration: BoxDecoration(
                  color: Colors.grey.shade600,
                  borderRadius: BorderRadius.circular(size * 0.08),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -2,
                      top: size * 0.08,
                      child: Container(
                        width: 10,
                        height: 14,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade500,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 6,
                      top: 8,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Colors.amber,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Colors.amber,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Аватар «Дракон» — при нажатии «дышит» искрами
class _AvatarDragon extends StatelessWidget {
  final double animationValue;

  const _AvatarDragon({required this.animationValue});

  @override
  Widget build(BuildContext context) {
    const size = 72.0;
    final breath = (animationValue * 2).clamp(0.0, 1.0);
    final glow = 0.3 + 0.7 * (0.5 - (breath - 0.5).abs());
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.55,
            height: size * 0.4,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.deepOrange.shade800, Colors.deepOrange.shade600],
              ),
              borderRadius: BorderRadius.circular(size * 0.12),
              boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4, offset: const Offset(0, 2))],
            ),
          ),
          Positioned(
            right: size * 0.08,
            top: size * 0.12,
            child: Container(
              width: size * 0.28,
              height: size * 0.22,
              decoration: BoxDecoration(
                color: Colors.deepOrange.shade700,
                borderRadius: BorderRadius.circular(size * 0.06),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -4,
                    top: size * 0.06,
                    child: Container(
                      width: 12,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Colors.deepOrange.shade800,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 4,
                    top: 6,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: Colors.amber,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: Colors.amber,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (breath > 0.2)
            Positioned(
              right: size * 0.02,
              top: size * 0.22,
              child: Opacity(
                opacity: glow,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (i) {
                    final delay = i * 0.15;
                    final o = (breath - delay).clamp(0.0, 1.0);
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(o),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.orange.withOpacity(o * 0.8),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Нижняя граница шторки: плавный переход прямой ↔ волна (две дуги, левая крупнее).
class _WaveSheetBorder extends StatelessWidget {
  const _WaveSheetBorder({
    required this.color,
    this.morph = 1,
    this.shadowStrength = 1,
  });

  final Color color;
  /// 0 — прямая линия, 1 — полная волна.
  final double morph;
  /// 0 — без тени, 1 — полная тень по линии границы.
  final double shadowStrength;

  @override
  Widget build(BuildContext context) {
    final m = morph.clamp(0.0, 1.0);
    final lift = shadowStrength.clamp(0.0, 1.0);
    final h = 14.0 + 12.0 * m + 10.0 * lift;
    return SizedBox(
      height: h,
      width: double.infinity,
      child: CustomPaint(
        painter: _WaveSheetBorderPainter(
          color: color,
          morph: m,
          shadowStrength: lift,
        ),
      ),
    );
  }
}

class _WaveSheetBorderPainter extends CustomPainter {
  _WaveSheetBorderPainter({
    required this.color,
    required this.morph,
    this.shadowStrength = 1,
  });

  final Color color;
  final double morph;
  final double shadowStrength;

  static Path buildWavePath(double width, double morph) {
    final w = width;
    const baseY = 2.0;
    const waveBand = 14.0;
    final path = Path()..moveTo(0, baseY);

    if (morph < 0.001) {
      path.lineTo(w, baseY);
    } else {
      final amp = (waveBand + 6) * 1.55 * morph;
      final split = w * 0.65;
      final leftCtrlX = split * 0.38;
      final leftEndY = baseY + 6.0 * morph;
      final rightCtrlX = split + (w - split) * 0.62;
      final rightCtrlY = baseY - 3.5 * morph;

      path.quadraticBezierTo(leftCtrlX, baseY + amp, split, leftEndY);
      path.quadraticBezierTo(rightCtrlX, rightCtrlY, w, baseY);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = buildWavePath(size.width, morph);
    final lift = shadowStrength.clamp(0.0, 1.0);

    if (lift > 0.01) {
      final blur = 3.0 + 9.0 * lift;
      final shadowPaint = Paint()
        ..color = Colors.black.withOpacity(0.06 + 0.14 * lift)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 + 3.0 * lift
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
      canvas.save();
      canvas.translate(0, 1.5 + 4.0 * lift);
      canvas.drawPath(path, shadowPaint);
      canvas.restore();
    }

    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _WaveSheetBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        (oldDelegate.morph - morph).abs() > 0.001 ||
        (oldDelegate.shadowStrength - shadowStrength).abs() > 0.001;
  }
}

/// Телематика и алармы под шкалой связи.
class _SoulTelemetryPanel extends StatefulWidget {
  const _SoulTelemetryPanel({
    required this.carId,
    this.compact = false,
  });

  final int carId;
  final bool compact;

  @override
  State<_SoulTelemetryPanel> createState() => _SoulTelemetryPanelState();
}

class _SoulTelemetryPanelState extends State<_SoulTelemetryPanel> {
  Map<String, String> _lines = const {};
  String? _alarmLine;
  String? _alarmLevel;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _SoulTelemetryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final id = widget.carId;
    final movement =
        (prefs.getString('car_${id}_movement_status') ?? 'Статус: —')
            .replaceFirst('Статус: ', '')
            .trim();
    final speed = prefs.getString('car_${id}_last_speed_kmh')?.trim();
    final voltage = prefs.getString('car_${id}_last_voltage_v')?.trim();
    final address = prefs.getString('car_${id}_last_address')?.trim();
    final ts = prefs.getString('car_${id}_last_telemetry_ts');
    final tsLabel = _formatTelemetryTs(ts);
    final critical = prefs.getString('car_${id}_widget_critical_line')?.trim();
    final service = prefs.getString('car_${id}_service_alert_line')?.trim();
    final lastMsg = prefs.getString('car_${id}_widget_last_message')?.trim();
    final level =
        prefs.getString('car_${id}_widget_last_message_level')?.trim();

    if (!mounted) return;
    setState(() {
      _lines = {
        'Движение': movement.isEmpty ? '—' : movement,
        if (speed != null && speed.isNotEmpty) 'Скорость': '$speed км/ч',
        if (voltage != null && voltage.isNotEmpty) 'Напряжение': voltage,
        if (address != null && address.isNotEmpty) 'Адрес': address,
        if (tsLabel != null) 'Обновлено': tsLabel,
      };
      _alarmLine = (critical != null && critical.isNotEmpty)
          ? critical
          : (service != null && service.isNotEmpty)
              ? service
              : ((level == 'warning' || level == 'critical') &&
                      lastMsg != null &&
                      lastMsg.isNotEmpty
                  ? lastMsg
                  : null);
      _alarmLevel = (critical != null && critical.isNotEmpty)
          ? 'critical'
          : (service != null && service.isNotEmpty)
              ? 'warning'
              : level;
    });
  }

  static String? _formatTelemetryTs(String? raw) {
    final dt = raw != null ? DateTime.tryParse(raw) : null;
    if (dt == null) return null;
    final local = dt.toLocal();
    final now = DateTime.now();
    final diff = now.difference(local);
    if (diff.inMinutes < 2) return 'только что';
    if (diff.inMinutes < 60) return '${diff.inMinutes} мин назад';
    if (diff.inHours < 24) return '${diff.inHours} ч назад';
    return '${local.day.toString().padLeft(2, '0')}.'
        '${local.month.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locked = context.watch<AuthProvider>().isFreeTier;
    final demoLines = const {
      'Движение': 'Припаркован',
      'Скорость': '0 км/ч',
      'Напряжение': '12.6 V',
      'Адрес': 'Демо — Москва, пример',
      'Обновлено': 'с трекером',
    };

    final lines = locked ? demoLines : _lines;
    final alarm = locked
        ? 'Демо: алерты АКБ и движения — с GPS-трекером'
        : _alarmLine;
    final alarmCritical = locked || _alarmLevel == 'critical';

    Widget panel = Material(
      color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.55),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? 10 : 12,
          vertical: widget.compact ? 8 : 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.sensors_outlined,
                  size: widget.compact ? 16 : 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Телематика',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (locked) ...[
                  const Spacer(),
                  Icon(
                    Icons.lock_outline,
                    size: 14,
                    color: theme.colorScheme.onSurface.withOpacity(0.45),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            ...lines.entries.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: widget.compact ? 78 : 88,
                      child: Text(
                        e.key,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withOpacity(0.55),
                          fontSize: widget.compact ? 11 : null,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        e.value,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: widget.compact ? 11.5 : null,
                          height: 1.25,
                        ),
                        maxLines: e.key == 'Адрес' ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (alarm != null && alarm.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: (alarmCritical
                          ? theme.colorScheme.error
                          : theme.colorScheme.tertiary)
                      .withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      alarmCritical
                          ? Icons.warning_amber_rounded
                          : Icons.info_outline,
                      size: 16,
                      color: alarmCritical
                          ? theme.colorScheme.error
                          : theme.colorScheme.tertiary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        alarm,
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.3,
                          color: alarmCritical
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurface.withOpacity(0.8),
                          fontSize: widget.compact ? 11 : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (locked) {
      return Opacity(opacity: 0.48, child: IgnorePointer(child: panel));
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showSoulInfo(
          context,
          title: 'Телематика',
          body:
              'Последние данные с трекера: движение, скорость, напряжение '
              'и адрес. Здесь же перепробег по обслуживанию, АКБ и эвакуация.\n\n'
              '${lines.entries.map((e) => '${e.key}: ${e.value}').join('\n')}',
          icon: Icons.sensors_outlined,
        ),
        child: panel,
      ),
    );
  }
}
