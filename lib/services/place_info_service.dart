import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import 'car_life_engagement_service.dart';

/// Справка о месте по названию (Wikipedia), без GPS машины.
/// Без GPT — экономия токенов. Кэш в памяти + SharedPreferences.
class PlaceInfoService {
  PlaceInfoService._();

  static const _userAgent = 'CarSoul/2.0.94 (place-info; contact@carsoul.app)';
  static const _prefsCacheKey = 'place_info_wiki_cache_v1';
  static const int _maxCacheEntries = 80;
  static const Duration _cacheTtl = Duration(days: 7);

  static final Map<String, _CachedPlace> _mem = {};

  static const String actionTypeOpenMaps = 'place_open_maps';
  static const String actionLabelOpenMaps = 'Открыть на карте';

  /// Вопрос про место / достопримечательность / «хочу туда поехать».
  static bool looksLikePlaceInfoRequest(String text) {
    final t = _norm(text);
    if (t.length < 6 || t.length > 180) return false;

    // Не перехватывать сервисные/запчастные запросы.
    if (_looksLikeCarDomain(t)) return false;

    // «Ближайшая АЗС» — другой роут.
    if ((t.contains('ближайш') || t.contains('рядом') || t.contains('поблизости')) &&
        (t.contains('азс') ||
            t.contains('заправ') ||
            t.contains('сто') ||
            t.contains('техосмотр'))) {
      return false;
    }

    const markers = [
      'достопримечат',
      'что за место',
      'что за здание',
      'что за памятник',
      'что за музей',
      'что за парк',
      'что за собор',
      'что за усадьб',
      'что за замок',
      'что такое ',
      'расскажи про ',
      'расскажи о ',
      'расскажи об ',
      'про место ',
      'про музей ',
      'про парк ',
      'про усадьб',
      'про замок ',
      'про собор ',
    ];
    for (final m in markers) {
      if (t.contains(m)) return true;
    }

    // «Хочу поехать в Эрмитаж» — нужен предлог + название (не «куда поехать» без места).
    if (RegExp(
      r'хочу\s+(?:поехать|съездить)\s+(?:в|на|к|ко)\s+\S',
    ).hasMatch(t)) {
      return true;
    }
    if (RegExp(
      r'стоит\s+ли\s+ехать\s+(?:в|на|к|ко)\s+\S',
    ).hasMatch(t)) {
      return true;
    }
    if (RegExp(
      r'интересно\s+ли\s+ехать\s+(?:в|на|к|ко)\s+\S',
    ).hasMatch(t)) {
      return true;
    }
    if (RegExp(r'куда\s+ехать\s+на\s+\S').hasMatch(t)) {
      return true;
    }

    // «Красная площадь что это» / «Эрмитаж расскажи»
    if (RegExp(r'(что\s+это|расскажи|интересн)').hasMatch(t) &&
        RegExp(
          r'(площад|музей|парк|усадьб|замок|собор|монастыр|дворец|башн|кремл|набережн|водопад|остров|гора\b)',
        ).hasMatch(t)) {
      return true;
    }
    return false;
  }

  static bool _looksLikeCarDomain(String t) {
    const bad = [
      'масл',
      'фильтр',
      'колодк',
      'акб',
      'аккумулятор',
      'свеч',
      'тормоз',
      'двигател',
      'коробк',
      'трансмисс',
      'подвеск',
      'запчаст',
      'заведи',
      'заглуши',
      'пробег',
      'осаго',
      'каско',
      'заправ',
      'бензин',
      'расход',
      'то ',
      'сервисное',
    ];
    for (final b in bad) {
      if (t.contains(b)) return true;
    }
    return false;
  }

