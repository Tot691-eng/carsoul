import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/battery_voltage_history.dart';
import '../ui/hub_theme.dart';

/// Аккуратный график напряжения АКБ с зонами и критичными периодами.
class BatteryVoltageChartCard extends StatelessWidget {
  const BatteryVoltageChartCard({
    super.key,
    required this.samples,
    required this.supplyVoltageV,
    required this.hours,
    required this.loading,
    required this.onHoursChanged,
    this.error,
  });

  final List<VoltageSample> samples;
  final int supplyVoltageV;
  final int hours;
  final bool loading;
  final String? error;
  final ValueChanged<int> onHoursChanged;

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);
    final periods = BatteryVoltageHistory.criticalPeriods(
      samples,
      supplyV: supplyVoltageV,
    );
    final last = samples.isEmpty ? null : samples.last;
    final minV = samples.isEmpty
        ? null
        : samples.map((s) => s.voltageV).reduce(math.min);
    final maxV = samples.isEmpty
        ? null
        : samples.map((s) => s.voltageV).reduce(math.max);
    final lastBand = last?.band(supplyVoltageV) ?? VoltageBand.ok;

    return Card(
      elevation: HubTheme.cardElevation,
      color: HubTheme.panelOf(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.battery_charging_full, color: HubTheme.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Напряжение АКБ',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: text,
                    ),
                  ),
                ),
                Text(
                  '$supplyVoltageV В бортсеть',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                _PeriodChip(
                  label: '24 ч',
                  selected: hours == 24,
                  onTap: () => onHoursChanged(24),
                ),
                _PeriodChip(
                  label: '7 дней',
                  selected: hours == 168,
                  onTap: () => onHoursChanged(168),
                ),
                _PeriodChip(
                  label: '30 дней',
                  selected: hours == 720,
                  onTap: () => onHoursChanged(720),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null && samples.isEmpty)
              Text(error!, style: TextStyle(color: muted, height: 1.35))
            else if (samples.isEmpty)
              Text(
                'Пока нет истории напряжения. Она появится, когда трекер начнёт присылать данные бортсети.',
                style: TextStyle(color: muted, height: 1.35),
              )
            else ...[
              Row(
                children: [
                  _StatPill(
                    label: 'Сейчас',
                    value: '${last!.voltageV.toStringAsFixed(2)} В',
                    color: _bandColor(lastBand),
                  ),
                  const SizedBox(width: 8),
                  _StatPill(
                    label: 'Мин',
                    value: '${minV!.toStringAsFixed(2)} В',
                    color: muted,
                  ),
                  const SizedBox(width: 8),
                  _StatPill(
                    label: 'Макс',
                    value: '${maxV!.toStringAsFixed(2)} В',
                    color: muted,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 196,
                width: double.infinity,
                child: CustomPaint(
                  painter: _VoltageChartPainter(
                    samples: samples,
                    periods: periods,
                    supplyV: supplyVoltageV,
                    textColor: text,
                    mutedColor: muted,
                    gridColor: HubTheme.hairlineOf(context),
                    okColor: HubTheme.statusOk,
                    warnColor: HubTheme.statusWarn,
                    criticalColor: HubTheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _LegendDot(color: HubTheme.statusOk, label: 'Норма'),
                  _LegendDot(color: HubTheme.statusWarn, label: 'Предупреждение'),
                  _LegendDot(color: HubTheme.primary, label: 'Критично'),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                periods.isEmpty
                    ? 'Критических периодов за выбранный срок нет.'
                    : 'Критичные и предупреждающие периоды',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: text,
                ),
              ),
              if (periods.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...periods.reversed.take(8).map(
                      (p) => _PeriodRow(period: p),
                    ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  static Color _bandColor(VoltageBand band) {
    switch (band) {
      case VoltageBand.ok:
        return HubTheme.statusOk;
      case VoltageBand.warn:
        return HubTheme.statusWarn;
      case VoltageBand.critical:
        return HubTheme.primary;
    }
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: HubTheme.primary.withValues(alpha: 0.14),
      labelStyle: TextStyle(
        color: selected ? HubTheme.primary : HubTheme.textOf(context),
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: HubTheme.subtleFillOf(context),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 11, color: HubTheme.mutedTextOf(context))),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: HubTheme.mutedTextOf(context))),
      ],
    );
  }
}

class _PeriodRow extends StatelessWidget {
  const _PeriodRow({required this.period});

  final VoltageCriticalPeriod period;

  @override
  Widget build(BuildContext context) {
    final color = period.band == VoltageBand.critical
        ? HubTheme.primary
        : HubTheme.statusWarn;
    final mode = period.running ? 'двигатель работал' : 'стоянка';
    final mins = math.max(1, period.duration.inMinutes);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            period.band == VoltageBand.critical
                ? Icons.warning_amber_rounded
                : Icons.info_outline,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_fmt(period.start)} — ${_fmt(period.end)} · $mins мин',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: HubTheme.textOf(context),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${period.minV.toStringAsFixed(2)}…${period.maxV.toStringAsFixed(2)} В · $mode',
                  style: TextStyle(
                    fontSize: 12.5,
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

  static String _fmt(DateTime t) {
    final dd = t.day.toString().padLeft(2, '0');
    final mm = t.month.toString().padLeft(2, '0');
    final hh = t.hour.toString().padLeft(2, '0');
    final mi = t.minute.toString().padLeft(2, '0');
    return '$dd.$mm $hh:$mi';
  }
}

class _VoltageChartPainter extends CustomPainter {
  _VoltageChartPainter({
    required this.samples,
    required this.periods,
    required this.supplyV,
    required this.textColor,
    required this.mutedColor,
    required this.gridColor,
    required this.okColor,
    required this.warnColor,
    required this.criticalColor,
  });

  final List<VoltageSample> samples;
  final List<VoltageCriticalPeriod> periods;
  final int supplyV;
  final Color textColor;
  final Color mutedColor;
  final Color gridColor;
  final Color okColor;
  final Color warnColor;
  final Color criticalColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty) return;
    const left = 36.0;
    const right = 8.0;
    const top = 8.0;
    const bottom = 22.0;
    final plot = Rect.fromLTWH(
      left,
      top,
      math.max(1, size.width - left - right),
      math.max(1, size.height - top - bottom),
    );

    final values = samples.map((s) => s.voltageV);
    var yMin = values.reduce(math.min);
    var yMax = values.reduce(math.max);
    final parkCrit = supplyV >= 24 ? 21.0 : 10.5;
    final runOk = supplyV >= 24 ? 25.2 : 12.6;
    yMin = math.min(yMin, parkCrit) - 0.25;
    yMax = math.max(yMax, runOk) + 0.35;
    if ((yMax - yMin) < 0.8) {
      yMin -= 0.4;
      yMax += 0.4;
    }

    double yOf(double v) {
      final t = (v - yMin) / (yMax - yMin);
      return plot.bottom - t * plot.height;
    }

    double xOf(DateTime t) {
      final a = samples.first.at.millisecondsSinceEpoch.toDouble();
      final b = samples.last.at.millisecondsSinceEpoch.toDouble();
      if ((b - a).abs() < 1) return plot.left;
      final x = (t.millisecondsSinceEpoch - a) / (b - a);
      return plot.left + x.clamp(0.0, 1.0) * plot.width;
    }

    // Зоны порогов (стоянка / норма заряда).
    final warnPaint = Paint()..color = warnColor.withValues(alpha: 0.08);
    final critPaint = Paint()..color = criticalColor.withValues(alpha: 0.08);
    canvas.drawRect(
      Rect.fromLTRB(plot.left, yOf(parkCrit + (supplyV >= 24 ? 1.2 : 0.5)), plot.right, yOf(parkCrit)),
      warnPaint,
    );
    canvas.drawRect(
      Rect.fromLTRB(plot.left, yOf(parkCrit), plot.right, plot.bottom),
      critPaint,
    );

    // Критичные периоды по времени.
    for (final p in periods) {
      final paint = Paint()
        ..color = (p.band == VoltageBand.critical ? criticalColor : warnColor)
            .withValues(alpha: 0.12);
      canvas.drawRect(
        Rect.fromLTRB(xOf(p.start), plot.top, xOf(p.end), plot.bottom),
        paint,
      );
    }

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final v = yMin + (yMax - yMin) * (i / 3);
      final y = yOf(v);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final tp = TextPainter(
        text: TextSpan(
          text: v.toStringAsFixed(1),
          style: TextStyle(fontSize: 10, color: mutedColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - tp.height / 2));
    }

    // Линия с цветом по уровню точки.
    for (var i = 1; i < samples.length; i++) {
      final a = samples[i - 1];
      final b = samples[i];
      final band = b.band(supplyV);
      final color = band == VoltageBand.critical
          ? criticalColor
          : (band == VoltageBand.warn ? warnColor : okColor);
      final paint = Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(xOf(a.at), yOf(a.voltageV)),
        Offset(xOf(b.at), yOf(b.voltageV)),
        paint,
      );
    }

    // Подписи оси времени.
    final startLbl = _short(samples.first.at);
    final endLbl = _short(samples.last.at);
    final sTp = TextPainter(
      text: TextSpan(text: startLbl, style: TextStyle(fontSize: 10, color: mutedColor)),
      textDirection: TextDirection.ltr,
    )..layout();
    final eTp = TextPainter(
      text: TextSpan(text: endLbl, style: TextStyle(fontSize: 10, color: mutedColor)),
      textDirection: TextDirection.ltr,
    )..layout();
    sTp.paint(canvas, Offset(plot.left, plot.bottom + 4));
    eTp.paint(canvas, Offset(plot.right - eTp.width, plot.bottom + 4));
  }

  static String _short(DateTime t) {
    final dd = t.day.toString().padLeft(2, '0');
    final mm = t.month.toString().padLeft(2, '0');
    final hh = t.hour.toString().padLeft(2, '0');
    final mi = t.minute.toString().padLeft(2, '0');
    return '$dd.$mm $hh:$mi';
  }

  @override
  bool shouldRepaint(covariant _VoltageChartPainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.periods != periods ||
        oldDelegate.supplyV != supplyV;
  }
}
