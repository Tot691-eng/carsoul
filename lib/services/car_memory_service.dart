import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import 'car_engagement_policy.dart';

/// Насколько можно доверять факту памяти.
enum MemoryStatus {
  /// Подтвердил владелец или пришло из достоверной записи (карточка авто, документ).
  confirmed,
  /// Машина сама заметила по реальным данным (поездки, телематика).
  observed,
  /// Предположение, которое нужно спросить у владельца.
  inferred,
  /// Неизвестно.
  unknown,
}

class MemoryCategory {
  MemoryCategory._();
  static const String timeline = 'timeline';
  static const String history = 'history';
  static const String places = 'places';
  static const String habits = 'habits';
  static const String preferences = 'preferences';
  static const String trips = 'trips';

  static const List<String> order = <String>[
    timeline,
    history,
    places,
    habits,
    preferences,
    trips,
  ];

  static String label(String c) {
    switch (c) {
      case timeline:
        return 'Наши даты';
      case history:
        return 'Наша история';
      case places:
        return 'Наши места';
      case habits:
        return 'Наши привычки';
      case preferences:
        return 'Что тебе нравится';
      case trips:
        return 'Памятные поездки';
    }
    return 'Другое';
  }
}

class MemorySource {
  MemorySource._();
  static const String ownerStory = 'owner_story';
  static const String ownerEdit = 'owner_edit';
  static const String ownerAnswer = 'owner_answer';
  static const String carProfile = 'car_profile';
  static const String carsoul = 'carsoul';
  static const String trips = 'trips';
  static const String documents = 'documents';
  static const String telemetry = 'telemetry';

  static String label(String s) {
    switch (s) {
      case ownerStory:
        return 'из твоего рассказа';
      case ownerEdit:
        return 'указано вручную';
      case ownerAnswer:
        return 'твой ответ на мой вопрос';
      case carProfile:
        return 'из карточки автомобиля';
      case carsoul:
        return 'данные CarSoul';
      case trips:
        return 'по нашим поездкам';
      case documents:
        return 'из документов';
      case telemetry:
        return 'по данным машины';
    }
    return 'источник не указан';
  }

  static bool fromOwner(String s) =>
      s == ownerStory || s == ownerEdit || s == ownerAnswer;
}

/// Ключи фактов, у которых одно значение на машину.
class MemoryKey {
  MemoryKey._();
  static const String manufactureYear = 'manufacture_year';
  static const String purchasedAt = 'purchased_at';
  static const String togetherSince = 'together_since';
  static const String addedToCarsoul = 'added_to_carsoul';
  static const String observationSince = 'observation_since';
  static const String ownerCount = 'owner_count';
  static const String boughtNew = 'bought_new';
  static const String mileageAtPurchase = 'mileage_at_purchase';
  static const String nicknameOrigin = 'nickname_origin';
  static const String mainUse = 'main_use';
  static const String whoDrives = 'who_drives';
  static const String parkingPlace = 'parking_place';
  static const String driveStyle = 'drive_style';
  static const String musicPref = 'music_pref';
  static const String departureWeekday = 'departure_weekday';
  static const String weekendTrips = 'weekend_trips';
  static const String shortTrips = 'short_trips';

  /// Порядок и подписи ленты времени. Чего нет — показываем «не знаю».
  static const List<String> timelineOrder = <String>[
    manufactureYear,
    purchasedAt,
    togetherSince,
    addedToCarsoul,
    observationSince,
  ];

  static String title(String key) {
    switch (key) {
      case manufactureYear:
        return 'Год выпуска';
      case purchasedAt:
        return 'Дата покупки';
      case togetherSince:
        return 'Мы вместе с';
      case addedToCarsoul:
        return 'В CarSoul с';
      case observationSince:
        return 'CarSoul наблюдает с';
      case ownerCount:
        return 'Какой по счёту владелец';
      case boughtNew:
        return 'Купили новой или с пробегом';
      case mileageAtPurchase:
        return 'Пробег при покупке';
      case nicknameOrigin:
        return 'Откуда имя';
      case mainUse:
        return 'Для чего машина';
      case whoDrives:
        return 'Кто ещё за рулём';
      case parkingPlace:
        return 'Где стоит ночью';
      case driveStyle:
        return 'Стиль езды';
      case musicPref:
        return 'Музыка в дороге';
      case departureWeekday:
        return 'Выезд по будням';
      case weekendTrips:
        return 'Выходные';
      case shortTrips:
        return 'Короткие поездки';
    }
    return 'Факт';
  }

