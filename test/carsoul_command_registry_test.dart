import 'package:car_soul_flutter/services/carsoul_command_registry.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CarsoulCommandRegistry', () {
    test('opens economy / service / map', () {
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('открой экономику')?.id,
        CarsoulFeatureId.economy,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('покажи сервис')?.id,
        CarsoulFeatureId.service,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('открой карту')?.id,
        CarsoulFeatureId.map,
      );
    });

    test('trip start/stop and sos', () {
      expect(CarsoulCommandRegistry.isTripStart('Начни запись поездки'), isTrue);
      expect(CarsoulCommandRegistry.isTripStop('Заверши поездку'), isTrue);
      expect(CarsoulCommandRegistry.isSos('Вызови SOS'), isTrue);
      expect(CarsoulCommandRegistry.isSos('расскажи про SOS'), isFalse);
    });

    test('explain economy', () {
      expect(
        CarsoulCommandRegistry.matchExplain('расскажи про экономику')?.id,
        CarsoulFeatureId.economy,
      );
    });
  });

  group('ChatMessageRouter voice priorities', () {
    ChatRouteContext ctx(String t) => ChatRouteContext(
          text: t,
          eveningAwaitingTripReply: false,
          hasPendingNewsArticle: false,
          inDiagnosticSession: false,
        );

    test('SOS before AI', () {
      expect(ChatMessageRouter.resolve(ctx('вызови SOS')), ChatMessageRoute.sos);
    });

    test('trip and open screen', () {
      expect(
        ChatMessageRouter.resolve(ctx('начни запись поездки')),
        ChatMessageRoute.tripRecord,
      );
      expect(
        ChatMessageRouter.resolve(ctx('открой экономику')),
        ChatMessageRoute.openScreen,
      );
    });

    test('music still music', () {
      expect(
        ChatMessageRouter.resolve(ctx('включи музыку')),
        ChatMessageRoute.musicControl,
      );
    });
  });
}
