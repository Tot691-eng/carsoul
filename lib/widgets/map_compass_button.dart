import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Компас карты (Flutter-слой): не под баннерами; тап — север вверх.
class MapCompassButton extends StatefulWidget {
  const MapCompassButton({
    super.key,
    required this.bearingOf,
    required this.onResetNorth,
    this.visible = true,
  });

  final double Function() bearingOf;
  final VoidCallback onResetNorth;
  final bool visible;

  @override
  State<MapCompassButton> createState() => _MapCompassButtonState();
}

class _MapCompassButtonState extends State<MapCompassButton> {
  Timer? _tick;
  double _bearing = 0;

  @override
  void initState() {
    super.initState();
    _bearing = _norm(widget.bearingOf());
    if (widget.visible) _startTick();
  }

  void _startTick() {
    _tick?.cancel();
    // 200 мс достаточно для компаса; 80 мс зря будит CPU на 3D-карте.
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || !widget.visible) return;
      final next = _norm(widget.bearingOf());
      if ((next - _bearing).abs() < 0.35) return;
      setState(() => _bearing = next);
    });
  }

  @override
  void didUpdateWidget(covariant MapCompassButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.visible) {
      _tick?.cancel();
      _tick = null;
      return;
    }
    if (_tick == null) _startTick();
    final next = _norm(widget.bearingOf());
    if ((next - _bearing).abs() >= 0.35) {
      _bearing = next;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static double _norm(double deg) {
    var d = deg % 360;
    if (d < 0) d += 360;
    return d;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final rot = -_bearing * math.pi / 180.0;
    return Material(
      color: HubTheme.panelOf(context).withValues(alpha: 0.94),
      elevation: 2,
      shadowColor: Colors.black26,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: widget.onResetNorth,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Transform.rotate(
            angle: rot,
            child: const CustomPaint(painter: _CompassPainter()),
          ),
        ),
      ),
    );
  }
}

class _CompassPainter extends CustomPainter {
  const _CompassPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2 - 4;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = HubTheme.primary.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = HubTheme.primary.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    final north = Path()
      ..moveTo(c.dx, c.dy - r * 0.72)
      ..lineTo(c.dx + 5, c.dy + 2)
      ..lineTo(c.dx, c.dy - 4)
      ..lineTo(c.dx - 5, c.dy + 2)
      ..close();
    canvas.drawPath(north, Paint()..color = const Color(0xFFC62828));
    final south = Path()
      ..moveTo(c.dx, c.dy + r * 0.72)
      ..lineTo(c.dx + 5, c.dy - 2)
      ..lineTo(c.dx, c.dy + 4)
      ..lineTo(c.dx - 5, c.dy - 2)
      ..close();
    canvas.drawPath(south, Paint()..color = const Color(0xFFEEEEEE));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
