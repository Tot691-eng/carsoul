import 'package:flutter/material.dart';

import '../models/feature_tour_step.dart';
import '../ui/hub_theme.dart';

/// Карточка шага тура (slim: без spotlight-дыры).
class FeatureTourOverlay extends StatelessWidget {
  const FeatureTourOverlay({
    super.key,
    required this.step,
    required this.index,
    required this.total,
    required this.onNext,
    required this.onSkip,
  });

  final FeatureTourStep step;
  final int index;
  final int total;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black54,
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            decoration: BoxDecoration(
              color: HubTheme.panelOf(context),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${index + 1}/$total · ${step.title}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: HubTheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(step.description, style: const TextStyle(height: 1.35)),
                if ((step.highlight ?? '').isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    step.highlight!,
                    style: TextStyle(
                      color: HubTheme.mutedTextOf(context),
                      fontStyle: FontStyle.italic,
                      height: 1.3,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    TextButton(onPressed: onSkip, child: const Text('Пропустить')),
                    const Spacer(),
                    FilledButton(
                      onPressed: onNext,
                      child: Text(step.isLast ? 'Готово' : 'Далее'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
