import '../models/chat_message.dart';
import 'car_background_alert_service.dart';

enum VoltageBand { ok, warn, critical }

class VoltageSample {
  const VoltageSample({
    required this.at,
    required this.voltageV,
    required this.running,
    this.ignition,
    this.speed,
  });

  final DateTime at;
  final double voltageV;
  final bool running;
  final bool? ignition;
  final double? speed;

  VoltageBand band(int supplyV) => BatteryVoltageHistory.bandFor(
        voltageV: voltageV,
        supplyV: supplyV,
        running: running,
      );
}

class VoltageCriticalPeriod {
  const VoltageCriticalPeriod({
    required this.start,
    required this.end,
    required this.minV,
    required this.maxV,
    required this.band,
    required this.running,
    required this.sampleCount,
  });

  final DateTime start;
  final DateTime end;
  final double minV;
  final double maxV;
  final VoltageBand band;
  final bool running;
  final int sampleCount;

  Duration get duration => end.difference(start);
}

class BatteryVoltageHistory {
  BatteryVoltageHistory._();

  static VoltageBand bandFor({
    required double voltageV,
    required int supplyV,
    required bool running,
  }) {
    final triple = CarBackgroundAlertService.voltageCriticalTriple(
      v: voltageV,
      supplyV: supplyV >= 24 ? 24 : 12,
      running: running,
    );
    if (triple == null) return VoltageBand.ok;
    return triple.$3 == ChatMessageEmotion.alert
        ? VoltageBand.critical
        : VoltageBand.warn;
  }

  static List<VoltageSample> parseItems(List<dynamic> raw) {
    final out = <VoltageSample>[];
    for (final e in raw) {
      if (e is! Map) continue;
      final m = Map<String, dynamic>.from(e);
      final v = (m['voltage_v'] as num?)?.toDouble();
      final ts = DateTime.tryParse('${m['timestamp'] ?? ''}');
      if (v == null || ts == null || !v.isFinite) continue;
      out.add(
        VoltageSample(
          at: ts.toLocal(),
          voltageV: v,
          running: m['running'] == true,
          ignition: m['ignition'] is bool ? m['ignition'] as bool : null,
          speed: (m['speed'] as num?)?.toDouble(),
        ),
      );
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  /// Склеивает соседние точки одного уровня (warn/critical) в периоды.
  static List<VoltageCriticalPeriod> criticalPeriods(
    List<VoltageSample> samples, {
    required int supplyV,
    Duration mergeGap = const Duration(minutes: 20),
  }) {
    if (samples.isEmpty) return const [];
    final out = <VoltageCriticalPeriod>[];
    VoltageBand? curBand;
    bool curRunning = false;
    DateTime? start;
    DateTime? end;
    double minV = 0;
    double maxV = 0;
    var count = 0;

    void flush() {
      final bandNow = curBand;
      final startNow = start;
      final endNow = end;
      if (bandNow == null || startNow == null || endNow == null || count <= 0) {
        return;
      }
      if (bandNow == VoltageBand.ok) return;
      out.add(
        VoltageCriticalPeriod(
          start: startNow,
          end: endNow,
          minV: minV,
          maxV: maxV,
          band: bandNow,
          running: curRunning,
          sampleCount: count,
        ),
      );
    }

    for (final s in samples) {
      final band = s.band(supplyV);
      if (band == VoltageBand.ok) {
        flush();
        curBand = null;
        count = 0;
        continue;
      }
      final endNow = end;
      final canMerge = curBand == band &&
          curRunning == s.running &&
          endNow != null &&
          s.at.difference(endNow) <= mergeGap;
      if (!canMerge) {
        flush();
        curBand = band;
        curRunning = s.running;
        start = s.at;
        end = s.at;
        minV = s.voltageV;
        maxV = s.voltageV;
        count = 1;
      } else {
        end = s.at;
        if (s.voltageV < minV) minV = s.voltageV;
        if (s.voltageV > maxV) maxV = s.voltageV;
        count++;
      }
    }
    flush();
    return out;
  }
}
