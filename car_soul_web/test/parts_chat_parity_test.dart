import 'dart:io';

import 'package:car_soul_web/utils/parts_chat_intent.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isPartsChatIntent', () {
    test('detects find/buy part phrases', () {
      expect(isPartsChatIntent('найди колодки'), isTrue);
      expect(isPartsChatIntent('подбери масляный фильтр'), isTrue);
      expect(isPartsChatIntent('купи свечи зажигания'), isTrue);
      expect(isPartsChatIntent('запчасть генератор'), isTrue);
    });

    test('rejects remote / economy / wear schedule', () {
      expect(isPartsChatIntent('заведи мотор'), isFalse);
      expect(isPartsChatIntent('заправил 40 литров'), isFalse);
      expect(isPartsChatIntent('когда менять масло'), isFalse);
      expect(isPartsChatIntent('где машина на карте'), isFalse);
    });
  });

  group('extractPartsQueryFromChat', () {
    test('strips verbs and car reference', () {
      expect(
        extractPartsQueryFromChat('найди колодки для птички'),
        'тормозные колодки',
      );
      expect(
        extractPartsQueryFromChat('подбери воздушный фильтр'),
        'воздушный фильтр',
      );
      expect(
        extractPartsQueryFromChat('ищу амортизатор передний'),
        contains('амортизатор'),
      );
    });
  });

  test('Hub wires parts intent and plus entry', () {
    final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
    expect(hub, contains('isPartsChatIntent'));
    expect(hub, contains('PartsSearchScreen'));
    expect(hub, contains('Подобрать запчасть'));
    expect(hub, contains('_openPartsSearch'));
  });
}
