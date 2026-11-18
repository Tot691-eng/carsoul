import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Круглая кнопка как голосовой вызов на главной: белый фон, тонкий красный контур.
class OutlineCircleButton extends StatelessWidget {
  const OutlineCircleButton({
    super.key,
    required this.size,
    required this.onTap,
    required this.child,
    this.active = false,
    this.tooltip,
    this.onLongPress,
  });

  final double size;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;
  final bool active;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      width: size,
      height: size,
      child: Material(
        color: Colors.white,
        elevation: 0,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Ink(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? const Color(0xFFFFF4F4) : Colors.white,
              border: Border.all(
                color: HubTheme.primary,
                width: active ? 2.15 : 1.35,
              ),
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
    final tip = tooltip;
    if (tip != null && tip.isNotEmpty) {
      return Tooltip(message: tip, child: button);
    }
    return button;
  }
}

/// Голосовой вызов: тонкая звуковая волна в круглом контуре.
class OutlineVoiceButton extends StatelessWidget {
  const OutlineVoiceButton({
    super.key,
    required this.size,
    required this.onTap,
    this.onLongPress,
    this.active = false,
    this.tooltip,
  });

  final double size;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool active;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return OutlineCircleButton(
      size: size,
      onTap: onTap,
      onLongPress: onLongPress,
      active: active,
      tooltip: tooltip,
      child: const OutlineVoiceWave(),
    );
  }
}

class OutlineVoiceWave extends StatelessWidget {
  const OutlineVoiceWave({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(22, 16),
      painter: _VoiceWavePainter(),
    );
  }
}

class _VoiceWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = HubTheme.primary
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round;
    const heights = <double>[0.28, 0.52, 0.78, 1.0, 0.62, 0.88, 0.46, 0.24];
    const inset = 0.8;
    final step = (size.width - inset * 2) / (heights.length - 1);
    final midY = size.height / 2;
    for (var i = 0; i < heights.length; i++) {
      final barH = size.height * heights[i];
      final x = inset + i * step;
      canvas.drawLine(
        Offset(x, midY - barH / 2),
        Offset(x, midY + barH / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
