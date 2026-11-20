import 'package:car_soul_flutter/models/car_document.dart';
import 'package:car_soul_flutter/services/carsoul_command_registry.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:car_soul_flutter/services/service_interval_voice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CarsoulCommandRegistry voice opens', () {
    test('garage / documents / achievements / trips', () {
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('открой мой гараж')?.action,
        CarsoulActionKind.openGarage,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('открой всё под рукой')?.action,
        CarsoulActionKind.openDocuments,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('покажи достижения')?.action,
        CarsoulActionKind.openAchievements,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('покажи мои поездки')?.action,
        CarsoulActionKind.openTripHistory,
      );
    });

    test('show attached document file vs calculator', () {
      final showOsago =
          CarsoulCommandRegistry.matchOpenOrAction('покажи страховой полис');
      expect(showOsago?.action, CarsoulActionKind.showDocumentFile);
      expect(showOsago?.documentKind, CarDocumentKind.osago);

      expect(
        CarsoulCommandRegistry.matchOpenOrAction('покажи ОСАГО')?.documentKind,
        CarDocumentKind.osago,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('покажи страховку')
            ?.documentKind,
        CarDocumentKind.osago,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('покажи права')?.documentKind,
        CarDocumentKind.license,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('открой права')?.documentKind,
        CarDocumentKind.license,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('покажи каско')?.documentKind,
        CarDocumentKind.kasko,
      );

      expect(
        CarsoulCommandRegistry.matchOpenOrAction('рассчитай осаго')?.action,
        CarsoulActionKind.openOsago,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('подбери каско')?.action,
        CarsoulActionKind.openKasko,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('оформить осаго')?.action,
        CarsoulActionKind.openOsago,
      );
    });

    test('scan receipt and work order', () {
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('отсканируй чек')?.action,
        CarsoulActionKind.scanReceipt,
      );
      expect(
        CarsoulCommandRegistry.matchOpenOrAction('отсканируй заказ-наряд')
            ?.action,
        CarsoulActionKind.scanWorkOrder,
      );
    });

    test('router sends open phrases to openScreen', () {
      final route = ChatMessageRouter.resolve(
        const ChatRouteContext(
          text: 'открой мой гараж',
          eveningAwaitingTripReply: false,
          hasPendingNewsArticle: false,
          inDiagnosticSession: false,
        ),
      );
      expect(route, ChatMessageRoute.openScreen);
    });
  });

  group('ServiceIntervalVoice', () {
    test('parse oil 7000', () {
      final p = ServiceIntervalVoice.parse(
        'Сервис, поменяй интервал замены моторного масла на семь тысяч километров',
      );
      expect(p, isNotNull);
      expect(p!.componentId, 'oil');
      expect(p.km, 7000);
      expect(p.hide, isFalse);
    });

    test('parse digit km', () {
      final p = ServiceIntervalVoice.parse('поставь интервал масла на 7000');
      expect(p?.componentId, 'oil');
      expect(p?.km, 7000);
    });

    test('hide interval', () {
      final p = ServiceIntervalVoice.parse('скрой интервал замены масла');
      expect(p?.componentId, 'oil');
      expect(p?.hide, isTrue);
    });

    test('router serviceIntervalUpdate', () {
      final route = ChatMessageRouter.resolve(
        const ChatRouteContext(
          text: 'поставь интервал масла на 7000',
          eveningAwaitingTripReply: false,
          hasPendingNewsArticle: false,
          inDiagnosticSession: false,
        ),
      );
      expect(route, ChatMessageRoute.serviceIntervalUpdate);
    });
  });
}
