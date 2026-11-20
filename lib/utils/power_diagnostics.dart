import 'package:flutter/foundation.dart';

/// Безопасная диагностика энергоёмких подсистем (только kDebugMode).
/// Не пишет персональные координаты — только счётчики и флаги.
class PowerDiagnostics {
  PowerDiagnostics._();

  static int gpsListenStarts = 0;
  static int gpsFixesAccepted = 0;
  static int gpsFixesRejected = 0;
  static String lastGpsRejectReason = '';
  static double? lastGpsAccuracyM;
  static int? lastGpsAgeMs;
  static int motionFrames = 0;
  static int motionWakeups = 0;
  static bool gpsStreamActive = false;
  static bool motionAnimating = false;
  static bool navRunning = false;

  static void noteGpsListenStart() {
    gpsListenStarts++;
    gpsStreamActive = true;
    log('gps_listen_start', {'starts': gpsListenStarts});
  }

  static void noteGpsListenStop() {
    gpsStreamActive = false;
    log('gps_listen_stop');
  }

  static void noteGpsFix({double? accuracyM, int? ageMs}) {
    gpsFixesAccepted++;
    lastGpsAccuracyM = accuracyM;
    lastGpsAgeMs = ageMs;
  }

  static void noteGpsRejected(String reason) {
    gpsFixesRejected++;
    lastGpsRejectReason = reason;
    log('gps_reject', {'reason': reason, 'total': gpsFixesRejected});
  }

  static void noteMotionWake() {
    motionWakeups++;
    motionAnimating = true;
    log('motion_wake', {'wakeups': motionWakeups});
  }

  static void noteMotionFrame() {
    motionFrames++;
  }

  static void noteMotionIdle() {
    if (motionAnimating) {
      motionAnimating = false;
      log('motion_idle', {'frames': motionFrames});
    }
  }

  static void noteNavRunning(bool running) {
    navRunning = running;
    log(running ? 'nav_start' : 'nav_stop');
  }

  static void log(String event, [Map<String, Object?> data = const {}]) {
    if (!kDebugMode) return;
    if (data.isEmpty) {
      debugPrint('[PowerDiag] $event');
    } else {
      debugPrint('[PowerDiag] $event $data');
    }
  }

  static Map<String, Object?> snapshot() => {
        'gpsStreamActive': gpsStreamActive,
        'gpsListenStarts': gpsListenStarts,
        'gpsFixesAccepted': gpsFixesAccepted,
        'gpsFixesRejected': gpsFixesRejected,
        'lastGpsRejectReason': lastGpsRejectReason,
        'lastGpsAccuracyM': lastGpsAccuracyM,
        'lastGpsAgeMs': lastGpsAgeMs,
        'motionAnimating': motionAnimating,
        'motionFrames': motionFrames,
        'motionWakeups': motionWakeups,
        'navRunning': navRunning,
      };
}
