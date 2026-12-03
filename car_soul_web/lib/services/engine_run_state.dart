import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/telemetry_time_utils.dart';

/// Фаза дистанционного запуска. Меняется только по данным машины,
/// а не по самому факту отправки команды.
enum EngineRunPhase { idle, starting, running, stopping }

/// Почему сессия запуска сменила фазу (для реплики в чате).
enum EngineRunTransition {
  /// Напряжение выросло: двигатель действительно завёлся.
  confirmedRunning,
  /// Напряжение осталось на уровне покоя: запуск не состоялся.
  notStarted,
  /// Двигатель работал и заглох (или отработал автозапуск).
  stalled,
  /// Машина поехала: автозапуск закончился, кнопка снова «Запуск».
  droveOff,
  /// Команда «заглушить» подтверждена падением напряжения.
  stopped,
  /// После «заглушить» напряжение зарядки осталось: мотор всё ещё работает.
  stopIgnored,
  /// Долго нет данных от машины: сбрасываем ожидание.
  noData,
}

class EngineRunSession {
  const EngineRunSession({
    this.phase = EngineRunPhase.idle,
    this.commandAtMs = 0,
    this.baselineV,
    this.confirmedAtMs = 0,
  });

  final EngineRunPhase phase;
  /// Когда отправили последнюю команду (запуск / остановка).
  final int commandAtMs;
  /// Напряжение до команды запуска: рост считаем от него.
  final double? baselineV;
  final int confirmedAtMs;

  static const EngineRunSession idle = EngineRunSession();

  Map<String, dynamic> toJson() => {
        'p': phase.name,
        'c': commandAtMs,
        if (baselineV != null) 'b': baselineV,
        'k': confirmedAtMs,
      };

