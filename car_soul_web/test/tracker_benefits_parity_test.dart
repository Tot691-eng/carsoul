import 'dart:io';

import 'package:car_soul_web/screens/tracker_benefits_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('isFreeTierMe detects free subscription fields', () {
    expect(isFreeTierMe(null), isTrue);
    expect(
      isFreeTierMe({'subscription_status': 'free'}),
      isTrue,
    );
    expect(
      isFreeTierMe({'tariff_key': 'free'}),
      isTrue,
    );
    expect(
      isFreeTierMe({
        'subscription_status': 'active',
        'tariff_name': 'Pro Tracker',
      }),
      isFalse,
    );
  });

  test('TrackerBenefitsScreen has Android benefit titles + CTA', () {
    final src =
        File('lib/screens/tracker_benefits_screen.dart').readAsStringSync();
    expect(src, contains('Местоположение автомобиля'));
    expect(src, contains('Автоматический пробег'));
    expect(src, contains('Контроль питания'));
    expect(src, contains('Подключить трекер'));
    expect(src, contains('AppSettingsScreen'));
    expect(src, contains('TariffChangeSheet'));
  });

  test('Settings / Map / Drive wire entry points', () {
    expect(
      File('lib/screens/app_settings_screen.dart').readAsStringSync(),
      contains('TrackerBenefitsScreen.open'),
    );
    expect(
      File('lib/screens/map_screen.dart').readAsStringSync(),
      contains('TrackerBenefitsScreen.open'),
    );
    expect(
      File('lib/widgets/drive_controls_sheet.dart').readAsStringSync(),
      contains('TrackerBenefitsScreen.open'),
    );
  });
}
