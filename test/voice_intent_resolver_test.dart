import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:car_soul_flutter/services/voice_dialog_context.dart';
import 'package:car_soul_flutter/services/voice_intent_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late VoiceDialogContext ctx;

  setUp(() {
    ctx = VoiceDialogContext.instance;
    ctx.clear();
  });

  tearDown(() {
    ctx.clear();
  });

  group('VoiceIntentResolver stage 2', () {
    test('vague music asks clarification and sets pending', () {
      final r = VoiceIntentResolver.resolve(
        'включи что-нибудь',
        carName: 'Птичка',
        context: ctx,
      );
      expect(r.kind, VoiceIntentKind.needsClarification);
      expect(r.confidence, VoiceConfidence.medium);
      expect(r.clarificationPrompt, contains('Птичка'));
      expect(ctx.hasPending, isTrue);
      expect(ctx.pending?.kind, VoicePendingKind.musicVague);
    });

    test('bare включи музыку stays musicOpen (stage 1)', () {
      final r = VoiceIntentResolver.resolve('включи музыку', context: ctx);
      expect(r.kind, VoiceIntentKind.action);
      expect(r.action?.kind, VoiceActionKind.musicOpen);
      expect(ctx.hasPending, isFalse);
    });

    test('pending music vague filled by artist name', () {
      VoiceIntentResolver.resolve('включи что-нибудь', context: ctx);
      final r = VoiceIntentResolver.resolve('Rammstein', context: ctx);
      expect(r.kind, VoiceIntentKind.action);
      expect(r.action?.kind, VoiceActionKind.musicPlayQuery);
      expect(r.action?.musicQuery?.query.toLowerCase(), contains('rammstein'));
      expect(ctx.hasPending, isFalse);
      expect(r.confidence, VoiceConfidence.high);
    });

    test('cancel clears pending', () {
      VoiceIntentResolver.resolve('включи что-нибудь', context: ctx);
      final r = VoiceIntentResolver.resolve('отмена', context: ctx);
      expect(r.kind, VoiceIntentKind.cancelledClarification);
      expect(ctx.hasPending, isFalse);
    });

    test('topic switch clears pending into conversation', () {
      VoiceIntentResolver.resolve('включи что-нибудь', context: ctx);
      final r = VoiceIntentResolver.resolve('Привет', context: ctx);
      expect(r.kind, VoiceIntentKind.conversation);
      expect(ctx.hasPending, isFalse);
    });

    test('ambiguous find entity asks music or info', () {
      final r = VoiceIntentResolver.resolve(
        'Найди Рамштайн',
        carName: 'хозяин',
        context: ctx,
      );
      expect(r.kind, VoiceIntentKind.needsClarification);
      expect(ctx.pending?.kind, VoicePendingKind.musicOrInfo);
      expect(r.clarificationPrompt, contains('музыку'));
    });

    test('musicOrInfo → music', () {
      VoiceIntentResolver.resolve('Найди Рамштайн', context: ctx);
      final r = VoiceIntentResolver.resolve('включи музыку', context: ctx);
      expect(r.kind, VoiceIntentKind.action);
      expect(r.action?.kind, VoiceActionKind.musicPlayQuery);
      expect(ctx.hasPending, isFalse);
    });

    test('musicOrInfo → info rewrite', () {
      VoiceIntentResolver.resolve('Найди Рамштайн', context: ctx);
      final r = VoiceIntentResolver.resolve('расскажи информацию', context: ctx);
      expect(r.kind, VoiceIntentKind.conversation);
      expect(r.conversationRewrite!.toLowerCase(), contains('рамштайн'));
      expect(ctx.hasPending, isFalse);
    });

    test('vague places clarification', () {
      final r = VoiceIntentResolver.resolve(
        'найди что-нибудь',
        carName: 'Птичка',
        context: ctx,
      );
      expect(r.kind, VoiceIntentKind.needsClarification);
      expect(ctx.pending?.kind, VoicePendingKind.placesVague);
      final filled = VoiceIntentResolver.resolve('кафе', context: ctx);
      expect(filled.kind, VoiceIntentKind.action);
      expect(filled.action?.kind, VoiceActionKind.navigationAsk);
    });

    test('greeting stays high-confidence conversation', () {
      final r = VoiceIntentResolver.resolve('Привет', context: ctx);
      expect(r.kind, VoiceIntentKind.conversation);
      expect(r.confidence, VoiceConfidence.high);
    });

    test('explicit play query is high confidence action', () {
      final r = VoiceIntentResolver.resolve(
        'Птичка, включи Rammstein',
        context: ctx,
      );
      expect(r.kind, VoiceIntentKind.action);
      expect(r.action?.kind, VoiceActionKind.musicPlayQuery);
      expect(r.confidence, VoiceConfidence.high);
    });

    test('pending music does not steal open economy', () {
      VoiceIntentResolver.resolve('включи что-нибудь', context: ctx);
      expect(ctx.hasPending, isTrue);
      final r = VoiceIntentResolver.resolve('открой экономику', context: ctx);
      expect(ctx.hasPending, isFalse);
      expect(r.kind, VoiceIntentKind.action);
      expect(r.action?.kind, VoiceActionKind.openScreen);
      expect(r.reason, isNot(contains('pending_music')));
    });

    test('pending music does not steal запиши расходы', () {
      VoiceIntentResolver.resolve('включи что-нибудь', context: ctx);
      final r = VoiceIntentResolver.resolve('запиши расходы', context: ctx);
      expect(ctx.hasPending, isFalse);
      expect(r.kind, VoiceIntentKind.conversation);
      expect(r.action?.musicQuery, isNull);
    });

    test('открой всё под рукой is openScreen', () {
      final r = VoiceIntentResolver.resolve(
        'открой всё под рукой',
        context: ctx,
      );
      expect(r.kind, VoiceIntentKind.action);
      expect(r.action?.kind, VoiceActionKind.openScreen);
    });
  });
}