  factory EngineRunSession.fromJson(Map<String, dynamic> j) {
    final name = (j['p'] ?? '').toString();
    final phase = EngineRunPhase.values.firstWhere(
      (p) => p.name == name,
      orElse: () => EngineRunPhase.idle,
    );
    return EngineRunSession(
      phase: phase,
      commandAtMs: (j['c'] as num?)?.toInt() ?? 0,
      baselineV: (j['b'] as num?)?.toDouble(),
      confirmedAtMs: (j['k'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Что машина сообщила о себе в последней точке телематики.
class EngineEvidence {
  const EngineEvidence({
    this.voltageV,
    this.ignitionOn,
    this.speedKmh,
    this.motionConfirmed = false,
    this.observedAt,
    this.supplyVoltageV = 12,
  });

  final double? voltageV;
  final bool? ignitionOn;
  final double? speedKmh;
  final bool motionConfirmed;
  /// Время точки телематики. null — данных нет.
  final DateTime? observedAt;
  final int supplyVoltageV;

  static const EngineEvidence none = EngineEvidence();

  /// Последнее, что приложение сохранило из телематики этой машины.
  factory EngineEvidence.fromPrefs(
    SharedPreferences prefs,
    int carId, {
    int supplyVoltageV = 12,
  }) {
    final rawV = prefs.getString('car_${carId}_last_voltage_v') ?? '';
    final v = double.tryParse(
      rawV.replaceAll(RegExp(r'[^0-9.,]'), '').replaceAll(',', '.'),
    );
    return EngineEvidence(
      voltageV: (v != null && v > 0) ? v : null,
      ignitionOn: prefs.getBool('car_${carId}_last_ignition_on'),
      speedKmh:
          double.tryParse(prefs.getString('car_${carId}_last_speed_kmh') ?? ''),
      motionConfirmed: prefs.getBool('car_${carId}_motion_confirmed') == true,
      observedAt: TelemetryTimeUtils.parseUtc(
        prefs.getString('car_${carId}_last_telemetry_ts'),
      ),
      supplyVoltageV: supplyVoltageV >= 24 ? 24 : 12,
    );
  }
}

class EngineRunDisplay {
  const EngineRunDisplay({
    required this.title,
    required this.status,
    required this.tapStops,
  });

  final String title;
  final String status;
  /// true — нажатие глушит двигатель, false — запускает.
  final bool tapStops;
}

class EngineRunLogic {
  EngineRunLogic._();

  /// Сколько ждём роста напряжения, прежде чем признать «не завелась».
  static const Duration startGrace = Duration(minutes: 3);
  /// Без единой точки от машины столько держим «Завожу двигатель».
  static const Duration startNoDataTimeout = Duration(minutes: 30);
  /// Автозапуск не работает дольше этого без новых данных.
  static const Duration runningNoDataTimeout = Duration(minutes: 90);
  static const Duration stopGrace = Duration(minutes: 2);
  static const Duration stopNoDataTimeout = Duration(minutes: 5);
  /// Точка считается «сейчас», если она не старше этого.
  static const Duration liveWindow = Duration(minutes: 4);

  static double _chargeV(int supply) => supply >= 24 ? 26.6 : 13.3;
  static double _restV(int supply) => supply >= 24 ? 25.8 : 12.9;
  static double _riseV(int supply) => supply >= 24 ? 1.2 : 0.6;
  static double _riseFloorV(int supply) => supply >= 24 ? 26.0 : 13.0;

  /// Генератор заряжает: двигатель работает.
  static bool charging(EngineEvidence e) {
    final v = e.voltageV;
    return v != null && v >= _chargeV(e.supplyVoltageV);
  }

  /// Напряжение покоя АКБ: двигатель не работает.
  static bool resting(EngineEvidence e) {
    final v = e.voltageV;
    return v != null && v > 0 && v <= _restV(e.supplyVoltageV);
  }

  static bool moving(EngineEvidence e) {
    if (e.motionConfirmed) return true;
    final s = e.speedKmh;
    return s != null && s >= 5.0;
  }

  /// Рост напряжения относительно значения до команды.
  static bool _rose(EngineEvidence e, double? baseline) {
    final v = e.voltageV;
    if (v == null || baseline == null) return false;
    return v - baseline >= _riseV(e.supplyVoltageV) &&
        v >= _riseFloorV(e.supplyVoltageV);
  }

  static bool _after(EngineEvidence e, int sinceMs) {
    final at = e.observedAt;
    if (at == null) return false;
    // Точка должна быть снята после команды (с запасом на задержку записи).
    return at.millisecondsSinceEpoch >= sinceMs + 3000;
  }

  static bool _live(EngineEvidence e, DateTime now) {
    final at = e.observedAt;
    if (at == null) return false;
    return now.toUtc().difference(at.toUtc()).abs() <= liveWindow;
  }

  static EngineRunSession startCommand(EngineEvidence e, DateTime now) {
    return EngineRunSession(
      phase: EngineRunPhase.starting,
      commandAtMs: now.millisecondsSinceEpoch,
      // Если мотор уже работал, базу не берём: рост от неё не увидеть.
      baselineV: charging(e) ? null : e.voltageV,
    );
  }

  static EngineRunSession stopCommand(DateTime now) {
    return EngineRunSession(
      phase: EngineRunPhase.stopping,
      commandAtMs: now.millisecondsSinceEpoch,
    );
  }

  /// Следующая фаза по свежим данным машины.
  static (EngineRunSession, EngineRunTransition?) advance(
    EngineRunSession s,
    EngineEvidence e,
    DateTime now,
  ) {
    final nowMs = now.millisecondsSinceEpoch;
    final age = Duration(milliseconds: nowMs - s.commandAtMs);
    switch (s.phase) {
      case EngineRunPhase.idle:
        return (s, null);
      case EngineRunPhase.starting:
        if (_after(e, s.commandAtMs)) {
          if (moving(e)) {
            return (EngineRunSession.idle, EngineRunTransition.droveOff);
          }
          if (charging(e) || _rose(e, s.baselineV)) {
            return (
              EngineRunSession(
                phase: EngineRunPhase.running,
                commandAtMs: s.commandAtMs,
                baselineV: s.baselineV,
                confirmedAtMs: nowMs,
              ),
              EngineRunTransition.confirmedRunning,
            );
          }
          if (resting(e) && age >= startGrace) {
            return (EngineRunSession.idle, EngineRunTransition.notStarted);
          }
        }
        if (age >= startNoDataTimeout) {
          return (EngineRunSession.idle, EngineRunTransition.noData);
        }
        return (s, null);
      case EngineRunPhase.running:
        if (_after(e, s.confirmedAtMs > 0 ? s.confirmedAtMs : s.commandAtMs)) {
          if (moving(e)) {
            return (EngineRunSession.idle, EngineRunTransition.droveOff);
          }
          if (resting(e)) {
            return (EngineRunSession.idle, EngineRunTransition.stalled);
          }
        }
        final sinceConfirm =
            Duration(milliseconds: nowMs - s.confirmedAtMs);
        if (!_live(e, now) && sinceConfirm >= runningNoDataTimeout) {
          return (EngineRunSession.idle, EngineRunTransition.noData);
        }
        return (s, null);
      case EngineRunPhase.stopping:
        if (_after(e, s.commandAtMs)) {
          if (resting(e) || (e.ignitionOn == false && !charging(e))) {
            return (EngineRunSession.idle, EngineRunTransition.stopped);
          }
          if (charging(e) && age >= stopGrace) {
            if (moving(e)) {
              return (EngineRunSession.idle, EngineRunTransition.droveOff);
            }
            return (
              EngineRunSession(
                phase: EngineRunPhase.running,
                commandAtMs: s.commandAtMs,
                confirmedAtMs: nowMs,
              ),
              EngineRunTransition.stopIgnored,
            );
          }
        }
        if (age >= stopNoDataTimeout) {
          return (EngineRunSession.idle, EngineRunTransition.noData);
        }
        return (s, null);
    }
  }

  static String _volts(EngineEvidence e) {
    final v = e.voltageV;
    return v == null ? '' : ' · ${v.toStringAsFixed(1)} В';
  }

  /// Подписи строки «Двигатель» в меню START.
  static EngineRunDisplay display(
    EngineRunSession s,
    EngineEvidence e,
    DateTime now,
  ) {
    switch (s.phase) {
      case EngineRunPhase.starting:
        return const EngineRunDisplay(
          title: 'Заглушить двигатель',
          status: 'Сейчас: завожу двигатель…',
          tapStops: true,
        );
      case EngineRunPhase.running:
        return EngineRunDisplay(
          title: 'Заглушить двигатель',
          status: 'Сейчас: двигатель запущен${_volts(e)}',
          tapStops: true,
        );
      case EngineRunPhase.stopping:
        return const EngineRunDisplay(
          title: 'Запуск двигателя',
          status: 'Сейчас: глушу двигатель…',
          tapStops: false,
        );
      case EngineRunPhase.idle:
        final live = _live(e, now);
        if (live && moving(e)) {
          return const EngineRunDisplay(
            title: 'Запуск двигателя',
            status: 'Сейчас: в поездке',
            tapStops: false,
          );
        }
        if (live && charging(e)) {
          // Мотор работает на стоянке (ключ, брелок, поддержание тепла).
          return EngineRunDisplay(
            title: 'Заглушить двигатель',
            status: 'Сейчас: двигатель работает${_volts(e)}',
            tapStops: true,
          );
        }
        if (resting(e) || e.ignitionOn == false) {
          return const EngineRunDisplay(
            title: 'Запуск двигателя',
            status: 'Сейчас: заглушен',
            tapStops: false,
          );
        }
        return const EngineRunDisplay(
          title: 'Запуск двигателя',
          status: 'Сейчас: нет свежих данных о двигателе',
          tapStops: false,
        );
    }
  }

  /// Реплика машины при смене фазы. Только по фактам телематики.
  static String? transitionText(EngineRunTransition t, EngineEvidence e) {
    final v = e.voltageV;
    final vt = v == null ? '' : ' Напряжение ${v.toStringAsFixed(1)} В.';
    switch (t) {
      case EngineRunTransition.confirmedRunning:
        return 'Двигатель запущен — вижу по росту напряжения.$vt';
      case EngineRunTransition.notStarted:
        return 'Не вижу, что двигатель завёлся: напряжение осталось прежним.$vt '
            'Попробуй ещё раз или проверь машину.';
      case EngineRunTransition.stalled:
        return 'Двигатель заглушен.$vt Если нужно — запущу снова.';
      case EngineRunTransition.stopped:
        return 'Двигатель заглушен.$vt';
      case EngineRunTransition.stopIgnored:
        return 'Команда «заглушить» отправлена, но двигатель всё ещё работает.$vt';
      case EngineRunTransition.droveOff:
      case EngineRunTransition.noData:
        return null;
    }
  }
}

class EngineRunStore {
  EngineRunStore._();

  static String key(int carId) => 'engine_run_session_v2_$carId';

  static EngineRunSession load(SharedPreferences prefs, int carId) {
    final raw = prefs.getString(key(carId));
    if (raw == null || raw.isEmpty) return EngineRunSession.idle;
    try {
      final j = jsonDecode(raw);
      if (j is Map) {
        return EngineRunSession.fromJson(Map<String, dynamic>.from(j));
      }
    } catch (_) {}
    return EngineRunSession.idle;
  }

  static Future<void> save(
    SharedPreferences prefs,
    int carId,
    EngineRunSession s,
  ) async {
    if (s.phase == EngineRunPhase.idle) {
      await prefs.remove(key(carId));
      return;
    }
    await prefs.setString(key(carId), jsonEncode(s.toJson()));
  }
}
