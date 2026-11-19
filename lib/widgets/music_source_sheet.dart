import 'dart:async';

import 'package:flutter/material.dart';

import '../services/music_player_ui.dart';
import '../services/now_playing_media_service.dart';
import '../ui/hub_theme.dart';

/// Общий sheet выбора источника музыки (карта и главная).
/// [pendingQuery] — после выбора сразу playFromSearch / deeplink.
Future<bool> showMusicSourceSheet(
  BuildContext context, {
  String? speakHint,
  String? pendingQuery,
  String? pendingFocus,
}) async {
  final media = NowPlayingMediaService.instance;
  final access = await media.isNotificationAccessGranted();
  if (!context.mounted) return false;
  if (!access) {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final muted = HubTheme.mutedTextOf(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Музыка на телефоне',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Нужен доступ к уведомлениям, чтобы видеть, что играет на телефоне.',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  '1. Карточка CarSoul → разрешить ограниченный доступ.\n'
                  '2. Доступ к уведомлениям → включи CarSoul.',
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        color: muted,
                        height: 1.35,
                      ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    unawaited(media.openAppDetailsSettings());
                  },
                  child: const Text('1. Карточка приложения'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    unawaited(media.openNotificationAccessSettings());
                  },
                  child: const Text('2. Доступ к уведомлениям'),
                ),
              ],
            ),
          ),
        );
      },
    );
    return false;
  }

  await media.refresh();
  final sources = await media.curatedMusicSources();
  if (!context.mounted) return false;
  final anyInstalled = sources.any((s) => s.installed);
  if (!anyInstalled) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Музыкальные приложения на телефоне не найдены'),
      ),
    );
    return false;
  }

  var launched = false;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final muted = HubTheme.mutedTextOf(ctx);
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text(
                speakHint?.trim().isNotEmpty == true
                    ? speakHint!.trim()
                    : 'Что включить?',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            for (final src in sources)
              ListTile(
                enabled: src.installed && src.packageName.isNotEmpty,
                leading: Icon(
                  src.id == 'yandex'
                      ? Icons.music_note_rounded
                      : src.id == 'vk'
                          ? Icons.library_music_rounded
                          : Icons.phone_android_rounded,
                ),
                title: Text(src.label),
                subtitle: Text(
                  src.installed
                      ? (src.subtitle ?? 'Установлено')
                      : 'Не установлено',
                  style: TextStyle(color: muted),
                ),
                onTap: !src.installed || src.packageName.isEmpty
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        launched = true;
                        unawaited(
                          media.rememberPreferredSource(src.packageName),
                        );
                        final q = pendingQuery?.trim() ?? '';
                        if (q.isNotEmpty) {
                          media.rememberVoiceQuery(q, focus: pendingFocus);
                          unawaited(
                            media.playFromSearch(
                              packageName: src.packageName,
                              query: q,
                              focus: pendingFocus,
                            ),
                          );
                        } else {
                          unawaited(media.launchApp(src.packageName));
                        }
                        MusicPlayerUi.instance.open();
                      },
              ),
          ],
        ),
      );
    },
  );
  return launched;
}
