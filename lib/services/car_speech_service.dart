import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service.dart';
import 'car_speech_personality.dart';
import 'car_voice_choice.dart';
import 'car_voice_wave.dart';
import 'speech_russian.dart';
import 'voice_engine_lock.dart';
import 'voice_trace.dart';
import 'voice_turn_clock.dart';
import '../navigation/speech_turn_priority.dart';

/// Озвучка машины: **один голос по полу** (Piper на сервере или закреплённый системный).
class CarSpeechService {
  CarSpeechService() {
    _alive.add(this);
  }

  /// Один системный синтез на приложение. Второй FlutterTts забирает
  /// колбэки у хаба, и выбранный голос начинает говорить поверх примера.
  static final FlutterTts sharedDeviceTts = FlutterTts();
  static final Set<CarSpeechService> _alive = <CarSpeechService>{};

  /// Пока в настройках звучит пример, ответы машины в выбранном голосе молчат.
  static bool suppressNonPreview = false;

  /// Навигационная фраза держит голос, обычная реплика её не обрывает.
  static final SpeechTurnPriority turnPriority = SpeechTurnPriority();

  static String _voicePrefsKey(int carId, bool female) =>
      'carsoul_tts_v3_c${carId}_${female ? 'f' : 'm'}';

  static const _prefsLocaleSuffix = '_locale';

  final FlutterTts _deviceTts = CarSpeechService.sharedDeviceTts;
  final AudioPlayer _player = AudioPlayer();

  VoidCallback? _onStart;
  VoidCallback? _onComplete;
  VoidCallback? _onCancel;
  void Function(Object?)? _onError;

  int _speakGeneration = 0;
  int _piperPlayGeneration = 0;
  int _piperHandledGen = -1;
  bool _holdPlaybackComplete = false;
  bool _useDeviceHandlers = false;
  int _wavEpoch = 0;
  final List<File> _openWavs = [];

  /// Живой фрагмент сдвигает сторож. Зависшая озвучка его не сдвигает.
  void Function()? onAudibleChunk;

  final TtsEngineLock engineLock = TtsEngineLock();
  String _piperFailReason = 'piper_error';
  String? _appliedVoiceId;

  void releaseEngineLock() => engineLock.release();

  StreamSubscription<Duration>? _positionSub;
  int _wordIndex = 0;
  List<String> _words = const [];

  Future<void> init({
    required VoidCallback onStart,
    required VoidCallback onComplete,
    required VoidCallback onCancel,
    required void Function(Object?) onError,
    void Function(String text, int start, int end, String word)? onWord,
  }) async {
    _onStart = onStart;
    _onComplete = onComplete;
    _onCancel = onCancel;
    _onError = onError;

    await _deviceTts.setLanguage('ru-RU');
    await _deviceTts.awaitSpeakCompletion(true);
    await _deviceTts.setSpeechRate(0.52);
    await _deviceTts.setPitch(1.04);
    await _deviceTts.setVolume(1.0);

    _deviceTts.setStartHandler(() {
      if (suppressNonPreview || !_useDeviceHandlers) return;
      _onStart?.call();
    });
    _deviceTts.setCompletionHandler(() {
      if (suppressNonPreview || !_useDeviceHandlers) return;
      _onComplete?.call();
    });
    _deviceTts.setCancelHandler(() {
      if (suppressNonPreview || !_useDeviceHandlers) return;
      _onCancel?.call();
    });
    _deviceTts.setErrorHandler((m) {
      if (suppressNonPreview || !_useDeviceHandlers) return;
      _onError?.call(m);
    });
    if (onWord != null) {
      _deviceTts.setProgressHandler((text, start, end, word) {
        if (suppressNonPreview || !_useDeviceHandlers) return;
        onWord(text, start, end, word);
      });
    }

    _player.playerStateStream.listen((state) {
      if (state.processingState != ProcessingState.completed) return;
      final playGen = _piperPlayGeneration;
      if (playGen == 0 || playGen != _speakGeneration) return;
      if (_holdPlaybackComplete || _piperHandledGen == playGen) return;
      _stopPositionPump();
      _onComplete?.call();
    });
  }

