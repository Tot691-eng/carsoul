import 'dart:math' as math;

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

  final VoidCallback? onReset;

  final double size;

  @override
  State<CameraControlOrb> createState() => _CameraControlOrbState();
}

class _CameraControlOrbState extends State<CameraControlOrb> {
  Offset _drag = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    // Индикатор: tilt 0→1 → ближе к центру сверху; bearing крутит.
    final tiltNorm = (widget.tiltDeg / 85.0).clamp(0.0, 1.0);
    final br = widget.bearingDeg * math.pi / 180.0;
    final radius = size * 0.28 * (0.35 + 0.65 * tiltNorm);
    final ind = Offset(math.sin(br) * radius, -math.cos(br) * radius);

    return Tooltip(
      message: 'Камера: тяните пальцем. Долгое нажатие — сброс',
      child: GestureDetector(
        onPanUpdate: (d) {
          setState(() => _drag += d.delta);
          widget.onNudge(d.delta.dx, d.delta.dy);
        },
        onPanEnd: (_) => setState(() => _drag = Offset.zero),
        onPanCancel: () => setState(() => _drag = Offset.zero),
        onLongPress: widget.onReset,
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
    final r = size.shortestSide / 2;

    final glow = Paint()
      ..color = HubTheme.primary.withValues(alpha: pressed ? 0.28 : 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawCircle(c, r * 0.92, glow);

    final fill = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.92),
          const Color(0xFFE8E8EE).withValues(alpha: 0.88),
          HubTheme.primary.withValues(alpha: 0.18),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r * 0.88, fill);

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = HubTheme.primary.withValues(alpha: 0.55);
    canvas.drawCircle(c, r * 0.88, ring);

    // Горизонт
    final horizon = Paint()
      ..color = Colors.black.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(c.dx - r * 0.55, c.dy),
      Offset(c.dx + r * 0.55, c.dy),
      horizon,
    );

    final tip = c + indicator;
    final tipPaint = Paint()..color = HubTheme.primary;
    canvas.drawCircle(tip, 5.5, tipPaint);
    canvas.drawCircle(
      tip,
      5.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _OrbPainter old) =>
      old.indicator != indicator || old.pressed != pressed;
}
