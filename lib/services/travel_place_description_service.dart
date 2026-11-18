import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'car_travel_themes.dart';

/// Короткая справка о месте.
///
/// Важно: свободный поиск Wikipedia по имени ОТКЛЮЧЁН —
/// иначе «Only Wine» / «Wine» тянет статью про программу Wine.
class TravelPlaceDescriptionService {
  TravelPlaceDescriptionService._();

  static const _userAgent = 'CarSoul/2.0.33 (travel-ideas; contact@carsoul.app)';
  static final _cache = <String, String>{};

  /// Максимальная дистанция wiki-статьи от точки OSM (км).
  static const _maxWikiDistanceKm = 4.0;

  static Future<String?> enrich({
    required String name,
    required double lat,
    required double lon,
    required Map<String, dynamic> tags,
    required TravelTheme theme,
    String? fallback,
  }) async {
    final cacheKey =
        '${lat.toStringAsFixed(4)}|${lon.toStringAsFixed(4)}|${name.trim()}';
    final cached = _cache[cacheKey];
    if (cached != null && cached.isNotEmpty) return cached;

    // 1) Сначала — то, что уже есть в OSM (самое надёжное).
    final fromTags = _fromOsmTextTags(tags);
    if (fromTags != null && fromTags.length >= 40) {
      _cache[cacheKey] = fromTags;
      return fromTags;
    }

    String? wiki;

    // 2) Только явная ссылка wikipedia/wikidata из OSM + проверка координат.
    final wikiTag = await _fromOsmWikipediaTag(
      tags,
      placeLat: lat,
      placeLon: lon,
      placeName: name,
    );
    if (_isAcceptablePlaceText(wikiTag, placeName: name)) {
      wiki = wikiTag;
    }

    if (!_isGoodEnough(wiki)) {
      final wdId = tags['wikidata']?.toString().trim();
      if (wdId != null && wdId.isNotEmpty) {
        final wd = await _fromWikidata(
          wdId,
          placeLat: lat,
          placeLon: lon,
          placeName: name,
        );
        if (_isAcceptablePlaceText(wd, placeName: name) &&
            _isRicher(wd, wiki)) {
          wiki = wd;
        }
      }
    }

    // 3) Geosearch рядом с точкой — только если заголовок похож на имя места.
    if (!_isGoodEnough(wiki)) {
      final geo = await _fromWikipediaGeoSearch(
        name: name,
        lat: lat,
        lon: lon,
      );
      if (_isAcceptablePlaceText(geo, placeName: name) &&
          _isRicher(geo, wiki)) {
        wiki = geo;
      }
    }

    // 4) Свободный поиск по имени — НЕ делаем (источник ложных совпадений).

    // 5) Локальная справка из тегов OSM (тип места, кухня, fee…).
    final local = _localBlurb(tags: tags, theme: theme, name: name);

    String? best;
    if (_isGoodEnough(wiki) && _isAcceptablePlaceText(wiki, placeName: name)) {
      best = wiki;
      // Добавим тип места, если wiki слишком общая.
      if (local.isNotEmpty &&
          !_containsIgnoreCase(best!, local.split('.').first)) {
        best = '$best $local';
      }
    } else if (fromTags != null && fromTags.isNotEmpty) {
      best = fromTags;
      if (local.isNotEmpty) best = '$fromTags $local';
    } else if (local.isNotEmpty) {
      best = local;
    } else {
      best = fallback;
    }

    if (best != null && best.isNotEmpty) {
      best = _trimForChat(best);
      // Финальный фильтр: если всё равно похоже на софт — выкидываем.
      if (!_isAcceptablePlaceText(best, placeName: name)) {
        best = local.isNotEmpty ? local : fallback;
      }
      if (best != null && best.isNotEmpty) {
        _cache[cacheKey] = best;
      }
    }
    return best;
  }

  static bool _isGoodEnough(String? s) =>
      s != null && s.trim().length >= 55;

  static bool _isRicher(String? candidate, String? current) {
    if (candidate == null || candidate.trim().isEmpty) return false;
    if (current == null || current.trim().isEmpty) return true;
    return candidate.trim().length > current.trim().length + 12;
  }

  static bool _containsIgnoreCase(String hay, String needle) {
    if (needle.trim().isEmpty) return false;
    return hay.toLowerCase().contains(needle.toLowerCase().trim());
  }

