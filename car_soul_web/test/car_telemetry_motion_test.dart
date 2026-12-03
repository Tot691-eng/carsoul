import 'package:car_soul_web/services/car_telemetry_motion.dart';
import 'package:car_soul_web/utils/telemetry_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ingest confirms Едет after streak ticks', () async {
    const carId = 11;
    final now = DateTime(2026, 12, 3, 12, 0, 0);
    final loc = {
      'timestamp': now.toUtc().toIso8601String(),
      'latitude': 55.75,
      'longitude': 37.62,
      'speed': 40.0,
      'ignition': true,
    };
    await CarTelemetryMotion.ingest(
      carId: carId,
      location: loc,
      now: now,
    );
    expect(await CarTelemetryMotion.movementStatus(carId), 'На холостых');
    await CarTelemetryMotion.ingest(
      carId: carId,
      location: loc,
      now: now.add(const Duration(seconds: 5)),
    );
    expect(await CarTelemetryMotion.movementStatus(carId), 'Едет');
  });

  test('mapLinkLine quiet when point older than 45 min', () async {
    const carId = 12;
    final now = DateTime(2026, 12, 3, 12);
    final old = now.subtract(const Duration(hours: 2));
    await CarTelemetryMotion.ingest(
      carId: carId,
      location: {
        'timestamp': old.toUtc().toIso8601String(),
        'latitude': 55.0,
        'longitude': 37.0,
        'speed': 0,
      },
      now: now,
    );
    final line = await CarTelemetryMotion.mapLinkLine(carId: carId, now: now);
    expect(line, contains('нет связи'));
    expect(
      TelemetryLink.classify(old, now: now),
      TelemetryLinkKind.quiet,
    );
  });

  test('hubStateLine uses fresh movement when point fresh', () async {
    const carId = 13;
    final now = DateTime(2026, 12, 3, 15);
    await CarTelemetryMotion.ingest(
      carId: carId,
      location: {
        'timestamp': now.toUtc().toIso8601String(),
        'latitude': 55.0,
        'longitude': 37.0,
        'speed': 0,
        'ignition': false,
      },
      now: now,
    );
    final line = await CarTelemetryMotion.hubStateLine(carId, now: now);
    expect(line, 'Припаркован');
  });
}
