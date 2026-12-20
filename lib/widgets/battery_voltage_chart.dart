import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/battery_voltage_history.dart';
import '../ui/hub_theme.dart';

const _kChartHiddenKey = 'service_akb_chart_hidden_v1';

/// Окно просмотра графика: масштаб и сдвиг по времени.
class VoltageChartViewport {
  const VoltageChartViewport({
    required this.startMs,
    required this.endMs,
  });

  final double startMs;
  final double endMs;

  double get spanMs => math.max(1, endMs - startMs);

  static VoltageChartViewport full(List<VoltageSample> samples) {
    if (samples.isEmpty) {
      return const VoltageChartViewport(startMs: 0, endMs: 1);
    }
    final a = samples.first.at.millisecondsSinceEpoch.toDouble();
    final b = samples.last.at.millisecondsSinceEpoch.toDouble();
    return VoltageChartViewport(startMs: a, endMs: math.max(a + 1, b));
  }

  VoltageChartViewport clamped(VoltageChartViewport full, {double minSpanMs = 15 * 60 * 1000}) {
    final minSpan = math.min(minSpanMs, full.spanMs);
    var span = spanMs.clamp(minSpan, full.spanMs);
    var start = startMs;
    var end = start + span;
    if (start < full.startMs) {
      start = full.startMs;
      end = start + span;
    }
    if (end > full.endMs) {
      end = full.endMs;
      start = end - span;
    }
    if (start < full.startMs) start = full.startMs;
    return VoltageChartViewport(startMs: start, endMs: end);
  }

  VoltageChartViewport zoomAround({
    required VoltageChartViewport full,
    required double factor,
    required double focusT,
  }) {
    final t = focusT.clamp(0.0, 1.0);
    final focus = startMs + spanMs * t;
    final nextSpan = spanMs / factor;
    return VoltageChartViewport(
      startMs: focus - nextSpan * t,
      endMs: focus + nextSpan * (1 - t),
    ).clamped(full);
  }

  VoltageChartViewport panByFraction(VoltageChartViewport full, double dxFraction) {
    final shift = spanMs * dxFraction;
    return VoltageChartViewport(
      startMs: startMs - shift,
      endMs: endMs - shift,
    ).clamped(full);
  }
}

/// Аккуратный график напряжения АКБ с зонами и критичными периодами.
class BatteryVoltageChartCard extends StatefulWidget {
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
  State<BatteryVoltageChartCard> createState() => _BatteryVoltageChartCardState();
}

class _BatteryVoltageChartCardState extends State<BatteryVoltageChartCard> {
  bool _hidden = false;
  late VoltageChartViewport _full;
  late VoltageChartViewport _view;
  late VoltageChartViewport _scaleStartView;
  double _scaleStartFocusT = 0.5;

  @override
  void initState() {
    super.initState();
    _resetView();
    _loadHidden();
  }

