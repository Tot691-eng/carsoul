import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:car_soul_flutter/utils/chat_intent.dart';

void main() {
  ChatRouteContext ctx(String text) => ChatRouteContext(
        text: text,
        eveningAwaitingTripReply: false,
        hasPendingNewsArticle: false,
        inDiagnosticSession: false,
      );

  group('economy entry', () {
    final phrases = [
      'внеси заправку',
      'добавь заправку 3000 руб 40л',
      'запиши штраф 5000',
      'оплатил осаго 15000',
      'внеси парковку 200',
      'замени масло 5000',
      'добавь колодки 8000',
      'запиши расходы',
      'запиши расход',
      'внеси трату',
      'запиши ремонт',
    ];
    for (final p in phrases) {
      test('"$p" → economy, not parts', () {
        expect(ChatIntent.isEconomyEntryRequest(p), isTrue);
        expect(ChatIntent.isPartsSearch(p), isFalse);
        expect(
          ChatMessageRouter.resolve(ctx(p)),
          anyOf(
            ChatMessageRoute.localServiceExpense,
            ChatMessageRoute.localReports,
          ),
        );
      });
    }

    test('открой экономику is screen, not expense entry', () {
      expect(ChatIntent.isEconomyEntryRequest('открой экономику'), isFalse);
      expect(
        ChatMessageRouter.resolve(ctx('открой экономику')),
        ChatMessageRoute.openScreen,
      );
    });

    test('открой всё под рукой is screen', () {
      expect(
        ChatMessageRouter.resolve(ctx('открой всё под рукой')),
        ChatMessageRoute.openScreen,
      );
    });
  });

  group('reports', () {
    final phrases = [
      'сколько потратил на бензин за месяц',
      'на что больше всего уходит денег',
      'сколько проехал за неделю',
      'сколько потрачено за месяц по категориям',
    ];
    for (final p in phrases) {
      test('"$p" → reports', () {
        expect(ChatIntent.isExpenseReportQuery(p), isTrue);
        expect(ChatIntent.isPartsSearch(p), isFalse);
        expect(ChatIntent.isDiagnostic(p), isFalse);
        expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localReports);
      });
    }
  });

  group('wear', () {
    test('когда менять масло', () {
      const p = 'когда менять масло';
      expect(ChatIntent.isWearOrMaintenanceQuery(p), isTrue);
      expect(ChatIntent.isDiagnostic(p), isFalse);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localWear);
    });

    test('когда менять масло? — не диагностика', () {
      const p = 'когда менять масло?';
      expect(ChatIntent.isWearOrMaintenanceQuery(p), isTrue);
      expect(ChatIntent.isDiagnostic(p), isFalse);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localWear);
    });

    test('когда следующее то? — выход из диагностической сессии', () {
      const p = 'когда следующее то?';
      final inDiag = ChatRouteContext(
        text: p,
        eveningAwaitingTripReply: false,
        hasPendingNewsArticle: false,
        inDiagnosticSession: true,
      );
      expect(ChatIntent.isWearOrMaintenanceQuery(p), isTrue);
      expect(ChatMessageRouter.resolve(inDiag), ChatMessageRoute.localWear);
    });

    test('когда замена масла? — износ, не приветствие', () {
      const p = 'когда замена масла?';
      expect(ChatIntent.isWearOrMaintenanceQuery(p), isTrue);
      expect(ChatMessageRouter.looksLikeCasualGreeting(p), isFalse);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localWear);
    });

    test('когда масло менять? — износ', () {
      const p = 'когда масло менять?';
      expect(ChatIntent.isWearOrMaintenanceQuery(p), isTrue);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localWear);
    });

    test('привет + сервис → износ, не приветствие', () {
      const p = 'привет, когда менять масло?';
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localWear);
    });

    test('по сервису когда масло? — износ', () {
      const p = 'по сервису когда масло?';
      expect(ChatIntent.isWearOrMaintenanceQuery(p), isTrue);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localWear);
    });
  });

  group('fuel reports', () {
    test('средний расход топлива за неделю', () {
      const p = 'какой у нас средний расход топлива за неделю';
      expect(ChatIntent.isExpenseReportQuery(p), isTrue);
      expect(ChatIntent.isDiagnostic(p), isFalse);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localReports);
    });
  });

  group('parts search', () {
    final phrases = [
      'найди колодки',
      'подбери масляный фильтр',
      'купи свечи',
      'артикул на помпу',
      'подбери катушку зажигания',
      'катушка зажигания',
      'катушку зажигания',
      'подскажи катушку зажигания',
    ];
    for (final p in phrases) {
      test('"$p" → parts', () {
        expect(ChatIntent.isPartsSearch(p), isTrue);
        expect(ChatIntent.isEconomyEntryRequest(p), isFalse);
        expect(ChatIntent.isTelemetryStatusQuery(p), isFalse);
        expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.partsSearch);
      });
    }

    test('включено ли зажигание → telemetry, not parts', () {
      const p = 'включено ли зажигание?';
      expect(ChatIntent.isPartsSearch(p), isFalse);
      expect(ChatIntent.isTelemetryStatusQuery(p), isTrue);
      expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.localTelemetry);
    });
  });

  group('diagnostic', () {
    final phrases = [
      'стучит при торможении',
      'почему не заводится',
      'плохо тормозят колодки',
      'бьёт педал тормоза, что может быть?',
    ];
    for (final p in phrases) {
      test('"$p" → diagnostic', () {
        expect(ChatIntent.isDiagnostic(p), isTrue);
        expect(ChatIntent.isPartsSearch(p), isFalse);
        expect(
          ChatMessageRouter.resolve(ctx(p)),
          ChatMessageRoute.localDiagnostic,
        );
      });
    }
  });

  group('remote command', () {
    test('заведи мотор', () {
      const p = 'заведи мотор';
      expect(ChatIntent.isRemoteCommand(p), isTrue);
      expect(ChatIntent.isPartsSearch(p), isFalse);
      expect(ChatIntent.isDiagnostic(p), isFalse);
      expect(
        ChatMessageRouter.resolve(ctx(p)),
        ChatMessageRoute.localRemoteCommand,
      );
    });
  });

  group('app capabilities — not remote warmup', () {
    final phrases = [
      'что ты умеешь',
      'что умеешь?',
      'что умеет машина',
      'что ты можешь',
      'какие функции',
      'чем можешь помочь',
    ];
    for (final p in phrases) {
      test('"$p"', () {
        expect(ChatIntent.isAppCapabilitiesQuestion(p), isTrue);
        expect(ChatIntent.isRemoteCommand(p), isFalse);
        expect(
          ChatMessageRouter.resolve(ctx(p)),
          ChatMessageRoute.appCapabilities,
        );
      });
    }

    test('прогрей машину остаётся командой', () {
      expect(ChatIntent.isAppCapabilitiesQuestion('прогрей машину'), isFalse);
      expect(ChatIntent.isRemoteCommand('прогрей машину'), isTrue);
    });
  });

  group('acknowledgement', () {
    final phrases = [
      'спасибо',
      'спасибо!',
      'благодарю',
      'ок',
      'понял',
    ];
    for (final p in phrases) {
      test('"$p" → casual, not diagnostic', () {
        expect(ChatIntent.isCasualAcknowledgement(p), isTrue);
        expect(ChatIntent.isDiagnostic(p), isFalse);
        expect(ChatMessageRouter.resolve(ctx(p)), ChatMessageRoute.casualGreeting);
      });
    }

    test('спасибо не уходит в диагностику даже в сессии', () {
      final inDiag = ChatRouteContext(
        text: 'спасибо',
        eveningAwaitingTripReply: false,
        hasPendingNewsArticle: false,
        inDiagnosticSession: true,
      );
      expect(ChatMessageRouter.resolve(inDiag), ChatMessageRoute.casualGreeting);
    });
  });

  group('fuel filter vs refuel', () {
    test('замена топливного фильтра — сервис, не заправка', () {
      const p = 'заменили топливный фильтр 2500';
      expect(ChatIntent.isFuelEntryContext(p), isFalse);
      expect(ChatIntent.isEconomyEntryRequest(p), isTrue);
      expect(ChatIntent.isPartsSearch(p), isFalse);
    });

    test('найди топливный фильтр — запчасти', () {
      const p = 'найди топливный фильтр';
      expect(ChatIntent.isPartsSearch(p), isTrue);
      expect(ChatIntent.isEconomyEntryRequest(p), isFalse);
    });
  });
}
