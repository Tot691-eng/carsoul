import 'package:flutter/material.dart';

import '../services/now_playing_media_service.dart';
import '../ui/hub_theme.dart';

/// Компактный блок музыки внутри панели маршрута (без отдельного экрана).
class MapMusicMiniPlayer extends StatelessWidget {
  const MapMusicMiniPlayer({
    super.key,
    required this.snapshot,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrev,
  });

  final NowPlayingSnapshot snapshot;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrev;

  @override
  Widget build(BuildContext context) {
    if (!snapshot.showPlayer) return const SizedBox.shrink();
    final title = (snapshot.title ?? '').trim();
    final artist = (snapshot.artist ?? '').trim();
    final dur = snapshot.durationMs;
    final pos = snapshot.positionMs ?? 0;
    final progress = (dur != null && dur > 0)
        ? (pos / dur).clamp(0.0, 1.0)
        : null;

    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.music_note_rounded,
                  size: 18,
                  color: HubTheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? 'Сейчас играет' : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                              color: HubTheme.textOf(context),
                            ),
                      ),
                      if (artist.isNotEmpty)
                        Text(
                          artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: HubTheme.mutedTextOf(context),
                                fontSize: 12,
                              ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Предыдущий',
                  onPressed: onPrev,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: Icon(
                    Icons.skip_previous_rounded,
                    color: HubTheme.textOf(context),
                  ),
                ),
                IconButton(
                  tooltip: snapshot.playing ? 'Пауза' : 'Играть',
                  onPressed: onPlayPause,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: Icon(
                    snapshot.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: HubTheme.primary,
                  ),
                ),
                IconButton(
                  tooltip: 'Следующий',
                  onPressed: onNext,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: Icon(
                    Icons.skip_next_rounded,
                    color: HubTheme.textOf(context),
                  ),
                ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  color: HubTheme.primary,
                  backgroundColor: HubTheme.subtleFillOf(context),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    _fmt(pos),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 11,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    _fmt(dur!),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 11,
                        ),
                  ),
                ],
              ),
            ],
            // Запас снизу — строка времени не уходит под композер / край карточки.
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  static String _fmt(int ms) {
    final total = (ms / 1000).floor().clamp(0, 360000);
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
