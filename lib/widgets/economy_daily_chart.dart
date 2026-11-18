import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Горизонтально прокручиваемый график дневных трат (столбцы): красный акцент, серый фон.
class EconomyDailyChart extends StatefulWidget {
  const EconomyDailyChart({
    super.key,
    required this.series,
    required this.periodStart,
    required this.periodEnd,
    required this.primaryColor,
    required this.trackColor,
    required this.gridColor,
    this.emptyLabel = 'Нет данных по расходам — добавьте траты по категориям.',
    this.dayMode = false,
    this.formatYAxis,
    this.formatTooltip,
    /// Та же длина, что у [series]: пробег на конец дня (одометр) для линии поверх столбиков.
    this.overlayEndOdometerKm,
    this.overlayLineColor,
    this.formatOverlayYAxis,
    /// Только линия одометра, без столбцов (график пробега).
    this.lineOnly = false,
  });

  /// По возрастанию даты: сумма в рублях за календарный день или км за день.
  final List<(DateTime date, int rub)> series;
  final DateTime periodStart;
  final DateTime periodEnd;
  final Color primaryColor;
  final Color trackColor;
  final Color gridColor;
  final String emptyLabel;
  final bool dayMode;
  /// Подписи слева (макс., середина, 0). По умолчанию — рубли.
  final String Function(int value)? formatYAxis;
  /// Всплывающая подпись столбца. По умолчанию — дата и сумма в рублях.
  final String Function(DateTime date, int value)? formatTooltip;

  final List<int?>? overlayEndOdometerKm;
  final Color? overlayLineColor;
  final String Function(int km)? formatOverlayYAxis;
  final bool lineOnly;

  @override
  State<EconomyDailyChart> createState() => _EconomyDailyChartState();
}

class _EconomyDailyChartState extends State<EconomyDailyChart> {
  final ScrollController _scrollController = ScrollController();

  static const double _barWidth = 11;
  static const double _barGap = 3;
  static const double _plotH = 132;
  static const double _labelH = 18;

  @override
  void initState() {
    super.initState();
    _scheduleScrollToEnd();
  }

  @override
  void didUpdateWidget(EconomyDailyChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldLast = oldWidget.series.isNotEmpty ? oldWidget.series.last.$1 : null;
    final newLast = widget.series.isNotEmpty ? widget.series.last.$1 : null;
    if (oldWidget.series.length != widget.series.length ||
        oldLast != newLast ||
        oldWidget.periodStart != widget.periodStart ||
        oldWidget.periodEnd != widget.periodEnd ||
        oldWidget.lineOnly != widget.lineOnly) {
      _scheduleScrollToEnd();
    }
  }

