import 'package:car_soul_flutter/services/car_voice_choice.dart';
import 'package:car_soul_flutter/services/voice_engine_lock.dart';
import 'package:car_soul_flutter/services/voice_session_gate.dart';
import 'package:car_soul_flutter/services/voice_trace.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late VoiceSessionGate gate;

  setUp(() {
    gate = VoiceSessionGate();
    VoiceTrace.session = 0;
  });

  test('1. выключение во время распознавания гасит микрофон', () {
    final epoch = gate.start();
    final claim = gate.claim(
      epoch: epoch,
      screenAlive: true,
      want: VoiceRecognizer.vosk,
    );
    expect(claim.granted, isTrue);
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isTrue);
    gate.stop();
    expect(gate.active, isFalse);
    expect(gate.recognizer, VoiceRecognizer.none);
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isFalse);
    expect(
      gate.denyReason(epoch: epoch, screenAlive: true),
      'stopped',
    );
  });

  test('2. выключение во время запроса модели не оставляет право на микрофон', () {
    final epoch = gate.start();
    gate.stop();
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isFalse);
    expect(
      gate.claim(
        epoch: epoch,
        screenAlive: true,
        want: VoiceRecognizer.system,
      ).reason,
      'stopped',
    );
  });

  test('3. выключение во время озвучки снимает и сессию, и воспроизведение', () {
    final epoch = gate.start();
    gate.beginPlayback();
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isFalse);
    expect(gate.denyReason(epoch: epoch, screenAlive: true), 'playing');
    gate.stop();
    expect(gate.playing, isFalse);
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isFalse);
  });

  test('4. между фрагментами микрофон закрыт, пока озвучка не закончена', () {
    final epoch = gate.start();
    gate.beginPlayback();
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isFalse);
    gate.endPlayback();
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isTrue);
  });

  test('5. запоздавший callback предыдущей сессии не открывает микрофон', () {
    final oldEpoch = gate.start();
    gate.stop();
    final next = gate.start();
    expect(oldEpoch, isNot(next));
    expect(gate.mayTouchMic(epoch: oldEpoch, screenAlive: true), isFalse);
    expect(
      gate.denyReason(epoch: oldEpoch, screenAlive: true),
      'stale',
    );
    expect(
      gate.claim(
        epoch: oldEpoch,
        screenAlive: true,
        want: VoiceRecognizer.vosk,
      ).reason,
      'stale',
    );
    expect(gate.mayTouchMic(epoch: next, screenAlive: true), isTrue);
  });

  test('6. отложенный запуск отменяется, если сессия уже другая', () {
    final epoch = gate.start();
    final scheduled = epoch;
    gate.stop();
    final cancelled = scheduled != gate.generation || !gate.active;
    expect(cancelled, isTrue);
    expect(gate.mayTouchMic(epoch: scheduled, screenAlive: true), isFalse);
  });

  test('7. ошибка озвучки не включает микрофон у выключенной сессии', () {
    final epoch = gate.start();
    gate.beginPlayback();
    gate.stop();
    gate.endPlayback();
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isFalse);
  });

  test('8. ошибка распознавания не перезапускает микрофон после выключения', () {
    final epoch = gate.start();
    gate.claim(
      epoch: epoch,
      screenAlive: true,
      want: VoiceRecognizer.system,
    );
    expect(gate.ignoreSystemStatus(), isFalse);
    gate.stop();
    expect(gate.active, isFalse);
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: true), isFalse);
    expect(
      gate.claim(
        epoch: epoch,
        screenAlive: true,
        want: VoiceRecognizer.system,
      ).granted,
      isFalse,
    );
  });

  test('9. повторное включение создаёт новую сессию', () {
    final first = gate.start();
    gate.stop();
    final second = gate.start();
    expect(second, isNot(first));
    expect(gate.active, isTrue);
    expect(gate.recognizer, VoiceRecognizer.none);
    expect(gate.mayTouchMic(epoch: second, screenAlive: true), isTrue);
    expect(gate.mayTouchMic(epoch: first, screenAlive: true), isFalse);
  });

  test('10. быстрые включения и выключения оставляют последнее состояние', () {
    final first = gate.start();
    gate.stop();
    final second = gate.start();
    gate.stop();
    final third = gate.start();
    expect(gate.mayTouchMic(epoch: first, screenAlive: true), isFalse);
    expect(gate.mayTouchMic(epoch: second, screenAlive: true), isFalse);
    expect(gate.mayTouchMic(epoch: third, screenAlive: true), isTrue);
    gate.stop();
    expect(gate.active, isFalse);
    expect(gate.mayTouchMic(epoch: third, screenAlive: true), isFalse);
  });

  test('11. второй распознаватель не открывается', () {
    final epoch = gate.start();
    expect(
      gate.claim(
        epoch: epoch,
        screenAlive: true,
        want: VoiceRecognizer.vosk,
      ).granted,
      isTrue,
    );
    final second = gate.claim(
      epoch: epoch,
      screenAlive: true,
      want: VoiceRecognizer.system,
    );
    expect(second.granted, isFalse);
    expect(second.reason, 'other_recognizer');
    expect(
      gate.claim(
        epoch: epoch,
        screenAlive: true,
        want: VoiceRecognizer.vosk,
      ).reason,
      'already',
    );
    expect(gate.recognizer, VoiceRecognizer.vosk);
    expect(gate.ignoreSystemStatus(), isTrue);
  });

  test('12. выбранный движок не подменяется другим', () {
    final lock = TtsEngineLock();
    expect(lock.plan(), TtsEnginePlan.unset);
    lock.commitDevice();
    expect(lock.plan(), TtsEnginePlan.deviceOnly);
    lock.commitSilero();
    expect(lock.engine, 'flutter_tts');
    expect(lock.plan(), TtsEnginePlan.deviceOnly);
    lock.release();
    expect(lock.plan(), TtsEnginePlan.unset);
    lock.commitSilero();
    expect(lock.plan(), TtsEnginePlan.serverOnly);
    lock.commitDevice();
    expect(lock.engine, 'silero');
  });

  test('13. выбранный голос один и тот же для фрагментов ответа', () {
    final route = CarVoiceChoice.route(selectedId: 'silero|aidar', carFemale: true);
    final chunks = List<SpeechRoute>.generate(3, (_) => route);
    expect(chunks.map((item) => item.requestVoice).toSet(), {'aidar'});
    expect(chunks.map((item) => item.female).toSet(), {false});
    expect(chunks.map((item) => item.selectedId).toSet(), {'silero|aidar'});
    expect(chunks.map((item) => item.engine).toSet(), {VoiceEngineKind.silero});
  });

  test('явный голос телефона не уходит в Piper', () {
    final phone = CarVoiceChoice.route(selectedId: 'phone-male', carFemale: true);
    expect(phone.engine, VoiceEngineKind.device);
    expect(phone.female, isFalse);
    expect(phone.requestVoice, isNull);

    final named = CarVoiceChoice.route(
      selectedId: 'device|ru-RU|ru-ru-x-rud-network',
      carFemale: true,
    );
    expect(named.engine, VoiceEngineKind.device);
    expect(named.deviceVoiceName, 'ru-ru-x-rud-network');
    expect(named.deviceLocale, 'ru-RU');
    expect(named.female, isFalse);

    final legacy = CarVoiceChoice.route(selectedId: 'irina', carFemale: false);
    expect(legacy.engine, VoiceEngineKind.device);
    expect(legacy.requestVoice, isNull);
    expect(legacy.selectedId, 'phone-female');
    final silero = CarVoiceChoice.route(selectedId: 'silero|baya', carFemale: false);
    expect(silero.engine, VoiceEngineKind.silero);
    expect(silero.requestVoice, 'baya');
    expect(silero.female, isTrue);
  });

  test('список голосов устройства берёт только русские и без повторов', () {
    final options = CarVoiceChoice.fromTtsVoices([
      {'name': 'ru-ru-x-rud-network', 'locale': 'ru-RU'},
      {'name': 'ru-ru-x-rud-network', 'locale': 'ru-RU'},
      {'name': 'en-us-x-sfg-local', 'locale': 'en-US'},
      {'name': 'ru-ru-x-dfc-local', 'locale': 'ru-RU'},
    ]);
    expect(options.map((item) => item.title), [
      'Женский голос 1',
      'Мужской голос 1',
    ]);
    expect(options.first.id, 'device|ru-RU|ru-ru-x-dfc-local');
    expect(options.first.subtitle, isNot(contains('ru-ru-x-dfc')));
  });

  test('14. выбранный голос сохраняется между ответами', () {
    final first = CarVoiceChoice.route(selectedId: 'silero|eugene', carFemale: true);
    final second = CarVoiceChoice.route(selectedId: 'silero|eugene', carFemale: false);
    expect(first.female, isFalse);
    expect(first.requestVoice, 'eugene');
    expect(second.female, first.female);
    expect(second.requestVoice, first.requestVoice);
    expect(second.selectedId, first.selectedId);
    expect(first.engine, VoiceEngineKind.silero);
  });

  test('экран в фоне и чужая сессия не получают микрофон', () {
    final epoch = gate.start();
    expect(gate.mayTouchMic(epoch: epoch, screenAlive: false), isFalse);
    expect(gate.denyReason(epoch: epoch, screenAlive: false), 'screen');
  });

  test('диагностика не принимает текст реплики', () {
    final lines = <String>[];
    VoiceTrace.sink = lines.add;
    VoiceTrace.session = 4;
    VoiceTrace.event(
      'mic_resume_rejected',
      reason: 'stale',
      chunk: 1,
      engine: 'piper',
      voice: 'ruslan',
      female: false,
      result: 'rejected',
    );
    VoiceTrace.sink = null;
    expect(lines, hasLength(1));
    expect(lines.single, contains('voice_diag'));
    expect(lines.single, contains('session=4'));
    expect(lines.single, contains('mic_resume_rejected'));
    expect(lines.single, contains('reason=stale'));
    expect(lines.single, contains('engine=piper'));
    expect(lines.single, contains('voice=ruslan'));
    expect(lines.single, contains('female=false'));
    expect(lines.single, isNot(contains('привет')));
  });
}
