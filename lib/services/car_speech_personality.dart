import 'package:shared_preferences/shared_preferences.dart';

import 'car_personality_voice.dart';

/// Тип уже существующего сообщения. Не новое настроение и не новый характер.
enum CarSpeechMessageKind {
  conversation,
  greeting,
  smallTalk,
  news,
  service,
  technical,
  critical,
  positive,
}

/// Подача одного ответа: характер постоянен, настроение и тип сообщения — на этот раз.
class CarSpeechDelivery {
  const CarSpeechDelivery({
    required this.personality,
    required this.moodKey,
    required this.kind,
    required this.female,
    required this.voiceId,
    required this.androidRate,
    required this.pitch,
    required this.gapMs,
    required this.moodApplied,
  });

  final String personality;
  final String moodKey;
  final CarSpeechMessageKind kind;
  final bool female;
  final String voiceId;

  /// Скорость, которую получит Android TextToSpeech после перевода flutter_tts.
  /// В плагине 0.5 превращается в 1.0, поэтому в движок уходит [androidRate], а не сырое 1.12.
  final double androidRate;
  final double pitch;
  final int gapMs;
  final bool moodApplied;

  double get flutterRate => androidRate / 2.0;

  String get kindName => kind.name;
}

/// Считает скорость, высоту и паузу для системного Android TTS.
///
/// Характеры только те, что уже есть у машины: careful, humor, attentive, energetic, calm.
/// Настроения только существующие ключи: joyful, calm, tired, sleepy, alert.
class CarSpeechPersonality {
  CarSpeechPersonality._();

  static const moodAdaptPrefKey = 'carsoul_speech_mood_adapt';

  static const androidBaseRate = 1.12;
  static const androidBasePitch = 1.04;
  static const minRate = 1.08;
  static const maxRate = 1.18;
  static const minPitch = 0.97;
  static const maxPitch = 1.10;

  static const _abbrev = {
    'ул',
    'д',
    'г',
    'п',
    'пр',
    'стр',
    'корп',
    'оф',
    'км',
    'см',
    'мм',
    'мл',
    'мин',
    'сек',
    'руб',
    'тыс',
    'им',
  };

