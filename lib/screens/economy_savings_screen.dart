import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/car.dart';
import '../ui/hub_theme.dart';

/// Тестовая аналитика сэкономленного с круговой диаграммой.
class EconomySavingsScreen extends StatelessWidget {
  final Car car;

  const EconomySavingsScreen({super.key, required this.car});

  static const _segments = [
    _Seg('Запчасти', 4200, Color(0xFFB30000)),
    _Seg('Заправки', 2800, Color(0xFFFF9800)),
    _Seg('Страховка', 6500, Color(0xFF4CAF50)),
    _Seg('Штрафы', 900, Color(0xFF9C27B0)),
    _Seg('Сервис', 3100, Color(0xFF2196F3)),
  ];

  @override
  Widget build(BuildContext context) {
    final totalSaved = _segments.fold<int>(0, (s, e) => s + e.amount);
    final withoutApp = (totalSaved * 1.35).round();

    return Scaffold(
      appBar: AppBar(title: const Text('Экономия')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${car.nickname} · наглядная выгода Car Soul',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatBox(
                  title: 'С приложением',
                  value: '$totalSaved ₽',
                  subtitle: 'сэкономлено (тест)',
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatBox(
                  title: 'Без приложения',
                  value: '$withoutApp ₽',
                  subtitle: 'оценка переплат',
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Center(
            child: SizedBox(
              width: 220,
              height: 220,
              child: CustomPaint(
                painter: _PiePainter(_segments),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$totalSaved ₽',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      Text('всего', style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          ..._segments.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(width: 14, height: 14, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(s.label)),
                  Text('${s.amount} ₽', style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Данные тестовые: показываем, как будет выглядеть аналитика по запчастям, '
                'заправкам, страховкам и штрафам после подключения реальных сервисов.',
                style: TextStyle(color: HubTheme.textOf(context), height: 1.35),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Seg {
  final String label;
  final int amount;
  final Color color;
  const _Seg(this.label, this.amount, this.color);
}

class _StatBox extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final Color color;

  const _StatBox({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _PiePainter extends CustomPainter {
  final List<_Seg> segments;

  _PiePainter(this.segments);

  @override
  void paint(Canvas canvas, Size size) {
    final total = segments.fold<int>(0, (s, e) => s + e.amount);
    if (total <= 0) return;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final center = rect.center;
    final radius = math.min(size.width, size.height) / 2 - 8;
    var start = -math.pi / 2;
    for (final seg in segments) {
      final sweep = 2 * math.pi * (seg.amount / total);
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.fill;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        true,
        paint,
      );
      start += sweep;
    }
    final hole = Paint()..color = Colors.white;
    canvas.drawCircle(center, radius * 0.55, hole);
  }

  @override
  bool shouldRepaint(covariant _PiePainter oldDelegate) => oldDelegate.segments != segments;
}
