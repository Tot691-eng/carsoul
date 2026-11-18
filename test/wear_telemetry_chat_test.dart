import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:car_soul_flutter/utils/chat_intent.dart';
import 'package:car_soul_flutter/utils/service_component_matcher.dart';
import 'package:car_soul_flutter/utils/telemetry_chat_reply.dart';

ChatRouteContext ctx(String text) => ChatRouteContext(
      text: text,
      eveningAwaitingTripReply: false,
      hasPendingNewsArticle: false,
      inDiagnosticSession: false,
    );

void main() {
  group('wear — только запрошенные компоненты', () {
    test('когда менять масло → только oil', () {
      expect(ServiceComponentMatcher.matchComponentIds('когда менять масло?'), ['oil']);
    });

    test('масло и колодки → два компонента', () {
      final ids = ServiceComponentMatcher.matchComponentIds('когда менять масло и колодки?');
      expect(ids, containsAll(['oil', 'brakes']));
    });

    test('пожалуйста не превращает вопрос в охлаждающую жидкость', () {
      final ids = ServiceComponentMatcher.matchComponentIds(
        'скажи пожалуйста когда нам нужно менять воздушный фильтр',
      );
      expect(ids, ['air_filter']);
      expect(
        ServiceComponentMatcher.matchComponentIds('когда менять ож'),
        contains('coolant'),
      );
      expect(
        ServiceComponentMatcher.matchComponentIds('когда менять шины'),
        contains('tires'),
      );
      expect(
        ServiceComponentMatcher.matchComponentIds('как там машина'),
        isNot(contains('tires')),
      );
    });

    test('ответ только про масло', () {
      final reply = ServiceComponentMatcher.buildWearReply(
        userText: 'когда менять масло?',
        mileage: 50000,
        components: [
          {
            'id': 'oil',
            'interval_km': 10000,
            'last_replaced_km': 45000,
          },
          {
            'id': 'brakes',
            'interval_km': 30000,
            'last_replaced_km': 20000,
          },
        ],
      );
      expect(reply, contains('Масло'));
      expect(reply, isNot(contains('колодк')));
      expect(reply, contains('5000'));
    });

    test('что по сервису → все компоненты в ответе', () {
      final reply = ServiceComponentMatcher.buildWearReply(
        userText: 'что по сервису?',
        mileage: 10000,
        components: [
          {'id': 'oil', 'interval_km': 10000, 'last_replaced_km': 5000},
          {'id': 'brakes', 'interval_km': 30000, 'last_replaced_km': 0},
        ],
      );
      expect(reply, contains('Масло'));
      expect(reply, contains('колодк'));
    });
  });

  group('telemetry', () {
    test('напряжение и адрес → localTelemetry', () {
      const p = 'какое напряжение акб и где ты сейчас находишься?';
      expect(ChatIntent.isTelemetryStatusQuery(p), isTrue);
      expect(ChatIntent.isWearOrMaintenanceQuery(p), isFalse);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localTelemetry);
      final aspects = TelemetryChatReply.detectAspects(p);
      expect(aspects, contains(TelemetryChatAspect.voltage));
      expect(aspects, contains(TelemetryChatAspect.location));
    });

    test('формат с точным напряжением и координатами', () {
      final text = TelemetryChatReply.format(
        aspects: {
          TelemetryChatAspect.voltage,
          TelemetryChatAspect.location,
        },
        merged: {
          'latitude': 55.75124,
          'longitude': 37.61842,
          'address': 'Москва, Красная площадь',
          'inputs': {'power_voltage_v': 12.35},
        },
        prefsSnapshot: {
          'last_ignition_on': false,
          'movement_status': 'Статус: Припаркован',
        },
        supplyVoltageV: 12,
      );
      expect(text, contains('12.35'));
      expect(text, contains('Красная площадь'));
      expect(text, contains('55.75124'));
    });

    test('когда менять акб → wear, не телематика', () {
      const p = 'когда менять акб?';
      expect(ChatIntent.isTelemetryStatusQuery(p), isFalse);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localWear);
    });

    test('в диагностике «как осмотреть диски» → localDiagnostic, не parts', () {
      const p = 'как осмотреть диски?';
      expect(ChatIntent.isDiagnosticHowTo(p), isTrue);
      expect(ChatIntent.isPartsSearch(p), isFalse);
      expect(
        ChatMessageRouter.resolve(
          ChatRouteContext(
            text: p,
            eveningAwaitingTripReply: false,
            hasPendingNewsArticle: false,
            inDiagnosticSession: true,
          ),
        ),
        ChatMessageRoute.localDiagnostic,
      );
    });
  });
}
