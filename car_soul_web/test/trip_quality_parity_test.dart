import 'dart:io';

import 'package:car_soul_web/services/trip_history_dedupe.dart';
import 'package:car_soul_web/services/trip_track_quality.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('two-point spike is rejected', () {
    final track = [
      (lat: 55.75, lon: 37.61),
      (lat: 55.90, lon: 37.80),
    ];
    expect(
      TripTrackQuality.isRealTrip(track: track, distanceKm: 25),
      isFalse,
    );
    expect(
      TripTrackQuality.score(track: track, distanceKm: 25),
      lessThan(TripTrackQuality.realTripThreshold),
    );
  });

  test('dense multi-point city path keeps real trip', () {
    // ~8 km zigzag with many points over ~25 min — looks real.
    final track = <({double lat, double lon})>[];
    for (var i = 0; i < 24; i++) {
      track.add((
        lat: 55.75 + i * 0.0025 + (i.isEven ? 0.0004 : -0.0003),
        lon: 37.61 + i * 0.003,
      ));
    }
    final start = DateTime.utc(2026, 6, 1, 10).millisecondsSinceEpoch;
    final end = DateTime.utc(2026, 6, 1, 10, 25).millisecondsSinceEpoch;
    final times = [
      for (var i = 0; i < track.length; i++)
        start + ((end - start) * i / (track.length - 1)).round(),
    ];
    final km = TripTrackQuality.score(
      track: track,
      distanceKm: 0,
      timesMs: times,
    );
    // Use distance from path by passing 0 → internal pathKm.
    expect(
      TripTrackQuality.isRealTrip(
        track: track,
        distanceKm: 0,
        timesMs: times,
      ),
      isTrue,
      reason: 'score was $km',
    );
  });

  test('keepRealTrips drops junk after dedupe prefers tracker', () {
    final raw = [
      {
        'started_at': '2026-06-01T10:00:00Z',
        'ended_at': '2026-06-01T10:01:00Z',
        'distance_km': 12.0,
        'source': 'phone',
        'track': [
          [55.75, 37.61],
          [55.85, 37.75],
        ],
      },
      {
        'started_at': '2026-06-01T10:00:30Z',
        'ended_at': '2026-06-01T10:25:00Z',
        'distance_km': 6.5,
        'source': 'tracker',
        'track': [
          for (var i = 0; i < 20; i++)
            [55.75 + i * 0.002, 37.61 + i * 0.0025 + (i.isEven ? 0.0003 : 0)],
        ],
      },
      {
        'started_at': '2026-06-02T08:00:00Z',
        'ended_at': '2026-06-02T08:00:40Z',
        'distance_km': 18.0,
        'source': 'tracker',
        'track': [
          [55.0, 37.0],
          [55.2, 37.2],
        ],
      },
    ];
    final deduped = TripHistoryDedupe.dedupe(raw);
    expect(deduped.length, 2); // phone+tracker same minute → tracker
    final kept = TripTrackQuality.keepRealTrips(deduped);
    expect(kept.length, 1);
    expect(kept.first['source'], 'tracker');
    expect((kept.first['distance_km'] as num).toDouble(), 6.5);
  });

  test('TripHistoryScreen wires quality filter', () {
    final src = File('lib/screens/trip_history_screen.dart').readAsStringSync();
    expect(src, contains('TripTrackQuality.keepRealTrips'));
    expect(src, contains('TripHistoryDedupe.dedupe'));
  });
}
