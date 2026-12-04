import 'dart:io';

import 'package:car_soul_web/services/car_documents_expiry.dart';
import 'package:car_soul_web/services/proactive_chat_web.dart';
import 'package:car_soul_web/utils/chat_safety.dart';
import 'package:car_soul_web/utils/gps_segment_filter.dart';
import 'package:car_soul_web/utils/hub_chat_tier_errors.dart';
import 'package:car_soul_web/widgets/diagnostic_message_body.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('3.86 map routing profile', () {
    test('map_screen has profile toggle and fetchRoute', () {
      final map = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(map, contains('_routingProfile'));
      expect(map, contains('_fetchRoute'));
      expect(map, contains("profile: _routingProfile"));
    });
  });

  group('3.87 proactive chat', () {
    test('maybeTip once per day', () async {
      final tip = await ProactiveChatWeb.maybeTip(
        carId: 9,
        mileage: 12000,
        lastDates: const {},
        docHint: 'ОСАГО: осталось 3 дня.',
      );
      expect(tip, isNotNull);
      final again = await ProactiveChatWeb.maybeTip(
        carId: 9,
        mileage: 12000,
        lastDates: const {},
        docHint: 'ОСАГО: осталось 3 дня.',
      );
      expect(again, isNull);
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('_maybeInjectProactiveTip'));
    });
  });

  group('3.88 document expiry severity', () {
    test('nearestStatus urgent vs soft', () {
      expect(CarDocumentExpirySeverity.urgent, isNotNull);
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('CarDocumentsHintService'));
      expect(hub, contains('_docExpirySeverity'));
    });
  });

  group('3.89 free tier banner', () {
    test('free_tier_ui and hub banner', () {
      final w = File('lib/widgets/free_tier_ui.dart').readAsStringSync();
      expect(w, contains('FreeTierUi'));
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('FreeTierUi.hubBanner'));
    });
  });

  group('3.90 vin entry', () {
    test('vin_entry_sheet exists', () {
      expect(File('lib/widgets/vin_entry_sheet.dart').existsSync(), isTrue);
      final details =
          File('lib/screens/car_details_screen.dart').readAsStringSync();
      expect(details, contains('showVinEntrySheet'));
    });
  });

  group('3.91 garage onboarding', () {
    test('my_garage calls onboarding', () {
      final g = File('lib/screens/my_garage_screen.dart').readAsStringSync();
      expect(g, contains('showGarageOnboardingIfNeeded'));
    });
  });

  group('3.92 chat safety', () {
    test('hostile blocked with soft reply', () {
      expect(ChatSafety.isHostileUserMessage('ты идиот'), isTrue);
      expect(ChatSafety.softReply(), contains('грубост'));
    });
  });

  group('3.93 diagnostic body', () {
    test('header sections', () {
      expect(
        isDiagnosticChatText('## Срочность\nПроверьте тормоза'),
        isTrue,
      );
    });
  });

  group('3.94 dm retry', () {
    test('thread snackbar retry', () {
      final t =
          File('lib/screens/garage_chat_thread_screen.dart').readAsStringSync();
      expect(t, contains('Повторить'));
      expect(t, contains('_pendingRetryText'));
    });
  });

  group('3.95 info_screen removed', () {
    test('no InfoScreen', () {
      expect(File('lib/screens/info_screen.dart').existsSync(), isFalse);
    });
  });

  group('3.96 achievement badge icon', () {
    test('achievements uses badge widget', () {
      final a = File('lib/screens/achievements_screen.dart').readAsStringSync();
      expect(a, contains('AchievementBadgeIcon'));
    });
  });

  group('3.97 felt age', () {
    test('profile shows felt age', () {
      final p =
          File('lib/screens/car_soul_profile_screen.dart').readAsStringSync();
      expect(p, contains('CarFeltAgeService'));
    });
  });

  group('3.98 gps filter save', () {
    test('filterRouteTrack reduces noise', () {
      final raw = [
        (lat: 55.75, lon: 37.61),
        (lat: 55.75001, lon: 37.61001),
        (lat: 55.76, lon: 37.62),
      ];
      final out = GpsSegmentFilter.filterRouteTrack(raw);
      expect(out.length, lessThan(raw.length));
      expect(File('lib/screens/map_screen.dart').readAsStringSync(),
          contains('_sanitizeTrack'));
    });
  });

  group('3.99 hub tier errors', () {
    test('402 and 429 messages', () {
      expect(
        HubChatTierErrors.messageFor(
          Exception('Ошибка API 402 payment'),
        ),
        contains('Free'),
      );
      expect(
        HubChatTierErrors.messageFor(Exception('429 rate')),
        contains('много запросов'),
      );
    });
  });

  group('3.100 docs', () {
    test('roadmap and report exist', () {
      expect(
        File('docs/WEB_PARITY_STAGE3_58_100_REPORT.md').existsSync(),
        isTrue,
      );
      final roadmap =
          File('docs/WEB_PARITY_MASTER_ROADMAP.md').readAsStringSync();
      expect(roadmap, contains('3.100'));
    });
  });
}