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
    final now = DateTime(2026, 12, 3, 12);
    const carId = 77;
    await EngineRunWeb.applyCommand(
      carId: carId,
      start: true,
      location: {
        'timestamp': now.toUtc().toIso8601String(),
        'voltage_v': 12.5,
        'ignition': false,
      },
    );
    final after = await EngineRunWeb.refreshDisplay(
      carId: carId,
      location: {
        'timestamp':
            now.add(const Duration(seconds: 10)).toUtc().toIso8601String(),
        'voltage_v': 14.0,
        'ignition': true,
      },
      sensors: null,
    );
    expect(after.tapStops, isTrue);
    expect(after.status.toLowerCase(), contains('двигатель'));
  });
}