  void _scheduleScrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd(0));
  }

  /// Для длинных рядов (год) maxScrollExtent часто 0 на первом кадре — повторяем.
  void _scrollToEnd(int attempt) {
    if (!mounted) return;
    if (!_scrollController.hasClients) {
      if (attempt < 12) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd(attempt + 1));
      }
      return;
    }
    final pos = _scrollController.position;
    final target = pos.maxScrollExtent;
    if (target > 0) {
      if ((pos.pixels - target).abs() > 0.5) {
        pos.jumpTo(target);
      }
      if (attempt < 12 && (pos.pixels - target).abs() > 0.5) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd(attempt + 1));
      }
      return;
    }
    if (attempt < 12) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd(attempt + 1));
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _inSelectedPeriod(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    final a = DateTime(widget.periodStart.year, widget.periodStart.month, widget.periodStart.day);
    final b = widget.periodEnd;
    return !day.isBefore(a) && day.isBefore(b);
  }

  static const _monthShortRu = <String>[
    'янв',
    'фев',
    'мар',
    'апр',
    'май',
    'июн',
    'июл',
    'авг',
    'сен',
    'окт',
    'ноя',
    'дек',
  ];

  /// Подпись даты на оси для коротких периодов (неделя): дд.мм
  String _fmtAxisDate(DateTime d, bool spanMultipleYears) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    if (!spanMultipleYears) return '$dd.$mm';
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '$dd.$mm.$yy';
  }

  /// Подпись месяца на оси: «сен» или «сен 25», если на графике несколько лет.
  String _fmtMonthAxis(DateTime d, bool spanMultipleYears) {
    final m = d.month.clamp(1, 12);
    final name = _monthShortRu[m - 1];
    if (!spanMultipleYears) return name;
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '$name $yy';
  }

  /// Для длинных рядов — метка у первого дня каждого месяца.
  Map<int, String> _monthLabelByIndex(List<(DateTime, int)> data, bool spanMultipleYears) {
    final out = <int, String>{};
    var prevMonth = -1;
    var prevYear = -1;
    for (var i = 0; i < data.length; i++) {
      final d = data[i].$1;
      if (d.month == prevMonth && d.year == prevYear) continue;
      out[i] = _fmtMonthAxis(d, spanMultipleYears);
      prevMonth = d.month;
      prevYear = d.year;
    }
    return out;
  }

  bool _useMonthAxisLabels(List<(DateTime, int)> data) {
    // Всегда подписи дат с шагом (~8 меток), как на месяце — иначе при длинном ряду
    // метки месяцев обрезаются контейнером и даты не видны.
    return false;
  }

  String _fmtTooltipDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd.$mm.${d.year}';
  }

  /// Индексы столбцов, где ставим подпись: ~8 меток, края всегда, шаг от длины ряда.
  /// Верх шкалы: округление вверх до 1·10^n, 2·10^n или 5·10^n.
  static int _niceScaleMax(int maxRub) {
    if (maxRub <= 0) return 1;
    final exp = (math.log(maxRub) / math.ln10).floor();
    final pow10 = math.pow(10, exp).toDouble();
    final n = (maxRub / pow10).ceil();
    final niceM = n <= 1
        ? 1
        : n <= 2
            ? 2
            : n <= 5
                ? 5
                : 10;
    return (niceM * pow10).round();
  }

  static String _fmtRubAxis(int v) {
    final s = v.abs().toString();
    if (s.length <= 3) {
      return '$s \u20BD';
    }
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('\u202f');
      buf.write(s[i]);
    }
    return '${buf.toString()} \u20BD';
  }

  static List<int> _labelIndices(int n) {
    if (n <= 0) return [];
    if (n == 1) return [0];
    const target = 8;
    var step = math.max(1, ((n - 1) / (target - 1)).ceil());
    var set = <int>{};
    void fill() {
      set = <int>{};
      for (var i = 0; i < n; i += step) {
        set.add(i);
      }
      set.add(n - 1);
    }

    fill();
    var guard = 0;
    while (set.length > 10 && guard < 48) {
      step++;
      fill();
      guard++;
    }
    final out = set.toList()..sort();
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.series;
    if (data.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: widget.trackColor.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          widget.emptyLabel,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }

    String yLabel(int v) => widget.formatYAxis?.call(v) ?? _fmtRubAxis(v);
    String tipLabel(DateTime d, int v) =>
        widget.formatTooltip?.call(d, v) ?? '${_fmtTooltipDate(d)} · $v \u20BD';

    final overlay = widget.overlayEndOdometerKm;
    final showOdoLine = overlay != null &&
        overlay.length == data.length &&
        overlay.where((e) => e != null).length >= 1;
    int? odoMin;
    int? odoMax;
    if (showOdoLine) {
      for (final v in overlay!) {
        if (v == null) continue;
        odoMin = odoMin == null ? v : math.min(odoMin, v);
        odoMax = odoMax == null ? v : math.max(odoMax, v);
      }
    }
    if (odoMax != null && odoMin != null && odoMax <= odoMin) {
      odoMax = odoMin + 1;
    }
    String fmtOdoAxis(int v) => widget.formatOverlayYAxis?.call(v) ?? '$v км';
    final lineColor = widget.overlayLineColor ?? const Color(0xFF00838F);
    final lineOnly = widget.lineOnly && showOdoLine;

    final maxRub = data.map((e) => e.$2).reduce(math.max);
    final niceMax = _niceScaleMax(maxRub);
    final scaleMax = math.max(niceMax, 1);
    final midRub = niceMax ~/ 2;
    final showBarMidTick = niceMax > 2 && midRub > 0 && midRub < niceMax;
    final odoMid = (odoMin != null && odoMax != null) ? (odoMin + odoMax) ~/ 2 : null;
    final showOdoMidTick = lineOnly &&
        odoMin != null &&
        odoMax != null &&
        odoMid != null &&
        odoMid > odoMin &&
        odoMid < odoMax;
    final onVar = Theme.of(context).colorScheme.onSurfaceVariant;

    const stackPad = 8.0;
    const chartInnerH = _plotH + 6 + _labelH;
    final stackH = stackPad + chartInnerH + stackPad;
    const axisTop = 6.0;
    final axisBottom = stackH - 14.0;
    final axisMidY = (axisTop + axisBottom) / 2 - 5.0;

    final firstD = data.first.$1;
    final lastD = data.last.$1;
    final spanMultipleYears = firstD.year != lastD.year;
    final useMonthAxis = _useMonthAxisLabels(data);
    final labelIdx = useMonthAxis ? <int>[] : _labelIndices(data.length);
    final labelIdxSet = Set<int>.from(labelIdx);
    // Всегда показываем дату под крайней правой точкой (сегодняшний день для года).
    labelIdxSet.add(data.length - 1);
    final monthLabels = useMonthAxis
        ? _monthLabelByIndex(data, spanMultipleYears)
        : const <int, String>{};
    final labelFontSize = data.length <= 12 ? 10.0 : 9.0;

    final cellW = _barWidth + _barGap;
    final totalChartWidth = data.length * cellW;

    Widget monthAxisRow() {
      if (!useMonthAxis || monthLabels.isEmpty) {
        return const SizedBox.shrink();
      }
      return SizedBox(
        height: _labelH,
        width: totalChartWidth,
        child: CustomPaint(
          painter: _MonthAxisLabelPainter(
            labelsByIndex: monthLabels,
            cellW: cellW,
            color: onVar.withValues(alpha: 0.9),
            fontSize: labelFontSize,
          ),
        ),
      );
    }

    Widget chartCell(int i) {
      final (d, rub) = data[i];
      final inPeriod = _inSelectedPeriod(d);
      final odo = showOdoLine ? overlay![i] : null;
      final tip = lineOnly
          ? (odo != null
              ? '${_fmtTooltipDate(d)} · ${fmtOdoAxis(odo)}'
              : _fmtTooltipDate(d))
          : tipLabel(d, rub);

      return SizedBox(
        width: _barWidth + _barGap,
        height: _plotH + 6 + _labelH,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (lineOnly)
              Expanded(
                child: Tooltip(
                  message: tip,
                  child: const SizedBox.expand(),
                ),
              )
            else
              Tooltip(
                message: tip,
                child: Container(
                  width: _barWidth,
                  height: math.max(
                    3.0,
                    (rub / scaleMax) * (_plotH - 24),
                  ),
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                    color: inPeriod
                        ? widget.primaryColor
                        : widget.primaryColor.withValues(alpha: 0.4),
                    boxShadow: inPeriod
                        ? [
                            BoxShadow(
                              color: widget.primaryColor.withValues(alpha: 0.3),
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            SizedBox(height: lineOnly ? 0 : 6),
            SizedBox(
              height: _labelH,
              child: (useMonthAxis && i != data.length - 1)
                  ? const SizedBox.shrink()
                  : Text(
                      labelIdxSet.contains(i) ? _fmtAxisDate(d, spanMultipleYears) : '',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: labelFontSize,
                        height: 1,
                        color: onVar.withValues(alpha: 0.9),
                      ),
                    ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              color: widget.trackColor.withValues(alpha: 0.9),
              border: Border.all(color: widget.gridColor.withValues(alpha: 0.45)),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GridPainter(
                      color: widget.gridColor.withValues(alpha: 0.35),
                      divisions: 4,
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    lineOnly ? 52 : 40,
                    8,
                    lineOnly ? 8 : (showOdoLine ? 44 : 8),
                    8,
                  ),
                  child: SizedBox(
                    height: _plotH + 6 + _labelH,
                    child: Scrollbar(
                      controller: _scrollController,
                      thumbVisibility: data.length > 6,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        scrollDirection: Axis.horizontal,
                        physics: const ClampingScrollPhysics(),
                        child: SizedBox(
                          width: totalChartWidth,
                          height: _plotH + 6 + _labelH,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              if (showOdoLine && odoMin != null && odoMax != null)
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  width: totalChartWidth,
                                  height: _plotH - 10,
                                  child: CustomPaint(
                                    painter: _OdometerLinePainter(
                                      odometers: overlay!,
                                      cellW: cellW,
                                      plotH: _plotH - 10,
                                      minOdo: odoMin!,
                                      maxOdo: odoMax!,
                                      color: lineColor,
                                    ),
                                  ),
                                ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: List<Widget>.generate(
                                      data.length,
                                      (i) => chartCell(i),
                                    ),
                                  ),
                                  monthAxisRow(),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 2,
                  top: axisTop,
                  child: Text(
                    lineOnly && odoMax != null
                        ? fmtOdoAxis(odoMax!)
                        : yLabel(niceMax),
                    style: TextStyle(fontSize: 10, height: 1, color: onVar.withValues(alpha: 0.85)),
                  ),
                ),
                if (lineOnly ? showOdoMidTick : showBarMidTick)
                  Positioned(
                    left: 2,
                    top: axisMidY,
                    child: Text(
                      lineOnly && odoMid != null
                          ? fmtOdoAxis(odoMid)
                          : yLabel(midRub),
                      style: TextStyle(fontSize: 10, height: 1, color: onVar.withValues(alpha: 0.78)),
                    ),
                  ),
                Positioned(
                  left: 2,
                  bottom: 14,
                  child: Text(
                    lineOnly && odoMin != null
                        ? fmtOdoAxis(odoMin!)
                        : yLabel(0),
                    style: TextStyle(fontSize: 10, height: 1, color: onVar.withValues(alpha: 0.85)),
                  ),
                ),
                if (showOdoLine && !lineOnly && odoMax != null && odoMin != null) ...[
                  Positioned(
                    right: 2,
                    top: axisTop,
                    child: Text(
                      fmtOdoAxis(odoMax!),
                      style: TextStyle(fontSize: 9, height: 1, color: lineColor.withValues(alpha: 0.95)),
                    ),
                  ),
                  Positioned(
                    right: 2,
                    bottom: 14,
                    child: Text(
                      fmtOdoAxis(odoMin!),
                      style: TextStyle(fontSize: 9, height: 1, color: lineColor.withValues(alpha: 0.95)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (showOdoLine) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Container(width: 12, height: 3, color: lineColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  lineOnly
                      ? 'Общий пробег по телематике'
                      : 'Линия — общий пробег по телематике; столбцы — км за день',
                  style: TextStyle(fontSize: 11, color: onVar.withValues(alpha: 0.8)),
                ),
              ),
            ],
          ),
        ],
        if (!widget.dayMode && data.length > 8) ...[
          const SizedBox(height: 6),
          Text(
            'Листайте график горизонтально',
            style: TextStyle(fontSize: 11, color: onVar.withValues(alpha: 0.75)),
          ),
        ],
      ],
    );
  }
}

class _MonthAxisLabelPainter extends CustomPainter {
  _MonthAxisLabelPainter({
    required this.labelsByIndex,
    required this.cellW,
    required this.color,
    required this.fontSize,
  });

  final Map<int, String> labelsByIndex;
  final double cellW;
  final Color color;
  final double fontSize;

  @override
  void paint(Canvas canvas, Size size) {
    final sorted = labelsByIndex.keys.toList()..sort();
    for (final i in sorted) {
      final text = labelsByIndex[i];
      if (text == null || text.isEmpty) continue;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontSize: fontSize, height: 1, color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: cellW * 4);
      final x = i * cellW + 1;
      final y = (size.height - tp.height) / 2;
      tp.paint(canvas, Offset(x, y));
    }
  }

  @override
  bool shouldRepaint(covariant _MonthAxisLabelPainter oldDelegate) =>
      oldDelegate.labelsByIndex != labelsByIndex ||
      oldDelegate.cellW != cellW ||
      oldDelegate.color != color ||
      oldDelegate.fontSize != fontSize;
}

class _OdometerLinePainter extends CustomPainter {
  _OdometerLinePainter({
    required this.odometers,
    required this.cellW,
    required this.plotH,
    required this.minOdo,
    required this.maxOdo,
    required this.color,
  });

  final List<int?> odometers;
  final double cellW;
  final double plotH;
  final int minOdo;
  final int maxOdo;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final range = (maxOdo - minOdo).toDouble();
    if (range <= 0) return;

    final stroke = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = color.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    final path = Path();
    var inSegment = false;
    double? segFirstX;
    double? segLastX;
    var segmentFill = Path();

    void closeSegment() {
      if (!inSegment || segFirstX == null || segLastX == null) return;
      segmentFill.lineTo(segLastX!, plotH);
      segmentFill.close();
      canvas.drawPath(segmentFill, fill);
      segmentFill = Path();
      inSegment = false;
      segFirstX = null;
      segLastX = null;
    }

    for (var i = 0; i < odometers.length; i++) {
      final o = odometers[i];
      if (o == null) {
        closeSegment();
        continue;
      }
      final cx = i * cellW + cellW / 2;
      final ny = (o - minOdo) / range;
      final y = plotH - 4 - ny * (plotH - 12);
      if (!inSegment) {
        path.moveTo(cx, y);
        segmentFill.moveTo(cx, plotH);
        segmentFill.lineTo(cx, y);
        inSegment = true;
        segFirstX = cx;
      } else {
        path.lineTo(cx, y);
        segmentFill.lineTo(cx, y);
      }
      segLastX = cx;
    }

    closeSegment();

    var hadPoints = false;
    for (final o in odometers) {
      if (o != null) {
        hadPoints = true;
        break;
      }
    }
    if (!hadPoints) return;

    canvas.drawPath(path, stroke);

    final dot = Paint()..color = color;
    for (var i = 0; i < odometers.length; i++) {
      final o = odometers[i];
      if (o == null) continue;
      final cx = i * cellW + cellW / 2;
      final ny = (o - minOdo) / range;
      final y = plotH - 4 - ny * (plotH - 12);
      canvas.drawCircle(Offset(cx, y), 3, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _OdometerLinePainter oldDelegate) =>
      oldDelegate.odometers != odometers ||
      oldDelegate.minOdo != minOdo ||
      oldDelegate.maxOdo != maxOdo ||
      oldDelegate.color != color;
}

class _GridPainter extends CustomPainter {
  _GridPainter({required this.color, required this.divisions});

  final Color color;
  final int divisions;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var i = 1; i < divisions; i++) {
      final y = size.height * i / divisions;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.divisions != divisions;
}