  /// Отсекает статьи про ПО, ОС, бренды без географии и т.п.
  static bool _isAcceptablePlaceText(String? text, {required String placeName}) {
    if (text == null) return false;
    final t = text.toLowerCase().replaceAll('ё', 'е').trim();
    if (t.length < 20) return false;

    const reject = [
      'программн',
      'операционн',
      'совместимост',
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
      'api ',
      'библиотека',
      'язык программирован',
      'приложение для',
      'software',
      'compatibility layer',
      'видеоигр',
      'компьютерн',
      'браузер',
      'поисковик',
      'социальн сеть',
      'мессенджер',
    ];
    for (final bad in reject) {
      if (t.contains(bad)) return false;
    }

    // «Wine» как программа часто содержит эти маркеры:
    if (RegExp(r'\bwine\b').hasMatch(t) &&
        (t.contains('windows') ||
            t.contains('linux') ||
            t.contains('приложен') ||
            t.contains('программ'))) {
      return false;
    }

    return true;
  }

  static String? _fromOsmTextTags(Map<String, dynamic> tags) {
    for (final key in [
      'description:ru',
      'description',
      'note',
      'tourism:description',
      'comment',
    ]) {
      final raw = tags[key]?.toString().trim() ?? '';
      if (raw.isEmpty) continue;
      if (_hasCyrillic(raw) || raw.length > 40) {
        final cut = _trimForChat(raw);
        if (_isAcceptablePlaceText(cut, placeName: '')) return cut;
      }
    }
    return null;
  }

  static Future<String?> _fromOsmWikipediaTag(
    Map<String, dynamic> tags, {
    required double placeLat,
    required double placeLon,
    required String placeName,
  }) async {
    final raw = tags['wikipedia']?.toString().trim();
    if (raw == null || raw.isEmpty) return null;

    var lang = 'ru';
    var title = raw;
    final colon = raw.indexOf(':');
    if (colon > 0 && colon < 12) {
      lang = raw.substring(0, colon).toLowerCase();
      title = raw.substring(colon + 1).trim();
    }
    // Предпочитаем русскую статью.
    if (lang != 'ru') {
      final ru = await _wikipediaSummary(
        lang: 'ru',
        title: title,
        placeLat: placeLat,
        placeLon: placeLon,
        placeName: placeName,
      );
      if (ru != null) return ru;
    }
    return _wikipediaSummary(
      lang: lang,
      title: title,
      placeLat: placeLat,
      placeLon: placeLon,
      placeName: placeName,
    );
  }

