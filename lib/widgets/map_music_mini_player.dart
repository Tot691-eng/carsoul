import 'package:flutter/material.dart';

import '../services/now_playing_media_service.dart';
import '../ui/hub_theme.dart';

/// Компактный блок музыки внутри панели маршрута (без отдельного экрана).
class MapMusicMiniPlayer extends StatefulWidget {
  const MapMusicMiniPlayer({
    super.key,
    required this.snapshot,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrev,
    this.onSeek,
  });

  final NowPlayingSnapshot snapshot;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  /// Перемотка по таймлайну (positionMs). Null — ползунок только отображает прогресс.
  final ValueChanged<int>? onSeek;

  @override
  State<MapMusicMiniPlayer> createState() => _MapMusicMiniPlayerState();
}

class _MapMusicMiniPlayerState extends State<MapMusicMiniPlayer> {
  double? _scrubProgress;
  bool _scrubbing = false;

  @override
  void didUpdateWidget(covariant MapMusicMiniPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_scrubbing) _scrubProgress = null;
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    if (!snapshot.showPlayer) return const SizedBox.shrink();
    final title = (snapshot.title ?? '').trim();
    final artist = (snapshot.artist ?? '').trim();
    final dur = snapshot.durationMs;
    final pos = snapshot.positionMs ?? 0;
    final liveProgress = (dur != null && dur > 0)
        ? (pos / dur).clamp(0.0, 1.0)
        : null;
    final progress = _scrubbing ? (_scrubProgress ?? liveProgress) : liveProgress;
    final canSeek = widget.onSeek != null && dur != null && dur > 0;
    final displayPos = progress != null && dur != null
        ? (progress * dur).round()
        : pos;

    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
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
                  onPressed: widget.onPrev,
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
                  onPressed: widget.onPlayPause,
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
                  onPressed: widget.onNext,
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
            if (progress != null && dur != null) ...[
              const SizedBox(height: 2),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                  activeTrackColor: HubTheme.primary,
                  inactiveTrackColor: HubTheme.subtleFillOf(context),
                  thumbColor: HubTheme.primary,
                  overlayColor: HubTheme.primary.withValues(alpha: 0.12),
                ),
                child: SizedBox(
                  height: 22,
                  child: Slider(
                    value: progress.clamp(0.0, 1.0),
                    onChangeStart: canSeek
                        ? (v) {
                            setState(() {
                              _scrubbing = true;
                              _scrubProgress = v;
                            });
                          }
                        : null,
                    onChanged: canSeek
                        ? (v) {
                            setState(() => _scrubProgress = v);
                          }
                        : null,
                    onChangeEnd: canSeek
                        ? (v) {
                            final ms = (v.clamp(0.0, 1.0) * dur).round();
                            setState(() {
                              _scrubbing = false;
                              _scrubProgress = null;
                            });
                            widget.onSeek?.call(ms);
                          }
                        : null,
                  ),
                ),
              ),
              Row(
                children: [
                  Text(
                    _fmt(displayPos),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 11,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    _fmt(dur),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 11,
                        ),
                  ),
                ],
              ),
            ],
            // Небольшой запас снизу — время не уходит под композер / край карточки.
            const SizedBox(height: 4),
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
