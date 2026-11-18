import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/utils/gps_segment_filter.dart';

void main() {
  test('large GPS outage marks needsRoadFill and stays continuous-capable', () {
    final t0 = DateTime.utc(2026, 8, 6, 12, 0, 0);
    final pts = <GpsTrackPoint>[
      GpsTrackPoint(latitude: 55.6900, longitude: 37.5500, timestamp: t0),
      GpsTrackPoint(
        latitude: 55.6910,
        longitude: 37.5510,
        timestamp: t0.add(const Duration(seconds: 20)),
      ),
      GpsTrackPoint(
        latitude: 10.0,
        longitude: 10.0,
        timestamp: t0.add(const Duration(seconds: 40)),
      ),
      GpsTrackPoint(
        latitude: 55.7500,
        longitude: 37.5800,
        timestamp: t0.add(const Duration(minutes: 4)),
      ),
      GpsTrackPoint(
        latitude: 55.7510,
        longitude: 37.5810,
        timestamp: t0.add(const Duration(minutes: 4, seconds: 20)),
      ),
    ];

    final out = GpsSegmentFilter.sanitizeTrackForDisplay(pts);
    expect(out.length, greaterThanOrEqualTo(3));
    expect(out.any((p) => p.needsRoadFill), isTrue);
    // Крупный разрыв не заполняется прямой хордой в sanitize.
    final synth = out.where((p) => p.synthetic).toList();
    expect(synth, isEmpty);
  });

  test('outage island of consistent points is recovered', () {
    final t0 = DateTime.utc(2026, 8, 6, 12, 0, 0);
    final pts = <GpsTrackPoint>[
      GpsTrackPoint(latitude: 55.6900, longitude: 37.5500, timestamp: t0),
      GpsTrackPoint(
        latitude: 55.7200,
        longitude: 37.6000,
        timestamp: t0.add(const Duration(seconds: 15)),
      ),
      GpsTrackPoint(
        latitude: 55.7210,
        longitude: 37.6010,
        timestamp: t0.add(const Duration(seconds: 30)),
      ),
      GpsTrackPoint(
        latitude: 55.7220,
        longitude: 37.6020,
        timestamp: t0.add(const Duration(seconds: 45)),
      ),
      GpsTrackPoint(
        latitude: 55.7230,
        longitude: 37.6030,
        timestamp: t0.add(const Duration(seconds: 60)),
      ),
    ];

    final out = GpsSegmentFilter.sanitizeTrackForDisplay(pts);
    final real = out.where((p) => !p.synthetic).toList();
    expect(real.length, greaterThanOrEqualTo(4));
  });

  test('multi-day silence breaks segment instead of road-fill', () {
    final t0 = DateTime.utc(2026, 8, 1, 12);
    final pts = <GpsTrackPoint>[
      GpsTrackPoint(latitude: 55.6900, longitude: 37.5500, timestamp: t0),
      GpsTrackPoint(
        latitude: 55.6910,
        longitude: 37.5510,
        timestamp: t0.add(const Duration(minutes: 1)),
      ),
      // Машина две недели в сервисе — следующий пинг далеко по времени.
      GpsTrackPoint(
        latitude: 55.8000,
        longitude: 37.7000,
        timestamp: t0.add(const Duration(days: 14)),
      ),
      GpsTrackPoint(
        latitude: 55.8010,
        longitude: 37.7010,
        timestamp: t0.add(const Duration(days: 14, minutes: 1)),
      ),
    ];
    final out = GpsSegmentFilter.sanitizeTrackForDisplay(pts);
    expect(out.any((p) => p.breakBefore), isTrue);
    expect(out.where((p) => p.needsRoadFill), isEmpty);
    expect(out.where((p) => p.synthetic), isEmpty);
  });

  test('short outage still requests road fill', () {
    final t0 = DateTime.utc(2026, 8, 6, 12);
    final pts = <GpsTrackPoint>[
      GpsTrackPoint(latitude: 55.6900, longitude: 37.5500, timestamp: t0),
      GpsTrackPoint(
        latitude: 55.6950,
        longitude: 37.5600,
        timestamp: t0.add(const Duration(minutes: 8)),
      ),
    ];
    final out = GpsSegmentFilter.sanitizeTrackForDisplay(pts);
    expect(out.any((p) => p.needsRoadFill), isTrue);
    expect(out.any((p) => p.breakBefore), isFalse);
  });

  test('downsampleForDisplay keeps edges and respects max', () {
    final t0 = DateTime.utc(2026, 8, 6, 12);
    final pts = <GpsTrackPoint>[
      for (var i = 0; i < 1000; i++)
        GpsTrackPoint(
          latitude: 55.69 + i * 0.0001,
          longitude: 37.55 + i * 0.0001,
          timestamp: t0.add(Duration(seconds: i * 2)),
        ),
    ];
    final out = GpsSegmentFilter.downsampleForDisplay(pts, maxPoints: 100);
    expect(out.length, 100);
    expect(out.first.latitude, pts.first.latitude);
    expect(out.last.latitude, pts.last.latitude);
  });

  test('sanitizeTrackForDisplay caps huge tracks', () {
    final t0 = DateTime.utc(2026, 8, 6, 12);
    final pts = <GpsTrackPoint>[
      for (var i = 0; i < 20000; i++)
        GpsTrackPoint(
          latitude: 55.69 + i * 0.00001,
          longitude: 37.55 + i * 0.00001,
          timestamp: t0.add(Duration(seconds: i * 2)),
        ),
    ];
    final out = GpsSegmentFilter.sanitizeTrackForDisplay(pts);
    expect(out.length, lessThanOrEqualTo(GpsSegmentFilter.maxSanitizePoints + 64));
  });

  test('linearFillBetween keeps continuous geometry', () {
    final a = GpsTrackPoint(
      latitude: 55.69,
      longitude: 37.55,
      timestamp: DateTime.utc(2026, 8, 6, 12),
    );
    final b = GpsTrackPoint(
      latitude: 55.75,
      longitude: 37.58,
      timestamp: DateTime.utc(2026, 8, 6, 12, 5),
    );
    final fill = GpsSegmentFilter.linearFillBetween(a, b);
    expect(fill, isNotEmpty);
    expect(fill.every((p) => p.synthetic), isTrue);
  });
}
