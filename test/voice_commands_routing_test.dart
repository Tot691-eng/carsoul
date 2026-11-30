import 'package:car_soul_flutter/services/carsoul_command_registry.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:car_soul_flutter/services/voice_dialog_context.dart';
import 'package:car_soul_flutter/services/voice_intent_resolver.dart';
import 'package:car_soul_flutter/utils/chat_intent.dart';
import 'package:flutter_test/flutter_test.dart';

ChatRouteContext ctx(String s) => ChatRouteContext(
      text: s,
      eveningAwaitingTripReply: false,
      hasPendingNewsArticle: false,
      inDiagnosticSession: false,
      carName: 'Птичка',
    );

void main() {
  tearDown(VoiceDialogContext.instance.clear);

  group('open screens', () {
    for (final s in [
      'открой экономику',
      'открой всё под рукой',
      'открой гараж',
      'открой сервис',
      'покажи документы',
    ]) {
      test('"$s" → openScreen', () {
        expect(CarsoulCommandRegistry.matchOpenOrAction(s), isNotNull);
        expect(ChatIntent.isEconomyEntryRequest(s), isFalse);
        expect(ChatMessageRouter.resolveClause(ctx(s)), ChatMessageRoute.openScreen);
        final intent = VoiceIntentResolver.resolve(s, carName: 'Птичка');
        expect(intent.kind, VoiceIntentKind.action);
        expect(intent.action?.kind, VoiceActionKind.openScreen);
      });
    }
  });

  group('expense / repair entry', () {
    for (final s in [
      'запиши расходы',
      'запиши расход',
      'внеси трату',
      'запиши ремонт',
      'добавь мойку 500',
      'замени масло 3000',
    ]) {
      test('"$s" → localServiceExpense', () {
        expect(ChatIntent.isEconomyEntryRequest(s), isTrue);
        expect(
          ChatMessageRouter.resolveClause(ctx(s)),
          ChatMessageRoute.localServiceExpense,
        );
        final intent = VoiceIntentResolver.resolve(s, carName: 'Птичка');
        // Не музыка и не pending-артист.
        expect(intent.action?.isMusic, isNot(isTrue));
        expect(intent.kind, isNot(VoiceIntentKind.needsClarification));
      });
    }
  });

  test('pending music does not steal open economy', () {
    VoiceDialogContext.instance.setPending(
      kind: VoicePendingKind.musicVague,
      prompt: 'Что включить?',
      seed: 'включи что-нибудь',
    );
    final intent = VoiceIntentResolver.resolve('открой экономику', carName: 'Птичка');
    expect(VoiceDialogContext.instance.hasPending, isFalse);
    expect(intent.kind, VoiceIntentKind.action);
    expect(intent.action?.kind, VoiceActionKind.openScreen);
    expect(intent.action?.musicQuery, isNull);
  });

  test('pending music does not steal запиши расходы', () {
    VoiceDialogContext.instance.setPending(
      kind: VoicePendingKind.musicVague,
      prompt: 'Что включить?',
      seed: 'включи что-нибудь',
    );
    final intent = VoiceIntentResolver.resolve('запиши расходы', carName: 'Птичка');
    expect(VoiceDialogContext.instance.hasPending, isFalse);
    expect(intent.action?.musicQuery, isNull);
    expect(
      ChatMessageRouter.resolveClause(ctx('запиши расходы')),
      ChatMessageRoute.localServiceExpense,
    );
  });
}
