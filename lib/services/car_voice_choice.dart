import 'package:shared_preferences/shared_preferences.dart';

/// Голос автомобиля. Piper больше не выбирается.
/// Телефон — системный TTS устройства. Silero — серверные голоса CarSoul.
class CarVoiceOption {
  const CarVoiceOption(this.id, this.title, this.subtitle);

  final String id;
  final String title;
  final String subtitle;
}

enum VoiceEngineKind { device, silero }

class CarVoiceChoice {
  CarVoiceChoice._();

  static const prefKey = 'carsoul_piper_voice';
  static const devicePrefix = 'device|';
  static const sileroPrefix = 'silero|';

  /// Официальные speakers Silero TTS v5_6_ru. Имена — как у модели, не выдуманные.
  static const sileroOptions = <CarVoiceOption>[
    CarVoiceOption('silero|aidar', 'Айдар', 'CarSoul · мужской · нужен интернет'),
    CarVoiceOption('silero|eugene', 'Евгений', 'CarSoul · мужской · нужен интернет'),
    CarVoiceOption('silero|baya', 'Бая', 'CarSoul · женский · нужен интернет'),
    CarVoiceOption('silero|kseniya', 'Ксения', 'CarSoul · женский · нужен интернет'),
    CarVoiceOption(
      'silero|xenia',
      'Ксения 2',
      'CarSoul · женский · второй голос модели · нужен интернет',
    ),
  ];

  static const phonePresets = <CarVoiceOption>[
    CarVoiceOption('phone', 'Как у пола машины', 'Телефон · тембр по карточке'),
    CarVoiceOption('phone-male', 'Мужской голос телефона', 'Телефон · мужской тембр'),
    CarVoiceOption('phone-female', 'Женский голос телефона', 'Телефон · женский тембр'),
  ];

  static String migrate(String id) {
    switch (id.trim()) {
      case 'auto':
        return 'phone';
      case 'ruslan':
        return 'phone-male';
      case 'terra':
      case 'irina':
      case 'mari':
        return 'phone-female';
      default:
        return id.trim();
    }
  }

  static bool isSelectable(String id) {
    final safe = migrate(id);
    if (phonePresets.any((option) => option.id == safe)) return true;
    if (sileroOptions.any((option) => option.id == safe)) return true;
    return safe.startsWith(devicePrefix) && safe.split('|').length >= 3;
  }