  static Future<String?> _fromWikidata(
    String id, {
    required double placeLat,
    required double placeLon,
    required String placeName,
  }) async {
    final qid = id.startsWith('Q') ? id : 'Q$id';
    try {
      // Сначала пробуем получить sitelink на ruwiki.
      final uri = Uri.https('www.wikidata.org', '/w/api.php', {
        'action': 'wbgetentities',
        'ids': qid,
        'props': 'descriptions|sitelinks|claims',
        'languages': 'ru|en',
        'sitefilter': 'ruwiki|enwiki',
        'format': 'json',
      });
      final resp = await http
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body);
      if (data is! Map) return null;
      final entities = data['entities'];
      if (entities is! Map) return null;
      final ent = entities[qid];
      if (ent is! Map) return null;

      // Координаты P625 — если есть и далеко, отбрасываем.
      if (!_wikidataCoordsNear(ent, placeLat, placeLon)) {
        return null;
      }

      final sitelinks = ent['sitelinks'];
      if (sitelinks is Map) {
        final ru = sitelinks['ruwiki'];
        if (ru is Map) {
          final title = ru['title']?.toString().trim();
          if (title != null && title.isNotEmpty) {
            final sum = await _wikipediaSummary(
              lang: 'ru',
              title: title,
              placeLat: placeLat,
              placeLon: placeLon,
              placeName: placeName,
            );
            if (sum != null) return sum;
          }
        }
      }

      final descriptions = ent['descriptions'];
      if (descriptions is Map) {
        final ru = descriptions['ru'];
        if (ru is Map) {
          final v = ru['value']?.toString().trim();
          if (v != null &&
              v.isNotEmpty &&
              _isAcceptablePlaceText(v, placeName: placeName)) {
            return _trimForChat(v);
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static bool _wikidataCoordsNear(
    Map ent,
    double placeLat,
    double placeLon,
  ) {
    try {
      final claims = ent['claims'];
      if (claims is! Map) return true; // нет координат — не режем жёстко
      final p625 = claims['P625'];
      if (p625 is! List || p625.isEmpty) return true;
      final first = p625.first;
      if (first is! Map) return true;
      final mainsnak = first['mainsnak'];
      if (mainsnak is! Map) return true;
      final datavalue = mainsnak['datavalue'];
      if (datavalue is! Map) return true;
      final value = datavalue['value'];
      if (value is! Map) return true;
      final lat = (value['latitude'] as num?)?.toDouble();
      final lon = (value['longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) return true;
      return _haversineKm(placeLat, placeLon, lat, lon) <= _maxWikiDistanceKm;
    } catch (_) {
      return true;
    }
  }

  static Future<String?> _fromWikipediaGeoSearch({
    required String name,
    required double lat,
    required double lon,
  }) async {
    try {
      final uri = Uri.https('ru.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'list': 'geosearch',
        'gscoord': '$lat|$lon',
        'gsradius': '2500',
        'gslimit': '10',
        'format': 'json',
      });
      final resp = await http
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body);
      if (data is! Map) return null;
      final query = data['query'];
      if (query is! Map) return null;
      final list = query['geosearch'];
      if (list is! List || list.isEmpty) return null;

      final nameNorm = _norm(name);
      String? bestTitle;
      var bestScore = 0;
      for (final item in list) {
        if (item is! Map) continue;
        final title = item['title']?.toString().trim() ?? '';
        if (title.isEmpty) continue;
        final dist = (item['dist'] as num?)?.toDouble() ?? 99999;
        if (dist > 2500) continue;
        final score = _titleMatchScore(nameNorm, _norm(title));
        // Требуем явное совпадение имени, не «первая статья рядом».
        if (score >= 4 && score > bestScore) {
          bestScore = score;
          bestTitle = title;
        }
      }
      if (bestTitle == null) return null;
      return _wikipediaSummary(
        lang: 'ru',
        title: bestTitle,
        placeLat: lat,
        placeLon: lon,
        placeName: name,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _wikipediaSummary({
    required String lang,
    required String title,
    required double placeLat,
    required double placeLon,
    required String placeName,
  }) async {
    final t = title.trim();
    if (t.isEmpty) return null;
    try {
      final encoded = Uri.encodeComponent(t.replaceAll(' ', '_'));
      final uri = Uri.parse(
        'https://$lang.wikipedia.org/api/rest_v1/page/summary/$encoded',
      );
      final resp = await http
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      if (data is! Map) return null;

      final type = data['type']?.toString() ?? '';
      if (type == 'disambiguation') return null;

      // Координаты статьи обязательны для «не OSM-ссылки»;
      // для OSM wikipedia-тега тоже проверяем, если есть.
      final coords = data['coordinates'];
      if (coords is Map) {
        final clat = (coords['lat'] as num?)?.toDouble();
        final clon = (coords['lon'] as num?)?.toDouble();
        if (clat != null && clon != null) {
          final d = _haversineKm(placeLat, placeLon, clat, clon);
          if (d > _maxWikiDistanceKm) return null;
        }
      }

      final extract = data['extract']?.toString().trim();
      if (extract == null || extract.isEmpty) return null;
      if (lang == 'ru' && !_hasCyrillic(extract)) return null;
      if (!_isAcceptablePlaceText(extract, placeName: placeName)) return null;

      // Заголовок статьи должен хоть как-то пересекаться с именем места
      // (кроме случаев, когда статья пришла по явному OSM wikipedia-тегу —
      // тогда title уже из тега; всё равно проверяем мягко).
      final pageTitle = data['title']?.toString() ?? t;
      final score = _titleMatchScore(_norm(placeName), _norm(pageTitle));
      if (score < 2 && !_nameTokensOverlap(placeName, pageTitle)) {
        return null;
      }

      return _trimForChat(extract);
    } catch (_) {
      return null;
    }
  }

  static bool _nameTokensOverlap(String a, String b) {
    final ta = _norm(a).split(' ').where((e) => e.length > 2).toSet();
    final tb = _norm(b).split(' ').where((e) => e.length > 2).toSet();
    if (ta.isEmpty || tb.isEmpty) return false;
    return ta.intersection(tb).isNotEmpty;
  }

  /// Локальная справка только из OSM — безопасный fallback.
  static String _localBlurb({
    required Map<String, dynamic> tags,
    required TravelTheme theme,
    required String name,
  }) {
    final parts = <String>[];

    final amenity = tags['amenity']?.toString().trim();
    final tourism = tags['tourism']?.toString().trim();
    final craft = tags['craft']?.toString().trim();
    final leisure = tags['leisure']?.toString().trim();
    final natural = tags['natural']?.toString().trim();
    final historic = tags['historic']?.toString().trim();
    final landuse = tags['landuse']?.toString().trim();
    final shop = tags['shop']?.toString().trim();
    final cuisine = tags['cuisine']?.toString().trim();

    String? kindRu;
    if (craft == 'winery') {
      kindRu = 'винодельня — можно попробовать местное вино и увидеть производство';
    } else if (landuse == 'vineyard') {
      kindRu = 'виноградник — место для прогулки среди лоз';
    } else if (tourism == 'wine_cellar') {
      kindRu = 'винный погреб / дегустация';
    } else if (amenity == 'bar' || amenity == 'pub') {
      if ((cuisine ?? '').contains('wine') ||
          name.toLowerCase().contains('wine') ||
          name.toLowerCase().contains('вин')) {
        kindRu = 'винный бар — место, где можно попробовать вина, а не виноградник';
      } else {
        kindRu = amenity == 'pub' ? 'паб' : 'бар';
      }
    } else if (amenity == 'restaurant' || amenity == 'cafe') {
      kindRu = amenity == 'cafe' ? 'кафе' : 'ресторан';
      if (cuisine != null && cuisine.isNotEmpty) {
        kindRu = '$kindRu (кухня: ${cuisine.replaceAll(';', ', ')})';
      }
    } else if (shop == 'wine') {
      kindRu = 'винный магазин';
    } else if (tourism != null) {
      kindRu = _kindMap[tourism];
    } else if (natural != null) {
      kindRu = _kindMap[natural];
    } else if (historic != null) {
      kindRu = _kindMap[historic];
    } else if (leisure != null) {
      kindRu = _kindMap[leisure];
    } else if (amenity != null) {
      kindRu = _kindMap[amenity];
    }

    if (kindRu != null) {
      parts.add(kindRu);
    } else {
      parts.add('Место по теме «${theme.title}»');
    }

    final fee = tags['fee']?.toString().trim();
    if (fee == 'no') {
      parts.add('вход свободный');
    } else if (fee == 'yes') {
      parts.add('может быть платный вход');
    }

    final opening = tags['opening_hours']?.toString().trim();
    if (opening != null &&
        opening.isNotEmpty &&
        opening.length < 40 &&
        opening.toLowerCase() != '24/7') {
      parts.add('часы: $opening');
    }

    final website = tags['website']?.toString().trim() ??
        tags['contact:website']?.toString().trim();
    if (website != null && website.isNotEmpty && parts.length < 3) {
      parts.add('есть сайт');
    }

    return parts.take(3).join('. ');
  }

  static const _kindMap = <String, String>{
    'camp_site': 'кемпинг — можно с ночёвкой на машине или в палатке',
    'caravan_site': 'стоянка для автодомов',
    'chalet': 'домик или шале',
    'hotel': 'отель',
    'hostel': 'хостел',
    'guest_house': 'гостевой дом',
    'motel': 'мотель',
    'museum': 'музей',
    'gallery': 'галерея',
    'attraction': 'туристическая достопримечательность',
    'viewpoint': 'смотровая площадка',
    'picnic_site': 'место для пикника',
    'zoo': 'зоопарк',
    'theme_park': 'парк развлечений',
    'castle': 'замок',
    'manor': 'усадьба',
    'monastery': 'монастырь',
    'ruins': 'руины',
    'waterfall': 'водопад',
    'spring': 'родник',
    'cave_entrance': 'вход в пещеру',
    'beach': 'пляж',
    'peak': 'вершина',
    'park': 'парк',
    'nature_reserve': 'заповедник / заказник',
    'national_park': 'национальный парк',
    'wine_cellar': 'винный погреб',
  };

  static int _titleMatchScore(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0;
    if (a == b) return 10;
    if (b.contains(a) || a.contains(b)) return 7;
    final aTokens = a.split(RegExp(r'\s+')).where((e) => e.length > 2);
    var score = 0;
    for (final t in aTokens) {
      if (b.contains(t)) score += 2;
    }
    // Штраф за слишком общие однословные совпадения вроде «wine».
    if (aTokens.length == 1 && score == 2) return 1;
    return score;
  }

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[^a-z0-9а-я\s]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool _hasCyrillic(String text) =>
      RegExp(r'[а-яА-ЯёЁ]').hasMatch(text);

  static String _trimForChat(String text, {int maxLen = 280}) {
    var cleaned = text
        .replaceAll(RegExp(r'\[\d+\]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return cleaned;

    final sentences = cleaned.split(RegExp(r'(?<=[.!?])\s+'));
    final buf = StringBuffer();
    for (final s in sentences) {
      if (s.trim().isEmpty) continue;
      if (buf.isNotEmpty && buf.length + s.length > maxLen) break;
      if (buf.isNotEmpty) buf.write(' ');
      buf.write(s.trim());
      if (buf.length >= 140) break;
    }
    cleaned = buf.toString().trim();
    if (cleaned.length <= maxLen) return cleaned;
    return '${cleaned.substring(0, maxLen - 1).trim()}…';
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
}
