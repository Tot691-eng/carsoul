import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Settings documents Push as BLOCKED (no fake WebPush)', () {
    final settings =
        File('lib/screens/app_settings_screen.dart').readAsStringSync();
    expect(settings, contains('BLOCKED'));
    expect(settings, contains('WebPush/VAPID'));
    expect(settings, contains('токен не регистрируется'));
    expect(settings, isNot(contains('FirebaseMessaging')));
    expect(settings, isNot(contains('serviceWorker')));
  });

  test('Web client has no push registration service', () {
    final api = File('lib/api_client.dart').readAsStringSync();
    expect(api, isNot(contains('fcm-token')));
    expect(api, isNot(contains('registerFcm')));
    expect(api, isNot(contains('webpush')));
  });

  test('Stage docs mark 3.6.10 Push BLOCKED', () {
    final report =
        File('docs/WEB_PARITY_STAGE3_6_REPORT.md').readAsStringSync();
    expect(report, contains('Stage 3.6.10'));
    expect(report, contains('BLOCKED'));
    expect(report, contains('WebpushConfig'));
  });
}