  static Future<CarSpeechDelivery> forCar({
    required int carId,
    required String text,
    String? moodKey,
    String? voiceId,
    CarSpeechMessageKind? kind,
    bool female = true,
  }) async {
    var personality = 'careful';
    var mood = (moodKey ?? '').trim();
    var adapt = true;
    var grammarFemale = female;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (carId > 0) {
        personality = CarPersonalityVoice.resolveTypeFromRaw(
          prefs.getString('car_${carId}_personality_type') ?? '',
        );
        if (mood.isEmpty) {
          mood = (prefs.getString('car_${carId}_hub_mood_key') ?? '').trim();
        }
        final gender = (prefs.getString('car_${carId}_car_gender') ?? '')
            .trim()
            .toLowerCase();
        if (gender == 'male' || gender == 'female') {
          grammarFemale = gender != 'male';
        }
      }
      adapt = prefs.getBool(moodAdaptPrefKey) ?? true;
    } catch (_) {}
    return resolve(
      personality: personality,
      moodKey: mood.isEmpty ? 'calm' : mood,
      kind: kind ?? classify(text),
      moodAdapt: adapt,
      female: grammarFemale,
      voiceId: voiceId ?? '',
    );
  }

  static CarSpeechDelivery resolve({
    required String personality,
    required String moodKey,
    required CarSpeechMessageKind kind,
    required bool moodAdapt,
    required bool female,
    String voiceId = '',
  }) {
    final persona = CarPersonalityVoice.resolveTypeFromRaw(personality);
    final mood = _knownMood(moodKey);
    final moodTone = _moodTone(mood);
    var rate = moodAdapt ? moodTone.$1 : androidBaseRate;
    var pitch = moodAdapt ? moodTone.$2 : androidBasePitch;
    final heavy = mood == 'alert' || mood == 'tired' || mood == 'sleepy';
    final personaShift = _personaShift(
      persona,
      heavy: (heavy && moodAdapt) || kind == CarSpeechMessageKind.technical,
    );

    if (kind == CarSpeechMessageKind.critical) {
      final seriousPitch = (1.0 + _criticalPitchHint(persona)).clamp(minPitch, maxPitch);
      return CarSpeechDelivery(
        personality: persona,
        moodKey: mood,
        kind: kind,
        female: female,
        voiceId: voiceId,
        androidRate: 1.10,
        pitch: _round(seriousPitch),
        gapMs: 150,
        moodApplied: moodAdapt,
      );
    }

    rate += personaShift.$1;
    pitch += personaShift.$2;
    final message = _messageShift(kind, persona);
    rate += message.$1;
    pitch += message.$2;
    if (kind == CarSpeechMessageKind.technical) {
      if (rate > 1.12) rate = 1.12;
      if (pitch > 1.03) pitch = 1.03;
    }
    rate = _round(rate.clamp(minRate, maxRate));
    pitch = _round(pitch.clamp(minPitch, maxPitch));
    return CarSpeechDelivery(
      personality: persona,
      moodKey: mood,
      kind: kind,
      female: female,
      voiceId: voiceId,
      androidRate: rate,
      pitch: pitch,
      gapMs: _gapMs(mood, kind),
      moodApplied: moodAdapt,
    );
  }

  /// Не пишет текст. Смотрит только на тип фразы.
  static CarSpeechMessageKind classify(String text) {
    final t = text.trim().toLowerCase();
    if (t.isEmpty) return CarSpeechMessageKind.conversation;
    if (RegExp(r'эвакуа|авари|критическ|акб на нуле|срочно проверь').hasMatch(t)) {
      return CarSpeechMessageKind.critical;
    }
    if (RegExp(r'^(доброе утро|добрый день|добрый вечер|спокойной ночи)\b').hasMatch(t)) {
      return CarSpeechMessageKind.greeting;
    }
    if (RegExp(r'\bновост').hasMatch(t)) return CarSpeechMessageKind.news;
    if (RegExp(r'достижен|получилось|молодец').hasMatch(t)) {
      return CarSpeechMessageKind.positive;
    }
    if (RegExp(r'масл|тормоз|износ|акб|напряжен').hasMatch(t) &&
        RegExp(r'пора|провер|низк|замен|просел').hasMatch(t)) {
      return CarSpeechMessageKind.technical;
    }
    if (RegExp(r'сервис').hasMatch(t) && RegExp(r'рекоменд|заглян|спокойно').hasMatch(t)) {
      return CarSpeechMessageKind.service;
    }
    return CarSpeechMessageKind.conversation;
  }

  /// Фразы для Android: пунктуация остаётся внутри, короткие предложения не режутся.
  static List<String> deviceChunks(String text) {
    final raw = text.replaceAll('\r\n', '\n').trim();
    if (raw.isEmpty) return const [];
    final chunks = <String>[];
    for (final para in raw.split(RegExp(r'\n\s*\n'))) {
      final sentences = _sentences(para.trim());
      final buf = StringBuffer();
      for (final sentence in sentences) {
        if (buf.isEmpty) {
          buf.write(sentence);
          continue;
        }
        if (buf.length + 1 + sentence.length > 280) {
          chunks.add(buf.toString());
          buf.clear();
          buf.write(sentence);
        } else {
          buf
            ..write(' ')
            ..write(sentence);
        }
      }
      if (buf.isNotEmpty) chunks.add(buf.toString());
    }
    return chunks;
  }

  static List<String> _sentences(String paragraph) {
    if (paragraph.isEmpty) return const [];
    final out = <String>[];
    final buf = StringBuffer();
    final chars = paragraph.split('');
    for (var i = 0; i < chars.length; i++) {
      buf.write(chars[i]);
      final ch = chars[i];
      if (ch != '.' && ch != '!' && ch != '?' && ch != '…') continue;
      var j = i + 1;
      while (j < chars.length && chars[j].trim().isEmpty) {
        j++;
      }
      if (j >= chars.length) break;
      if (!_isSentenceStart(chars[j])) continue;
      if (_abbreviationBefore(buf.toString())) continue;
      final sentence = buf.toString().trim();
      if (sentence.isNotEmpty) out.add(sentence);
      buf.clear();
      i = j - 1;
    }
    final tail = buf.toString().trim();
    if (tail.isNotEmpty) out.add(tail);
    return out;
  }

  static bool _isSentenceStart(String ch) {
    if (ch.isEmpty) return false;
    final code = ch.codeUnitAt(0);
    return (code >= 0x41 && code <= 0x5A) || (code >= 0x410 && code <= 0x42F) || ch == 'Ё';
  }

  static bool _abbreviationBefore(String soFar) {
    final trimmed = soFar.trimRight();
    if (!trimmed.endsWith('.')) return false;
    final word = trimmed
        .substring(0, trimmed.length - 1)
        .split(RegExp(r'\s+'))
        .last
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-zа-яё]'), '');
    if (word.length == 1) return true;
    return _abbrev.contains(word);
  }

  static String _knownMood(String raw) {
    final key = raw.trim().toLowerCase();
    const known = {
      'joyful',
      'calm',
      'tired',
      'sleepy',
      'alert',
      'happy',
      'interested',
      'excited',
      'displeased',
    };
    return known.contains(key) ? key : 'calm';
  }

  /// Отличное, спокойное, уставшее, обеспокоенное — на существующих ключах.
  static (double, double) _moodTone(String mood) {
    return switch (mood) {
      'joyful' => (1.16, 1.06),
      'happy' => (1.14, 1.05),
      'interested' => (1.15, 1.06),
      'excited' => (1.13, 1.07),
      'tired' || 'sleepy' => (1.08, 1.00),
      'alert' => (1.10, 1.02),
      'displeased' => (1.10, 0.99),
      _ => (1.10, 1.02),
    };
  }

  static (double, double) _personaShift(String persona, {required bool heavy}) {
    var (rate, pitch) = switch (persona) {
      'humor' => (0.02, 0.02),
      'energetic' => (0.03, 0.01),
      'attentive' => (-0.01, -0.01),
      'calm' => (-0.02, -0.01),
      _ => (-0.02, 0.01),
    };
    if (!heavy) return (rate, pitch);
    if (persona == 'humor') return (0.0, 0.01);
    if (rate > 0.02) rate = 0.02;
    return (rate, pitch);
  }

  static (double, double) _messageShift(CarSpeechMessageKind kind, String persona) {
    return switch (kind) {
      CarSpeechMessageKind.greeting => (0.02, 0.01),
      CarSpeechMessageKind.smallTalk => (0.01, 0.01),
      CarSpeechMessageKind.news => (0.0, -0.01),
      CarSpeechMessageKind.service => (-0.01, 0.0),
      CarSpeechMessageKind.technical => (-0.02, -0.02),
      CarSpeechMessageKind.positive => persona == 'careful' ? (0.01, 0.01) : (0.02, 0.01),
      CarSpeechMessageKind.conversation || CarSpeechMessageKind.critical => (0.0, 0.0),
    };
  }

  static double _criticalPitchHint(String persona) {
    return switch (persona) {
      'careful' || 'energetic' => 0.01,
      'attentive' || 'calm' => -0.01,
      _ => 0.0,
    };
  }

  static int _gapMs(String mood, CarSpeechMessageKind kind) {
    var ms = switch (mood) {
      'joyful' || 'happy' => 130,
      'tired' || 'sleepy' => 180,
      'alert' || 'displeased' => 200,
      _ => 170,
    };
    if (kind == CarSpeechMessageKind.technical) ms = 170;
    if (kind == CarSpeechMessageKind.greeting || kind == CarSpeechMessageKind.positive) {
      if (ms > 140) ms = 140;
    }
    if (ms < 110) return 110;
    if (ms > 210) return 210;
    return ms;
  }

  static double _round(double value) => (value * 100).round() / 100.0;
}
