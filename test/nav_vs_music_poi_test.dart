import 'package:car_soul_flutter/navigation/navigation_voice.dart';
import 'package:car_soul_flutter/services/backend_geocoding_service.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('nav vs music', () {
    test('route phrases are navigationAsk not music', () {
      for (final p in [
        'построй маршрут до АЗС',
        'проложи маршрут до заправки',
        'ближайшая заправка',
        'до СТО',
        'маршрут до автосервиса',
        'найди АЗС рядом',
      ]) {
        expect(
          VoiceActionRouter.resolve(p).kind,
          VoiceActionKind.navigationAsk,
          reason: p,
        );
        expect(VoiceActionRouter.resolve(p).isMusic, isFalse, reason: p);
        expect(NavigationVoice.looksLikeRouteRequest(p), isTrue, reason: p);
      }
    });

    test('chat router prefers navigation over music', () {
      final route = ChatMessageRouter.resolve(
        const ChatRouteContext(
          text: 'построй маршрут до АЗС',
          eveningAwaitingTripReply: false,
          hasPendingNewsArticle: false,
          inDiagnosticSession: false,
        ),
      );
      expect(route, ChatMessageRoute.navigationAsk);
    });

    test('music still works for artists', () {
      expect(
        VoiceActionRouter.resolve('включи Rammstein').kind,
        VoiceActionKind.musicPlayQuery,
      );
      expect(
        VoiceActionRouter.resolve('включи музыку').kind,
        VoiceActionKind.musicOpen,
      );
    });

    test('open service tab is not route', () {
      expect(NavigationVoice.looksLikeRouteRequest('открой сервис'), isFalse);
    });
  });

  group('poi canonicalize', () {
    test('strip and canonicalize AZS / STO', () {
      expect(
        BackendGeocodingService.stripSearchQuery('построй маршрут до АЗС'),
        'АЗС',
      );
      expect(
        BackendGeocodingService.stripSearchQuery('ближайшая заправка'),
        'АЗС',
      );
      expect(
        BackendGeocodingService.stripSearchQuery('до СТО'),
        'автосервис',
      );
      expect(
        BackendGeocodingService.stripSearchQuery('сервис'),
        'автосервис',
      );
      expect(
        BackendGeocodingService.canonicalizePoiQuery('мойка'),
        'автомойка',
      );
    });
  });
}
