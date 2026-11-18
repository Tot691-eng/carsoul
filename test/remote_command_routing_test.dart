import 'package:flutter_test/flutter_test.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:car_soul_flutter/utils/chat_intent.dart';
import 'package:car_soul_flutter/utils/galileo_remote_command_local.dart';
import 'package:car_soul_flutter/utils/parts_vocab.dart';

ChatRouteContext ctx(String text) => ChatRouteContext(
      text: text,
      eveningAwaitingTripReply: false,
      hasPendingNewsArticle: false,
      inDiagnosticSession: false,
    );

void main() {
  group('remote control — not parts/diagnostic', () {
    final phrases = [
      'ты можешь прогреть машину?',
      'можешь прогреть машину',
      'прогреть машину',
      'прогрей машину',
      'прогрей салон',
      'заведи мотор',
      'запусти двигатель',
      'заглуши машину',
      'можно завести машину?',
      'включи прогрев',
      'нужен прогрев салона',
    ];
    for (final p in phrases) {
      test('"$p"', () {
        expect(
          ChatIntent.isRemoteCommand(p),
          isTrue,
          reason: 'isRemoteCommand',
        );
        expect(
          ChatIntent.isPartsSearch(p),
          isFalse,
          reason: 'isPartsSearch',
        );
        expect(
          ChatIntent.isDiagnostic(p),
          isFalse,
          reason: 'isDiagnostic',
        );
        expect(
          ChatMessageRouter.resolve(ctx(p)),
          ChatMessageRoute.localRemoteCommand,
          reason: 'router',
        );
        expect(PartsVocab.match(p), isNull, reason: 'parts vocab');
      });
    }
  });

  group('galileo resolve', () {
    test('прогреть машину → hot15 or start', () {
      final code = GalileoRemoteCommandLocal.resolve('прогреть машину');
      expect(code, isIn(['start', 'hot15', 'hot20', 'hotkeep15']));
    });
  });
}
