import 'dart:async';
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
    // Индикатор: tilt 0→1 → ближе к центру сверху; bearing крутит.
    final tiltNorm = (widget.tiltDeg / 85.0).clamp(0.0, 1.0);
    final br = widget.bearingDeg * math.pi / 180.0;
    final radius = size * 0.28 * (0.35 + 0.65 * tiltNorm);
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
    final r = size.shortestSide / 2;
    final glow = Paint()
      ..color = HubTheme.primary.withValues(alpha: pressed ? 0.28 : 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawCircle(c, r * 0.92, glow);

    final fill = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.92),
          HubTheme.primary.withValues(alpha: 0.18),
          HubTheme.primary.withValues(alpha: 0.42),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r * 0.86, fill);

    final ring = Paint()
      ..color = HubTheme.primary.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawCircle(c, r * 0.86, ring);

    final tip = c + indicator;
    canvas.drawCircle(
      tip,
      5.5,
      Paint()..color = HubTheme.primary,
    );
    canvas.drawCircle(
      tip,
      5.5,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _OrbPainter oldDelegate) =>
      oldDelegate.indicator != indicator || oldDelegate.pressed != pressed;
}
