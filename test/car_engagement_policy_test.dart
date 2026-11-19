import 'package:car_soul_flutter/services/car_engagement_policy.dart';
import 'package:car_soul_flutter/utils/constants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      AppConstants.notificationLevelKey: AppConstants.notificationLevelAll,
    });
  });

  test('morning routine does not burn daily-fact slot', () async {
    final prefs = await SharedPreferences.getInstance();
    const carId = 42;
    await CarEngagementPolicy.ensureFirstOpen(prefs, carId);

    expect(
      CarEngagementPolicy.isRoutine(CasualEngagementKind.routineMorning),
      isTrue,
    );
    expect(
      CarEngagementPolicy.canSend(
        prefs,
        carId,
        CasualEngagementKind.routineMorning,
      ),
      isTrue,
    );
    await CarEngagementPolicy.markSent(
      prefs,
      carId,
      CasualEngagementKind.routineMorning,
    );

    final factKeys = prefs
        .getKeys()
        .where((k) => k.contains('daily_fact'))
        .toList();
    expect(factKeys, isEmpty, reason: 'routine must not set daily_fact keys: $factKeys');
    expect(CarEngagementPolicy.canSendDailyFact(prefs, carId), isTrue);

    // Gap после routine — сбрасываем, чтобы проверить personality.
    await prefs.remove('car_${carId}_last_casual_proactive_at');
    expect(
      CarEngagementPolicy.canSend(
        prefs,
        carId,
        CasualEngagementKind.contentPersonality,
      ),
      isTrue,
    );
  });

  test('content daily cap is at least 2 in steady mode', () {
    expect(CarEngagementPolicy.maxContentPerDaySteady, greaterThanOrEqualTo(2));
  });
}
