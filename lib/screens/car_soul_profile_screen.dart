import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../services/avatar_manager.dart';
import '../services/car_milestone_engagement_service.dart';
import '../services/hub_daily_insights_service.dart';
import '../ui/hub_theme.dart';
import 'family_access_screen.dart';
import 'our_path_screen.dart';
import '../utils/constants.dart';
import '../utils/distance_format.dart';
import '../widgets/achievement_badge_icon.dart';
import '../widgets/mood_car_illustration.dart';

/// Полноэкранный профиль души машины (замена шторки в чате).
class CarSoulProfileScreen extends StatefulWidget {
  const CarSoulProfileScreen({
    super.key,
    required this.car,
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
    this.statusText = 'Припаркован',
    this.moodTextOverride,
    this.embedInParent = false,
  });

  final Car car;
  final int? bondScore;
  final String? bondLabel;
  final int daysTogether;
  final int kmTogether;
  final bool drivenToday;
  final List<CarSoulBadge> badges;
  final int neglectedDays;
  final int overdueCount;
  final CarSoulRank? rank;
  final String? moodTip;
  final String? bondMoodKey;
  final String? bondMoodLabel;
  final int? realAgeYears;
  final double? feltAgeYears;
  final String? feltAgeLabel;
  final String? feltAgeTip;
  final String statusText;
  final String? moodTextOverride;
  final bool embedInParent;

  @override
  State<CarSoulProfileScreen> createState() => _CarSoulProfileScreenState();
}

class _CarSoulProfileScreenState extends State<CarSoulProfileScreen> {
  String? _photoPath;
  String? _cartoonPath;
  bool _avatarLoaded = false;
  EconomyQuickStats? _quick;

  @override
  void initState() {
    super.initState();
    _loadAvatar();
    _loadQuickStats();
  }

  Future<void> _loadQuickStats() async {
    try {
      final q = await EconomyQuickStats.compute(widget.car);
      if (mounted) setState(() => _quick = q);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant CarSoulProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.car.id != widget.car.id ||
        oldWidget.bondMoodKey != widget.bondMoodKey) {
      _loadAvatar();
    }
  }

  String get _moodKey {
    final k = (widget.bondMoodKey ?? '').trim().toLowerCase();
    return k.isNotEmpty ? k : 'calm';
  }

  String get _moodLine {
    final override = (widget.moodTextOverride ?? '').trim();
    if (override.isNotEmpty) return override;
    final label = (widget.bondMoodLabel ?? '').trim();
    if (label.isNotEmpty) return label;
    return switch (_moodKey) {
      'joyful' => 'Мне хорошо',
      'tired' => 'Устала',
      'sleepy' => 'Сонное',
      'alert' => 'Настороже',
      _ => 'Мне спокойно',
    };
  }

  IconData get _moodIcon => switch (_moodKey) {
        'joyful' => Icons.sentiment_very_satisfied,
        'tired' => Icons.sentiment_dissatisfied,
        'sleepy' => Icons.bedtime,
        'alert' => Icons.warning_amber_rounded,
        _ => Icons.sentiment_neutral,
      };

  Future<void> _loadAvatar() async {
    String? photo;
    String? cartoon;

    if (widget.car.id > 0) {
      final prefs = await SharedPreferences.getInstance();
      final key = 'car_${widget.car.id}_${AppConstants.avatarPhotoPathSuffix}';
      final path = prefs.getString(key);
      if (path != null && path.isNotEmpty && await File(path).exists()) {
        photo = path;
      } else {
        cartoon = await AvatarManager.getMoodAvatarPath(widget.car.id, _moodKey);
      }
    }

    if (!mounted) return;
    setState(() {
      _photoPath = photo;
      _cartoonPath = cartoon;
      _avatarLoaded = true;
    });
  }

