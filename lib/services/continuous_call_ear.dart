import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:vosk_flutter_fixed/vosk_flutter.dart';

import 'voice_endpoint.dart';
import 'voice_trace.dart';
import 'voice_turn_clock.dart';

/// Один микрофон на весь голосовой звонок.
/// Запись не отпускается между фразами и пока машина говорит:
/// в это время распознавание только ставится на паузу.
class ContinuousCallEar {
  ContinuousCallEar._();

  static final ContinuousCallEar instance = ContinuousCallEar._();

  static const _modelName = 'vosk-model-small-ru-0.22';
  static const _modelUrls = [
    'https://api.ewaz-m.ru/download/vosk-model-small-ru-0.22.zip',
    'https://alphacephei.com/vosk/models/vosk-model-small-ru-0.22.zip',
  ];

  final ModelLoader _loader = ModelLoader();
  VoskFlutterPlugin? _vosk;
  Model? _model;
  Recognizer? _recognizer;
  SpeechService? _service;
  StreamSubscription<String>? _partialSub;
  StreamSubscription<String>? _resultSub;

  Timer? _endpoint;
  final EarPhraseHold _hold = EarPhraseHold();
  String _lastEmitted = '';
  void Function(String text)? _onUtterance;
  DateTime? _heardAt;
  int _partialCount = 0;
  int _resultCount = 0;
  bool _segmentClosed = false;

  bool isRunning = false;
  bool _paused = false;
  bool _starting = false;
  int _session = 0;
  Future<void>? _warmFuture;

  /// Модель без микрофона. Иначе первый «привет» начинается, пока слух ещё грузится,
  /// и в распознавание попадает только хвост слова.
  Future<void> warm() {
    if (!Platform.isAndroid) return Future<void>.value();
    return _warmFuture ??= _warmBody();
  }

  Future<void> _warmBody() async {
    try {
      final modelPath = await _ensureModel();
      _vosk ??= VoskFlutterPlugin.instance();
      _model ??= await _vosk!.createModel(modelPath);
      _recognizer ??= await _vosk!.createRecognizer(
        model: _model!,
        sampleRate: 16000,
      );
    } catch (_) {
      _warmFuture = null;
    }
  }

  Future<bool> hasModel() => _loader.isModelAlreadyLoaded(_modelName);

  Future<String?> start({
    required void Function(String text) onUtterance,
  }) async {
    if (!Platform.isAndroid) return 'Непрерывный слух доступен на Android';
    _onUtterance = onUtterance;
    if (isRunning) {
      await resume();
      return null;
    }
    if (_starting) return null;
    _starting = true;
    final session = ++_session;
    try {
      await warm();
      if (session != _session) return 'stopped';
      if (_recognizer == null || _vosk == null) {
        return 'Микрофон не открылся';
      }
      _service ??= await _vosk!.initSpeechService(_recognizer!);
      _partialSub ??= _service!.onPartial().listen(_onPartial);
      _resultSub ??= _service!.onResult().listen(_onResult);
      if (session != _session) {
        await _release();
        return 'stopped';
      }
      final started = await _service!.start();
      if (session != _session) {
        await _release();
        return 'stopped';
      }
      if (started == false && !isRunning) {
        return 'Микрофон не открылся';
      }
      isRunning = true;
      _paused = false;
      return null;
    } catch (e) {
      return _humanError(e);
    } finally {
      _starting = false;
    }
  }

  Future<void> pause({bool flushClosed = false}) async {
    if (!isRunning) return;
    final phrase = _hold.pending.trim();
    final closed = _segmentClosed;
    _paused = true;
    _endpoint?.cancel();
    _hold.clear();
    _segmentClosed = false;
    // Уход приложения не должен съесть уже закрытую фразу.
    // Озвучка вызывает pause без flush: хвост эха в чат не попадает.
    if (flushClosed && closed && phrase.length >= 2) {
      _emit(phrase);
    }
    try {
      await _service?.setPause(paused: true);
    } catch (_) {}
  }

