import 'package:flutter/material.dart';

import '../models/car.dart';
import '../services/hub_daily_insights_service.dart';
import '../ui/hub_theme.dart';
import '../utils/distance_format.dart';

/// Альбом «Наш путь»: по месяцам — пробег, заправки, траты, дни в дороге.
class OurPathScreen extends StatefulWidget {
  const OurPathScreen({
    super.key,
    required this.car,
    this.daysTogether = 0,
    this.kmTogether = 0,
  });

  final Car car;
  final int daysTogether;
  final int kmTogether;

  @override
  State<OurPathScreen> createState() => _OurPathScreenState();
}

class _OurPathScreenState extends State<OurPathScreen> {
  List<OurPathMonth>? _months;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final months = await OurPathService.load(widget.car);
    if (!mounted) return;
    setState(() => _months = months);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final df = DistanceFormat.of(context);
    final name = widget.car.nickname.trim().isNotEmpty
        ? widget.car.nickname.trim()
        : widget.car.getDisplayName();
    final months = _months;

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        foregroundColor: HubTheme.textOf(context),
        elevation: 0,
        title: Text(
          'Наш путь',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: HubTheme.textOf(context),
          ),
        ),
      ),
      body: months == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                _HeaderCard(
                  name: name,
                  daysTogether: widget.daysTogether,
                  kmLabel: df.mileage(widget.kmTogether),
                ),
                if (months.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _YearCard(months: months, df: df),
                ],
                const SizedBox(height: 14),
                if (months.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Пока пусто. Первые страницы появятся после поездок, '
                      'заправок и расходов — я всё сохраню.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: HubTheme.mutedTextOf(context),
                        height: 1.4,
                      ),
                    ),
                  )
                else
                  for (final m in months) ...[
                    _MonthCard(month: m, df: df),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
    );
  }
}

class _YearCard extends StatelessWidget {
  const _YearCard({required this.months, required this.df});

  final List<OurPathMonth> months;
  final DistanceFormat df;

  @override
  Widget build(BuildContext context) {
    final year = DateTime.now().year;
    final ofYear = months.where((m) => m.year == year).toList();
    if (ofYear.isEmpty) return const SizedBox.shrink();
    var km = 0;
    var rub = 0;
    var refuels = 0;
    var days = 0;
    for (final m in ofYear) {
      km += m.km;
      rub += m.spendRub;
      refuels += m.refuels;
      days += m.daysDriven;
    }
    final theme = Theme.of(context);
    final bits = <String>[
      if (km > 0) df.mileage(km),
      if (days > 0) '$days дн. в дороге',
      if (refuels > 0) '$refuels запр.',
      if (rub > 0) '${_rub(rub)} ₽',
    ];
    if (bits.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: HubTheme.panelRadius,
        color: HubTheme.panelOf(context),
        boxShadow: HubTheme.softShadowOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Этот год · $year',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: HubTheme.textOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            bits.join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: HubTheme.mutedTextOf(context),
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  static String _rub(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final left = s.length - i;
      buf.write(s[i]);
      if (left > 1 && left % 3 == 1) buf.write(' ');
    }
    return buf.toString();
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.name,
    required this.daysTogether,
    required this.kmLabel,
  });

  final String name;
  final int daysTogether;
  final String kmLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        borderRadius: HubTheme.panelRadius,
        color: HubTheme.panelOf(context),
        boxShadow: HubTheme.softShadowOf(context),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_stories_rounded,
              color: theme.colorScheme.primary, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Вместе с $name',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: HubTheme.textOf(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$daysTogether ${_daysRu(daysTogether)} · $kmLabel',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: HubTheme.mutedTextOf(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _daysRu(int n) {
    final n10 = n % 10;
    final n100 = n % 100;
    if (n100 >= 11 && n100 <= 14) return 'дней';
    if (n10 == 1) return 'день';
    if (n10 >= 2 && n10 <= 4) return 'дня';
    return 'дней';
  }
}

class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.month, required this.df});

  final OurPathMonth month;
  final DistanceFormat df;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = HubTheme.mutedTextOf(context);
    final chips = <Widget>[
      if (month.km > 0)
        _Chip(icon: Icons.route_rounded, text: df.mileage(month.km)),
      if (month.daysDriven > 0)
        _Chip(
          icon: Icons.directions_car_filled_rounded,
          text: '${month.daysDriven} дн. в дороге',
        ),
      if (month.refuels > 0)
        _Chip(
          icon: Icons.local_gas_station_rounded,
          text: '${month.refuels} запр. · ${month.liters.toStringAsFixed(0)} л',
        ),
      if (month.spendRub > 0)
        _Chip(icon: Icons.payments_outlined, text: '${_rub(month.spendRub)} ₽'),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: HubTheme.panelRadius,
        color: HubTheme.panelOf(context),
        boxShadow: HubTheme.softShadowOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            month.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: HubTheme.textOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: chips),
          if (chips.isEmpty)
            Text('Без записей', style: TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    );
  }

  static String _rub(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final left = s.length - i;
      buf.write(s[i]);
      if (left > 1 && left % 3 == 1) buf.write(' ');
    }
    return buf.toString();
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: theme.colorScheme.primary.withValues(alpha: 0.08),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: HubTheme.textOf(context),
            ),
          ),
        ],
      ),
    );
  }
}