  static String categoryOf(String key) {
    switch (key) {
      case manufactureYear:
      case purchasedAt:
      case togetherSince:
      case addedToCarsoul:
      case observationSince:
        return MemoryCategory.timeline;
      case ownerCount:
      case boughtNew:
      case mileageAtPurchase:
      case nicknameOrigin:
      case mainUse:
      case whoDrives:
        return MemoryCategory.history;
      case parkingPlace:
        return MemoryCategory.places;
      case departureWeekday:
      case weekendTrips:
      case shortTrips:
        return MemoryCategory.habits;
      case driveStyle:
      case musicPref:
        return MemoryCategory.preferences;
    }
    if (key.startsWith('place:')) return MemoryCategory.places;
    if (key.startsWith('trip:')) return MemoryCategory.trips;
    return MemoryCategory.history;
  }

  /// Ключи, которые владелец может рассказать в истории.
  static const List<String> storyKeys = <String>[
    purchasedAt,
    togetherSince,
    ownerCount,
    boughtNew,
    mileageAtPurchase,
    nicknameOrigin,
    mainUse,
    whoDrives,
    parkingPlace,
    driveStyle,
    musicPref,
  ];
}

class CarMemoryFact {
  CarMemoryFact({
    required this.id,
    required this.key,
    required this.category,
    required this.title,
    required this.value,
    required this.source,
    required this.status,
    this.confidence = 1.0,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.expiresAt,
    Map<String, dynamic>? data,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        data = data ?? const <String, dynamic>{};

  final String id;
  final String key;
  final String category;
  final String title;
  final String value;
  final String source;
  final MemoryStatus status;
  /// 0…1: насколько машина уверена.
  final double confidence;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? expiresAt;
  /// Числовые детали: координаты места, час выезда и т.п.
  final Map<String, dynamic> data;

  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  CarMemoryFact copyWith({
    String? title,
    String? value,
    String? source,
    MemoryStatus? status,
    double? confidence,
    DateTime? updatedAt,
    Map<String, dynamic>? data,
  }) {
    return CarMemoryFact(
      id: id,
      key: key,
      category: category,
      title: title ?? this.title,
      value: value ?? this.value,
      source: source ?? this.source,
      status: status ?? this.status,
      confidence: confidence ?? this.confidence,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      expiresAt: expiresAt,
      data: data ?? this.data,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'k': key,
        'c': category,
        't': title,
        'v': value,
        's': source,
        'st': status.name,
        'cf': confidence,
        'ca': createdAt.toIso8601String(),
        'ua': updatedAt.toIso8601String(),
        if (expiresAt != null) 'ex': expiresAt!.toIso8601String(),
        if (data.isNotEmpty) 'd': data,
      };

  static CarMemoryFact? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    final key = (j['k'] ?? '').toString();
    final value = (j['v'] ?? '').toString();
    if (key.isEmpty || value.trim().isEmpty) return null;
    final stName = (j['st'] ?? '').toString();
    return CarMemoryFact(
      id: (j['id'] ?? key).toString(),
      key: key,
      category: (j['c'] ?? MemoryKey.categoryOf(key)).toString(),
      title: (j['t'] ?? MemoryKey.title(key)).toString(),
      value: value,
      source: (j['s'] ?? '').toString(),
      status: MemoryStatus.values.firstWhere(
        (s) => s.name == stName,
        orElse: () => MemoryStatus.unknown,
      ),
      confidence: (j['cf'] as num?)?.toDouble() ?? 1.0,
      createdAt: DateTime.tryParse('${j['ca'] ?? ''}'),
      updatedAt: DateTime.tryParse('${j['ua'] ?? ''}'),
      expiresAt: DateTime.tryParse('${j['ex'] ?? ''}'),
      data: j['d'] is Map ? Map<String, dynamic>.from(j['d'] as Map) : null,
    );
  }
}

/// Что владелец разрешил машине замечать самой.
class MemorySettings {
  const MemorySettings({
    this.analyzeTrips = true,
    this.learnPlaces = true,
    this.dailyCare = true,
    this.musicHints = true,
  });

  /// Замечать привычки по поездкам (время выезда, короткие поездки, выходные).
  final bool analyzeTrips;
  /// Запоминать места, куда часто приезжаем.
  final bool learnPlaces;
  /// Ежедневная забота: реплики в начале и конце поездки.
  final bool dailyCare;
  /// Подсказки про музыку.
  final bool musicHints;

  MemorySettings copyWith({
    bool? analyzeTrips,
    bool? learnPlaces,
    bool? dailyCare,
    bool? musicHints,
  }) {
    return MemorySettings(
      analyzeTrips: analyzeTrips ?? this.analyzeTrips,
      learnPlaces: learnPlaces ?? this.learnPlaces,
      dailyCare: dailyCare ?? this.dailyCare,
      musicHints: musicHints ?? this.musicHints,
    );
  }

  Map<String, dynamic> toJson() => {
        'trips': analyzeTrips,
        'places': learnPlaces,
        'care': dailyCare,
        'music': musicHints,
      };

  factory MemorySettings.fromJson(Object? raw) {
    if (raw is! Map) return const MemorySettings();
    return MemorySettings(
      analyzeTrips: raw['trips'] != false,
      learnPlaces: raw['places'] != false,
      dailyCare: raw['care'] != false,
      musicHints: raw['music'] != false,
    );
  }
}

/// Состояние знакомства: машина не начинает жизнь с нуля, а спрашивает о прошлом.
class AcquaintanceState {
  const AcquaintanceState({
    this.mode = '',
    this.offeredAt,
    this.snoozeUntil,
    this.asked = const <String>[],
    this.lastQuestionAt,
  });

  /// '' — ещё не предлагали; story — рассказал; gradual — узнавать постепенно;
  /// later — отложил; done — знакомство пройдено.
  final String mode;
  final DateTime? offeredAt;
  final DateTime? snoozeUntil;
  /// Ключи, о которых уже спрашивали (не повторяем).
  final List<String> asked;
  final DateTime? lastQuestionAt;

  AcquaintanceState copyWith({
    String? mode,
    DateTime? offeredAt,
    DateTime? snoozeUntil,
    List<String>? asked,
    DateTime? lastQuestionAt,
  }) {
    return AcquaintanceState(
      mode: mode ?? this.mode,
      offeredAt: offeredAt ?? this.offeredAt,
      snoozeUntil: snoozeUntil ?? this.snoozeUntil,
      asked: asked ?? this.asked,
      lastQuestionAt: lastQuestionAt ?? this.lastQuestionAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'm': mode,
        if (offeredAt != null) 'o': offeredAt!.toIso8601String(),
        if (snoozeUntil != null) 'z': snoozeUntil!.toIso8601String(),
        if (asked.isNotEmpty) 'a': asked,
        if (lastQuestionAt != null) 'q': lastQuestionAt!.toIso8601String(),
      };

  factory AcquaintanceState.fromJson(Object? raw) {
    if (raw is! Map) return const AcquaintanceState();
    return AcquaintanceState(
      mode: (raw['m'] ?? '').toString(),
      offeredAt: DateTime.tryParse('${raw['o'] ?? ''}'),
      snoozeUntil: DateTime.tryParse('${raw['z'] ?? ''}'),
      asked: raw['a'] is List
          ? (raw['a'] as List).map((e) => '$e').toList()
          : const <String>[],
      lastQuestionAt: DateTime.tryParse('${raw['q'] ?? ''}'),
    );
  }
}

/// Память одной машины. Память разных машин не смешивается: ключ хранения — id машины.
class CarMemory {
  CarMemory({
    List<CarMemoryFact>? facts,
    this.settings = const MemorySettings(),
    this.acquaintance = const AcquaintanceState(),
    List<String>? rejected,
  })  : facts = facts ?? <CarMemoryFact>[],
        rejected = rejected ?? <String>[];

  final List<CarMemoryFact> facts;
  MemorySettings settings;
  AcquaintanceState acquaintance;
  /// Ключи гипотез, которые владелец отклонил: больше не спрашиваем.
  final List<String> rejected;

  CarMemoryFact? byKey(String key) {
    for (final f in facts) {
      if (f.key == key && !f.isExpired) return f;
    }
    return null;
  }

  bool has(String key) => byKey(key) != null;

  bool isRejected(String key) => rejected.contains(key);

  List<CarMemoryFact> inCategory(String category) => facts
      .where((f) => f.category == category && !f.isExpired)
      .toList(growable: false);

  /// Факты, которым можно верить без оговорок.
  List<CarMemoryFact> get trusted => facts
      .where((f) => f.status == MemoryStatus.confirmed && !f.isExpired)
      .toList(growable: false);

  /// Наблюдения и предположения: говорить о них можно только как о догадке.
  List<CarMemoryFact> get guesses => facts
      .where((f) =>
          (f.status == MemoryStatus.observed ||
              f.status == MemoryStatus.inferred) &&
          !f.isExpired)
      .toList(growable: false);

  /// Положить факт. Наблюдение не затирает подтверждённое владельцем.
  /// Возвращает true, если память изменилась.
  bool upsert(CarMemoryFact fact) {
    final i = facts.indexWhere((f) => f.key == fact.key);
    if (i < 0) {
      facts.add(fact);
      return true;
    }
    final old = facts[i];
    final oldStrong = old.status == MemoryStatus.confirmed;
    final newStrong = fact.status == MemoryStatus.confirmed;
    if (oldStrong && !newStrong) return false;
    if (oldStrong &&
        newStrong &&
        MemorySource.fromOwner(old.source) &&
        !MemorySource.fromOwner(fact.source)) {
      // Слова владельца важнее автоматической записи.
      return false;
    }
    if (old.value == fact.value &&
        old.status == fact.status &&
        old.source == fact.source) {
      return false;
    }
    facts[i] = CarMemoryFact(
      id: old.id,
      key: fact.key,
      category: fact.category,
      title: fact.title,
      value: fact.value,
      source: fact.source,
      status: fact.status,
      confidence: fact.confidence,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
      expiresAt: fact.expiresAt,
      data: fact.data,
    );
    return true;
  }

  bool removeById(String id) {
    final before = facts.length;
    facts.removeWhere((f) => f.id == id);
    return facts.length != before;
  }

  Map<String, dynamic> toJson() => {
        'v': 1,
        'facts': facts.map((f) => f.toJson()).toList(),
        'settings': settings.toJson(),
        'acq': acquaintance.toJson(),
        if (rejected.isNotEmpty) 'rej': rejected,
      };

  factory CarMemory.fromJson(Object? raw) {
    if (raw is! Map) return CarMemory();
    final out = <CarMemoryFact>[];
    final list = raw['facts'];
    if (list is List) {
      for (final e in list) {
        final f = CarMemoryFact.fromJson(e);
        if (f != null) out.add(f);
      }
    }
    return CarMemory(
      facts: out,
      settings: MemorySettings.fromJson(raw['settings']),
      acquaintance: AcquaintanceState.fromJson(raw['acq']),
      rejected: raw['rej'] is List
          ? (raw['rej'] as List).map((e) => '$e').toList()
          : null,
    );
  }
}

/// Факт, который машина поняла из рассказа и показывает на подтверждение.
class MemoryDraftFact {
  const MemoryDraftFact({
    required this.key,
    required this.title,
    required this.value,
    this.confidence = 0.8,
  });

  final String key;
  final String title;
  final String value;
  final double confidence;

  Map<String, dynamic> toJson() =>
      {'k': key, 't': title, 'v': value, 'cf': confidence};

  static MemoryDraftFact? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = (raw['k'] ?? '').toString();
    final value = (raw['v'] ?? '').toString().trim();
    if (key.isEmpty || value.isEmpty) return null;
    return MemoryDraftFact(
      key: key,
      title: (raw['t'] ?? MemoryKey.title(key)).toString(),
      value: value,
      confidence: (raw['cf'] as num?)?.toDouble() ?? 0.8,
    );
  }
}

/// Единая память автомобиля: её читают лента, забота, чат и голос.
class CarMemoryService {
  CarMemoryService._();

  static String storageKey(int carId) => 'car_${carId}_memory_v1';
  static String _draftKey(int carId) => 'car_${carId}_memory_draft_v1';
  static String _awaitKey(int carId) => 'car_${carId}_memory_await_v1';

  static String newId() => 'm${DateTime.now().microsecondsSinceEpoch}';

  static CarMemory load(SharedPreferences prefs, int carId) {
    if (carId <= 0) return CarMemory();
    final raw = prefs.getString(storageKey(carId));
    if (raw == null || raw.isEmpty) return CarMemory();
    try {
      return CarMemory.fromJson(jsonDecode(raw));
    } catch (_) {
      return CarMemory();
    }
  }

  static Future<void> save(
    SharedPreferences prefs,
    int carId,
    CarMemory memory,
  ) async {
    if (carId <= 0) return;
    await prefs.setString(storageKey(carId), jsonEncode(memory.toJson()));
  }

  static Future<void> clear(SharedPreferences prefs, int carId) async {
    await prefs.remove(storageKey(carId));
    await prefs.remove(_draftKey(carId));
    await prefs.remove(_awaitKey(carId));
  }

  static String _monthYear(DateTime d) {
    const months = <String>[
      'январь', 'февраль', 'март', 'апрель', 'май', 'июнь',
      'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь',
    ];
    return '${months[d.month - 1]} ${d.year}';
  }

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  /// Факты, которые известны достоверно без вопросов: год выпуска из карточки,
  /// дата появления в CarSoul. Возвращает true, если память изменилась.
  static Future<bool> seedSystemFacts({
    required SharedPreferences prefs,
    required Car car,
  }) async {
    if (car.id <= 0) return false;
    final memory = load(prefs, car.id);
    var changed = false;

    final year = car.year ?? 0;
    if (year > 1900) {
      changed = memory.upsert(CarMemoryFact(
            id: newId(),
            key: MemoryKey.manufactureYear,
            category: MemoryCategory.timeline,
            title: MemoryKey.title(MemoryKey.manufactureYear),
            value: '$year',
            source: MemorySource.carProfile,
            status: MemoryStatus.confirmed,
            data: {'year': year},
          )) ||
          changed;
    }

    // Когда машину добавили в приложение: это не дата покупки и не начало жизни.
    DateTime? added = car.createdAt;
    final paired = DateTime.tryParse(
      prefs.getString('car_${car.id}_paired_at') ?? '',
    );
    if (paired != null && (added == null || paired.isBefore(added))) {
      added = paired;
    }
    if (added != null) {
      changed = memory.upsert(CarMemoryFact(
            id: newId(),
            key: MemoryKey.addedToCarsoul,
            category: MemoryCategory.timeline,
            title: MemoryKey.title(MemoryKey.addedToCarsoul),
            value: _date(added.toLocal()),
            source: MemorySource.carsoul,
            status: MemoryStatus.confirmed,
            data: {'date': added.toIso8601String()},
          )) ||
          changed;
    }

    final firstOpen = DateTime.tryParse(
      prefs.getString(CarEngagementPolicy.firstOpenKey(car.id)) ?? '',
    );
    final observe = firstOpen ?? added;
    if (observe != null) {
      changed = memory.upsert(CarMemoryFact(
            id: newId(),
            key: MemoryKey.observationSince,
            category: MemoryCategory.timeline,
            title: MemoryKey.title(MemoryKey.observationSince),
            value: _date(observe.toLocal()),
            source: MemorySource.carsoul,
            status: MemoryStatus.confirmed,
            data: {'date': observe.toIso8601String()},
          )) ||
          changed;
    }

    if (changed) await save(prefs, car.id, memory);
    return changed;
  }

  // ---------------------------------------------------------------------------
  // Рассказ владельца → структурированные факты (на подтверждение).
  // ---------------------------------------------------------------------------

  /// Что машина ждёт от владельца следующим сообщением: 'story' или ключ вопроса.
  static String awaiting(SharedPreferences prefs, int carId) {
    final raw = prefs.getString(_awaitKey(carId)) ?? '';
    if (raw.isEmpty) return '';
    final parts = raw.split('|');
    final at = DateTime.tryParse(parts.length > 1 ? parts[1] : '');
    // Рассказ / ответ на вопрос — короткое окно, иначе «залипает» на всё подряд.
    final ttl = parts.first == 'story'
        ? const Duration(minutes: 5)
        : const Duration(minutes: 12);
    if (at == null || DateTime.now().difference(at) > ttl) {
      return '';
    }
    return parts.first;
  }

  static Future<void> setAwaiting(
    SharedPreferences prefs,
    int carId,
    String what,
  ) async {
    if (what.isEmpty) {
      await prefs.remove(_awaitKey(carId));
      return;
    }
    await prefs.setString(
      _awaitKey(carId),
      '$what|${DateTime.now().toIso8601String()}',
    );
  }

  static List<MemoryDraftFact> loadDraft(SharedPreferences prefs, int carId) {
    final raw = prefs.getString(_draftKey(carId));
    if (raw == null || raw.isEmpty) return const <MemoryDraftFact>[];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const <MemoryDraftFact>[];
      final out = <MemoryDraftFact>[];
      for (final e in list) {
        final f = MemoryDraftFact.fromJson(e);
        if (f != null) out.add(f);
      }
      return out;
    } catch (_) {
      return const <MemoryDraftFact>[];
    }
  }

  static Future<void> saveDraft(
    SharedPreferences prefs,
    int carId,
    List<MemoryDraftFact> draft,
  ) async {
    if (draft.isEmpty) {
      await prefs.remove(_draftKey(carId));
      return;
    }
    await prefs.setString(
      _draftKey(carId),
      jsonEncode(draft.map((d) => d.toJson()).toList()),
    );
  }

  /// Системная инструкция для разбора рассказа. ИИ только раскладывает слова
  /// владельца по полям; ничего не додумывает.
  static String storyExtractionPrompt({int? nowYear}) {
    final y = nowYear ?? DateTime.now().year;
    return 'Ты разбираешь рассказ владельца о его автомобиле. Сейчас $y год. '
        'Верни ТОЛЬКО JSON без пояснений вида '
        '{"facts":[{"key":"...","value":"...","confidence":0.0}]}. '
        'Разрешённые key: '
        'purchased_at (когда купил: месяц и год или год), '
        'together_since (с какого времени ездит на этой машине, если отличается от покупки), '
        'owner_count (какой по счёту владелец, словами: «второй владелец»), '
        'bought_new (значение «новой из салона» или «с пробегом»), '
        'mileage_at_purchase (пробег при покупке, число с «км»), '
        'nickname_origin (почему машину так зовут), '
        'main_use (для чего машина: работа, семья, дача, путешествия), '
        'who_drives (кто ещё водит), '
        'parking_place (где машина обычно стоит ночью: двор, гараж, паркинг), '
        'drive_style (как владелец ездит, его словами), '
        'music_pref (какую музыку слушает в дороге), '
        'note (любой другой важный факт о машине или общей истории, коротко). '
        'Правила: бери только то, что прямо сказано. Ничего не додумывай и не '
        'приукрашивай. Если сказано «пять лет назад», запиши «${y - 5} год». '
        'value — короткая фраза по-русски, до 80 символов. '
        'confidence от 0 до 1. Если фактов нет, верни {"facts":[]}.';
  }

  static final RegExp _jsonBlock = RegExp(r'\{[\s\S]*\}');

  /// Разбор ответа ИИ. Незнакомые ключи превращаются в заметку.
  static List<MemoryDraftFact> parseStoryJson(String raw) {
    final m = _jsonBlock.firstMatch(raw);
    if (m == null) return const <MemoryDraftFact>[];
    Object? decoded;
    try {
      decoded = jsonDecode(m.group(0)!);
    } catch (_) {
      return const <MemoryDraftFact>[];
    }
    if (decoded is! Map) return const <MemoryDraftFact>[];
    final list = decoded['facts'];
    if (list is! List) return const <MemoryDraftFact>[];
    final out = <MemoryDraftFact>[];
    var notes = 0;
    final seen = <String>{};
    for (final e in list) {
      if (e is! Map) continue;
      var key = (e['key'] ?? '').toString().trim();
      var value = (e['value'] ?? '').toString().trim();
      if (value.isEmpty) continue;
      if (value.length > 120) value = '${value.substring(0, 117)}…';
      final conf = (e['confidence'] as num?)?.toDouble() ?? 0.7;
      if (!MemoryKey.storyKeys.contains(key)) {
        notes += 1;
        if (notes > 6) continue;
        key = 'note:${value.toLowerCase().hashCode.toUnsigned(32)}';
      }
      if (!seen.add(key)) continue;
      out.add(MemoryDraftFact(
        key: key,
        title: key.startsWith('note:') ? 'Из нашей истории' : MemoryKey.title(key),
        value: value,
        confidence: conf.clamp(0.0, 1.0),
      ));
    }
    return out;
  }

  static final RegExp _yearWord = RegExp(r'(19[89]\d|20[0-4]\d)');
  static final RegExp _buyVerb = RegExp(
    r'(купил|купила|купили|взял|взяла|взяли|приобр[её]л|приобрела|покупал|забрал|забрала)',
    caseSensitive: false,
  );
  static final RegExp _yearsAgo = RegExp(
    r'(\d{1,2})\s*(?:год|года|лет)\s*(?:назад|уже|вместе|езжу|владею)',
    caseSensitive: false,
  );
  static final RegExp _ownerNo = RegExp(
    r'(перв|втор|трет|четв[её]рт|пят)\S*\s+(?:владел|хозя)',
    caseSensitive: false,
  );
  static final RegExp _mileageBuy = RegExp(
    r'пробег\S*\s+(?:был\s+|была\s+|при\s+покупке\s+)?(?:около\s+|примерно\s+)?(\d[\d\s]{1,8})\s*(тыс|т\.?\s*км|км)?',
    caseSensitive: false,
  );

  /// Запасной разбор без ИИ: только то, что сказано прямо и однозначно.
  static List<MemoryDraftFact> parseStoryLocally(String text, {DateTime? now}) {
    final t = text.trim();
    if (t.isEmpty) return const <MemoryDraftFact>[];
    final low = t.toLowerCase();
    final nowYear = (now ?? DateTime.now()).year;
    final out = <MemoryDraftFact>[];

    final buy = _buyVerb.firstMatch(low);
    if (buy != null) {
      // Год рядом с глаголом покупки (в пределах 40 символов).
      final from = buy.start;
      final windowEnd = (buy.end + 40).clamp(0, low.length);
      final windowStart = (from - 40).clamp(0, low.length);
      final near = low.substring(windowStart, windowEnd);
      final y = _yearWord.firstMatch(near);
      if (y != null) {
        final year = int.parse(y.group(1)!);
        if (year <= nowYear) {
          out.add(MemoryDraftFact(
            key: MemoryKey.purchasedAt,
            title: MemoryKey.title(MemoryKey.purchasedAt),
            value: '$year год',
            confidence: 0.85,
          ));
        }
      }
    }
    if (out.every((d) => d.key != MemoryKey.purchasedAt)) {
      final ago = _yearsAgo.firstMatch(low);
      if (ago != null) {
        final n = int.tryParse(ago.group(1)!) ?? 0;
        if (n > 0 && n < 60) {
          out.add(MemoryDraftFact(
            key: MemoryKey.togetherSince,
            title: MemoryKey.title(MemoryKey.togetherSince),
            value: 'примерно с ${nowYear - n} года',
            confidence: 0.6,
          ));
        }
      }
    }
    final owner = _ownerNo.firstMatch(low);
    if (owner != null) {
      const names = <String, String>{
        'перв': 'первый владелец',
        'втор': 'второй владелец',
        'трет': 'третий владелец',
        'четв': 'четвёртый владелец',
        'пят': 'пятый владелец',
      };
      final stem = owner.group(1)!.replaceAll('ё', 'е');
      for (final e in names.entries) {
        if (stem.startsWith(e.key)) {
          out.add(MemoryDraftFact(
            key: MemoryKey.ownerCount,
            title: MemoryKey.title(MemoryKey.ownerCount),
            value: e.value,
            confidence: 0.85,
          ));
          break;
        }
      }
    }
    if (RegExp(r'(из салона|новой|новую|новым|с нуля)').hasMatch(low) &&
        buy != null) {
      out.add(MemoryDraftFact(
        key: MemoryKey.boughtNew,
        title: MemoryKey.title(MemoryKey.boughtNew),
        value: 'новой из салона',
        confidence: 0.7,
      ));
    } else if (RegExp(r'(с пробегом|б/у|бу |подержан)').hasMatch(low)) {
      out.add(MemoryDraftFact(
        key: MemoryKey.boughtNew,
        title: MemoryKey.title(MemoryKey.boughtNew),
        value: 'с пробегом',
        confidence: 0.75,
      ));
    }
    final mil = _mileageBuy.firstMatch(low);
    if (mil != null && buy != null) {
      final digits = mil.group(1)!.replaceAll(RegExp(r'\s'), '');
      var km = int.tryParse(digits) ?? 0;
      final unit = (mil.group(2) ?? '').toLowerCase();
      if (unit.startsWith('тыс') || unit.startsWith('т')) km *= 1000;
      if (km >= 100 && km < 2000000) {
        out.add(MemoryDraftFact(
          key: MemoryKey.mileageAtPurchase,
          title: MemoryKey.title(MemoryKey.mileageAtPurchase),
          value: '$km км',
          confidence: 0.7,
        ));
      }
    }
    // Короткие фразы знакомства — черновик-заметка, чтобы диалог не обрывался впустую.
    if (out.isEmpty &&
        RegExp(
          r'знаком|познакомил|мы\s+с\s+тобой|появил[ао]сь?\s+у\s+меня|'
          r'стала?\s+моей|стал\s+моим|взял[аи]?\s+(?:тебя|машину)',
        ).hasMatch(low)) {
      var note = text.trim();
      if (note.length > 120) note = '${note.substring(0, 117)}…';
      out.add(MemoryDraftFact(
        key: 'note:${note.toLowerCase().hashCode.toUnsigned(32)}',
        title: 'Из нашей истории',
        value: note,
        confidence: 0.55,
      ));
    }
    return out;
  }

  /// Текст «Вот что я поняла» для подтверждения перед сохранением.
  static String draftSummary(List<MemoryDraftFact> draft, {bool female = true}) {
    final buf = StringBuffer(
      female ? 'Вот что я поняла из рассказа:\n' : 'Вот что я понял из рассказа:\n',
    );
    for (final d in draft) {
      buf.writeln('• ${d.title}: ${d.value}');
    }
    buf.write('Всё верно? Запомню только после твоего «да».');
    return buf.toString();
  }

  /// Сохранить подтверждённые владельцем факты.
  static Future<int> commitDraft({
    required SharedPreferences prefs,
    required int carId,
    String source = MemorySource.ownerStory,
  }) async {
    final draft = loadDraft(prefs, carId);
    if (draft.isEmpty) return 0;
    final memory = load(prefs, carId);
    var n = 0;
    for (final d in draft) {
      final ok = memory.upsert(CarMemoryFact(
        id: newId() + n.toString(),
        key: d.key,
        category: MemoryKey.categoryOf(d.key),
        title: d.title,
        value: d.value,
        source: source,
        status: MemoryStatus.confirmed,
        confidence: 1.0,
      ));
      if (ok) n += 1;
    }
    memory.acquaintance = memory.acquaintance.copyWith(
      mode: memory.acquaintance.mode == 'gradual' ? 'gradual' : 'story',
    );
    await save(prefs, carId, memory);
    await saveDraft(prefs, carId, const <MemoryDraftFact>[]);
    return n;
  }

  // ---------------------------------------------------------------------------
  // Память для ИИ: подтверждённое отдельно от догадок.
  // ---------------------------------------------------------------------------

  /// Короткий блок для системного промпта чата и голоса.
  static String promptBlock(SharedPreferences prefs, int carId) {
    final memory = load(prefs, carId);
    final sure = memory.trusted;
    final guess = memory.guesses;
    if (sure.isEmpty && guess.isEmpty) return '';
    final buf = StringBuffer();
    if (sure.isNotEmpty) {
      buf.writeln(
        'car_memory_confirmed (это точно, можно опираться и упоминать к месту):',
      );
      for (final f in sure.take(14)) {
        buf.writeln('- ${f.title}: ${f.value}');
      }
    }
    if (guess.isNotEmpty) {
      buf.writeln(
        'car_memory_guess (это наблюдения, не факты: говори «похоже», «кажется», '
        'не утверждай):',
      );
      for (final f in guess.take(6)) {
        buf.writeln('- ${f.title}: ${f.value}');
      }
    }
    final unknown = <String>[
      for (final k in const [MemoryKey.purchasedAt, MemoryKey.togetherSince])
        if (!memory.has(k)) MemoryKey.title(k),
    ];
    if (unknown.length == 2) {
      buf.writeln(
        'car_memory_unknown: неизвестно, когда владелец купил машину и сколько '
        'они вместе. Дата добавления в CarSoul — это не дата покупки. Не называй '
        'срок знакомства, пока владелец не рассказал.',
      );
    }
    return buf.toString().trim();
  }

  /// То же для `app_context` бэкенда (/ai/command).
  static Map<String, dynamic> contextMap(SharedPreferences prefs, int carId) {
    final memory = load(prefs, carId);
    return {
      'confirmed': [
        for (final f in memory.trusted.take(14))
          {'title': f.title, 'value': f.value, 'source': f.source},
      ],
      'guesses': [
        for (final f in memory.guesses.take(6))
          {'title': f.title, 'value': f.value},
      ],
      'purchase_known':
          memory.has(MemoryKey.purchasedAt) || memory.has(MemoryKey.togetherSince),
    };
  }

  /// Сколько лет машине по году выпуска (для фраз «мне уже 8 лет»).
  static int? ageYears(CarMemory memory, {DateTime? now}) {
    final f = memory.byKey(MemoryKey.manufactureYear);
    final y = (f?.data['year'] as num?)?.toInt() ?? int.tryParse(f?.value ?? '');
    if (y == null || y < 1900) return null;
    final age = (now ?? DateTime.now()).year - y;
    return age < 0 ? null : age;
  }

  static String monthYear(DateTime d) => _monthYear(d);
}
