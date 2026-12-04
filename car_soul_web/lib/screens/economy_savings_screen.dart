import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../local_store.dart';
import '../services/virtual_odometer_service.dart';
import '../ui/hub_theme.dart';
import '../utils/feature_flags.dart';

/// Аналитика экономии: из LocalStore расходов; demo только при preview whitelist.
class EconomySavingsScreen extends StatefulWidget {
  const EconomySavingsScreen({super.key, required this.car});

  final Map<String, dynamic> car;

  @override
  State<EconomySavingsScreen> createState() => _EconomySavingsScreenState();
}

class _EconomySavingsScreenState extends State<EconomySavingsScreen> {
  static const _demo = [
    _Seg('Запчасти', 4200, Color(0xFFB30000)),
    _Seg('Заправки', 2800, Color(0xFFFF9800)),
    _Seg('Страховка', 6500, Color(0xFF4CAF50)),
    _Seg('Штрафы', 900, Color(0xFF9C27B0)),
    _Seg('Сервис', 3100, Color(0xFF2196F3)),
  ];

  static const _palette = <Color>[
    Color(0xFFFF9800),
    Color(0xFF4CAF50),
    Color(0xFF673AB7),
    Color(0xFFFF5722),
    Color(0xFF607D8B),
    Color(0xFF03A9F4),
    Color(0xFFE91E63),
    Color(0xFF795548),
  ];

  List<_Seg>? _segments;
  bool _fromExpenses = false;
  String _period = 'month';
  String? _rubPerKm;

  String get _nickname {
    final nick =
        (widget.car['nickname'] ?? widget.car['name'] ?? '').toString().trim();
    if (nick.isNotEmpty) return nick;
    final brand = (widget.car['brand'] ?? '').toString().trim();
    final model = (widget.car['model'] ?? '').toString().trim();
    final joined = ('$brand $model').trim();
    return joined.isEmpty ? 'Авто' : joined;
  }

  Object? get _carId => widget.car['id'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _inPeriod(DateTime? d) {
    if (d == null) return false;
    final now = DateTime.now();
    switch (_period) {
      case 'quarter':
        return d.isAfter(now.subtract(const Duration(days: 92)));
      case 'year':
        return d.isAfter(now.subtract(const Duration(days: 366)));
      default:
        return d.isAfter(now.subtract(const Duration(days: 31)));
    }
  }

  Future<void> _load() async {
    final items = await LocalStore.loadExpenses(_carId);
    final refuels = await LocalStore.loadRefuels(_carId);
    final byCat = <String, int>{};
    var total = 0;
    for (final e in items) {
      final d = DateTime.tryParse('${e['date'] ?? ''}');
      if (!_inPeriod(d)) continue;
      final cat = (e['category'] ?? 'прочее').toString();
      final amount = (e['amount'] as num?)?.toInt() ??
          int.tryParse('${e['amount'] ?? ''}') ??
          0;
      if (amount <= 0) continue;
      byCat[cat] = (byCat[cat] ?? 0) + amount;
      total += amount;
    }
    for (final e in refuels) {
      final d = DateTime.tryParse('${e['date'] ?? ''}');
      if (!_inPeriod(d)) continue;
      final amount = (e['amount'] as num?)?.toInt() ??
          int.tryParse('${e['amount'] ?? ''}') ??
          0;
      if (amount <= 0) continue;
      byCat['топливо'] = (byCat['топливо'] ?? 0) + amount;
      total += amount;
    }
    String? rubKm;
    final idRaw = _carId;
    final carId = idRaw is int ? idRaw : int.tryParse('$idRaw');
    if (carId != null && total > 0) {
      try {
        final km = await VirtualOdometerService.getEffectiveMileage(
          carId: carId,
          fallbackBaseMileage: 0,
        );
        if (km > 0) rubKm = (total / km).toStringAsFixed(1);
      } catch (_) {}
    }
    if (!mounted) return;
    if (byCat.isEmpty) {
      final allowDemo = FeatureFlags.showIncompleteFeatures(context);
      setState(() {
        _segments = allowDemo ? _demo : const [];
        _fromExpenses = false;
        _rubPerKm = null;
      });
      return;
    }
    final entries = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    setState(() {
      _fromExpenses = true;
      _rubPerKm = rubKm;
      _segments = [
        for (var i = 0; i < entries.length; i++)
          _Seg(
            _label(entries[i].key),
            entries[i].value,
            _palette[i % _palette.length],
          ),
      ];
    });
  }

  String _label(String id) {
    switch (id) {
      case 'топливо':
        return 'Заправки';
      case 'страховка':
        return 'Страховка';
      case 'парковка':
        return 'Парковка';
      case 'дороги':
        return 'Платные дороги';
      case 'штрафы':
        return 'Штрафы';
      case 'обслуживание':
        return 'Сервис';
      case 'мойка':
        return 'Мойка';
      case 'налоги':
        return 'Налоги';
      default:
        return id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final segments = _segments;
    if (segments == null) {
      return Scaffold(
        backgroundColor: HubTheme.pageOf(context),
        appBar: AppBar(
          title: const Text('Экономия'),
          backgroundColor: HubTheme.pageOf(context),
          surfaceTintColor: Colors.transparent,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final total = segments.fold<int>(0, (s, e) => s + e.amount);
    final withoutApp = (total * 1.35).round();

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Экономия'),
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '$_nickname · наглядная выгода Car Soul',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final e in const [
                ('month', 'Месяц'),
                ('quarter', 'Квартал'),
                ('year', 'Год'),
              ])
                ChoiceChip(
                  label: Text(e.$2),
                  selected: _period == e.$1,
                  onSelected: (_) {
                    setState(() => _period = e.$1);
                    _load();
                  },
                ),
            ],
          ),
          if (_fromExpenses)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'По вашим расходам',
                style: TextStyle(
                  color: HubTheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          if (_rubPerKm != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('≈ $_rubPerKm ₽/км'),
            ),
          const SizedBox(height: 16),
          if (segments.isEmpty)
            Text(
              'Пока нет расходов за период. Добавьте записи в Экономике — '
              'диаграмма появится из ваших данных (без демо).',
              style: TextStyle(color: HubTheme.mutedTextOf(context), height: 1.35),
            )
          else ...[
          Row(
            children: [
              Expanded(
                child: _StatBox(
                  title: _fromExpenses ? 'Ваши расходы' : 'С приложением',
                  value: '$total ₽',
                  subtitle: _fromExpenses
                      ? 'сумма записей'
                      : 'сэкономлено (тест)',
                  color: HubTheme.primary,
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
                painter: _PiePainter(segments),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$total ₽',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'всего',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          for (final s in segments)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: s.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(s.label)),
                  Text(
                    '${s.amount} ₽',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Card(
            color: HubTheme.panelOf(context),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                _fromExpenses
                    ? 'Диаграмма построена по вашим локальным расходам в Экономике. '
                        'Оценка «без приложения» — ориентир, не банковский расчёт.'
                    : 'Данные тестовые: так будет выглядеть аналитика после накопления '
                        'записей о заправках, страховках и сервисе. Раздел доступен '
                        'тестировщикам (preview_whitelist).',
                style: TextStyle(
                  color: HubTheme.textOf(context),
                  height: 1.35,
                ),
              ),
            ),
          ),
          ],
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
  const _StatBox({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
  });

  final String title;
  final String value;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: HubTheme.panelOf(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _PiePainter extends CustomPainter {
  _PiePainter(this.segments);

  final List<_Seg> segments;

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
  bool shouldRepaint(covariant _PiePainter oldDelegate) =>
      oldDelegate.segments != segments;
}
