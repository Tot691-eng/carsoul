import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Простая столбчатая диаграмма расходов по дням (Stage 3.78).
class EconomyDailyChart extends StatelessWidget {
  const EconomyDailyChart({
    super.key,
    this.series = const [],
    this.byDay,
  });

  /// Пары (день, сумма ₽) — основной контракт EconomyScreen.
  final List<(DateTime, int)> series;

  /// Альтернатива: ключ yyyy-mm-dd → сумма ₽.
  final Map<String, int>? byDay;

  List<(DateTime, int)> get _points {
    if (series.isNotEmpty) return series;
    final map = byDay;
    if (map == null || map.isEmpty) return const [];
    final out = <(DateTime, int)>[];
    for (final e in map.entries) {
      final dt = DateTime.tryParse(e.key);
      if (dt != null) out.add((dt, e.value));
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final points = _points;
    if (points.isEmpty) {
      return Text(
        'Нет расходов за период для диаграммы.',
        style: TextStyle(color: HubTheme.mutedTextOf(context)),
      );
    }
    final maxVal = points.map((e) => e.$2).fold<int>(1, math.max);
    final shown = points.length > 14 ? points.sublist(points.length - 14) : points;
    return SizedBox(
      height: 140,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final e in shown)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: FractionallySizedBox(
                        heightFactor: (e.$2 / maxVal).clamp(0.05, 1.0),
                        widthFactor: 1,
                        alignment: Alignment.bottomCenter,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: HubTheme.primary.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      e.$1.day.toString().padLeft(2, '0'),
                      style: TextStyle(
                        fontSize: 9,
                        color: HubTheme.mutedTextOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
