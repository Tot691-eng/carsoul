import 'package:flutter/material.dart';

import '../widgets/music_source_sheet.dart';
import 'music_artist_corrector.dart';
import 'music_player_ui.dart';
import 'music_voice_query.dart';
import 'now_playing_media_service.dart';

/// Общие действия голоса по музыке (хаб + карта) без второго плеера.
class MusicVoiceActions {
  MusicVoiceActions._();

  static Future<String> applyPreferredHint({
    required String carName,
    required MusicPreferredHint hint,
    required BuildContext context,
  }) async {
    final media = NowPlayingMediaService.instance;
    switch (hint) {
      case MusicPreferredHint.ask:
        if (context.mounted) {
          await showMusicSourceSheet(
            context,
            speakHint: '$carName: какой сервис использовать?',
          );
        }
        return '$carName: выбери Яндекс или VK — запомню.';
      case MusicPreferredHint.clear:
        await media.clearPreferredSource();
        return '$carName: сбросила музыкальный сервис. В следующий раз спрошу.';
      case MusicPreferredHint.yandex:
        final ok = await media.setPreferredSourceId('yandex');
        return ok
            ? '$carName: дальше включаю через Яндекс Музыку.'
            : '$carName: Яндекс Музыка не установлена. Попробуем VK?';
      case MusicPreferredHint.vk:
        final ok = await media.setPreferredSourceId('vk');
        return ok
            ? '$carName: дальше включаю через VK Музыку.'
            : '$carName: VK Музыка не установлена. Попробуем Яндекс?';
    }
  }

  /// Запуск с query: preferred → playFromSearch; иначе sheet + query.
  static Future<String> playQuery({
    required String carName,
    required MusicVoiceQuery query,
    required BuildContext context,
  }) async {
    // Ещё раз правим имя: STT мог отдать «лакримоза» / «металлика».
    final fix = MusicArtistCorrector.applyToQuery(
      query: query.query,
      artist: query.artist,
      track: query.track,
    );
    query = MusicVoiceQuery(
      kind: query.kind,
      query: fix.query,
      artist: fix.artist ?? query.artist,
      track: query.track,
      album: query.album,
    );

    if (query.kind == MusicQueryKind.artist ||
        query.kind == MusicQueryKind.generic ||
        query.kind == MusicQueryKind.track) {
      final probe = (query.artist ?? query.query).trim();
      if (MusicArtistCorrector.needsEnglishRepeat(probe)) {
        return '$carName: не расслышала исполнителя. '
            'Повтори имя ещё раз — лучше по-английски, например Metallica.';
      }
    }

    final media = NowPlayingMediaService.instance;
    await media.start();
    media.rememberVoiceQuery(query.query, focus: query.mediaFocus);

    final sources = await media.curatedMusicSources();
    final anyInstalled = sources.any((s) => s.installed);
    if (!anyInstalled) {
      return '$carName: не вижу Яндекс Музыку или VK на телефоне.';
    }

    final hasPref = await media.hasPreferredSourceStored();
    if (!hasPref) {
      if (!context.mounted) {
        return '$carName: выбери сервис для «${query.query}».';
      }
      final opened = await showMusicSourceSheet(
        context,
        speakHint: '$carName: через какой сервис включить «${query.query}»?',
        pendingQuery: query.query,
        pendingFocus: query.mediaFocus,
      );
      if (opened) {
        return _speechForLaunch(
          carName: carName,
          query: query,
          mode: 'deeplink',
        );
      }
      return '$carName: скажи «через Яндекс» или «через VK», либо выбери в меню.';
    }

    final preferred = await media.resolvePreferredMusicApp();
    if (preferred == null) {
      if (context.mounted) {
        await showMusicSourceSheet(
          context,
          speakHint: '$carName: куда включить «${query.query}»?',
          pendingQuery: query.query,
          pendingFocus: query.mediaFocus,
        );
      }
      return '$carName: сохранённый сервис недоступен. Выбери другой.';
    }

    final result = await media.playFromSearch(
      packageName: preferred.packageName,
      query: query.query,
      focus: query.mediaFocus,
    );
    MusicPlayerUi.instance.open();
    if (!result.ok) {
      return '$carName: не удалось открыть ${preferred.label}. '
          'Скажи «смени музыкальный сервис».';
    }
    return _speechForLaunch(
      carName: carName,
      query: query,
      mode: result.mode,
      appLabel: preferred.label,
    );
  }

  /// «Включи музыку» без исполнителя: preferred launch или sheet.
  static Future<String> openMusic({
    required String carName,
    required BuildContext context,
  }) async {
    final media = NowPlayingMediaService.instance;
    await media.start();
    final hasPref = await media.hasPreferredSourceStored();
    if (hasPref) {
      final preferred = await media.resolvePreferredMusicApp();
      if (preferred != null) {
        final ok = await media.launchApp(preferred.packageName);
        MusicPlayerUi.instance.open();
        return ok
            ? '$carName: открываю ${preferred.label}.'
            : '$carName: не удалось открыть ${preferred.label}. '
                'Скажи «смени музыкальный сервис».';
      }
    }
    if (context.mounted) {
      await showMusicSourceSheet(
        context,
        speakHint: '$carName: что включить?',
      );
    }
    return '$carName: выбери источник музыки.';
  }

  static String _speechForLaunch({
    required String carName,
    required MusicVoiceQuery query,
    required String mode,
    String? appLabel,
  }) {
    final label = appLabel == null ? '' : ' в $appLabel';
    final what = switch (query.kind) {
      MusicQueryKind.album => 'альбом «${query.query}»',
      MusicQueryKind.track =>
        query.artist != null && query.track != null
            ? '«${query.track}» — ${query.artist}'
            : '«${query.query}»',
      MusicQueryKind.playlist => 'плейлист «${query.query}»',
      MusicQueryKind.genre || MusicQueryKind.mood => query.query,
      MusicQueryKind.artist || MusicQueryKind.generic => query.query,
    };
    if (mode == 'session' || mode == 'intent') {
      return '$carName: $what — запускаю$label.';
    }
    if (mode == 'deeplink') {
      return '$carName: открыла поиск «${query.query}»$label. '
          'Если трек не пошёл сам — выбери его в приложении.';
    }
    if (mode == 'launch') {
      return '$carName: открыла музыкальное приложение$label. '
          'Автопоиск для этого сервиса недоступен — найди «${query.query}» там.';
    }
    return '$carName: не получилось запустить «${query.query}».';
  }
}
