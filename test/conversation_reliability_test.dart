import 'package:car_soul_flutter/services/action_draft_store.dart';
import 'package:car_soul_flutter/services/api_service.dart';
import 'package:car_soul_flutter/services/voice_listen_policy.dart';
import 'package:car_soul_flutter/services/voice_session_gate.dart';
import 'package:car_soul_flutter/utils/chat_intent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('черновик заправки переживает перезапуск и не пишется сам', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const snap = ActionDraftSnapshot(
      carId: 4,
      pending: ActionDraft(kind: 'fuel', op: 'op4fuel'),
      parked: ActionDraft(kind: 'repair', op: 'op4repair', serviceName: 'Ремонт'),
    );
    await ActionDraftStore.write(prefs, snap);
    final loaded = ActionDraftStore.decode(
      prefs.getString(ActionDraftStore.key(4)),
      4,
    );
    expect(loaded?.pending?.kind, 'fuel');
    expect(loaded?.pending?.op, 'op4fuel');
    expect(loaded?.parked?.serviceName, 'Ремонт');
    expect(ActionDraftStore.decode(prefs.getString(ActionDraftStore.key(4)), 9), isNull);

    await ActionDraftStore.write(
      prefs,
      const ActionDraftSnapshot(carId: 4),
    );
    expect(prefs.getString(ActionDraftStore.key(4)), isNull);
  });

  test('привет при открытом черновике не похож на литры', () {
    expect(ChatIntent.looksLikeQuantityAttempt('Сорок'), isTrue);
    expect(ChatIntent.looksLikeQuantityAttempt('40 литров'), isTrue);
    expect(ChatIntent.looksLikeQuantityAttempt('Привет, Птичка'), isFalse);
    expect(ChatIntent.parseQuantity('Привет, Птичка').isEmpty, isTrue);
  });

  test('диалог с моделью не повторяется после 504', () {
    expect(ApiService.retriesGateway('/ai/chat'), isFalse);
    expect(ApiService.retriesGateway('/ai/command'), isFalse);
    expect(ApiService.retriesGateway('/cars/1/local-sync'), isTrue);
    const html = '<html>504 Gateway Time-out nginx/1.24.0</html>';
    expect(ApiService.looksLikeUpstreamTimeout(html), isTrue);
    final shown = ApiService.userMessage(Exception(html));
    expect(shown.toLowerCase(), isNot(contains('nginx')));
    expect(shown.toLowerCase(), isNot(contains('504')));
    expect(
      ApiService.userMessage(Exception('SocketException: Connection failed')),
      ApiService.serverUnreachableShort(),
    );
  });

  test('таймер склейки не открывает второй микрофон', () {
    final gate = VoiceSessionGate()..start();
    gate.recognizer = VoiceRecognizer.vosk;
    expect(gate.ignoreSystemStatus(), isTrue);
    expect(
      VoiceListenPolicy.relistenBlocked(
        loading: false,
        handoff: false,
        mutedNow: false,
        gotWords: false,
        systemListening: false,
        partialPending: true,
      ),
      isTrue,
    );
    expect(
      VoiceListenPolicy.scheduleBlocked(
        loading: false,
        hardMute: true,
        ttsActive: false,
        turnScheduled: false,
      ),
      isTrue,
    );
  });
}
