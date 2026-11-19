import 'dart:async';

import 'package:flutter/foundation.dart';

import 'now_playing_media_service.dart';

/// Общая видимость мини-плеера на карте и на главной.
/// Закрытие с крестика / иконки на карте гасит UI везде и ставит на паузу.
class MusicPlayerUi extends ChangeNotifier {
  MusicPlayerUi._();
  static final MusicPlayerUi instance = MusicPlayerUi._();

  bool _visible = false;

  bool get visible => _visible;

  void open() {
    if (_visible) return;
    _visible = true;
    notifyListeners();
  }

  /// Скрыть плеер; [pause] — остановить воспроизведение MediaSession.
  Future<void> close({bool pause = true}) async {
    final was = _visible;
    _visible = false;
    if (was) notifyListeners();
    if (pause) {
      final snap = NowPlayingMediaService.instance.snapshot;
      if (snap.playing) {
        await NowPlayingMediaService.instance.pause();
      }
    }
  }

  void toggleFromMapFab() {
    if (_visible) {
      unawaited(close(pause: true));
    } else {
      open();
    }
  }
}