  /// Вытащить название места из фразы пользователя.
  static String? extractPlaceQuery(String text) {
    var t = text.trim();
    if (t.isEmpty) return null;

    final quoted = RegExp(r'[«"„](.+?)[»"“]').firstMatch(t);
    if (quoted != null) {
      final q = quoted.group(1)?.trim() ?? '';
      if (q.length >= 2) return q;
    }

    final patterns = <RegExp>[
      RegExp(
        r'^расскажи\s+(?:подробнее\s+)?(?:про|о|об)\s+(.+?)[\?!.]*$',
        caseSensitive: false,
      ),
      RegExp(
        r'^что\s+(?:такое|за)\s+(.+?)[\?!.]*$',
        caseSensitive: false,
      ),
      RegExp(
        r'^(?:про|о|об)\s+(место\s+)?(.+?)[\?!.]*$',
        caseSensitive: false,
      ),
      RegExp(
        r'хочу\s+(?:поехать|съездить)\s+(?:в|на|к|ко)\s+(.+?)[\?!.]*$',
        caseSensitive: false,
      ),
      RegExp(
        r'стоит\s+ли\s+ехать\s+(?:в|на|к|ко)\s+(.+?)[\?!.]*$',
        caseSensitive: false,
      ),
      RegExp(
        r'достопримечательност\w*\s+(.+?)[\?!.]*$',
        caseSensitive: false,
      ),
      RegExp(
        r'^(.+?)\s+(?:что\s+это|расскажи|интересн\w*)[\?!.]*$',
        caseSensitive: false,
      ),
    ];

    for (final re in patterns) {
      final m = re.firstMatch(t);
      if (m == null) continue;
      // last non-null group
      for (var i = m.groupCount; i >= 1; i--) {
        final g = (m.group(i) ?? '').trim();
        if (g.length >= 2 && g.toLowerCase() != 'место') {
          return _cleanupQuery(g);
        }
      }
    }

    // Fallback: убрать вопросительные хвосты.
    t = t
        .replaceAll(
          RegExp(r'расскажи\s+(про|о|об)\s+', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'что\s+(такое|за)\s+', caseSensitive: false),
          '',
        )
        .replaceAll(
          RegExp(r'достопримечательност\w*\s*', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'[?!.]+$'), '')
        .trim();
    if (t.length >= 3 && t.length <= 80 && !_looksLikeCarDomain(_norm(t))) {
      return _cleanupQuery(t);
    }
    return null;
  }

  static String _cleanupQuery(String q) {
    var s = q.trim();
    s = s.replaceAll(
      RegExp(r'^(это|там|сюда|туда)\s+', caseSensitive: false),
      '',
    );
    s = s.replaceAll(
      RegExp(r'\s+(пожалуйста|плиз)$', caseSensitive: false),
      '',
    );
    s = s.replaceAll(RegExp(r'[?!.]+$'), '').trim();
    return s;
  }

  static Future<CarEngagementMessage?> answerPlaceQuestion({
    required Car car,
    required SharedPreferences prefs,
    required String userText,
  }) async {
    final query = extractPlaceQuery(userText);
    if (query == null || query.length < 2) {
      return _fail(car, 'Не понял, про какое место речь. Напиши название яснее.');
    }

    final hit = await lookup(query, prefs: prefs);
    final dn = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();

    if (hit == null) {
      return CarEngagementMessage(
        text:
            'По «$query» в открытых источниках ничего надёжного не нашёл. '
            'Уточни название или город — попробую ещё раз.\n\n— $dn',
        emotion: ChatMessageEmotion.neutral,
      );
    }

    final buf = StringBuffer()
      ..writeln('📍 ${hit.title}')
      ..writeln()
      ..writeln(hit.extract);
    if (hit.description != null &&
        hit.description!.isNotEmpty &&
        !hit.extract.contains(hit.description!)) {
      buf.writeln();
      buf.writeln(hit.description);
    }
    buf.writeln();
    buf.writeln('Если соберёшься туда — могу подсказать маршрут на карте.');
    buf.writeln('\n— $dn');

    String? mapsUrl;
    if (hit.lat != null && hit.lon != null) {
      mapsUrl =
          'https://yandex.ru/maps/?pt=${hit.lon},${hit.lat}&z=15&l=map';
    } else if (hit.pageUrl != null && hit.pageUrl!.isNotEmpty) {
      mapsUrl = hit.pageUrl;
    }

    return CarEngagementMessage(
      text: buf.toString().trim(),
      emotion: ChatMessageEmotion.joy,
      actionLabel: mapsUrl != null
          ? (hit.lat != null ? actionLabelOpenMaps : 'Подробнее')
          : null,
      actionType: mapsUrl != null ? actionTypeOpenMaps : null,
      actionUrl: mapsUrl,
    );
  }

