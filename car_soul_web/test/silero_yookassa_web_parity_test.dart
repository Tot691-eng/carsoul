import 'dart:io';

import 'package:car_soul_web/services/car_speech_web.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Silero TTS web', () {
    test('api_client has voices + speech endpoints', () {
      final api = File('lib/api_client.dart').readAsStringSync();
      expect(api, contains('listSpeechVoices'));
      expect(api, contains('/ai/voices'));
      expect(api, contains('synthesizeSpeech'));
      expect(api, contains('/ai/speech'));
    });

    test('hub wires CarSpeechWeb and mute toggle', () {
      final hub = File('lib/screens/hub_screen.dart').readAsStringSync();
      expect(hub, contains('CarSpeechWeb'));
      expect(hub, contains('_speakAssistant'));
      expect(hub, contains('_ttsMuted = !_ttsMuted'));
    });

    test('chunk splits long text', () {
      final long = List.filled(20, 'Фраза номер один.').join(' ');
      final chunks = CarSpeechWeb.chunkForTest(long, maxChars: 40);
      expect(chunks.length, greaterThan(1));
      expect(chunks.every((c) => c.isNotEmpty), isTrue);
    });
  });

  group('YooKassa from tariff sheet', () {
    test('sheet calls createBillingPayment', () {
      final sheet =
          File('lib/widgets/tariff_change_sheet.dart').readAsStringSync();
      expect(sheet, contains('createBillingPayment'));
      expect(sheet, contains('Оплатить в ЮKassa'));
      expect(sheet, contains('confirmation_url'));
      expect(sheet, contains('Заявка менеджеру'));
    });
  });
}
