import 'dart:io';

import 'package:car_soul_web/utils/telemetry_link.dart';
import 'package:car_soul_web/utils/telemetry_time_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 10, 4, 12);

  group('TelemetryLink (Android parity)', () {
    test('свежая точка → movement label', () {
      final at = now.subtract(const Duration(minutes: 4));
      expect(TelemetryLink.classify(at, now: now), TelemetryLinkKind.fresh);
      expect(
        TelemetryLink.homeStatus(
          movement: 'Припаркован',
          kind: TelemetryLinkKind.fresh,
          pointAt: at,
          now: now,
        ),
        'Припаркован',
      );
    });

    test('тишина трекера >45 мин', () {
      final at = now.subtract(const Duration(hours: 3));
      final kind = TelemetryLink.classify(at, now: now);
      expect(kind, TelemetryLinkKind.quiet);
      expect(
        TelemetryLink.homeStatus(
          movement: 'Припаркован',
          kind: kind,
          pointAt: at,
          now: now,
        ),
        'нет связи 3 ч',
      );
    });

    test('порог 45 минут', () {
      expect(
        TelemetryLink.classify(
          now.subtract(const Duration(minutes: 45)),
          now: now,
        ),
        TelemetryLinkKind.fresh,
      );
      expect(
        TelemetryLink.classify(
          now.subtract(const Duration(minutes: 46)),
          now: now,
        ),
        TelemetryLinkKind.quiet,
      );
    });

    test('нет точки → нет данных', () {
      expect(TelemetryLink.classify(null, now: now), TelemetryLinkKind.unknown);
      expect(
        TelemetryLink.homeStatus(
          movement: 'Едет',
          kind: TelemetryLinkKind.unknown,
          pointAt: null,
          now: now,
        ),
        'нет данных',
      );
    });

    test('movementLabel порог 5 км/ч', () {
      expect(
        TelemetryLink.movementLabel(speedKmh: 4.9, ignitionOn: false),
        'Припаркован',
      );
      expect(
        TelemetryLink.movementLabel(speedKmh: 5.0, ignitionOn: false),
        'Едет',
      );
      expect(
        TelemetryLink.movementLabel(speedKmh: null, ignitionOn: true),
        'На холостых',
      );
    });
  });

  test('TelemetryTimeUtils naive ISO → UTC', () {
    final t = TelemetryTimeUtils.parseUtc('2026-10-04T09:00:00');
    expect(t, isNotNull);
    expect(t!.isUtc, isTrue);
  });

  test('LiveTelematicsStrip does not coerce null speed to 0', () {
    final src =
        File('lib/widgets/telematics_strip.dart').readAsStringSync();
    expect(src.contains("'0 км/ч'"), isFalse);
    expect(src, contains("'— км/ч'"));
    expect(src, contains('TelemetryLink.classify'));
    expect(src, contains('CarTelemetryMotion.hubStateLine'));
    expect(src, contains('CarTelemetryMotion.ingest'));
  });
}