  static CarEngagementMessage _fail(Car car, String msg) {
    final dn = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();
    return CarEngagementMessage(
      text: '$msg\n\n— $dn',
      emotion: ChatMessageEmotion.neutral,
    );
  }

  static Future<PlaceLookupHit?> lookup(
    String query, {
    SharedPreferences? prefs,
  }) async {
    final key = _norm(query);
    if (key.isEmpty) return null;

    final mem = _mem[key];
    if (mem != null && DateTime.now().difference(mem.at) < _cacheTtl) {
      return mem.hit;
    }

    if (prefs != null) {
      final disk = await _loadDisk(prefs, key);
      if (disk != null) {
        _mem[key] = _CachedPlace(hit: disk, at: DateTime.now());
        return disk;
      }
    }

    final hit = await _fetchWikipedia(query);
    if (hit != null) {
      _mem[key] = _CachedPlace(hit: hit, at: DateTime.now());
      if (prefs != null) await _saveDisk(prefs, key, hit);
    }
    return hit;
  }

  static Future<PlaceLookupHit?> _fetchWikipedia(String query) async {
    try {
      final searchUri = Uri.https('ru.wikipedia.org', '/w/api.php', {
        'action': 'opensearch',
        'search': query,
        'limit': '6',
        'namespace': '0',
        'format': 'json',
      });
      final searchResp = await http
          .get(searchUri, headers: {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 12));
      if (searchResp.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(searchResp.bodyBytes));
      if (decoded is! List || decoded.length < 2) return null;
      final titles = decoded[1];
      if (titles is! List || titles.isEmpty) return null;

      PlaceLookupHit? best;
      var bestScore = -1;
      for (final raw in titles) {
        final title = raw?.toString().trim() ?? '';
        if (title.isEmpty) continue;
        final summary = await _summary(title);
        if (summary == null) continue;
        final score = _scoreHit(query, summary);
        if (score > bestScore) {
          bestScore = score;
          best = summary;
        }
        if (bestScore >= 12) break;
      }
      if (best == null || bestScore < 3) return null;
      return best;
    } catch (_) {
      return null;
    }
  }

  static Future<PlaceLookupHit?> _summary(String title) async {
    try {
      final encoded = Uri.encodeComponent(title.replaceAll(' ', '_'));
      final uri = Uri.parse(
        'https://ru.wikipedia.org/api/rest_v1/page/summary/$encoded',
      );
      final resp = await http
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      if (data is! Map) return null;
      final type = data['type']?.toString() ?? '';
      if (type == 'disambiguation') return null;

      final extract = (data['extract'] ?? '').toString().trim();
      if (extract.length < 40) return null;
      if (!_isAcceptablePlaceText(extract)) return null;

      double? lat;
      double? lon;
      final coords = data['coordinates'];
      if (coords is Map) {
        lat = (coords['lat'] as num?)?.toDouble();
        lon = (coords['lon'] as num?)?.toDouble();
      }

      final desc = data['description']?.toString().trim();
      final pageUrl = data['content_urls'] is Map
          ? ((data['content_urls'] as Map)['desktop'] is Map
                ? ((data['content_urls'] as Map)['desktop'] as Map)['page']
                      ?.toString()
                : null)
          : null;

      return PlaceLookupHit(
        title: (data['title'] ?? title).toString(),
        extract: _trimForChat(extract),
        description: desc,
        lat: lat,
        lon: lon,
        pageUrl: pageUrl,
      );
    } catch (_) {
      return null;
    }
  }