  /// [female] — пол машины, если в настройках выбран «как у пола».
  /// [voiceId] — явный голос (terra, irina, mari, ruslan) или auto.
  Future<bool> speak(
    String text, {
    ApiService? api,
    bool female = true,
    int carId = 0,
    String? voiceId,
    bool allowDeviceFallback = true,
    String? moodKey,
    CarSpeechMessageKind? messageKind,
    bool preview = false,
    bool navigation = false,
  }) async {
    if (!preview && suppressNonPreview) return false;
    if (!preview && turnPriority.blocksCasual(navigation: navigation)) {
      return false;
    }
    if (navigation) turnPriority.hold(const Duration(seconds: 8));
    if (preview) {
      suppressNonPreview = true;
      await _haltOthers();
    }
    _useDeviceHandlers = false;
    await stop(reason: 'replaced');
    final speakGen = _speakGeneration;
    if (text.trim().isEmpty) return false;

    final clean = cleanForSpeech(text);
    var chosen = voiceId ?? await CarVoiceChoice.selectedId();
    if (voiceId == null && carId > 0) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('car_${carId}_car_gender') ?? '';
        if (CarVoiceChoice.explicitPersona(raw) != null) {
          final aligned = await CarVoiceChoice.alignStoredVoice(
            carId: carId,
            genderRaw: raw,
          );
          if (aligned.gap) {
            VoiceTrace.event(
              'tts_failed',
              engine: CarVoiceChoice.engineOf(chosen).name,
              voice: chosen,
              female: female,
              reason: 'voice_gender_unavailable',
              result: 'no_fallback',
            );
            return false;
          }
          chosen = aligned.voiceId;
        }
      } catch (_) {}
    }
    if (speakGen != _speakGeneration) return false;
    if (_appliedVoiceId != chosen) {
      engineLock.release();
      _appliedVoiceId = chosen;
    }
    final route = CarVoiceChoice.route(selectedId: chosen, carFemale: female);
    VoiceTurnClock.mark('tts_request_start');
    VoiceTrace.event(
      'tts_voice_selected',
      voice: route.requestVoice ?? route.selectedId,
      female: route.female,
      reason: route.engine.name,
    );
    if (route.engine == VoiceEngineKind.device) {
      VoiceTrace.event(
        'tts_provider_selected',
        engine: 'flutter_tts',
        voice: route.selectedId,
        female: route.female,
        deviceVoice: route.deviceVoiceName,
        reason: 'selected',
      );
      final spoke = await _speakDevice(
        clean,
        route: route,
        carId: carId,
        moodKey: moodKey,
        messageKind: messageKind,
        preview: preview,
      );
      if (!spoke) return false;
      engineLock.commitDevice();
      return true;
    }
    VoiceTrace.event(
      'tts_provider_selected',
      engine: 'silero',
      voice: route.requestVoice ?? 'aidar',
      female: route.female,
      reason: 'selected',
    );
    if (!await _sileroServerReady(api)) {
      _piperFailReason = 'silero_not_on_server';
      VoiceTrace.event(
        'tts_failed',
        engine: 'silero',
        voice: route.requestVoice ?? 'aidar',
        female: route.female,
        reason: _piperFailReason,
        result: 'no_fallback',
      );
      return false;
    }
    if (await _tryPiperServer(
      clean,
      api: api,
      female: route.female,
      voice: route.requestVoice,
    )) {
      engineLock.commitSilero();
      return true;
    }
    if (speakGen != _speakGeneration) return false;
    VoiceTrace.event(
      'tts_failed',
      engine: 'silero',
      voice: route.requestVoice ?? 'aidar',
      female: route.female,
      reason: _piperFailReason,
      result: 'no_fallback',
    );
    return false;
  }

  bool? _sileroReady;
  DateTime? _sileroReadyAt;

  Future<bool> _sileroServerReady(ApiService? api) async {
    if (api == null) return false;
    final at = _sileroReadyAt;
    if (_sileroReady != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 2)) {
      return _sileroReady!;
    }
    try {
      final data = await api.get('/ai/voices');
      final voices = data['voices'];
      final ready = voices is List &&
          voices.any((item) => item is Map && item['engine'] == 'silero');
      _sileroReady = ready;
      _sileroReadyAt = DateTime.now();
      return ready;
    } catch (_) {
      _sileroReady = false;
      _sileroReadyAt = DateTime.now();
      return false;
    }
  }

  Future<bool> _speakDevice(
    String clean, {
    required SpeechRoute route,
    required int carId,
    String? moodKey,
    CarSpeechMessageKind? messageKind,
    bool preview = false,
  }) async {
    final deviceVoice = await _applyLockedDeviceVoice(
      female: route.female,
      carId: carId,
      forcedName: route.deviceVoiceName,
      forcedLocale: route.deviceLocale,
    );
    final asked = route.deviceVoiceName;
    if (asked != null && asked.isNotEmpty && deviceVoice == null) {
      return false;
    }
    if (preview) {
      await _deviceTts.awaitSpeakCompletion(true);
      await _deviceTts.setSpeechRate(0.5);
      await _deviceTts.setPitch(1.0);
      await _deviceTts.setVolume(1.0);
      _useDeviceHandlers = false;
      final before = _speakGeneration;
      await _speakByPhrases(
        clean,
        voice: route.selectedId,
        female: route.female,
        deviceVoice: deviceVoice,
        phrases: [clean],
        gapMs: 0,
      );
      return _speakGeneration == before + 1;
    }
    _useDeviceHandlers = true;
    if (!Platform.isAndroid) {
      await _deviceTts.setSpeechRate(0.52);
      await _deviceTts.setPitch(1.0);
      final before = _speakGeneration;
      await _speakByPhrases(
        clean,
        voice: route.selectedId,
        female: route.female,
        deviceVoice: deviceVoice,
      );
      return _speakGeneration == before + 1;
    }
    final askedAt = DateTime.now();
    final delivery = await CarSpeechPersonality.forCar(
      carId: carId,
      text: clean,
      moodKey: moodKey,
      voiceId: deviceVoice ?? route.selectedId,
      kind: messageKind,
      female: route.female,
    );
    await _deviceTts.setSpeechRate(delivery.flutterRate);
    await _deviceTts.setPitch(delivery.pitch);
    VoiceTrace.event(
      'tts_delivery',
      engine: 'flutter_tts',
      voice: delivery.voiceId,
      female: delivery.female,
      deviceVoice: deviceVoice,
      personality: delivery.personality,
      mood: delivery.moodKey,
      kind: delivery.kindName,
      rate: delivery.androidRate.toStringAsFixed(2),
      pitch: delivery.pitch.toStringAsFixed(2),
      reason: delivery.moodApplied ? 'mood_on' : 'mood_off',
    );
    final before = _speakGeneration;
    await _speakByPhrases(
      clean,
      voice: route.selectedId,
      female: route.female,
      deviceVoice: deviceVoice,
      phrases: CarSpeechPersonality.deviceChunks(clean),
      gapMs: delivery.gapMs,
      delivery: delivery,
      synthMs: DateTime.now().difference(askedAt).inMilliseconds,
    );
    return _speakGeneration == before + 1;
  }

  /// Piper на VPS. Первая фраза начинает звучать сразу, следующая готовится во время неё.
  Future<bool> _tryPiperServer(
    String text, {
    ApiService? api,
    required bool female,
    String? voice,
  }) async {
    if (api == null) {
      _piperFailReason = 'no_api';
      return false;
    }
    final chunks = _chunksOfClean(text);
    if (chunks.isEmpty) {
      _piperFailReason = 'empty_text';
      return false;
    }
    _piperFailReason = 'empty_wav';

    Future<List<int>?> fetch(String chunk) {
      return api.postBinary(
        '/ai/speech',
        {
          'text': chunk,
          'female': female,
          'engine': 'silero',
          if (voice != null) 'voice': voice,
        },
        timeout: const Duration(seconds: 20),
      );
    }

    var acceptFiles = true;
    final mine = <File>[];
    Future<File?> materialize(List<int>? bytes) async {
      final epoch = _wavEpoch;
      if (!wavPayloadUsable(bytes)) return null;
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/carsoul_voice_${DateTime.now().microsecondsSinceEpoch}.wav',
      );
      await file.writeAsBytes(bytes!, flush: true);
      if (!acceptFiles || epoch != _wavEpoch) {
        await _discardWav(file);
        return null;
      }
      mine.add(file);
      _openWavs.add(file);
      if (!acceptFiles || epoch != _wavEpoch) {
        await _discardWav(file);
        return null;
      }
      return file;
    }

    // Повтор вместо телефонного голоса: иначе тембр меняется посреди разговора.
    // Файл пишется, пока играет предыдущая фраза, чтобы стык был короче.
    var synthStarted = DateTime.now().millisecondsSinceEpoch;
    var pending = fetch(chunks.first).then((bytes) async {
      if (!wavPayloadUsable(bytes)) {
        bytes = await fetch(chunks.first);
      }
      return materialize(bytes);
    });
    _holdPlaybackComplete = true;
    var played = false;
    var gen = _speakGeneration;
    var previousEndedAt = 0;
    try {
      for (var i = 0; i < chunks.length; i++) {
        final file = await pending;
        final synthMs = DateTime.now().millisecondsSinceEpoch - synthStarted;
        if (gen != _speakGeneration) return played;
        if (i + 1 < chunks.length) {
          final next = chunks[i + 1];
          synthStarted = DateTime.now().millisecondsSinceEpoch;
          pending = fetch(next).then(materialize);
        }
        if (file == null) {
          _piperFailReason = 'empty_wav';
          VoiceTrace.event(
            'tts_failed',
            engine: 'silero',
            voice: voice ?? 'auto',
            female: female,
            chunk: i,
            reason: 'empty_wav',
            result: played ? 'partial' : 'fail',
          );
          if (!played && i == 0) return false;
          break;
        }
        final first = !played;
        if (first) {
          gen = ++_speakGeneration;
          _piperPlayGeneration = gen;
          _words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
          _wordIndex = 0;
          _useDeviceHandlers = false;
          VoiceTurnClock.mark('tts_first_audio');
          _onStart?.call();
          CarVoiceWave.instance.speaking();
          played = true;
        }
        if (gen != _speakGeneration) return true;
        await _player.setFilePath(file.path);
        await _player.seek(Duration.zero);
        if (gen != _speakGeneration) return true;
        if (!first && previousEndedAt > 0) {
          VoiceTurnClock.noteChunkGap(
            VoiceTurnClock.clock() - previousEndedAt,
          );
        }
        _startPositionPump();
        // play() часто возвращается в момент старта. Ждём конец именно этого
        // файла: старое completed сразу после seek(0) не считаем.
        final done = _player.playerStateStream.firstWhere((state) {
          if (gen != _speakGeneration) return true;
          final dur = _player.duration?.inMilliseconds ?? 0;
          if (state.processingState != ProcessingState.completed || dur < 80) {
            return false;
          }
          return _player.position.inMilliseconds + 150 >= dur;
        });
        final playStarted = DateTime.now().millisecondsSinceEpoch;
        await _player.play();
        if (first) VoiceTurnClock.mark('playback_start');
        VoiceTrace.event(
          'playback_started',
          engine: 'silero',
          voice: voice ?? 'auto',
          female: female,
          chunk: i,
          synthMs: synthMs,
          result: 'ok',
        );
        onAudibleChunk?.call();
        try {
          await done.timeout(const Duration(seconds: 45));
          VoiceTrace.event(
            'playback_completed',
            engine: 'silero',
            voice: voice ?? 'auto',
            female: female,
            chunk: i,
            synthMs: synthMs,
            playMs: DateTime.now().millisecondsSinceEpoch - playStarted,
            result: 'ok',
          );
        } on TimeoutException {
          if (gen != _speakGeneration) return true;
          try {
            await _player.stop();
          } catch (_) {}
          await _discardWav(file);
          break;
        }
        if (gen != _speakGeneration) return true;
        previousEndedAt = VoiceTurnClock.clock();
        await _discardWav(file);
      }
    } catch (e) {
      _piperFailReason = 'silero_error';
      VoiceTrace.event(
        'tts_failed',
        engine: 'silero',
        voice: voice ?? 'auto',
        female: female,
        reason: 'silero_error',
        result: played ? 'partial' : 'fail',
      );
      if (!played) return false;
    } finally {
      acceptFiles = false;
      if (played && gen == _speakGeneration) {
        _piperHandledGen = gen;
      }
      _holdPlaybackComplete = false;
      for (final file in List<File>.from(mine)) {
        if (_openWavs.contains(file)) await _discardWav(file);
      }
    }
    if (played && gen == _speakGeneration) {
      _stopPositionPump();
      VoiceTrace.event(
        'playback_completed',
        engine: 'silero',
        voice: voice ?? 'auto',
        female: female,
        result: 'ok',
      );
      VoiceTurnClock.finish('playback_complete');
      _onComplete?.call();
    }
    return played;
  }

  static List<String> _chunksOfClean(String text) {
    final t = text.trim();
    if (t.isEmpty) return const [];
    final parts = t.split(RegExp(r'(?<=[.!?…])\s+'));
    final out = <String>[];
    for (final part in parts) {
      var s = part.trim();
      if (s.isEmpty) continue;
      while (s.length > 140) {
        var cut = s.lastIndexOf(',', 140);
        if (cut < 40) cut = s.lastIndexOf(' ', 140);
        if (cut < 40) cut = 140;
        final head = s.substring(0, cut).trim();
        if (head.isNotEmpty) out.add(head);
        s = s.substring(cut).replaceFirst(RegExp(r'^[\s,]+'), '');
      }
      if (s.isNotEmpty) out.add(s);
    }
    if (out.isNotEmpty && out.first.length > 80) {
      final first = out.first;
      final cut = first.indexOf(',', 24);
      if (cut > 0 && cut < 80 && first.length - cut > 20) {
        out
          ..removeAt(0)
          ..insertAll(0, [
            first.substring(0, cut + 1).trim(),
            first.substring(cut + 1).trim(),
          ]);
      }
    }
    return out;
  }

  Future<void> _speakByPhrases(
    String text, {
    required String voice,
    required bool female,
    String? deviceVoice,
    List<String>? phrases,
    int gapMs = 260,
    CarSpeechDelivery? delivery,
    int? synthMs,
  }) async {
    final spokenPhrases = phrases ?? splitPhrases(text);
    if (spokenPhrases.isEmpty) return;

    final gen = ++_speakGeneration;

    VoiceTurnClock.mark('tts_first_audio');
    VoiceTurnClock.mark('playback_start');
    _onStart?.call();
    CarVoiceWave.instance.speaking();
    onAudibleChunk?.call();

    try {
      for (var i = 0; i < spokenPhrases.length; i++) {
        if (gen != _speakGeneration) return;
        final spokenAt = DateTime.now().millisecondsSinceEpoch;
        VoiceTrace.event(
          'playback_started',
          engine: 'flutter_tts',
          voice: voice,
          female: female,
          deviceVoice: deviceVoice,
          chunk: i,
          synthMs: i == 0 ? synthMs : null,
          personality: delivery?.personality,
          mood: delivery?.moodKey,
          kind: delivery?.kindName,
          rate: delivery?.androidRate.toStringAsFixed(2),
          pitch: delivery?.pitch.toStringAsFixed(2),
          result: 'ok',
        );
        if (i > 0) onAudibleChunk?.call();
        await _deviceTts.speak(spokenPhrases[i]);
        VoiceTrace.event(
          'playback_completed',
          engine: 'flutter_tts',
          voice: voice,
          female: female,
          deviceVoice: deviceVoice,
          chunk: i,
          playMs: DateTime.now().millisecondsSinceEpoch - spokenAt,
          personality: delivery?.personality,
          mood: delivery?.moodKey,
          kind: delivery?.kindName,
          rate: delivery?.androidRate.toStringAsFixed(2),
          pitch: delivery?.pitch.toStringAsFixed(2),
          result: 'ok',
        );
        if (gen != _speakGeneration) return;
        if (i < spokenPhrases.length - 1 && gapMs > 0) {
          await Future<void>.delayed(Duration(milliseconds: gapMs));
        }
      }
      if (gen == _speakGeneration) {
        VoiceTrace.event(
          'playback_completed',
          engine: 'flutter_tts',
          voice: voice,
          female: female,
          result: 'ok',
        );
        VoiceTurnClock.finish('playback_complete');
        _onComplete?.call();
      }
    } catch (e) {
      if (gen == _speakGeneration) {
        _onError?.call(e);
      }
    }
  }

  static bool _voiceNameMatchesGender(String name, bool female) {
    final timbre = CarVoiceChoice.timbreOf('${CarVoiceChoice.devicePrefix}ru|$name');
    if (timbre == 'female') return female;
    if (timbre == 'male') return !female;
    return false;
  }

  /// Первый запуск — выбрать лучший RU-голос под пол; дальше только он (prefs).
  Future<List<CarVoiceOption>> deviceVoiceOptions() async {
    try {
      return CarVoiceChoice.fromTtsVoices(await _deviceTts.getVoices);
    } catch (_) {
      return const [];
    }
  }

  Future<String?> _applyLockedDeviceVoice({
    required bool female,
    required int carId,
    String? forcedName,
    String? forcedLocale,
  }) async {
    if (forcedName != null && forcedName.isNotEmpty) {
      final locale = (forcedLocale == null || forcedLocale.isEmpty)
          ? 'ru-RU'
          : forcedLocale;
      if (!await _setExactDeviceVoice(forcedName, locale)) return null;
      return forcedName;
    }
    final prefs = await SharedPreferences.getInstance();
    final key = _voicePrefsKey(carId, female);
    final saved = prefs.getString(key);
    final savedLocale =
        prefs.getString('$key$_prefsLocaleSuffix') ?? 'ru-RU';
    if (saved != null &&
        saved.isNotEmpty &&
        _voiceNameMatchesGender(saved, female)) {
      await _deviceTts.setVoice({'name': saved, 'locale': savedLocale});
      return saved;
    }

    final picked = await _pickInitialRuVoice(female: female);
    if (picked == null) return null;
    await _deviceTts.setVoice(picked);
    await prefs.setString(key, '${picked['name']}');
    await prefs.setString('$key$_prefsLocaleSuffix', '${picked['locale']}');
    return picked['name'];
  }

  Future<Map<String, String>?> _pickInitialRuVoice({
    required bool female,
  }) async {
    try {
      final raw = await _deviceTts.getVoices;
      if (raw is! List) return null;

      int score(Map v) {
        final name = '${v['name'] ?? ''}'.toLowerCase();
        final locale = '${v['locale'] ?? ''}'.toLowerCase();
        if (!locale.startsWith('ru')) return -1;
        if (!_voiceNameMatchesGender(name, female)) return -1;
        var s = 0;
        if (name.contains('network')) s += 40;
        if (name.contains('neural')) s += 35;
        if (name.contains('premium')) s += 30;
        if (female) {
          if (name.contains('irina')) s += 80;
          if (name.contains('female')) s += 35;
          if (name.contains('dariya') ||
              name.contains('svetlana') ||
              name.contains('rue')) {
            s += 30;
          }
        } else {
          if (name.contains('denis')) s += 80;
          if (name.contains('male')) s += 35;
          if (name.contains('dmitry') ||
              name.contains('ruslan') ||
              name.contains('rud') ||
              name.contains('ruf')) {
            s += 30;
          }
        }
        return s;
      }

      Map? best;
      var bestScore = -1;
      for (final v in raw) {
        if (v is! Map) continue;
        final s = score(v);
        if (s > bestScore) {
          bestScore = s;
          best = v;
        }
      }
      if (best == null || bestScore < 0) return null;
      return {
        'name': '${best['name']}',
        'locale': '${best['locale'] ?? 'ru-RU'}',
      };
    } catch (_) {
      return null;
    }
  }

  void _startPositionPump() {
    _stopPositionPump();
    _positionSub = _player.positionStream.listen((pos) {
      final dur = _player.duration;
      if (dur == null || dur.inMilliseconds <= 0 || _words.isEmpty) return;
      final ratio = pos.inMilliseconds / dur.inMilliseconds;
      final idx = (ratio * _words.length).floor().clamp(0, _words.length - 1);
      if (idx != _wordIndex) {
        _wordIndex = idx;
        CarVoiceWave.instance.onSpokenWord(_words[idx]);
      }
    });
  }

  void _stopPositionPump() {
    unawaited(_positionSub?.cancel());
    _positionSub = null;
  }

  Future<void> _haltOthers() async {
    for (final other in List<CarSpeechService>.from(_alive)) {
      if (identical(other, this)) continue;
      try {
        await other.stop(reason: 'preview');
      } catch (_) {}
    }
  }

  Future<bool> _setExactDeviceVoice(String name, String locale) async {
    final exact = await _deviceTts.setVoice({'name': name, 'locale': locale});
    if (exact == 1 || exact == true) return true;
    final raw = await _deviceTts.getVoices;
    if (raw is! List) return false;
    for (final item in raw) {
      if (item is! Map) continue;
      if ('${item['name'] ?? ''}' != name) continue;
      final tag = '${item['locale'] ?? ''}'.trim();
      if (tag.isEmpty) continue;
      final again = await _deviceTts.setVoice({'name': name, 'locale': tag});
      if (again == 1 || again == true) return true;
    }
    return false;
  }

  Future<void> stop({String reason = 'stop'}) async {
    _speakGeneration++;
    _wavEpoch++;
    _piperPlayGeneration = 0;
    _useDeviceHandlers = false;
    _stopPositionPump();
    final leftover = List<File>.from(_openWavs);
    _openWavs.clear();
    VoiceTrace.event('playback_stopped', reason: reason);
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _deviceTts.stop();
    } catch (_) {}
    for (final file in leftover) {
      await _discardWav(file);
    }
  }

  Future<void> _discardWav(File file) async {
    _openWavs.remove(file);
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  static bool wavPayloadUsable(List<int>? bytes) =>
      bytes != null && bytes.length >= 64;

  static List<String> phraseChunks(String text) => _chunksOfClean(text);

  Future<void> dispose() async {
    _alive.remove(this);
    await stop();
    await _player.dispose();
  }

  static String cleanForSpeech(String text) {
    var t = text
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'https?://\S+'), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'Closure:\s*\([^)]*\)\s*=>[^.!?]*', caseSensitive: false), ' ')
        .replaceAll(RegExp(r"Function\s+'[^']+'", caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b(static\.|from Function)\b', caseSensitive: false), ' ')
        .replaceAll(
          RegExp(
            r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE00}-\u{FE0F}\u{200D}\u{20E3}]',
            unicode: true,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[★☆♥❤♡✓✔✕✖❖◆●○■□▪▫※❀✿🤝]'), ' ')
        .replaceAll(RegExp(r'[*_#>`]'), ' ')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u202F', ' ')
        .replaceAll('\u2009', ' ')
        .replaceAll(RegExp(r'[~∼〜≈]\s*(?=\d)'), 'около ')
        .replaceAll(RegExp(r'[~∼〜`^]'), ' ')
        .replaceAll(RegExp(r'\s*[→⇒➜►▶•]\s*'), ', ')
        .replaceAll(RegExp(r'(?<![0-9A-Za-zА-Яа-яЁё])[−–-](?=\d)'), 'минус ')
        .replaceAll(RegExp(r'[—–−]'), ', ')
        .replaceAll(RegExp(r'\s[-–]\s'), ', ')
        .replaceAll('\$', ' ');
    t = t
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final latinNoise = RegExp(
      r'\b(Closure|Function|static|async|await|null|true|false)\b',
      caseSensitive: false,
    );
    while (latinNoise.hasMatch(t)) {
      t = t.replaceAll(latinNoise, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    final low = t.toLowerCase();
    if (low.contains('gateway time') ||
        low.contains('nginx/') ||
        low.contains('traceback') ||
        low.contains('<html')) {
      return 'Повтори через несколько секунд.';
    }
    return SpeechRussian.prepare(t);
  }

  static List<String> splitPhrases(String text) {
    final t = cleanForSpeech(text);
    if (t.isEmpty) return const [];
    final parts = t.split(RegExp(r'(?<=[.!?…])\s+'));
    final out = <String>[];
    for (final p in parts) {
      final s = p.trim();
      if (s.isEmpty) continue;
      if (s.length <= 140) {
        out.add(s);
        continue;
      }
      final chunks = s.split(RegExp(r'(?<=[,;])\s+'));
      for (final c in chunks) {
        final x = c.trim();
        if (x.isNotEmpty) out.add(x);
      }
    }
    return out;
  }
}
