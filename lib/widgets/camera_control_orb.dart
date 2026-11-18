import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Интерактивный шарик управления bearing/pitch. На карте (3D), не в меню «+».
class CameraControlOrb extends StatefulWidget {
  const CameraControlOrb({
    super.key,
    required this.bearingDeg,
    required this.tiltDeg,
    required this.onNudge,
    this.onReset,
    this.size = 72,
  });

  /// 0 = север, по часовой.
  final double bearingDeg;

  /// 0 = сверху, ~82 = drive tilt.
  final double tiltDeg;

  /// dx > 0 → вправо (bearing+), dy > 0 → вниз (больше top-down).
  final void Function(double dx, double dy) onNudge;

  /// Короткое удержание (~320 мс) — сброс 3D в исходное положение.
  final VoidCallback? onReset;

  final double size;

  @override
  State<CameraControlOrb> createState() => _CameraControlOrbState();
}

class _CameraControlOrbState extends State<CameraControlOrb> {
  Offset _drag = Offset.zero;
  Timer? _holdTimer;
  bool _holdFired = false;

  static const _holdReset = Duration(milliseconds: 320);

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  void _armHold() {
    _cancelHold();
    _holdFired = false;
    if (widget.onReset == null) return;
    _holdTimer = Timer(_holdReset, () {
      if (!mounted || _drag.distance > 6) return;
      _holdFired = true;
      widget.onReset!.call();
    });
  }

  @override
  void dispose() {
    _cancelHold();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    // Индикатор на «поверхности» шара: tilt → широта, bearing → долгота.
    final tiltNorm = (widget.tiltDeg / 85.0).clamp(0.0, 1.0);
    final br = widget.bearingDeg * math.pi / 180.0;
    final radius = size * 0.30 * (0.28 + 0.72 * tiltNorm);
    final ind = Offset(math.sin(br) * radius, -math.cos(br) * radius);

    return Tooltip(
      message: 'Камера: тяните. Короткое удержание — сброс 3D',
      child: GestureDetector(
        onPanStart: (_) => _armHold(),
        onPanUpdate: (d) {
          setState(() => _drag += d.delta);
          if (_drag.distance > 6) _cancelHold();
          if (!_holdFired) widget.onNudge(d.delta.dx, d.delta.dy);
        },
        onPanEnd: (_) {
          _cancelHold();
          setState(() => _drag = Offset.zero);
        },
        onPanCancel: () {
          _cancelHold();
          setState(() => _drag = Offset.zero);
        },
        onTapDown: (_) => _armHold(),
        onTapUp: (_) => _cancelHold(),
        onTapCancel: _cancelHold,
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _OrbPainter(
              indicator: ind + _drag * 0.08,
              pressed: _drag.distance > 0.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({required this.indicator, required this.pressed});

  final Offset indicator;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2 - 1.5;

    // Мягкая тень под шаром — объём, не плоский диск.
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: pressed ? 0.28 : 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy + r * 0.72),
        width: r * 1.35,
        height: r * 0.42,
      ),
      shadow,
    );

    // Основной шар: свет сверху-слева, затемнение снизу-справа.
    final light = Offset(c.dx - r * 0.32, c.dy - r * 0.38);
    final body = Paint()
      ..shader = ui.Gradient.radial(
        light,
        r * 1.55,
        [
          const Color(0xFFFFFBFA),
          Color.lerp(Colors.white, HubTheme.primary, 0.12)!,
          Color.lerp(HubTheme.primary, const Color(0xFF5A1010), 0.35)!,
          Color.lerp(HubTheme.primary, const Color(0xFF2A0808), 0.55)!,
        ],
        const [0.0, 0.28, 0.72, 1.0],
      );
    canvas.drawCircle(c, r, body);

    // Вторичный объём: лёгкий обод по контуру.
    final rim = Paint()
      ..shader = ui.Gradient.radial(
        c,
        r,
        [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.0),
          Colors.black.withValues(alpha: 0.22),
        ],
        const [0.0, 0.78, 1.0],
      );
    canvas.drawCircle(c, r, rim);

    // Зеркальный блик — маленькое пятно света на «передней» стороне.
    final glossCenter = Offset(c.dx - r * 0.28, c.dy - r * 0.34);
    final gloss = Paint()
      ..shader = ui.Gradient.radial(
        glossCenter,
        r * 0.42,
        [
          Colors.white.withValues(alpha: pressed ? 0.95 : 0.88),
          Colors.white.withValues(alpha: 0.35),
          Colors.white.withValues(alpha: 0.0),
        ],
        const [0.0, 0.45, 1.0],
      );
    canvas.drawCircle(glossCenter, r * 0.42, gloss);

    // Тонкое экваториальное кольцо — читается как сфера, не кнопка.
    final equator = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawOval(
      Rect.fromCenter(center: c, width: r * 1.72, height: r * 0.55),
      equator,
    );

    // Индикатор направления камеры на поверхности.
    final tip = c + indicator;
    final tipR = 5.8;
    canvas.drawCircle(
      tip.translate(0.6, 0.8),
      tipR,
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );
    canvas.drawCircle(tip, tipR, Paint()..color = HubTheme.primary);
    canvas.drawCircle(
      tip,
      tipR,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      tip.translate(-1.4, -1.6),
      1.6,
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
  }

  @override
  bool shouldRepaint(covariant _OrbPainter oldDelegate) =>
      oldDelegate.indicator != indicator || oldDelegate.pressed != pressed;
}