  static int _scoreHit(String query, PlaceLookupHit hit) {
    var score = 0;
    final q = _norm(query);
    final title = _norm(hit.title);
    if (title == q) {
      score += 10;
    } else if (title.contains(q) || q.contains(title)) {
      score += 7;
    } else {
      final qt = q.split(' ').where((e) => e.length > 2).toSet();
      final tt = title.split(' ').where((e) => e.length > 2).toSet();
      score += qt.intersection(tt).length * 2;
    }
    if (hit.lat != null && hit.lon != null) score += 4;
    final d = (hit.description ?? '').toLowerCase();
    const geoHints = [
      'город',
      'село',
      'деревн',
      'музей',
      'парк',
      'дворец',
      'замок',
      'собор',
      'храм',
      'площад',
      'набереж',
      'остров',
      'гора',
      'водопад',
      'памятник',
      'достопримечат',
      'архитектур',
      'район',
      'область',
      'край',
      'республик',
    ];
    for (final h in geoHints) {
      if (d.contains(h) || hit.extract.toLowerCase().contains(h)) {
        score += 2;
        break;
      }
    }
    return score;
  }

  static bool _isAcceptablePlaceText(String text) {
    final t = text.toLowerCase().replaceAll('ё', 'е');
    const reject = [
      'программн',
      'операционн',
      'microsoft',
      'windows',
      'linux',
      'unix',
      'android',
      'ios ',
      'компьютер',
      'открытый исход',
      'open source',
      'программное обеспеч',
      'эмулятор',
      'фреймворк',
      'framework',
      'язык программирован',
      'software',
      'compatibility layer',
      'видеоигр',
      'браузер',
      'поисковик',
      'мессенджер',
    ];
    for (final bad in reject) {
      if (t.contains(bad)) return false;
    }
    return true;
  }

  static String _trimForChat(String text, {int maxLen = 420}) {
    var cleaned = text
        .replaceAll(RegExp(r'\[\d+\]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.length <= maxLen) return cleaned;
    final cut = cleaned.substring(0, maxLen);
    final dot = cut.lastIndexOf('.');
    if (dot > 120) return cut.substring(0, dot + 1).trim();
    return '${cut.trim()}…';
  }

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[^a-z0-9а-я\s\-]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static Future<PlaceLookupHit?> _loadDisk(
    SharedPreferences prefs,
    String key,
  ) async {
    try {
      final raw = prefs.getString(_prefsCacheKey);
      if (raw == null || raw.isEmpty) return null;
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final entry = map[key];
      if (entry is! Map) return null;
      final at = DateTime.tryParse(entry['at']?.toString() ?? '');
      if (at == null || DateTime.now().difference(at) > _cacheTtl) return null;
      return PlaceLookupHit.fromJson(
        Map<String, dynamic>.from(entry['hit'] as Map),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveDisk(
    SharedPreferences prefs,
    String key,
    PlaceLookupHit hit,
  ) async {
    try {
      final raw = prefs.getString(_prefsCacheKey);
      final map = raw == null || raw.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      map[key] = {
        'at': DateTime.now().toIso8601String(),
        'hit': hit.toJson(),
      };
      while (map.length > _maxCacheEntries) {
        map.remove(map.keys.first);
      }
      await prefs.setString(_prefsCacheKey, jsonEncode(map));
    } catch (_) {}
  }
}

class PlaceLookupHit {
  final String title;
  final String extract;
  final String? description;
  final double? lat;
  final double? lon;
  final String? pageUrl;

  const PlaceLookupHit({
    required this.title,
    required this.extract,
    this.description,
    this.lat,
    this.lon,
    this.pageUrl,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'extract': extract,
        'description': description,
        'lat': lat,
        'lon': lon,
        'page_url': pageUrl,
      };

  factory PlaceLookupHit.fromJson(Map<String, dynamic> json) => PlaceLookupHit(
        title: (json['title'] ?? '').toString(),
        extract: (json['extract'] ?? '').toString(),
        description: json['description']?.toString(),
        lat: (json['lat'] as num?)?.toDouble(),
        lon: (json['lon'] as num?)?.toDouble(),
        pageUrl: json['page_url']?.toString(),
      );
}

class _CachedPlace {
  final PlaceLookupHit hit;
  final DateTime at;
  _CachedPlace({required this.hit, required this.at});
}
