import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Переход «аватар машины ↔ стрелка навигатора»: 0 — аватар, 1 — стрелка.
///
/// Кадры идут только во время перехода; в покое ничего не тикает.
class NavMarkerMorph extends ChangeNotifier {
  NavMarkerMorph({this.seconds = 0.38});

  final double seconds;

  double _t = 0;
  bool _arrow = false;
  int? _frameId;
  Duration _lastFrame = Duration.zero;
  bool _disposed = false;

  bool get arrowWanted => _arrow;
  bool get animating => _arrow ? _t < 1 : _t > 0;

  /// Сглаженная доля стрелки 0..1.
  double get value {
    final u = _t.clamp(0.0, 1.0);
    return u * u * (3 - 2 * u);
  }

  double get arrowOpacity => value;
  double get avatarOpacity => 1 - value;

  /// Стрелка «вырастает» из аватара: от 0.55 до полного размера.
  double get arrowScale => 0.55 + 0.45 * value;

  void setArrow(bool arrow, {bool animate = true}) {
    if (_disposed) return;
    if (!animate) {
      _arrow = arrow;
      _cancelFrame();
      final t = arrow ? 1.0 : 0.0;
      if (t != _t) {
        _t = t;
        notifyListeners();
      }
      return;
    }
    if (arrow == _arrow) return;
    _arrow = arrow;
    if (animating) _schedule(reset: true);
  }

  void _schedule({bool reset = false}) {
    if (_frameId != null) return;
    if (reset) _lastFrame = Duration.zero;
    _frameId = SchedulerBinding.instance.scheduleFrameCallback((ts) {
      _frameId = null;
      if (_disposed) return;
      final dt = _lastFrame == Duration.zero
          ? 0.016
          : (ts - _lastFrame).inMicroseconds / 1e6;
      _lastFrame = ts;
      advance(dt);
      if (animating) _schedule();
    });
  }

  /// Шаг перехода; вынесен для тестов без SchedulerBinding.
  @visibleForTesting
  void advance(double dt) {
    final step = (dt.clamp(0.0, 0.1)) / (seconds <= 0 ? 0.001 : seconds);
    final next = (_arrow ? _t + step : _t - step).clamp(0.0, 1.0);
    if (next == _t) return;
    _t = next;
    notifyListeners();
  }

  void _cancelFrame() {
    final id = _frameId;
    if (id != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
      _frameId = null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelFrame();
    super.dispose();
  }
}
