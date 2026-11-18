import 'dart:async';

import 'package:flutter/foundation.dart';

/// Состояние звуковой волны. Амплитуда приходит от микрофона и от TTS.
enum CarVoiceWavePhase { idle, listening, thinking, speaking, error }

class CarVoiceWave extends ChangeNotifier {
  CarVoiceWave._();
  static final CarVoiceWave instance = CarVoiceWave._();

  CarVoiceWavePhase phase = CarVoiceWavePhase.idle;

  /// 0 — тишина, 1 — максимум волны.
  double level = 0.15;

  Timer? _decay;
  DateTime? _lastLevelNotify;

  static const _levelNotifyMinGap = Duration(milliseconds: 160);

  void listening({bool force = false}) {
    if (!force && phase == CarVoiceWavePhase.speaking) return;
    _decay?.cancel();
    _set(CarVoiceWavePhase.listening, force ? 0.32 : level);
  }

  /// Уровень микрофона speech_to_text (обычно около −2…10).
  void listeningLevel(double raw) {
    if (phase == CarVoiceWavePhase.speaking ||
        phase == CarVoiceWavePhase.thinking) {
      return;
    }
    final norm = ((raw + 2) / 12).clamp(0.0, 1.0);
    final next = 0.2 + norm * 0.8;
    final now = DateTime.now();
    if (_lastLevelNotify != null &&
        now.difference(_lastLevelNotify!) < _levelNotifyMinGap &&
        (next - level).abs() < 0.06) {
      return;
    }
    _lastLevelNotify = now;
    _set(CarVoiceWavePhase.listening, next);
  }

  void thinking() {
    if (phase == CarVoiceWavePhase.speaking) return;
    _set(CarVoiceWavePhase.thinking, 0.35);
  }

  void speaking() {
    _decay?.cancel();
    _set(CarVoiceWavePhase.speaking, 0.58);
    _decay = Timer.periodic(const Duration(milliseconds: 220), (_) {
      if (phase != CarVoiceWavePhase.speaking) {
        _decay?.cancel();
        return;
      }
      level = (level * 0.90 + 0.05).clamp(0.38, 0.88);
      notifyListeners();
    });
  }

  /// Граница слова из TTS: мягкий подъём без резких пиков.
  /// Не возвращает эквалайзер, если фраза уже закончилась.
  void onSpokenWord(String word) {
    if (phase != CarVoiceWavePhase.speaking) return;
    final weight = (word.trim().length / 14).clamp(0.2, 0.85);
    final next = (level * 0.55 + (0.42 + weight * 0.42) * 0.45).clamp(0.40, 0.88);
    _set(CarVoiceWavePhase.speaking, next);
  }

  void error() {
    _decay?.cancel();
    _set(CarVoiceWavePhase.error, 0.12);
  }

  void idle() {
    _decay?.cancel();
    _set(CarVoiceWavePhase.idle, 0.18);
  }

  void idleIfThinking() {
    if (phase == CarVoiceWavePhase.thinking) idle();
  }

  void _set(CarVoiceWavePhase next, double nextLevel) {
    phase = next;
    level = nextLevel.clamp(0.0, 1.0);
    notifyListeners();
  }
}
