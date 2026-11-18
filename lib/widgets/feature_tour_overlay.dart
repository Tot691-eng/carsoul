import 'dart:ui';

import 'package:flutter/material.dart';

import '../models/feature_tour_step.dart';

/// Затемнение с «прожектором» и карточкой подсказки.
class FeatureTourOverlay extends StatelessWidget {
  const FeatureTourOverlay({
    super.key,
    required this.step,
    required this.stepIndex,
    required this.totalSteps,
    required this.targetRect,
    required this.onNext,
    required this.onSkip,
  });

  final FeatureTourStep step;
  final int stepIndex;
  final int totalSteps;
  final Rect? targetRect;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  static const double _holePadding = 10;

  RRect? get _holeRRect {
    if (targetRect == null || step.target == FeatureTourTarget.none) {
      return null;
    }
    final rect = targetRect!.inflate(_holePadding);
    return RRect.fromRectAndRadius(rect, const Radius.circular(14));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hole = _holeRRect;
    final card = _TourCard(
      step: step,
      stepIndex: stepIndex,
      totalSteps: totalSteps,
      onNext: onNext,
      onSkip: onSkip,
    );

    return Material(
      color: Colors.transparent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipPath(
            clipper: _SpotlightClipper(hole: hole),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: Container(
                color: Colors.black.withValues(alpha: 0.42),
              ),
            ),
          ),
          if (hole != null)
            CustomPaint(
              painter: _SpotlightBorderPainter(hole: hole, color: cs.primary),
            ),
          if (hole == null)
            Positioned(
              left: 24,
              right: 24,
              top: MediaQuery.paddingOf(context).top + 72,
              child: card,
            )
          else
            _PositionedCard(hole: hole, child: card),
        ],
      ),
    );
  }
}

class _PositionedCard extends StatelessWidget {
  const _PositionedCard({required this.hole, required this.child});

  final RRect hole;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final safeTop = media.padding.top;
    final safeBottom = media.padding.bottom;
    const margin = 16.0;
    const maxCardWidth = 360.0;
    final cardWidth = (size.width - margin * 2).clamp(0.0, maxCardWidth);
    final left = ((size.width - cardWidth) / 2).clamp(margin, size.width - cardWidth - margin);

    final holeCenterY = hole.center.dy;
    final holeBottom = hole.bottom;

    double? top;
    double? bottom;

    if (holeCenterY > size.height * 0.58) {
      // Подсветка внизу (нижнее меню) — карточка в верхней части, но ниже статус-бара.
      top = safeTop + 28;
    } else if (holeCenterY < size.height * 0.22) {
      // Подсветка вверху (шапка) — карточка под выделенным элементом.
      top = (holeBottom + 14).clamp(safeTop + 16, size.height * 0.55);
    } else if (holeBottom + 160 < size.height - safeBottom - margin) {
      top = holeBottom + 14;
    } else {
      bottom = margin + safeBottom;
    }

    return Positioned(
      left: left,
      top: top,
      bottom: bottom,
      width: cardWidth,
      child: child,
    );
  }
}

class _TourCard extends StatelessWidget {
  const _TourCard({
    required this.step,
    required this.stepIndex,
    required this.totalSteps,
    required this.onNext,
    required this.onSkip,
  });

  final FeatureTourStep step;
  final int stepIndex;
  final int totalSteps;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      color: isDark ? cs.surfaceContainerHigh : cs.surface,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    step.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                Text(
                  '${stepIndex + 1}/$totalSteps',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              step.description,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.35,
                  ),
            ),
            if (step.highlight != null && step.highlight!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  step.highlight!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                TextButton(
                  onPressed: onSkip,
                  child: const Text('Пропустить'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: onNext,
                  child: Text(step.isLast ? 'Начать' : 'Далее'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotlightClipper extends CustomClipper<Path> {
  _SpotlightClipper({required this.hole});

  final RRect? hole;

  @override
  Path getClip(Size size) {
    final path = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    if (hole != null) {
      path.addRRect(hole!);
      path.fillType = PathFillType.evenOdd;
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _SpotlightClipper oldClipper) =>
      oldClipper.hole != hole;
}

class _SpotlightBorderPainter extends CustomPainter {
  _SpotlightBorderPainter({required this.hole, required this.color});

  final RRect hole;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      hole,
      Paint()
        ..color = color.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightBorderPainter oldDelegate) =>
      oldDelegate.hole != hole || oldDelegate.color != color;
}

/// Вычисление прямоугольника подсветки для шага обучения.
Rect? resolveFeatureTourTargetRect({
  required BuildContext context,
  required FeatureTourTarget target,
  GlobalKey? chatInputKey,
  GlobalKey? settingsKey,
  GlobalKey? hubChatKey,
  GlobalKey? hubCarKey,
  GlobalKey? hubWaveKey,
  GlobalKey? hubComposerKey,
  GlobalKey? hubPlusKey,
  GlobalKey? hubDockKey,
  GlobalKey? hubMapKey,
  GlobalKey? hubServiceKey,
  GlobalKey? hubHistoryKey,
  GlobalKey? hubEconomyKey,
}) {
  Rect? fromKey(GlobalKey? key) {
    final ctx = key?.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final offset = box.localToGlobal(Offset.zero);
    return offset & box.size;
  }

  switch (target) {
    case FeatureTourTarget.none:
      return null;
    case FeatureTourTarget.chatInput:
      return fromKey(chatInputKey);
    case FeatureTourTarget.appBarSettings:
      return fromKey(settingsKey);
    case FeatureTourTarget.hubChat:
      return fromKey(hubChatKey);
    case FeatureTourTarget.hubCar:
      return fromKey(hubCarKey);
    case FeatureTourTarget.hubWave:
      return fromKey(hubWaveKey);
    case FeatureTourTarget.hubComposer:
      return fromKey(hubComposerKey);
    case FeatureTourTarget.hubPlus:
      return fromKey(hubPlusKey);
    case FeatureTourTarget.hubDock:
      return fromKey(hubDockKey);
    case FeatureTourTarget.hubMap:
      return fromKey(hubMapKey);
    case FeatureTourTarget.hubService:
      return fromKey(hubServiceKey);
    case FeatureTourTarget.hubHistory:
      return fromKey(hubHistoryKey);
    case FeatureTourTarget.hubEconomy:
      return fromKey(hubEconomyKey);
  }
}
