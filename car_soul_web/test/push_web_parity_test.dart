import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Settings wires real Web Push (VAPID), not FCM fake', () {
    final settings =
        File('lib/screens/app_settings_screen.dart').readAsStringSync();
    expect(settings, contains('WebPushService'));
    expect(settings, contains('Web Push (браузер)'));
    expect(settings, contains('VAPID'));
    expect(settings, isNot(contains('FirebaseMessaging')));
    expect(settings, isNot(contains('токен не регистрируется')));
  });

  test('Web client has WebPush + SMS API paths', () {
    final api = File('lib/api_client.dart').readAsStringSync();
    expect(api, contains('webpush'));
    expect(api, contains('/push/webpush-subscription'));
    expect(api, contains('/sms/command'));
    expect(api, contains('/sms/blast'));
    expect(api, isNot(contains('registerFcm')));
  });

  test('Push SW + bridge assets exist', () {
    expect(File('web/push_sw.js').existsSync(), isTrue);
    expect(File('web/push_bridge.js').existsSync(), isTrue);
    final index = File('web/index.html').readAsStringSync();
    expect(index, contains('push_bridge.js'));
    expect(index, contains('push_sw.js'));
  });

  test('WebPush service uses bridge subscribe', () {
    final svc = File('lib/services/web_push_service.dart').readAsStringSync();
    expect(svc, contains('registerWebPushSubscription'));
    expect(svc, contains('ensureRegisteredIfEnabled'));
  });
}
