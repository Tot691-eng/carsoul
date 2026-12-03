import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

enum CarVoiceWavePhase { idle, listening, thinking, speaking, error }

class CarVoiceWave {
  CarVoiceWave._();
  static final CarVoiceWave instance = CarVoiceWave._();
  CarVoiceWavePhase phase = CarVoiceWavePhase.idle;
  double level = 0.18;
  final listeners = <VoidCallback>[];
  void addListener(VoidCallback l) => listeners.add(l);
  void removeListener(VoidCallback l) => listeners.remove(l);
  void notify() { for (final l in List.of(listeners)) { l(); } }
  void idle() { phase = CarVoiceWavePhase.idle; level = 0.18; notify(); }
  void listening({bool force = false}) {
    phase = CarVoiceWavePhase.listening;
    if (force) level = 0.32;
    notify();
  }
  void speaking() { phase = CarVoiceWavePhase.speaking; level = 0.58; notify(); }
  void thinking() { phase = CarVoiceWavePhase.thinking; level = 0.35; notify(); }
}

class HubVoiceWave extends StatefulWidget {
  const HubVoiceWave({
    super.key,
    required this.onTap,
    this.voiceDialogueActive = false,
    this.moodKey = 'calm',
  });

  final VoidCallback onTap;
  final bool voiceDialogueActive;
  final String moodKey;

  @override
  State<HubVoiceWave> createState() => _HubVoiceWaveState();
}

