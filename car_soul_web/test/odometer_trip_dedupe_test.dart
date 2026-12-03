import 'package:car_soul_web/services/trip_history_dedupe.dart';
import 'package:car_soul_web/services/virtual_odometer_service.dart';
import 'package:car_soul_web/utils/gps_segment_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('GpsSegmentFilter rejects teleport / null island', () {
    expect(GpsSegmentFilter.isTrustworthyCoord(0, 0), isFalse);
    expect(
      GpsSegmentFilter.isTrustworthySegmentKm(
        distanceKm: 600,
        dtSeconds: 10,
      ),
      isFalse,
    );
    expect(
      GpsSegmentFilter.isTrustworthySegmentKm(
        distanceKm: 0.5,
        dtSeconds: 60,
      ),
      isTrue,
    );
  });

  test('odometer accumulates tracker segments; same ts dedupes', () async {
    const carId = 5;
    await VirtualOdometerService.setManualBaseMileage(
      carId: carId,
      baseMileage: 1000,
      fromUserSave: true,
    );
    final t1 = DateTime.utc(2026, 12, 3, 10, 0, 0);
    await VirtualOdometerService.updateFromTelemetryPoint(
      carId: carId,
      fallbackBaseMileage: 1000,
      latitude: 55.75,
      longitude: 37.62,
      timestampIso: t1.toIso8601String(),
    );
    final t2 = t1.add(const Duration(minutes: 2));
    // ~1.1 km north
    await VirtualOdometerService.updateFromTelemetryPoint(
      carId: carId,
      fallbackBaseMileage: 1000,
      latitude: 55.76,
      longitude: 37.62,
      timestampIso: t2.toIso8601String(),
    );
    final mid = await VirtualOdometerService.getEffectiveMileage(
      carId: carId,
      fallbackBaseMileage: 1000,
    );
    expect(mid, greaterThan(1000));

    // Same timestamp — no double add.
    await VirtualOdometerService.updateFromTelemetryPoint(
      carId: carId,
      fallbackBaseMileage: 1000,
      latitude: 55.77,
      longitude: 37.62,
      timestampIso: t2.toIso8601String(),
    );
    final again = await VirtualOdometerService.getEffectiveMileage(
      carId: carId,
      fallbackBaseMileage: 1000,
    );
    expect(again, mid);
  });

  test('TripHistoryDedupe prefers tracker over phone same minute', () {
    final out = TripHistoryDedupe.dedupe([
      {
        'started_at': '2026-12-03T10:00:15Z',
        'source': 'phone',
        'distance_km': 3,
      },
      {
        'started_at': '2026-12-03T10:00:40Z',
        'source': 'tracker',
        'distance_km': 3.2,
      },
    ]);
    expect(out, hasLength(1));
    expect(out.first['source'], 'tracker');
  });
}
