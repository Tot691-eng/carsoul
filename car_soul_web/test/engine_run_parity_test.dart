import 'package:car_soul_web/services/engine_run_state.dart';
import 'package:car_soul_web/services/engine_run_web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('idle + charging voltage → tapStops true (заглушить)', () {
    final now = DateTime(2026, 12, 3, 12);
    final e = EngineEvidence(
      voltageV: 14.2,
      ignitionOn: true,
      observedAt: now,
    );
    final d = EngineRunLogic.display(EngineRunSession.idle, e, now);
    expect(d.tapStops, isTrue);
    expect(d.title, contains('Заглушить'));
  });

  test('idle + resting → запуск', () {
    final now = DateTime(2026, 12, 3, 12);
    final e = EngineEvidence(
      voltageV: 12.4,
      ignitionOn: false,
      observedAt: now,
    );
    final d = EngineRunLogic.display(EngineRunSession.idle, e, now);
    expect(d.tapStops, isFalse);
    expect(d.status, contains('заглушен'));
  });

  test('startCommand then advance confirms running on charge rise', () async {
    // commandAtMs = wall clock; confirmation point must be ≥ +3s after it.
    // TelemetryFields.resolveVoltage reads `voltage`, not `voltage_v`.
    final wall = DateTime.now().toUtc();
    const carId = 77;
    await EngineRunWeb.applyCommand(
      carId: carId,
      start: true,
      location: {
        'timestamp': wall.toIso8601String(),
        'voltage': 12.5,
        'ignition': false,
      },
    );
    final after = await EngineRunWeb.refreshDisplay(
      carId: carId,
      location: {
        'timestamp':
            wall.add(const Duration(seconds: 5)).toIso8601String(),
        'voltage': 14.0,
        'ignition': true,
      },
      sensors: null,
    );
    expect(after.display.tapStops, isTrue);
    expect(after.display.status.toLowerCase(), contains('двигатель'));
    expect(after.transition, isNotNull);
    expect(after.transition!.toLowerCase(), contains('двигатель'));
  });
}