  static Future<String> selectedId() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = (prefs.getString(prefKey) ?? 'phone').trim();
    final id = migrate(raw);
    if (!isSelectable(id)) return 'phone';
    if (id != raw) await prefs.setString(prefKey, id);
    return id;
  }

  static Future<void> save(
    String id, {
    int carId = 0,
    String? persona,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final safe = migrate(id);
    final stored = isSelectable(safe) ? safe : 'phone';
    await prefs.setString(prefKey, stored);
    await rememberSlot(prefs, carId: carId, voiceId: stored, persona: persona);
  }

  /// male | female, только если пол явно выбран. Пусто и «не задан» не фильтруют.
  static String? explicitPersona(String raw) {
    final value = raw.trim().toLowerCase();
    if (value == 'male' || value == 'female') return value;
    return null;
  }

  static String slotKey(int carId, String persona, VoiceEngineKind engine) {
    final scope = carId > 0 ? 'car_$carId' : 'carsoul';
    final source = engine == VoiceEngineKind.silero ? 'silero' : 'android';
    return '${scope}_${persona}_${source}_voice_id';
  }

  static Future<void> rememberSlot(
    SharedPreferences prefs, {
    required int carId,
    required String voiceId,
    String? persona,
  }) async {
    final safe = migrate(voiceId);
    if (!isSelectable(safe)) return;
    final timbre = timbreOf(safe);
    final bucket = explicitPersona(persona ?? '') ?? timbre;
    if (bucket != 'male' && bucket != 'female') return;
    if (timbre != null && timbre != bucket) return;
    await prefs.setString(slotKey(carId, bucket!, engineOf(safe)), safe);
  }

  static List<CarVoiceOption> voicesFor({
    required String persona,
    required VoiceEngineKind engine,
    required List<CarVoiceOption> deviceVoices,
  }) {
    if (engine == VoiceEngineKind.silero) {
      return [
        for (final option in sileroOptions)
          if (timbreOf(option.id) == persona) option,
      ];
    }
    final named = [
      for (final option in deviceVoices)
        if (timbreOf(option.id) == persona) option,
    ];
    if (persona == 'male') return [...named, phonePresets[1]];
    // «Женский голос телефона» на этом телефоне звучит мужским.
    // Пока есть настоящие женские голоса, этот пункт в список не входит.
    if (named.isNotEmpty) return named;
    return [phonePresets[2]];
  }

  /// Какой голос оставить при смене пола. null — у этого источника нет голоса нужного пола.
  static String? chooseForPersona({
    required String? persona,
    required String currentId,
    required String? rememberedId,
    required List<CarVoiceOption> sameEngineMatches,
  }) {
    final current = isSelectable(currentId) ? migrate(currentId) : 'phone';
    if (persona == null) return current;
    final concreteFemale = sameEngineMatches.any((option) => option.id != 'phone-female');
    bool acceptable(String id) {
      final safe = migrate(id);
      if (safe == 'phone-female' && concreteFemale) return false;
      return timbreOf(safe) == persona;
    }

    if (acceptable(current)) return current;
    final remembered = (rememberedId ?? '').trim();
    if (remembered.isNotEmpty &&
        isSelectable(remembered) &&
        engineOf(remembered) == engineOf(current) &&
        acceptable(remembered)) {
      return migrate(remembered);
    }
    if (sameEngineMatches.isEmpty) return null;
    for (final option in sameEngineMatches) {
      if (option.id != 'phone-female') return option.id;
    }
    return sameEngineMatches.first.id;
  }

  static String gapNotice({
    required VoiceEngineKind engine,
    required String persona,
  }) {
    final who = persona == 'male' ? 'мужского' : 'женского';
    final source = engine == VoiceEngineKind.silero ? 'CarSoul' : 'телефона';
    return 'У источника «$source» пока нет голоса $who пола. '
        'Выберите другой источник. Голос другого пола не включаю.';
  }

  /// Пишет выбор в память. Текущее воспроизведение не останавливает.
  static Future<VoiceGenderAlign> alignStoredVoice({
    required int carId,
    required String genderRaw,
    List<CarVoiceOption> deviceVoices = const [],
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await selectedId();
    final persona = explicitPersona(genderRaw);
    if (persona == null) {
      return VoiceGenderAlign(voiceId: current, changed: false, gap: false);
    }
    await rememberSlot(prefs, carId: carId, voiceId: current);
    final engine = engineOf(current);
    final remembered = prefs.getString(slotKey(carId, persona, engine));
    final matches = voicesFor(
      persona: persona,
      engine: engine,
      deviceVoices: deviceVoices,
    );
    final next = chooseForPersona(
      persona: persona,
      currentId: current,
      rememberedId: remembered,
      sameEngineMatches: matches,
    );
    if (next == null) {
      return VoiceGenderAlign(
        voiceId: current,
        changed: false,
        gap: true,
        notice: gapNotice(engine: engine, persona: persona),
      );
    }
    if (next != current) {
      await prefs.setString(prefKey, next);
    }
    await rememberSlot(prefs, carId: carId, voiceId: next, persona: persona);
    return VoiceGenderAlign(
      voiceId: next,
      changed: next != current,
      gap: false,
    );
  }

  static String sourceLabel(String id) {
    return engineOf(id) == VoiceEngineKind.silero
        ? 'Голос CarSoul'
        : 'Голос телефона';
  }

  static String titleOf(String id, List<CarVoiceOption> deviceVoices) {
    final safe = migrate(id);
    for (final option in [
      ...phonePresets,
      ...deviceVoices,
      ...sileroOptions,
    ]) {
      if (option.id == safe) return option.title;
    }
    return sourceLabel(safe);
  }

  static VoiceEngineKind engineOf(String id) {
    final safe = migrate(id);
    if (safe.startsWith(sileroPrefix)) return VoiceEngineKind.silero;
    return VoiceEngineKind.device;
  }

  /// Идентификатор speaker для сервера. Для телефона сервер не вызывается.
  static String? requestVoice(String id) {
    final safe = migrate(id);
    if (!safe.startsWith(sileroPrefix)) return null;
    final speaker = safe.split('|').last;
    return speaker.isEmpty ? null : speaker;
  }

  static SpeechRoute route({
    required String selectedId,
    required bool carFemale,
  }) {
    final id = isSelectable(selectedId) ? migrate(selectedId) : 'phone';
    String? deviceName;
    String? deviceLocale;
    if (id.startsWith(devicePrefix)) {
      final parts = id.split('|');
      deviceLocale = parts[1];
      deviceName = parts.sublist(2).join('|');
    }
    return SpeechRoute(
      selectedId: id,
      requestVoice: requestVoice(id),
      female: deviceFemale(id, fallback: carFemale),
      engine: engineOf(id),
      deviceVoiceName: deviceName,
      deviceLocale: deviceLocale,
    );
  }

  static bool deviceFemale(String id, {required bool fallback}) {
    final safe = migrate(id);
    switch (safe) {
      case 'phone-male':
      case 'silero|aidar':
      case 'silero|eugene':
        return false;
      case 'phone-female':
      case 'silero|baya':
      case 'silero|kseniya':
      case 'silero|xenia':
        return true;
      default:
        final timbre = timbreOf(safe);
        if (timbre == 'female') return true;
        if (timbre == 'male') return false;
        return fallback;
    }
  }

  /// male | female | null. null — пол по идентификатору не доказан.
  static String? timbreOf(String id) {
    final safe = migrate(id);
    if (safe == 'phone-male' || safe == 'silero|aidar' || safe == 'silero|eugene') {
      return 'male';
    }
    if (safe == 'phone-female' ||
        safe == 'silero|baya' ||
        safe == 'silero|kseniya' ||
        safe == 'silero|xenia') {
      return 'female';
    }
    if (!safe.startsWith(devicePrefix)) return null;
    final name = safe.split('|').sublist(2).join('|').toLowerCase();
    // Слух на телефоне: ruf — мужской, rue — женский, ru-RU-language — женский.
    const maleHints = [
      'denis',
      'dmitry',
      'dmitri',
      'ruslan',
      'male',
      '-rud',
      '_rud',
      'x-rud',
      'x-ruf',
      'x-ruk',
      'yuriy',
      'pavel',
    ];
    const femaleHints = [
      'irina',
      'dariya',
      'svetlana',
      'milena',
      'female',
      '-rue',
      '_rue',
      'x-rue',
      'x-ruc',
      'x-dfc',
      'alyona',
      'language',
    ];
    for (final hint in maleHints) {
      if (name.contains(hint)) return 'male';
    }
    for (final hint in femaleHints) {
      if (name.contains(hint)) return 'female';
    }
    return null;
  }

  /// Русские голоса устройства. В названии нет технического ID.
  static List<CarVoiceOption> fromTtsVoices(Object? raw) {
    if (raw is! List) return const [];
    final found = <({String id, String name, String locale, bool network})>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final name = '${item['name'] ?? ''}'.trim();
      final locale = '${item['locale'] ?? ''}'.trim();
      if (name.isEmpty || !locale.toLowerCase().startsWith('ru')) continue;
      final id = '$devicePrefix$locale|$name';
      if (!seen.add(id)) continue;
      final marker = '${name.toLowerCase()} ${locale.toLowerCase()}';
      found.add((
        id: id,
        name: name,
        locale: locale,
        network: marker.contains('network'),
      ));
    }
    found.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    var maleCount = 0;
    var femaleCount = 0;
    var otherCount = 0;
    return [
      for (final voice in found)
        () {
          final timbre = timbreOf(voice.id);
          final String title;
          if (timbre == 'male') {
            maleCount += 1;
            title = 'Мужской голос $maleCount';
          } else if (timbre == 'female') {
            femaleCount += 1;
            title = 'Женский голос $femaleCount';
          } else {
            otherCount += 1;
            title = 'Голос телефона $otherCount';
          }
          final where = voice.network ? 'нужен интернет' : 'на телефоне';
          final tone = timbre == 'male'
              ? 'Мужской тембр'
              : timbre == 'female'
                  ? 'Женский тембр'
                  : 'Тембр не определён';
          return CarVoiceOption(voice.id, title, 'Телефон · $tone · $where');
        }(),
    ];
  }
}

class VoiceGenderAlign {
  const VoiceGenderAlign({
    required this.voiceId,
    required this.changed,
    required this.gap,
    this.notice,
  });

  final String voiceId;
  final bool changed;
  final bool gap;
  final String? notice;
}

/// Один и тот же выбор для всех фрагментов ответа.
class SpeechRoute {
  const SpeechRoute({
    required this.selectedId,
    required this.requestVoice,
    required this.female,
    required this.engine,
    this.deviceVoiceName,
    this.deviceLocale,
  });

  final String selectedId;
  final String? requestVoice;
  final bool female;
  final VoiceEngineKind engine;
  final String? deviceVoiceName;
  final String? deviceLocale;
}