  @override
  void didUpdateWidget(covariant BatteryVoltageChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hours != widget.hours ||
        oldWidget.samples.length != widget.samples.length ||
        (widget.samples.isNotEmpty &&
            oldWidget.samples.isNotEmpty &&
            (oldWidget.samples.first.at != widget.samples.first.at ||
                oldWidget.samples.last.at != widget.samples.last.at))) {
      _resetView();
    }
  }

  void _resetView() {
    _full = VoltageChartViewport.full(widget.samples);
    _view = _full;
    _scaleStartView = _full;
  }

  Future<void> _loadHidden() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hidden = prefs.getBool(_kChartHiddenKey) ?? false;
      if (mounted && hidden != _hidden) setState(() => _hidden = hidden);
    } catch (_) {}
  }

  Future<void> _toggleHidden() async {
    final next = !_hidden;
    setState(() => _hidden = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kChartHiddenKey, next);
    } catch (_) {}
  }

  void _zoomBy(double factor) {
    setState(() {
      _view = _view.zoomAround(full: _full, factor: factor, focusT: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);
    final periods = BatteryVoltageHistory.criticalPeriods(
      widget.samples,
      supplyV: widget.supplyVoltageV,
    );
    final last = widget.samples.isEmpty ? null : widget.samples.last;
    final minV = widget.samples.isEmpty
        ? null
        : widget.samples.map((s) => s.voltageV).reduce(math.min);
    final maxV = widget.samples.isEmpty
        ? null
        : widget.samples.map((s) => s.voltageV).reduce(math.max);
    final lastBand = last?.band(widget.supplyVoltageV) ?? VoltageBand.ok;
    final zoomed = (_view.spanMs + 1) < _full.spanMs;

    final theme = Theme.of(context);
    final titleStyle = (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: text,
    );
    final bodyStyle = (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      color: muted,
      height: 1.35,
    );
    final hintStyle = (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      color: muted,
      height: 1.3,
    );

    return Card(
      elevation: HubTheme.cardElevation,
      color: HubTheme.panelOf(context),
      shape: RoundedRectangleBorder(borderRadius: HubTheme.panelRadius),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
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
                    style: titleStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (last != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: Text(
                      '${last.voltageV.toStringAsFixed(2)} В',
                      style: (theme.textTheme.labelLarge ?? const TextStyle())
                          .copyWith(
                        fontWeight: FontWeight.w700,
                        color: _bandColor(lastBand),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: _hidden ? 'Показать график' : 'Скрыть график',
                  onPressed: _toggleHidden,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    _hidden ? Icons.expand_more : Icons.expand_less,
                    color: muted,
                  ),
                ),
              ],
            ),
            if (_hidden)
              Text(
                'График скрыт. Нажмите стрелку, чтобы открыть.',
                style: hintStyle,
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _PeriodChip(
                    label: '24 ч',
                    selected: widget.hours == 24,
                    onTap: () => widget.onHoursChanged(24),
                  ),
                  _PeriodChip(
                    label: '7 дней',
                    selected: widget.hours == 168,
                    onTap: () => widget.onHoursChanged(168),
                  ),
                  _PeriodChip(
                    label: '30 дней',
                    selected: widget.hours == 720,
                    onTap: () => widget.onHoursChanged(720),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (widget.loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (widget.error != null && widget.samples.isEmpty)
                Text(widget.error!, style: bodyStyle)
              else if (widget.samples.isEmpty)
                Text(
                  'Пока нет истории напряжения. Она появится, когда трекер начнёт присылать данные бортсети.',
                  style: bodyStyle,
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
                      color: text,
                    ),
                    const SizedBox(width: 8),
                    _StatPill(
                      label: 'Макс',
                      value: '${maxV!.toStringAsFixed(2)} В',
                      color: text,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Щипок — масштаб, сдвиг — влево или вправо',
                  style: hintStyle,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _ChartIconButton(
                      tooltip: 'Отдалить',
                      icon: Icons.remove,
                      onPressed: zoomed ? () => _zoomBy(0.7) : null,
                    ),
                    const SizedBox(width: 8),
                    _ChartIconButton(
                      tooltip: 'Приблизить',
                      icon: Icons.add,
                      onPressed: () => _zoomBy(1.4),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: zoomed ? () => setState(_resetView) : null,
                      style: TextButton.styleFrom(
                        foregroundColor: HubTheme.primary,
                        disabledForegroundColor: muted,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: (theme.textTheme.labelLarge ??
                                const TextStyle())
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      child: const Text('Весь срок'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 196,
                  width: double.infinity,
                  child: LayoutBuilder(
                    builder: (chartContext, constraints) {
                      final chartW = math.max(1.0, constraints.maxWidth);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onScaleStart: (d) {
                          _scaleStartView = _view;
                          _scaleStartFocusT =
                              (d.localFocalPoint.dx / chartW).clamp(0.0, 1.0);
                        },
                        onScaleUpdate: (d) {
                          setState(() {
                            if (d.pointerCount >= 2) {
                              _view = _scaleStartView.zoomAround(
                                full: _full,
                                factor: d.scale.clamp(0.2, 8.0),
                                focusT: _scaleStartFocusT,
                              );
                            } else {
                              _view = _view.panByFraction(
                                _full,
                                d.focalPointDelta.dx / chartW,
                              );
                            }
                          });
                        },
                        child: CustomPaint(
                          painter: _VoltageChartPainter(
                            samples: widget.samples,
                            periods: periods,
                            supplyV: widget.supplyVoltageV,
                            view: _view,
                            mutedColor: muted,
                            gridColor: HubTheme.hairlineOf(context),
                            okColor: HubTheme.statusOk,
                            warnColor: HubTheme.statusWarn,
                            criticalColor: HubTheme.primary,
                            labelStyle: hintStyle.copyWith(fontSize: 10),
                          ),
                        ),
                      );
                    },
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
                  style: (theme.textTheme.titleSmall ?? const TextStyle())
                      .copyWith(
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
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? HubTheme.primary.withValues(alpha: 0.12)
          : HubTheme.subtleFillOf(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
              color: selected ? HubTheme.primary : HubTheme.textOf(context),
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChartIconButton extends StatelessWidget {
  const _ChartIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: HubTheme.subtleFillOf(context),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(
              icon,
              size: 18,
              color: enabled
                  ? HubTheme.textOf(context)
                  : HubTheme.mutedTextOf(context),
            ),
          ),
        ),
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
            Text(
              label,
              style: (Theme.of(context).textTheme.bodySmall ?? const TextStyle())
                  .copyWith(color: HubTheme.mutedTextOf(context)),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (Theme.of(context).textTheme.titleSmall ?? const TextStyle())
                  .copyWith(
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
        Text(
          label,
          style: (Theme.of(context).textTheme.bodySmall ?? const TextStyle())
              .copyWith(color: HubTheme.mutedTextOf(context)),
        ),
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
                  style: (Theme.of(context).textTheme.bodyMedium ??
                          const TextStyle())
                      .copyWith(
                    fontWeight: FontWeight.w600,
                    color: HubTheme.textOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${period.minV.toStringAsFixed(2)}…${period.maxV.toStringAsFixed(2)} В · $mode',
                  style: (Theme.of(context).textTheme.bodySmall ??
                          const TextStyle())
                      .copyWith(color: HubTheme.mutedTextOf(context)),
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
    required this.view,
    required this.mutedColor,
    required this.gridColor,
    required this.okColor,
    required this.warnColor,
    required this.criticalColor,
    required this.labelStyle,
  });

  final List<VoltageSample> samples;
  final List<VoltageCriticalPeriod> periods;
  final int supplyV;
  final VoltageChartViewport view;
  final Color mutedColor;
  final Color gridColor;
  final Color okColor;
  final Color warnColor;
  final Color criticalColor;
  final TextStyle labelStyle;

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

    final visible = samples
        .where((s) {
          final t = s.at.millisecondsSinceEpoch.toDouble();
          return t >= view.startMs - 1 && t <= view.endMs + 1;
        })
        .toList();
    final values = (visible.isEmpty ? samples : visible).map((s) => s.voltageV);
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

    double xOfMs(double ms) {
      final x = (ms - view.startMs) / view.spanMs;
      return plot.left + x * plot.width;
    }

    double xOf(DateTime t) => xOfMs(t.millisecondsSinceEpoch.toDouble());

    canvas.save();
    canvas.clipRect(plot);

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

    for (final p in periods) {
      final paint = Paint()
        ..color = (p.band == VoltageBand.critical ? criticalColor : warnColor)
            .withValues(alpha: 0.12);
      canvas.drawRect(
        Rect.fromLTRB(xOf(p.start), plot.top, xOf(p.end), plot.bottom),
        paint,
      );
    }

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
    canvas.restore();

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
          style: labelStyle.copyWith(color: mutedColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - tp.height / 2));
    }

    final startLbl = _short(DateTime.fromMillisecondsSinceEpoch(view.startMs.round()));
    final endLbl = _short(DateTime.fromMillisecondsSinceEpoch(view.endMs.round()));
    final sTp = TextPainter(
      text: TextSpan(text: startLbl, style: labelStyle.copyWith(color: mutedColor)),
      textDirection: TextDirection.ltr,
    )..layout();
    final eTp = TextPainter(
      text: TextSpan(text: endLbl, style: labelStyle.copyWith(color: mutedColor)),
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
        oldDelegate.supplyV != supplyV ||
        oldDelegate.view.startMs != view.startMs ||
        oldDelegate.view.endMs != view.endMs ||
        oldDelegate.labelStyle != labelStyle;
  }
}