class _HubVoiceWaveState extends State<HubVoiceWave>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration? _lastElapsed;
  /// Непрерывная фаза в оборотах (без % 1.0 — нецелые множители в волне не рвут цикл).
  double _phaseTurns = 0;
  double _smoothLevel = 0.22;

  @override
  void initState() {
    super.initState();
    CarVoiceWave.instance.addListener(_onVoice);
    _ticker = createTicker(_onFrame)..start();
  }

  void _onFrame(Duration elapsed) {
    if (!mounted) return;
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    final dt = prev == null
        ? 0.016
        : (elapsed - prev).inMicroseconds / 1000000.0;
    final clampedDt = dt.clamp(0.0, 0.05);

    final voice = CarVoiceWave.instance;
    // Оборотов в секунду — плавное движение без рывков.
    var turnsPerSec = switch (voice.phase) {
      CarVoiceWavePhase.speaking => 0.72,
      CarVoiceWavePhase.listening => 0.58,
      CarVoiceWavePhase.thinking => 0.45,
      CarVoiceWavePhase.error => 0.22,
      CarVoiceWavePhase.idle => 0.28,
    };
    if (widget.moodKey != 'calm' &&
        widget.moodKey != 'neutral' &&
        voice.phase == CarVoiceWavePhase.idle) {
      turnsPerSec *= 1.18;
    }
    _phaseTurns += clampedDt * turnsPerSec;

    final target = voice.level;
    final lerp = (clampedDt * 8.5).clamp(0.05, 0.28);
    _smoothLevel += (target - _smoothLevel) * lerp;
    setState(() {});
  }

  void _onVoice() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    CarVoiceWave.instance.removeListener(_onVoice);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final voice = CarVoiceWave.instance;
    final label = widget.voiceDialogueActive
        ? 'Голосовой вызов включён. Нажмите, чтобы выключить'
        : 'Голосовой вызов. Нажмите, чтобы начать';
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (widget.voiceDialogueActive) {
            HapticFeedback.mediumImpact();
          }
          widget.onTap();
        },
        child: SizedBox(
          height: 64,
          width: double.infinity,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _WavePainter(
                t: _phaseTurns,
                level: _smoothLevel,
                phase: voice.phase,
                moodKey: widget.moodKey,
                voiceDialogueActive: widget.voiceDialogueActive,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.t,
    required this.level,
    required this.phase,
    required this.moodKey,
    this.voiceDialogueActive = false,
  });

  final double t;
  final double level;
  final CarVoiceWavePhase phase;
  final String moodKey;
  final bool voiceDialogueActive;

  CarVoiceWavePhase get _drawPhase {
    if (voiceDialogueActive && phase == CarVoiceWavePhase.idle) {
      return CarVoiceWavePhase.listening;
    }
    return phase;
  }

  static const _redBright = Color(0xFFE31B23);
  static const _redDeep = Color(0xFFB10810);
  static const _redSoft = Color(0xFFFF6B6B);
  static const _smoke = Color(0xFF8C7E80);

  @override
  void paint(Canvas canvas, Size size) {
    switch (_drawPhase) {
      case CarVoiceWavePhase.speaking:
        _paintSpeakingBars(canvas, size);
      case CarVoiceWavePhase.listening:
        _paintListeningWave(canvas, size);
      case CarVoiceWavePhase.thinking:
        _paintRibbonWave(canvas, size, mode: _RibbonMode.thinking);
      case CarVoiceWavePhase.error:
        _paintRibbonWave(canvas, size, mode: _RibbonMode.error);
      case CarVoiceWavePhase.idle:
        final emotional = moodKey.isNotEmpty &&
            moodKey != 'calm' &&
            moodKey != 'neutral';
        _paintRibbonWave(
          canvas,
          size,
          mode: emotional ? _RibbonMode.mood : _RibbonMode.idle,
        );
    }
  }

  /// Речь автомобиля: плавные вертикальные капсулы (стиль голосового ИИ).
  void _paintSpeakingBars(Canvas canvas, Size size) {
    const count = 13;
    final midY = size.height / 2;
    final usableW = size.width * 0.68;
    final startX = (size.width - usableW) / 2;
    final step = usableW / (count - 1);
    final barW = (step * 0.42).clamp(3.6, 5.6);
    final omega = t * math.pi * 2;
    final energy = (0.48 + level * 0.52).clamp(0.42, 1.0);

    final glowPaint = Paint()
      ..color = _redBright.withValues(alpha: 0.14 * energy)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, midY),
        width: usableW * 0.58,
        height: size.height * 0.65 * energy,
      ),
      glowPaint,
    );

    for (var i = 0; i < count; i++) {
      final norm = (i / (count - 1)) * 2 - 1;
      final bell = math.exp(-norm * norm * 2.4);
      final w1 = math.sin(omega * 2.0 + i * 0.52);
      final w2 = math.sin(omega * 1.0 - i * 0.38);
      final wave = 0.66 + 0.22 * w1 + 0.12 * w2;
      final minH = barW * 1.35;
      final maxH = size.height * 0.78;
      final h = (maxH * bell * wave * energy).clamp(minH, maxH);
      final x = startX + i * step;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, midY), width: barW, height: h),
        Radius.circular(barW),
      );
      final alpha = (0.32 + 0.68 * bell).clamp(0.28, 1.0);
      final barPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _redSoft.withValues(alpha: alpha * 0.92),
            _redBright.withValues(alpha: alpha),
            _redDeep.withValues(alpha: alpha * 0.95),
          ],
        ).createShader(rect.outerRect);
      canvas.drawRRect(rect, barPaint);
    }
  }

  /// Речь пользователя: частая живая осциллограмма с полупрозрачными шлейфами.
  void _paintListeningWave(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final phaseShift = t * math.pi * 2 * 4;
    final amp = size.height * (0.16 + 0.30 * level);

    final glow = Paint()
      ..color = _redBright.withValues(alpha: 0.14)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.48, midY),
        width: size.width * 0.55,
        height: amp * 2.1,
      ),
      glow,
    );

    void drawOsc({
      required double freq,
      required double speed,
      required double scale,
      required double stroke,
      required double alpha,
      required bool fill,
    }) {
      const steps = 72;
      final path = Path();
      final fillPath = Path();
      for (var i = 0; i <= steps; i++) {
        final u = i / steps;
        final x = size.width * (0.08 + 0.84 * u);
        final centered = (u - 0.47) / 0.42;
        final env = math.exp(-centered * centered * 2.6);
        final carrier = math.sin(u * math.pi * 2 * freq + phaseShift * speed);
        final mod = 0.65 + 0.35 * math.cos(u * math.pi * 5 - phaseShift * 0.7);
        final y = midY - amp * scale * env * carrier * mod;
        if (i == 0) {
          path.moveTo(x, y);
          fillPath.moveTo(x, midY);
          fillPath.lineTo(x, y);
        } else {
          path.lineTo(x, y);
          fillPath.lineTo(x, y);
        }
      }
      fillPath.lineTo(size.width * 0.92, midY);
      fillPath.close();

      final bounds = Offset.zero & size;
      if (fill) {
        canvas.drawPath(
          fillPath,
          Paint()
            ..shader = LinearGradient(
              colors: [
                _redBright.withValues(alpha: 0),
                _redBright.withValues(alpha: alpha * 0.38),
                _smoke.withValues(alpha: alpha * 0.18),
                _smoke.withValues(alpha: 0),
              ],
              stops: const [0.08, 0.45, 0.75, 0.94],
            ).createShader(bounds),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [
              _redBright.withValues(alpha: 0),
              _redBright.withValues(alpha: alpha),
              _redDeep.withValues(alpha: alpha * 0.9),
              _smoke.withValues(alpha: alpha * 0.45),
              _smoke.withValues(alpha: 0),
            ],
            stops: const [0.06, 0.38, 0.56, 0.78, 0.94],
          ).createShader(bounds),
      );
    }

    drawOsc(
      freq: 6.5,
      speed: -0.8,
      scale: 0.72,
      stroke: 1.3,
      alpha: 0.36,
      fill: true,
    );
    drawOsc(
      freq: 8.0,
      speed: 1.25,
      scale: 0.88,
      stroke: 1.6,
      alpha: 0.52,
      fill: true,
    );
    drawOsc(
      freq: 7.2,
      speed: 1.0,
      scale: 1.0,
      stroke: 2.4,
      alpha: 0.95,
      fill: false,
    );
  }

  /// Многослойные шёлковые волны: ожидание, мышление, ошибка, эмоция.
  void _paintRibbonWave(
    Canvas canvas,
    Size size, {
    required _RibbonMode mode,
  }) {
    final midY = size.height / 2;
    final w = size.width;
    final phaseShift = t * math.pi * 2;
    final breathe = 0.22 * level.clamp(0.0, 1.0);
    final (ampScale, speed, peaks, errFlat) = switch (mode) {
      _RibbonMode.idle => (0.28 + breathe, 1.15, 1.75, false),
      _RibbonMode.thinking => (0.33 + breathe * 0.6, 2.15, 2.2, false),
      _RibbonMode.error => (0.11, 0.5, 1.4, true),
      _RibbonMode.mood => (0.40 + breathe * 0.5, 1.45, 2.5, false),
    };
    final maxAmp = size.height * ampScale;
    final bounds = Offset.zero & size;

    if (!errFlat) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.46, midY),
          width: w * 0.52,
          height: maxAmp * 2.2,
        ),
        Paint()
          ..color = _redBright.withValues(
            alpha: mode == _RibbonMode.mood ? 0.16 : 0.11,
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }

    double sample(double u, double shift, double freqMul, double heightMul) {
      final edge = math.sin(u * math.pi).clamp(0.0, 1.0);
      final env = math.pow(edge, 1.7).toDouble();
      final w1 = math.sin((u * peaks * freqMul * math.pi * 2) + shift);
      final w2 = 0.45 * math.cos((u * (peaks + 1.1) * math.pi * 2) - shift * 0.7);
      return midY - maxAmp * heightMul * env * (w1 + w2) * 0.72;
    }

    void drawLayer({
      required double shift,
      required double freqMul,
      required double heightMul,
      required double stroke,
      required double fillAlpha,
      required double strokeAlpha,
    }) {
      final steps = mode == _RibbonMode.idle ? 56 : 72;
      final line = Path();
      final ribbon = Path();
      for (var i = 0; i <= steps; i++) {
        final u = i / steps;
        final x = w * (0.06 + 0.88 * u);
        final y = sample(u, shift, freqMul, heightMul);
        if (i == 0) {
          line.moveTo(x, y);
          ribbon.moveTo(x, midY);
          ribbon.lineTo(x, y);
        } else {
          line.lineTo(x, y);
          ribbon.lineTo(x, y);
        }
      }
      for (var i = steps; i >= 0; i--) {
        final u = i / steps;
        final x = w * (0.06 + 0.88 * u);
        final y = sample(u, shift + 0.55, freqMul, heightMul * 0.38);
        ribbon.lineTo(x, y);
      }
      ribbon.close();

      canvas.drawPath(
        ribbon,
        Paint()
          ..shader = LinearGradient(
            colors: [
              _redBright.withValues(alpha: 0),
              _redBright.withValues(alpha: fillAlpha),
              _smoke.withValues(alpha: fillAlpha * 0.75),
              _smoke.withValues(alpha: 0),
            ],
            stops: const [0.06, 0.42, 0.74, 0.94],
          ).createShader(bounds),
      );

      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [
              _redBright.withValues(alpha: 0),
              _redBright.withValues(alpha: strokeAlpha),
              _redDeep.withValues(alpha: strokeAlpha),
              _smoke.withValues(alpha: strokeAlpha * 0.65),
              _smoke.withValues(alpha: 0),
            ],
            stops: const [0.06, 0.36, 0.55, 0.78, 0.94],
          ).createShader(bounds),
      );
    }

    final s = phaseShift * speed;
    drawLayer(
      shift: s - 0.9,
      freqMul: 1.08,
      heightMul: 1.05,
      stroke: 1.1,
      fillAlpha: 0.14,
      strokeAlpha: 0.28,
    );
    drawLayer(
      shift: -s * 0.75 + 0.6,
      freqMul: 0.94,
      heightMul: 0.82,
      stroke: 1.4,
      fillAlpha: 0.20,
      strokeAlpha: 0.48,
    );
    drawLayer(
      shift: s,
      freqMul: 1.0,
      heightMul: 0.92,
      stroke: 2.5,
      fillAlpha: 0.28,
      strokeAlpha: 0.95,
    );
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.level != level ||
      oldDelegate.phase != phase ||
      oldDelegate.moodKey != moodKey ||
      oldDelegate.voiceDialogueActive != voiceDialogueActive;
}

enum _RibbonMode { idle, thinking, error, mood }