  Future<void> resume() async {
    if (!isRunning) return;
    final session = _session;
    _endpoint?.cancel();
    _hold.clear();
    _segmentClosed = false;
    _lastEmitted = '';
    _partialCount = 0;
    _resultCount = 0;
    _heardAt = DateTime.now();
    try {
      await _service?.reset();
      if (session != _session || !isRunning) return;
      await _service?.setPause(paused: false);
    } catch (_) {}
    if (session != _session || !isRunning) return;
    _paused = false;
  }

  /// Полностью отпускает микрофон: stop оставляет AudioRecord за приложением.
  Future<void> stop() async {
    _session++;
    _endpoint?.cancel();
    _hold.clear();
    _segmentClosed = false;
    _paused = true;
    _onUtterance = null;
    isRunning = false;
    await _release();
  }

  Future<void> _release() async {
    final service = _service;
    _service = null;
    final partialSub = _partialSub;
    final resultSub = _resultSub;
    _partialSub = null;
    _resultSub = null;
    await partialSub?.cancel();
    await resultSub?.cancel();
    if (service == null) return;
    try {
      await service.stop().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      await service.dispose().timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<String> _ensureModel() async {
    if (await _loader.isModelAlreadyLoaded(_modelName)) {
      return _loader.modelPath(_modelName);
    }
    Object? last;
    for (final url in _modelUrls) {
      try {
        return await _loader.loadFromNetwork(url);
      } catch (e) {
        last = e;
      }
    }
    throw last ?? Exception('model');
  }

  void _onPartial(String raw) {
    if (_paused || !isRunning) return;
    _partialCount++;
    final text = _phrase(raw, 'partial');
    if (text.length < 2) return;
    _heardAt ??= DateTime.now();
    // Повтор того же partial не сдвигает конец фразы: иначе шум держит микрофон.
    // Новая гипотеза заменяет черновик. Иначе каждая правка Vosk дописывается в конец.
    if (!_hold.offerPartial(text)) return;
    _segmentClosed = false;
    _arm();
  }

  void _onResult(String raw) {
    if (_paused || !isRunning) return;
    _resultCount++;
    final text = _phrase(raw, 'text');
    if (text.length < 2) return;
    _heardAt ??= DateTime.now();
    // Final Vosk — это кусок до короткой паузы, не вся реплика человека.
    _hold.offer(text);
    _segmentClosed = true;
    _arm();
  }

  void _arm() {
    VoiceTurnClock.touchSpeechEnd();
    _endpoint?.cancel();
    final delay = VoiceEndpoint.delayFor(
      _hold.pending,
      segmentClosed: _segmentClosed,
    );
    _endpoint = Timer(delay, () {
      final phrase = _hold.take();
      if (phrase.length < 2 || _paused) return;
      final heard = _heardAt;
      VoiceTrace.event(
        'stt_commit',
        reason: 'silence',
        engine: 'vosk',
        chunk: phrase.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length,
        partials: _partialCount,
        finals: _resultCount,
        listenMs: heard == null ? null : DateTime.now().difference(heard).inMilliseconds,
      );
      _partialCount = 0;
      _resultCount = 0;
      _heardAt = null;
      _emit(phrase);
    });
  }

  void _emit(String text) {
    if (text == _lastEmitted) return;
    _lastEmitted = text;
    final send = _onUtterance;
    if (send == null) return;
    send(text);
  }

  String _phrase(String raw, String key) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded[key] is String) {
        return (decoded[key] as String).trim();
      }
    } catch (_) {}
    return raw.trim();
  }

  String _humanError(Object error) {
    final text = error.toString();
    if (text.contains('Socket') || text.contains('ClientException') || text.contains('Failed host')) {
      return 'Нет сети, чтобы один раз скачать слух';
    }
    return 'Слух не подготовился';
  }
}
