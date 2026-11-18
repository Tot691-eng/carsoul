import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import 'car_engagement_policy.dart';
import 'car_life_engagement_service.dart';
import 'car_travel_themes.dart';
import 'nearby_poi_service.dart';
import 'travel_place_description_service.dart';

/// Идея автопутешествия: 1–2 места из 1–2 тематик по настроению / наугад.
class TravelPlaceIdea {
  final String themeId;
  final String themeTitle;
  final String name;
  /// Короткое описание/подсказка из тегов OSM (или derived-from-tags).
  final String? description;
  final String? address;
  final double lat;
  final double lon;
  final double distanceKm;

  const TravelPlaceIdea({
    required this.themeId,
    required this.themeTitle,
    required this.name,
    this.description,
    required this.lat,
    required this.lon,
    required this.distanceKm,
    this.address,
  });

  Map<String, dynamic> toJson() => {
        'theme_id': themeId,
        'theme_title': themeTitle,
        'name': name,
        'description': description,
        'address': address,
        'lat': lat,
        'lon': lon,
        'distance_km': distanceKm,
      };

  factory TravelPlaceIdea.fromJson(Map<String, dynamic> json) {
    return TravelPlaceIdea(
      themeId: (json['theme_id'] ?? '').toString(),
      themeTitle: (json['theme_title'] ?? '').toString(),
      name: (json['name'] ?? 'Место').toString(),
      description: json['description']?.toString(),
      address: json['address']?.toString(),
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
    );
  }

  String get distanceLabel {
    if (distanceKm < 1) return '${(distanceKm * 1000).round()} м';
    return '${distanceKm.toStringAsFixed(0)} км';
  }
}

/// Проактивные и по запросу идеи автопутешествий (OSM Overpass).
class CarTravelIdeasService {
  CarTravelIdeasService._();

  /// Не повторять полный поиск сразу после пустого результата (по запросу).
  static const Duration _onRequestFailCooldown = Duration(minutes: 3);
  /// Проактивно не дергать Overpass, если недавно уже был пустой ответ.
  static const Duration _proactiveSkipAfterFail = Duration(minutes: 30);
  /// «Давно не выезжали» — раз в ~2 недели.
  static const Duration _fortnightTripInterval = Duration(days: 14);

  static final Set<int> _searchInFlight = {};

  static const String actionTypeOpenRoute = 'travel_open_route';
  static const String actionLabelOpenRoute = 'Построить маршрут';
  static const String actionTypeMoreIdeas = 'travel_more_ideas';
  static const String actionLabelMoreIdeas = 'Ещё идею';

  static const _userAgent = 'CarSoul/2.0.28 (travel-ideas; contact@carsoul.app)';
  static const _overpassHosts = [
    'https://overpass-api.de/api/interpreter',
    'https://lz4.overpass-api.de/api/interpreter',
  ];

  static String _lastKey(int carId) => 'car_${carId}_travel_ideas_last';
  static String _lastFailKey(int carId) => 'car_${carId}_travel_ideas_last_fail';
  static String _pendingKey(int carId) => 'car_${carId}_travel_ideas_pending';
  static String _shownKey(int carId) => 'car_${carId}_travel_ideas_shown';

  static bool _containsAny(String text, List<String> needles) {
    final l = text.toLowerCase().replaceAll('ё', 'е');
    for (final n in needles) {
      if (n.isNotEmpty && l.contains(n)) return true;
    }
    return false;
  }

  /// «Куда поехать», «интересные места», «подскажи куда съездить»…
  static bool looksLikeTravelRequest(String text) {
    final l = text.toLowerCase().replaceAll('ё', 'е').trim();
    if (l.isEmpty) return false;
    if (l.contains('осаго') || l.contains('запчаст') || l.contains('новост')) {
      return false;
    }

    const direct = [
      'куда поехать',
      'куда съездить',
      'куда съезжать',
      'куда махнуть',
      'куда сгонять',
      'автопутешеств',
      'путешеств',
      'предложи маршрут',
      'построй маршрут',
      'идея поездк',
      'идею поездк',
      'идеи для поезд',
      'выходные на машин',
      'маршрут на выходн',
      'на природу',
      'кемпинг',
      'глэмпинг',
      'достопримечательн',
      'интересные мест',
      'интересное мест',
      'есть настроение',
      'махнуть на',
      'махнуть в ',
      'махнуть к ',
      'куда свернуть',
    ];
    if (_containsAny(l, direct)) return true;

    if (_containsAny(l, ['подскаж', 'посовет', 'предлож', 'подбери', 'найди'])) {
      if (_containsAny(l, [
        'куда',
        'маршрут',
        'поездк',
        'съезд',
        'поехать',
        'махнуть',
        'отдых',
        'природ',
        'мест',
        'достоприм',
        'выходн',
        'путешеств',
        'кемпинг',
        'глэмпинг',
        'усадьб',
        'замок',
        'озер',
        'лес',
        'оздоров',
      ])) {
        return true;
      }
    }

    if (l.contains('маршрут') &&
        _containsAny(l, ['интерес', 'отдых', 'поездк', 'выходн', 'природ', 'красив'])) {
      return true;
    }

    if (_containsAny(l, ['место', 'места', 'локаци']) &&
        _containsAny(l, ['интересн', 'красив', 'отдых', 'поезд', 'посетить', 'съездить'])) {
      return true;
    }

    return false;
  }