  String _daysTogetherLabel(int days) {
    if (days <= 0) return 'Сегодня';
    final mod10 = days % 10;
    final mod100 = days % 100;
    if (mod10 == 1 && mod100 != 11) return '$days день';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return '$days дня';
    }
    return '$days дней';
  }

  String _daysRu(int n) {
    final n10 = n % 10;
    final n100 = n % 100;
    if (n10 == 1 && n100 != 11) return '$n день';
    if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return '$n дня';
    return '$n дней';
  }

  String _yearsRu(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod100 >= 11 && mod100 <= 14) return 'лет';
    if (mod10 == 1) return 'год';
    if (mod10 >= 2 && mod10 <= 4) return 'года';
    return 'лет';
  }

  String _kmLabel(BuildContext context) {
    try {
      return DistanceFormat.of(context).mileage(widget.kmTogether);
    } catch (_) {
      return '${widget.kmTogether} км';
    }
  }

  bool get _useMiles {
    try {
      return DistanceFormat.of(context, listen: false).useMiles;
    } catch (_) {
      return widget.car.useMiles;
    }
  }

  void _showInfo({
    required String title,
    required String body,
    IconData? icon,
  }) {
    final theme = Theme.of(context);
    final tint = theme.colorScheme.primary;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.46),
      builder: (ctx) {
        return Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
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
                      color: tint.withValues(alpha: 0.14),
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
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _panel({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HubTheme.panelOf(context),
        borderRadius: HubTheme.panelRadius,
        boxShadow: HubTheme.softShadowOf(context),
      ),
      child: child,
    );
  }

  Widget _statTile({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: _panel(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: HubTheme.mutedTextOf(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: HubTheme.textOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(double size) {
    final scheme = Theme.of(context).colorScheme;
    final isPhoto = _photoPath != null;
    final path = _photoPath ?? _cartoonPath;

    Widget imageChild;
    if (path != null) {
      // Фото — cover; мультяшный аватар — contain, чтобы не обрезало края в круг.
      imageChild = Image.file(
        File(path),
        width: size,
        height: size,
        fit: isPhoto ? BoxFit.cover : BoxFit.contain,
        alignment: Alignment.center,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          Icons.directions_car,
          size: size * 0.45,
          color: scheme.primary,
        ),
      );
    } else {
      imageChild = Icon(
        Icons.directions_car,
        size: size * 0.45,
        color: scheme.primary,
      );
    }

    final ring = scheme.primary.withValues(alpha: 0.28);
    final fill = Theme.of(context).brightness == Brightness.dark
        ? scheme.surfaceContainerHighest
        : Colors.white;
    final inner = size - 4;

    // Рамка отдельно от клипа: красный бордер не «съедает» фото по краю.
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
            ),
          ),
          ClipOval(
            child: SizedBox(
              width: inner,
              height: inner,
              child: _avatarLoaded
                  ? (isPhoto
                      ? imageChild
                      : Padding(
                          padding: const EdgeInsets.all(5),
                          child: imageChild,
                        ))
                  : Center(
                      child: SizedBox(
                        width: size * 0.28,
                        height: size * 0.28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.primary,
                        ),
                      ),
                    ),
            ),
          ),
          IgnorePointer(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ring, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final car = widget.car;
    final name =
        car.nickname.isNotEmpty ? car.nickname : car.getDisplayName();
    final titleLine = '$name • ${car.brand}';
    final score = widget.bondScore?.clamp(0, 100);
    final tip = (widget.moodTip ?? '').trim();
    final rank = widget.rank;
    final showAge = (widget.realAgeYears != null && widget.realAgeYears! > 0) ||
        (widget.feltAgeLabel ?? '').trim().isNotEmpty;
    final artH = MediaQuery.sizeOf(context).width < 360 ? 120.0 : 148.0;
    final kmText = _kmLabel(context);
    final useMiles = _useMiles;

    final body = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A) Header
          Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildAvatar(72),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleLine,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: HubTheme.textOf(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            _moodIcon,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _moodLine,
                              style: theme.textTheme.bodyMedium?.copyWith(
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
            const SizedBox(height: 18),

            // B) Mood art
            Center(
              child: MoodCarIllustration(
                moodKey: _moodKey,
                height: artH,
                carId: car.id > 0 ? car.id : null,
              ),
            ),
            const SizedBox(height: 16),

            // C) Bond score
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: HubTheme.panelRadius,
                onTap: () => _showInfo(
                  title: widget.bondLabel ?? 'Связь',
                  body:
                      'Шкала от 0 до 100. Растёт от поездок, сообщений, расходов '
                      'и вечернего закрытия дня. Слабеет, если долго не писать, '
                      'не ездить или тянуть с заменой узлов.\n\n'
                      'Это не наказание, а приглашение вернуться.',
                  icon: Icons.auto_awesome_rounded,
                ),
                child: _panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.bondLabel ?? 'Связь',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: HubTheme.textOf(context),
                              ),
                            ),
                          ),
                          Text(
                            score == null ? '—' : '$score',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: HubTheme.textOf(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: ((score ?? 0) / 100).clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: theme.colorScheme.onSurface
                              .withValues(alpha: 0.12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // D) Mood tip
            if (tip.isNotEmpty) ...[
              const SizedBox(height: 10),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _showInfo(
                    title: 'Сейчас поможет',
                    body: tip,
                    icon: Icons.tips_and_updates_rounded,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: theme.colorScheme.primary.withValues(alpha: 0.08),
                      border: Border.all(
                        color:
                            theme.colorScheme.primary.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.tips_and_updates_rounded,
                          size: 18,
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
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tip,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: HubTheme.textOf(context)
                                      .withValues(alpha: 0.85),
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 12),

            // E) Stats
            Row(
              children: [
                Expanded(
                  child: _statTile(
                    icon: Icons.favorite_rounded,
                    label: 'Вместе',
                    value: _daysTogetherLabel(widget.daysTogether),
                    onTap: () => _showInfo(
                      title: 'Вместе',
                      body:
                          'Столько дней вы с машиной в Car Soul. Счёт идёт с первого '
                          'разговора или с появления автомобиля в приложении.\n\n'
                          'Сейчас: ${_daysTogetherLabel(widget.daysTogether)}.',
                      icon: Icons.favorite_rounded,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _statTile(
                    icon: Icons.route_rounded,
                    label: 'Путь вместе',
                    value: kmText,
                    onTap: () => _showInfo(
                      title: 'Путь вместе',
                      body:
                          'Сколько вы проехали вместе с момента знакомства.\n\n'
                          'Сейчас: $kmText.',
                      icon: Icons.route_rounded,
                    ),
                  ),
                ),
              ],
            ),

            // F) Age
            if (showAge) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  if (widget.realAgeYears != null && widget.realAgeYears! > 0)
                    Expanded(
                      child: _statTile(
                        icon: Icons.calendar_month_outlined,
                        label: 'Реальный возраст',
                        value: '${widget.realAgeYears}',
                        onTap: () => _showInfo(
                          title: 'Реальный возраст',
                          body:
                              'Сколько лет машине по году выпуска из карточки авто.\n\n'
                              'Сейчас: ${widget.realAgeYears} ${_yearsRu(widget.realAgeYears!)}.',
                          icon: Icons.calendar_month_outlined,
                        ),
                      ),
                    ),
                  if (widget.realAgeYears != null &&
                      widget.realAgeYears! > 0 &&
                      (widget.feltAgeLabel ?? '').trim().isNotEmpty)
                    const SizedBox(width: 10),
                  if ((widget.feltAgeLabel ?? '').trim().isNotEmpty)
                    Expanded(
                      child: _statTile(
                        icon: Icons.self_improvement_outlined,
                        label: 'Как себя чувствует',
                        value: widget.feltAgeLabel!.trim(),
                        onTap: () => _showInfo(
                          title: 'Как себя чувствует',
                          body:
                              'Ощущаемый возраст зависит от пробега, сервиса и просрочек.\n\n'
                              '${(widget.feltAgeTip ?? '').trim()}',
                          icon: Icons.self_improvement_outlined,
                        ),
                      ),
                    ),
                ],
              ),
            ],

            // F2) Progress: честные цифры на одном экране
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _statTile(
                    icon: Icons.local_gas_station_outlined,
                    label: 'Расход',
                    value: _quick?.litersPer100 != null
                        ? '${_quick!.litersPer100} л/100'
                        : '—',
                    onTap: () => _showInfo(
                      title: 'Средний расход',
                      body: _quick?.litersPer100 != null
                          ? 'Считаю только по заправкам с пробегом на одометре — '
                              'литры между двумя заправками ÷ километры между ними.\n\n'
                              'Сейчас: ${_quick!.litersPer100} л/100 км '
                              '(${_quick!.basisFuel}).'
                          : 'Появится после двух заправок с указанным пробегом. '
                              'Так расход будет честным, а не приблизительным.',
                      icon: Icons.local_gas_station_outlined,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _statTile(
                    icon: Icons.payments_outlined,
                    label: 'Стоимость км',
                    value: _quick?.rubPerKm != null
                        ? '${_quick!.rubPerKm} ₽'
                        : '—',
                    onTap: () => _showInfo(
                      title: 'Стоимость километра',
                      body: _quick?.rubPerKm != null
                          ? 'Все траты за последние 30 дней ÷ пробег за те же дни.\n\n'
                              'Сейчас: ${_quick!.rubPerKm} ₽/км (${_quick!.basisCost}).'
                          : 'Нужны траты и пробег за последние 30 дней. '
                              'С трекером пробег считается сам; без него — внеси его в чате.',
                      icon: Icons.payments_outlined,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _statTile(
              icon: Icons.group_outlined,
              label: 'Семья',
              value: 'Общий доступ',
              onTap: () async {
                final changed = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => FamilyAccessScreen(car: widget.car),
                  ),
                );
                if (changed == true && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Семейный доступ обновлён. Обновите список машин в гараже.',
                      ),
                      duration: Duration(seconds: 3),
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 10),
            _statTile(
              icon: Icons.auto_stories_rounded,
              label: 'Альбом',
              value: 'Наш путь',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => OurPathScreen(
                    car: widget.car,
                    daysTogether: widget.daysTogether,
                    kmTogether: widget.kmTogether,
                  ),
                ),
              ),
            ),

            // G) Rank
            if (rank != null) ...[
              const SizedBox(height: 10),
              _statTile(
                icon: Icons.military_tech_rounded,
                label: 'Статус',
                value: rank.title,
                onTap: () => _showInfo(
                  title: rank.title,
                  body: '${rank.blurb}\n\n${rank.nextHint}',
                  icon: Icons.military_tech_rounded,
                ),
              ),
            ],

            const SizedBox(height: 12),

            // H) Driven / parked
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _showInfo(
                  title: widget.drivenToday
                      ? 'Сегодня уже ездили'
                      : 'Сегодня пока стояли',
                  body: widget.drivenToday
                      ? 'Сегодня была поездка. Для нас это главный знак, что день живой.'
                      : 'Сегодня машина ещё не ездила. Настроение от этого тускнеет, '
                          'если так несколько дней подряд.\n\n'
                          'Сейчас на линии: ${widget.statusText}.',
                  icon: widget.drivenToday
                      ? Icons.directions_car_filled_rounded
                      : Icons.local_parking_rounded,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        widget.drivenToday
                            ? Icons.directions_car_filled_rounded
                            : Icons.local_parking_rounded,
                        size: 18,
                        color: widget.drivenToday
                            ? theme.colorScheme.primary
                            : HubTheme.mutedTextOf(context),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.drivenToday
                              ? 'Сегодня уже ездили'
                              : 'Сегодня пока стояли',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: HubTheme.textOf(context)
                                .withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                      Icon(
                        Icons.local_parking,
                        size: 14,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          widget.statusText,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: HubTheme.mutedTextOf(context),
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

            // I) Neglect
            if (widget.neglectedDays >= 2) ...[
              const SizedBox(height: 8),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _showInfo(
                    title: 'Пауза в общении',
                    body: widget.neglectedDays >= 5
                        ? 'Уже ${_daysRu(widget.neglectedDays)} без поездки и разговора. '
                            'От этого настроение уходит в одиночество, но статус хозяина '
                            'не пропадает.\n\n'
                            'Одно сообщение или одна поездка уже возвращают тепло общения.'
                        : '${_daysRu(widget.neglectedDays)} без поездки и разговора. '
                            'Машина уже скучает, но мы всё ещё на связи.',
                    icon: Icons.hourglass_empty_rounded,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      widget.neglectedDays >= 5
                          ? 'Уже ${_daysRu(widget.neglectedDays)} без поездки и чата — очень скучаю. Напишите или прокатитесь.'
                          : '${_daysRu(widget.neglectedDays)} без общения — я уже скучаю.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 18),

            // J) Achievements
            Text(
              'Достижения',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: HubTheme.textOf(context),
              ),
            ),
            const SizedBox(height: 10),
            if (widget.badges.isEmpty)
              Text(
                'Появятся после первых километров и дней вместе.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: HubTheme.mutedTextOf(context),
                ),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 12,
                children: [
                  for (final badge in widget.badges)
                    SizedBox(
                      width: 88,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          final title =
                              badge.displayTitle(useMiles: useMiles);
                          String body = badge.description;
                          try {
                            body =
                                DistanceFormat.of(context).rewriteKm(body);
                          } catch (_) {}
                          _showInfo(
                            title: title,
                            body: body,
                            icon: Icons.emoji_events_rounded,
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 2,
                          ),
                          child: Column(
                            children: [
                              AchievementBadgeIcon(
                                badgeKey: badge.key,
                                size: 52,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                badge.displayTitle(useMiles: useMiles),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                  color: HubTheme.textOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
        ],
      ),
    );

    if (widget.embedInParent) {
      return ColoredBox(
        color: HubTheme.pageOf(context),
        child: body,
      );
    }

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        foregroundColor: HubTheme.textOf(context),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          car.nickname.isNotEmpty ? car.nickname : 'Душа машины',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: HubTheme.textOf(context),
          ),
        ),
      ),
      body: body,
    );
  }
}
