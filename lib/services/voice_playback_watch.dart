import 'dart:async';

/// Сторож зависшей озвучки. Новый звук сдвигает срок, живой ответ не обрывается.
class VoicePlaybackWatch {
  VoicePlaybackWatch({this.limit = const Duration(minutes: 3)});

  final Duration limit;
  Timer? _timer;

  void arm(void Function() onStuck) {
    _timer?.cancel();
    _timer = Timer(limit, onStuck);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}