  static bool _isFemale(SharedPreferences prefs, Car car) =>
      (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase() ==
      'female';

  static TravelMood detectMood(String text) {
    final l = text.toLowerCase().replaceAll('ё', 'е');
    if (l.contains('с дет') ||
        l.contains('семь') ||
        l.contains('зоопарк') ||
        l.contains('аквариум') ||
        l.contains('ребён') ||
        l.contains('ребен') ||
        l.contains('для детей')) {
      return TravelMood.family;
    }
    if (l.contains('романт') ||
        l.contains('вдвоём') ||
        l.contains('вдвоем') ||
        l.contains('свидан') ||
        l.contains('для двоих')) {
      return TravelMood.romance;
    }
    if (l.contains('культур') ||
        l.contains('музей') ||
        l.contains('усадьб') ||
        l.contains('замок') ||
        l.contains('храм') ||
        l.contains('монастыр') ||
        l.contains('галере') ||
        l.contains('истори') ||
        l.contains('руин')) {
      return TravelMood.culture;
    }
    if (l.contains('приключ') ||
        l.contains('троп') ||
        l.contains('пещер') ||
        l.contains('активн') ||
        l.contains('вело') ||
        l.contains('поход') ||
        l.contains('экстрим')) {
      return TravelMood.adventure;
    }
    if (l.contains('город') ||
        l.contains('прогулк') ||
        l.contains('по город') ||
        l.contains('смотров')) {
      return TravelMood.cityTrip;
    }
    if (l.contains('природ') ||
        l.contains('лес') ||
        l.contains('озёр') ||
        l.contains('озер') ||
        l.contains('водопад') ||
        l.contains('пляж') ||
        l.contains('парк') ||
        l.contains('вид ') ||
        l.contains('водоем') ||
        l.contains('водоём')) {
      return TravelMood.nature;
    }
    if (l.contains('отдых') ||
        l.contains('спа') ||
        l.contains('тишин') ||
        l.contains('расслаб') ||
        l.contains('отель') ||
        l.contains('глэмп') ||
        l.contains('кемпинг') ||
        l.contains('терм')) {
      return TravelMood.rest;
    }
    return TravelMood.any;
  }

  /// Конкретные тематики из текста («водопады», «усадьбы», «винодельни»…).
  static List<TravelTheme> detectPreferredThemes(String text) {
    final l = text.toLowerCase().replaceAll('ё', 'е');
    if (l.trim().isEmpty) return const [];

    const keywordToTheme = <String, String>{
      'кемпинг': 'camping',
      'кемп': 'camping',
      'палатк': 'camping',
      'глэмп': 'glamping',
      'шале': 'chalet',
      'домик': 'chalet',
      'троп': 'trails',
      'хайк': 'trails',
      'поход': 'trails',
      'город': 'cities',
      'усадьб': 'estates',
      'поместь': 'estates',
      'достопримечательн': 'attractions',
      'интересн': 'attractions',
      'природн': 'nature',
      'парк': 'parks',
      'отель': 'hotels',
      'гостиниц': 'hotels',
      'музей': 'museums',
      'замок': 'castles',
      'крепост': 'castles',
      'монастыр': 'monasteries',
      'храм': 'monasteries',
      'пляж': 'beaches',
      'озер': 'lakes',
      'озёр': 'lakes',
      'смотр': 'viewpoints',
      'водопад': 'waterfalls',
      'пещер': 'caves',
      'зоопарк': 'zoos',
      'аттракцион': 'theme_parks',
      'сад': 'gardens',
      'пикник': 'picnic',
      'руин': 'ruins',
      'памятник': 'monuments',
      'галере': 'galleries',
      'спа': 'spas',
      'баня': 'spas',
      'ферм': 'farmstay',
      'агро': 'farmstay',
      'винодел': 'vineyards',
      'виноград': 'vineyards',
      'винзавод': 'vineyards',
      'винный': 'vineyards',
      'терм': 'hot_springs',
      'горяч': 'hot_springs',
      'рыбалк': 'fishing',
      'птиц': 'birdwatching',
      'лошад': 'horse',
      'конн': 'horse',
      'вело': 'cycling',
      'башн': 'towers',
      'водохран': 'reservoirs',
      'аквариум': 'aquarium',
      'караван': 'caravan',
      'автокемп': 'caravan',
    };

    final ids = <String>{};
    for (final entry in keywordToTheme.entries) {
      if (l.contains(entry.key)) ids.add(entry.value);
    }
    // «на природу» без уточнения — broad nature themes.
    if (l.contains('на природ') || l.contains('в природ')) {
      ids.addAll(['nature', 'parks', 'lakes', 'viewpoints', 'waterfalls']);
    }

    final out = <TravelTheme>[];
    for (final id in ids) {
      final t = CarTravelThemes.byId(id);
      if (t != null) out.add(t);
    }
    return out;
  }

  /// Настроение «наугад» по времени суток (для проактивных подсказок).
  static TravelMood moodForNow() {
    final h = DateTime.now().hour;
    final weekday = DateTime.now().weekday;
    if (weekday >= 6) {
      final opts = [
        TravelMood.nature,
        TravelMood.rest,
        TravelMood.family,
        TravelMood.adventure,
        TravelMood.cityTrip,
      ];
      return opts[DateTime.now().millisecond % opts.length];
    }
    if (h < 11) return TravelMood.cityTrip;
    if (h < 16) return TravelMood.nature;
    if (h < 20) return TravelMood.culture;
    return TravelMood.rest;
  }

  static Future<void> savePendingPlaces(
    SharedPreferences prefs,
    int carId,
    List<TravelPlaceIdea> places,
  ) async {
    await prefs.setString(
      _pendingKey(carId),
      jsonEncode({
        'saved_at': DateTime.now().toIso8601String(),
        'places': places.map((e) => e.toJson()).toList(),
      }),
    );
  }

  static Future<List<TravelPlaceIdea>> loadPendingPlaces(
    SharedPreferences prefs,
    int carId,
  ) async {
    final raw = prefs.getString(_pendingKey(carId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final list = m['places'];
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((e) => TravelPlaceIdea.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.name.isNotEmpty && e.lat != 0)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> clearPending(SharedPreferences prefs, int carId) async {
    await prefs.remove(_pendingKey(carId));
  }

  static Future<CarEngagementMessage?> maybeBuildTravelMessage({
    required Car car,
    required SharedPreferences prefs,
    required Future<({double lat, double lon})?> Function() resolveLocation,
  }) {
    return fetchTravelMessage(
      car: car,
      prefs: prefs,
      resolveLocation: resolveLocation,
      forceOnRequest: false,
      userText: '',
    );
  }

  /// Раз в ~2 недели: мягкий намёк «давно не выбирались», без Overpass.
  static Future<CarEngagementMessage?> maybeBuildFortnightTripNudge({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    final lastRaw = prefs.getString('car_${car.id}_fortnight_trip_nudge_last');
    final last = lastRaw != null ? DateTime.tryParse(lastRaw) : null;
    if (last != null && DateTime.now().difference(last) < _fortnightTripInterval) {
      return null;
    }

    final lastTravelMs = prefs.getInt(_lastKey(car.id)) ?? 0;
    if (lastTravelMs > 0) {
      final sinceTravel = DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(lastTravelMs),
      );
      // Если travel-идеи и так свежие — nudge не нужен.
      if (sinceTravel < const Duration(days: 10)) return null;
    }

    final name = _displayName(car);
    const body =
        'Давно не выбирались вместе в небольшую поездку. Если будет окно — '
        'могу снова подсказать места рядом: природа, усадьбы или спокойный маршрут на пару часов.';

    return CarEngagementMessage(
      text: '$body\n\n— $name',
      emotion: ChatMessageEmotion.care,
      actionLabel: actionLabelMoreIdeas,
      actionType: actionTypeMoreIdeas,
    );
  }

  static Future<void> markFortnightNudgeDelivered(
    SharedPreferences prefs,
    int carId,
  ) async {
    if (carId <= 0) return;
    await prefs.setString(
      'car_${carId}_fortnight_trip_nudge_last',
      DateTime.now().toIso8601String(),
    );
  }

  static Future<CarEngagementMessage?> fetchTravelMessage({
    required Car car,
    required SharedPreferences prefs,
    required Future<({double lat, double lon})?> Function() resolveLocation,
    required bool forceOnRequest,
    String userText = '',
  }) async {
    if (car.id <= 0) return null;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final lastFailMs = prefs.getInt(_lastFailKey(car.id)) ?? 0;
    if (lastFailMs > 0) {
      final sinceFail = DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(lastFailMs),
      );
      if (forceOnRequest) {
        if (sinceFail < _onRequestFailCooldown) {
          return buildSearchCooldownMessage(
            car,
            prefs,
            wait: _onRequestFailCooldown - sinceFail,
          );
        }
      } else if (sinceFail < _proactiveSkipAfterFail) {
        return null;
      }
    }

    if (!forceOnRequest) {
      final lastMs = prefs.getInt(_lastKey(car.id)) ?? 0;
      if (lastMs > 0) {
        final elapsed = DateTime.now().difference(
          DateTime.fromMillisecondsSinceEpoch(lastMs),
        );
        final gap = CarEngagementPolicy.scaledInterval(
          prefs,
          car.id,
          CarEngagementPolicy.travelIntervalSteady,
        );
        if (elapsed < gap) return null;
      }
    }

    if (_searchInFlight.contains(car.id)) {
      if (forceOnRequest) {
        return buildSearchInProgressMessage(car, prefs);
      }
      return null;
    }

    _searchInFlight.add(car.id);
    try {
      final loc = await resolveLocation();
      if (loc == null) {
        if (!forceOnRequest) return null;
        return _noLocationMessage(car, prefs);
      }

      final mood = forceOnRequest && userText.trim().isNotEmpty
          ? detectMood(userText)
          : moodForNow();
      final preferredThemes = forceOnRequest
          ? detectPreferredThemes(userText)
          : const <TravelTheme>[];

      final places = await _pickIdeas(
        prefs: prefs,
        carId: car.id,
        lat: loc.lat,
        lon: loc.lon,
        mood: mood,
        preferredThemes: preferredThemes,
        // По запросу — всегда стараемся дать 2 разные тематики.
        wantVariety: forceOnRequest,
      );
      if (places.isEmpty) {
        await prefs.setInt(_lastFailKey(car.id), nowMs);
        if (!forceOnRequest) return null;
        return buildUnavailableMessage(car, prefs, onRequest: true);
      }

      await prefs.remove(_lastFailKey(car.id));
      await savePendingPlaces(prefs, car.id, places);
      // Проактив: интервал/«уже показано» — только после доставки в чат
      // (иначе при «Среднем» уровне уведомлений таймер сгорал без сообщения).
      if (forceOnRequest) {
        await prefs.setInt(_lastKey(car.id), nowMs);
        await _markShown(prefs, car.id, places);
      }

      return _engagementForPlaces(
        car: car,
        prefs: prefs,
        places: places,
        onRequest: forceOnRequest,
        mood: mood,
      );
    } finally {
      _searchInFlight.remove(car.id);
    }
  }

  static CarEngagementMessage _engagementForPlaces({
    required Car car,
    required SharedPreferences prefs,
    required List<TravelPlaceIdea> places,
    required bool onRequest,
    required TravelMood mood,
  }) {
    final first = places.first;
    final second = places.length > 1 ? places[1] : null;
    return CarEngagementMessage(
      text: buildTeaser(car, prefs, places, onRequest: onRequest, mood: mood),
      emotion: ChatMessageEmotion.joy,
      actionLabel: _routeButtonLabel(first),
      actionType: actionTypeOpenRoute,
      actionUrl: '0',
      actionLabel2: second != null ? _routeButtonLabel(second) : null,
      actionType2: second != null ? actionTypeOpenRoute : null,
      actionUrl2: second != null ? '1' : null,
    );
  }

  static String _routeButtonLabel(TravelPlaceIdea place) {
    final name = place.name.trim();
    if (name.length <= 24) return 'Маршрут: $name';
    return 'Маршрут: ${name.substring(0, 22).trim()}…';
  }

  static CarEngagementMessage buildUnavailableMessage(
    Car car,
    SharedPreferences prefs, {
    required bool onRequest,
  }) {
    final name = _displayName(car);
    final body = onRequest
        ? 'Рядом пока не нашла ярких мест по картам. Попробуй через пару минут '
            'или уточни запрос: природа, с детьми, усадьбы, отдых на природе.'
        : 'Не удалось подобрать идею поездки — загляни в чат позже.';
    final female = _isFemale(prefs, car);
    final fixed = female
        ? body
        : body
            .replaceFirst('не нашла', 'не нашёл')
            .replaceFirst('Не удалось', 'Не удалось');
    return CarEngagementMessage(
      text: '$fixed\n\n— $name',
      emotion: ChatMessageEmotion.neutral,
      actionLabel: actionLabelMoreIdeas,
      actionType: actionTypeMoreIdeas,
    );
  }

  /// Уже идёт поиск — не запускать второй параллельно.
  static CarEngagementMessage buildSearchInProgressMessage(
    Car car,
    SharedPreferences prefs,
  ) {
    final name = _displayName(car);
    final female = _isFemale(prefs, car);
    final body = female
        ? 'Уже ищу места по картам — подожди немного, скоро отвечу.'
        : 'Уже ищу места по картам — подожди немного, скоро отвечу.';
    return CarEngagementMessage(
      text: '$body\n\n— $name',
      emotion: ChatMessageEmotion.neutral,
    );
  }

  /// Слишком частый повтор после пустого результата.
  static CarEngagementMessage buildSearchCooldownMessage(
    Car car,
    SharedPreferences prefs, {
    required Duration wait,
  }) {
    final name = _displayName(car);
    final mins = wait.inMinutes.clamp(1, 99);
    final female = _isFemale(prefs, car);
    final body = female
        ? 'Недавно уже искала рядом — новый поиск через ~$mins мин. '
            'Можно уточнить запрос: природа, дети, усадьбы.'
        : 'Недавно уже искал рядом — новый поиск через ~$mins мин. '
            'Можно уточнить запрос: природа, дети, усадьбы.';
    return CarEngagementMessage(
      text: '$body\n\n— $name',
      emotion: ChatMessageEmotion.neutral,
    );
  }

  /// Не дублировать подряд одинаковые ответы «ничего не найдено».
  static bool isDuplicateTravelReply(String? previousAiText, String nextText) {
    final prev = (previousAiText ?? '').trim();
    final next = nextText.trim();
    if (prev.isEmpty || next.isEmpty) return false;
    if (prev == next) return true;
    const markers = [
      'Рядом пока не нашла',
      'Рядом пока не нашёл',
      'Уже ищу места по картам',
      'Недавно уже искала',
      'Недавно уже искал',
    ];
    for (final m in markers) {
      if (prev.contains(m) && next.contains(m)) return true;
    }
    return false;
  }

  static CarEngagementMessage _noLocationMessage(Car car, SharedPreferences prefs) {
    final name = _displayName(car);
    return CarEngagementMessage(
      text:
          'Чтобы предложить маршрут, нужна геолокация машины или телефона. '
          'Включи передачу координат и скажи снова «куда поехать».\n\n— $name',
      emotion: ChatMessageEmotion.care,
    );
  }

  static String buildTeaser(
    Car car,
    SharedPreferences prefs,
    List<TravelPlaceIdea> places, {
    required bool onRequest,
    required TravelMood mood,
  }) {
    final name = _displayName(car);
    final female = _isFemale(prefs, car);
    final moodHint = _moodHintRu(mood);
    final intro = onRequest
        ? (female
            ? 'Подобрала идею для автопутешествия$moodHint:'
            : 'Подобрал идею для автопутешествия$moodHint:')
        : (female
            ? 'Если есть настроение куда-нибудь махнуть$moodHint — вот идея:'
            : 'Если есть настроение куда-нибудь махнуть$moodHint — вот идея:');

    final buf = StringBuffer(intro);
    if (onRequest && places.length >= 2 && places[0].themeId != places[1].themeId) {
      buf.writeln();
      buf.write(
        female
            ? 'Два разных типа мест — выбери, что ближе по настроению.'
            : 'Два разных типа мест — выбери, что ближе по настроению.',
      );
    }
    buf.writeln();
    for (var i = 0; i < places.length; i++) {
      final p = places[i];
      buf.writeln();
      buf.writeln('${i + 1}. ${p.themeTitle}: «${p.name}» (~${p.distanceLabel})');
      final d = p.description?.trim();
      if (d != null && d.isNotEmpty) {
        buf.writeln('   $d');
      }
      final addr = (p.address ?? '').trim();
      if (addr.isNotEmpty && addr.length < 100) {
        buf.writeln('   📍 $addr');
      }
    }
    buf.writeln();
    buf.write(
      places.length == 1
          ? 'Нажми кнопку ниже — построю маршрут в навигаторе. Или скажи «ещё идею».'
          : 'Две кнопки маршрута — к каждому месту отдельно. Или скажи «ещё идею».',
    );
    buf.write('\n\n— $name');
    return buf.toString();
  }

  static String _moodHintRu(TravelMood mood) {
    switch (mood) {
      case TravelMood.rest:
        return ' (на отдых)';
      case TravelMood.adventure:
        return ' (поактивнее)';
      case TravelMood.culture:
        return ' (культура и история)';
      case TravelMood.nature:
        return ' (природа)';
      case TravelMood.romance:
        return ' (для двоих)';
      case TravelMood.family:
        return ' (с семьёй)';
      case TravelMood.cityTrip:
        return ' (городки и прогулки)';
      case TravelMood.any:
        return '';
    }
  }

  static String _displayName(Car car) =>
      car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();

  static Future<List<TravelPlaceIdea>> _pickIdeas({
    required SharedPreferences prefs,
    required int carId,
    required double lat,
    required double lon,
    required TravelMood mood,
    List<TravelTheme> preferredThemes = const [],
    bool wantVariety = false,
  }) async {
    final rng = math.Random();
    final shown = prefs.getStringList(_shownKey(carId)) ?? const <String>[];
    final results = <TravelPlaceIdea>[];
    final usedThemeIds = <String>{};

    Future<void> tryThemes(Iterable<TravelTheme> themes, {int limit = 8}) async {
      for (final theme in themes.take(limit)) {
        if (results.length >= 2) break;
        if (usedThemeIds.contains(theme.id)) continue;
        final found = await _searchTheme(
          theme: theme,
          lat: lat,
          lon: lon,
          avoidKeys: {...shown, ...results.map(_placeKey)},
        );
        if (found != null) {
          results.add(found);
          usedThemeIds.add(theme.id);
        }
      }
    }

    // 1) Явные тематики из фразы («водопад», «усадьба»…).
    if (preferredThemes.isNotEmpty) {
      final preferred = List<TravelTheme>.from(preferredThemes)..shuffle(rng);
      await tryThemes(preferred, limit: preferred.length);
    }

    // 2) Добираем по настроению / случайно — разными типами мест.
    if (results.length < (wantVariety ? 2 : 1)) {
      final pool = List<TravelTheme>.from(CarTravelThemes.forMood(mood))
        ..shuffle(rng);
      // На запрос без явной темы — всегда целимся в 2 разные тематики.
      final need = wantVariety ? 2 : (1 + rng.nextInt(2));
      await tryThemes(
        pool.where((t) => !usedThemeIds.contains(t.id)),
        limit: need + 4,
      );
    }

    // 3) Fallback: любые тематики, пока нет хотя бы одного места.
    if (results.isEmpty) {
      final fallback = List<TravelTheme>.from(CarTravelThemes.all)..shuffle(rng);
      await tryThemes(fallback, limit: 8);
    }

    // 4) Если по запросу одно место — добьём второе из другой тематики.
    if (wantVariety && results.length == 1) {
      final fill = List<TravelTheme>.from(CarTravelThemes.all)..shuffle(rng);
      await tryThemes(
        fill.where((t) => !usedThemeIds.contains(t.id)),
        limit: 6,
      );
    }

    return results;
  }

  static String _placeKey(TravelPlaceIdea p) =>
      '${p.themeId}|${p.name}|${p.lat.toStringAsFixed(3)}';

  static Future<void> _markShown(
    SharedPreferences prefs,
    int carId,
    List<TravelPlaceIdea> places,
  ) async {
    final list = prefs.getStringList(_shownKey(carId)) ?? <String>[];
    for (final p in places) {
      final k = _placeKey(p);
      list.remove(k);
      list.add(k);
    }
    while (list.length > 120) {
      list.removeAt(0);
    }
    await prefs.setStringList(_shownKey(carId), list);
  }

  /// После успешной постановки проактивной идеи поездки в чат.
  static Future<void> markProactiveDelivered(
    SharedPreferences prefs,
    int carId,
  ) async {
    final places = await loadPendingPlaces(prefs, carId);
    if (places.isEmpty) return;
    await prefs.setInt(_lastKey(carId), DateTime.now().millisecondsSinceEpoch);
    await _markShown(prefs, carId, places);
  }

  static Future<TravelPlaceIdea?> _searchTheme({
    required TravelTheme theme,
    required double lat,
    required double lon,
    required Set<String> avoidKeys,
  }) async {
    final radiusM = (theme.preferredRadiusKm * 1000).round().clamp(15000, 200000);
    // Несколько фильтров через `;` — OR по разным ключам OSM.
    final filters = theme.overpassFilter
        .split(';')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (filters.isEmpty) return null;

    final buf = StringBuffer('[out:json][timeout:25];(');
    for (final filter in filters) {
      buf.write('node$filter(around:$radiusM,$lat,$lon);');
      buf.write('way$filter(around:$radiusM,$lat,$lon);');
      buf.write('relation$filter(around:$radiusM,$lat,$lon);');
    }
    buf.write(');out center 40;');
    final query = buf.toString();

    Map<String, dynamic>? data;
    for (final host in _overpassHosts) {
      try {
        final resp = await http
            .post(
              Uri.parse(host),
              headers: {
                'User-Agent': _userAgent,
                'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
              },
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 28));
        if (resp.statusCode != 200) continue;
        data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        break;
      } catch (_) {
        continue;
      }
    }
    if (data == null) return null;

    final elements = data['elements'];
    if (elements is! List || elements.isEmpty) return null;

    final candidates = <TravelPlaceIdea>[];
    for (final raw in elements) {
      if (raw is! Map) continue;
      final el = Map<String, dynamic>.from(raw);
      final tags = el['tags'] is Map
          ? Map<String, dynamic>.from(el['tags'] as Map)
          : <String, dynamic>{};
      final name = (tags['name'] ?? tags['name:ru'] ?? '').toString().trim();
      if (name.isEmpty) continue;

      // Винодельни: не подсовываем обычные бары/кафе как «виноградники».
      if (theme.id == 'vineyards') {
        final amenity = tags['amenity']?.toString();
        final craft = tags['craft']?.toString();
        final landuse = tags['landuse']?.toString();
        final tourism = tags['tourism']?.toString();
        final isWinery = craft == 'winery' ||
            landuse == 'vineyard' ||
            tourism == 'wine_cellar';
        if (!isWinery) continue;
        if ((amenity == 'bar' || amenity == 'pub' || amenity == 'cafe') &&
            craft != 'winery' &&
            landuse != 'vineyard') {
          continue;
        }
      }

      double? plat = (el['lat'] as num?)?.toDouble();
      double? plon = (el['lon'] as num?)?.toDouble();
      final center = el['center'];
      if ((plat == null || plon == null) && center is Map) {
        plat = (center['lat'] as num?)?.toDouble();
        plon = (center['lon'] as num?)?.toDouble();
      }
      if (plat == null || plon == null) continue;

      final dist = _haversineKm(lat, lon, plat, plon);
      if (dist < 1.5) continue; // слишком рядом — не «поездка»

      final addr = _addressFromTags(tags);
      final baseDesc = _describeFromTags(theme: theme, tags: tags, name: name);
      final description = await TravelPlaceDescriptionService.enrich(
            name: name,
            lat: plat,
            lon: plon,
            tags: tags,
            theme: theme,
            fallback: baseDesc,
          ) ??
          baseDesc;
      final idea = TravelPlaceIdea(
        themeId: theme.id,
        themeTitle: theme.title,
        name: name,
        description: description,
        address: addr,
        lat: plat,
        lon: plon,
        distanceKm: dist,
      );
      if (avoidKeys.contains(_placeKey(idea))) continue;
      candidates.add(idea);
    }

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    // Берём случайное из ближайшей десятки — не всегда одно и то же.
    final top = candidates.take(10).toList()..shuffle(math.Random());
    return top.first;
  }

  static String? _addressFromTags(Map<String, dynamic> tags) {
    final full = (tags['addr:full'] ?? '').toString().trim();
    if (full.isNotEmpty) return full;
    final city = (tags['addr:city'] ??
            tags['addr:town'] ??
            tags['addr:place'] ??
            tags['is_in:city'] ??
            '')
        .toString()
        .trim();
    final street = (tags['addr:street'] ?? '').toString().trim();
    if (street.isNotEmpty && city.isNotEmpty) return '$street, $city';
    if (city.isNotEmpty) return city;
    if (street.isNotEmpty) return street;
    return null;
  }

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(lat1)) *
            math.cos(_rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  static double _rad(double deg) => deg * math.pi / 180.0;

  static Future<bool> openRouteAtIndex(
    SharedPreferences prefs,
    int carId,
    int index,
  ) async {
    final places = await loadPendingPlaces(prefs, carId);
    if (places.isEmpty || index < 0 || index >= places.length) return false;
    final p = places[index];
    return NearbyPoiService.openInNavigator(
      lat: p.lat,
      lon: p.lon,
      name: p.name,
    );
  }

  static Future<bool> openPendingRoute(SharedPreferences prefs, int carId) async {
    return openRouteAtIndex(prefs, carId, 0);
  }

  static const _osmKindRu = <String, String>{
    'camp_site': 'кемпинг — можно с ночёвкой на машине или в палатке',
    'caravan_site': 'стоянка для автодомов и кемперов',
    'chalet': 'домик или шале для спокойного отдыха',
    'hotel': 'отель для остановки и ночлега',
    'hostel': 'хостел для бюджетной ночёвки',
    'guest_house': 'гостевой дом',
    'motel': 'мотель у трассы',
    'museum': 'музей — можно осмотреть экспозицию',
    'gallery': 'художественная галерея',
    'attraction': 'туристическая достопримечательность',
    'viewpoint': 'смотровая площадка с красивым видом',
    'picnic_site': 'место для пикника на природе',
    'zoo': 'зоопарк — подходит для семейной поездки',
    'theme_park': 'парк развлечений',
    'castle': 'замок — историческое место для прогулки',
    'manor': 'усадьба или поместье',
    'monastery': 'монастырь или храм',
    'ruins': 'руины — интересно для любителей истории',
    'archaeological_site': 'археологический памятник',
    'memorial': 'мемориал или памятник',
    'peak': 'вершина или смотровая точка',
    'cliff': 'скала или обрыв с видом',
    'waterfall': 'водопад',
    'spring': 'родник или ключ',
    'cave_entrance': 'вход в пещеру',
    'beach': 'пляж или берег для отдыха',
    'forest': 'лесной массив для прогулок',
    'wood': 'лесопарк',
    'nature_reserve': 'заповедник или заказник',
    'national_park': 'национальный парк',
    'park': 'парк для прогулок',
    'garden': 'сад или парк',
    'lake': 'озеро',
    'reservoir': 'водохранилище',
    'river': 'река',
    'town': 'городок для прогулки и кафе',
    'city': 'город для однодневной поездки',
    'village': 'деревня или село',
    'hamlet': 'маленький населённый пункт',
  };

  static bool _hasCyrillic(String text) =>
      RegExp(r'[а-яА-ЯёЁ]').hasMatch(text);

  static String _firstSentence(String text, {int maxLen = 140}) {
    final cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return '';
    final dot = cleaned.indexOf('. ');
    final cut = dot > 20 && dot < maxLen ? cleaned.substring(0, dot + 1) : cleaned;
    if (cut.length <= maxLen) return cut;
    return '${cut.substring(0, maxLen - 1).trim()}…';
  }

  static String? _describeFromTags({
    required TravelTheme theme,
    required Map<String, dynamic> tags,
    String name = '',
  }) {
    for (final key in ['description:ru', 'description', 'note', 'tourism:description']) {
      final raw = tags[key]?.toString().trim() ?? '';
      if (raw.isNotEmpty && _hasCyrillic(raw)) {
        return _firstSentence(raw, maxLen: 220);
      }
    }

    final amenity = tags['amenity']?.toString().trim();
    final craft = tags['craft']?.toString().trim();
    final landuse = tags['landuse']?.toString().trim();
    final tourism = tags['tourism']?.toString().trim();
    final cuisine = tags['cuisine']?.toString().trim() ?? '';
    final nameL = name.toLowerCase();

    // Явно различаем бар и винодельню — частая путаница.
    if (amenity == 'bar' || amenity == 'pub') {
      if (cuisine.contains('wine') ||
          nameL.contains('wine') ||
          nameL.contains('вин')) {
        return 'Винный бар / винная точка — можно попробовать вина. '
            'Это не виноградник и не производство.';
      }
      return amenity == 'pub' ? 'Паб' : 'Бар';
    }
    if (craft == 'winery') {
      return 'Винодельня — производство и дегустация вина.';
    }
    if (landuse == 'vineyard') {
      return 'Виноградник — прогулка среди лоз.';
    }
    if (tourism == 'wine_cellar') {
      return 'Винный погреб / дегустационная.';
    }

    final parts = <String>[];

    final kindKey = tourism ??
        tags['natural']?.toString().trim() ??
        tags['historic']?.toString().trim() ??
        tags['leisure']?.toString().trim() ??
        amenity ??
        tags['place']?.toString().trim();
    if (kindKey != null && kindKey.isNotEmpty) {
      final ru = _osmKindRu[kindKey];
      if (ru != null) {
        parts.add(ru);
      }
    }

    final routeKind = tags['route']?.toString().trim();
    if (routeKind == 'hiking' && parts.isEmpty) {
      parts.add('пеший маршрут или туристическая тропа');
    } else if (routeKind == 'bicycle' && parts.isEmpty) {
      parts.add('веломаршрут');
    }

    if (parts.isEmpty) {
      parts.add('Место по теме «${theme.title}»');
    }

    final fee = tags['fee']?.toString().trim();
    if (fee == 'no') {
      parts.add('вход свободный');
    } else if (fee == 'yes') {
      parts.add('может быть платный вход');
    }

    return parts.take(2).join('. ');
  }
}
