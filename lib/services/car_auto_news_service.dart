import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import 'car_engagement_policy.dart';
import 'car_life_engagement_service.dart';

/// Бесплатные RSS-ленты авторынка и краткий пересказ по запросу.
class CarAutoNewsService {
  CarAutoNewsService._();

  /// Согласовано с [CarEngagementPolicy.newsIntervalSteady].
  static const Duration _minInterval = Duration(hours: 8);
  static const int _maxStoredShown = 80;
  static const String actionTypeDetailMore = 'news_detail_more';
  static const String actionLabelDetailMore = 'Подробнее';

  /// Актуальные URL (старые news.drom.ru/rss/, autonews.ru/rss/ отдают 404).
  /// Сначала UTF-8-ленты; Drom (windows-1251) — запасная.
  static const List<({String id, String url})> _feeds = [
    (id: 'vedomosti', url: 'https://www.vedomosti.ru/rss/rubric/auto'),
    (id: 'drom', url: 'https://www.drom.ru/export/xml/news.rss'),
    (id: 'drom_reviews', url: 'https://www.drom.ru/export/xml/reviews.rss'),
  ];

  static const _httpHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'Accept': 'application/rss+xml, application/xml, text/xml, */*',
    'Accept-Language': 'ru-RU,ru;q=0.9',
  };

  static String _lastFetchKey(int carId) => 'car_${carId}_auto_news_last';
  static String _shownKey(int carId) => 'car_${carId}_auto_news_shown';
  static String _pendingKey(int carId) => 'car_${carId}_auto_news_pending';

  static bool _isFemale(SharedPreferences prefs, Car car) =>
      (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase() ==
      'female';

  /// Пользователь просит новости в чате.
  static bool looksLikeNewsRequest(String text) {
    final l = text.toLowerCase().replaceAll('ё', 'е').trim();
    if (!l.contains('новост')) return false;
    if (l == 'новости' || l == 'новость') return true;
    return l.contains('авто') ||
        l.contains('машин') ||
        l.contains('рынок') ||
        l.contains('что нового') ||
        l.contains('что в новост') ||
        l.contains('расскаж') ||
        l.contains('покаж') ||
        l.contains('поделись') ||
        l.contains('свеж') ||
        l.contains('лент') ||
        l.contains('дром') ||
        l.contains('autonews') ||
        l.contains('автоновост');
  }

  /// Согласие на подробный пересказ (текстом).
  static bool looksLikeDetailAffirmative(String text) {
    if (looksLikeDetailDecline(text)) return false;
    final l = text.trim().toLowerCase().replaceAll('ё', 'е');
    if (l.length > 120) return false;
    return l == 'да' ||
        l.startsWith('да ') ||
        l == 'yes' ||
        l.contains('подробн') ||
        l.contains('расскаж') ||
        l.contains('рассказ') ||
        l.contains('давай') ||
        l.contains('хочу') ||
        l.contains('конечно') ||
        l.contains('ага') ||
        l.contains('интересно') ||
        l.contains('слушаю') ||
        l.contains('продолжай');
  }

  static bool looksLikeDetailDecline(String text) {
    final l = text.trim().toLowerCase().replaceAll('ё', 'е');
    return l.contains('не надо') ||
        l.contains('не нуж') ||
        l.contains('потом') ||
        l.startsWith('нет') ||
        l == 'no';
  }

  static Future<void> savePendingArticle(
    SharedPreferences prefs,
    int carId, {
    required String title,
    required String link,
    required String feedId,
    String description = '',
  }) async {
    await prefs.setString(
      _pendingKey(carId),
      jsonEncode({
        'title': title,
        'link': link,
        'feed_id': feedId,
        'description': description,
        'saved_at': DateTime.now().toIso8601String(),
      }),
    );
  }

  static Future<({String title, String link, String feedId, String description})?>
      loadPendingArticle(
    SharedPreferences prefs,
    int carId,
  ) async {
    final raw = prefs.getString(_pendingKey(carId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final title = (m['title'] ?? '').toString().trim();
      final link = (m['link'] ?? '').toString().trim();
      final feedId = (m['feed_id'] ?? '').toString();
      final description = (m['description'] ?? '').toString().trim();
      if (title.isEmpty) return null;
      return (
        title: title,
        link: link,
        feedId: feedId,
        description: description,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearPendingArticle(SharedPreferences prefs, int carId) async {
    await prefs.remove(_pendingKey(carId));
  }

  static String _decodeHttpBody(http.Response res) {
    final bytes = res.bodyBytes;
    if (bytes.isEmpty) return '';
    // Drom отдаёт windows-1251; для парсинга XML достаточно UTF-8 с allowMalformed
    // (теги <item>/<link> ASCII, заголовки читаемы на практике).
    return utf8.decode(bytes, allowMalformed: true);
  }

  static Future<String?> _fetchFeedBody(String url) async {
    try {
      final res = await http
          .get(Uri.parse(url), headers: _httpHeaders)
          .timeout(const Duration(seconds: 18));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final body = _decodeHttpBody(res);
      return body.trim().isEmpty ? null : body;
    } catch (_) {
      return null;
    }
  }

  static List<({String title, String link, String description})> _parseRssItems(
    String body,
  ) {
    final out = <({String title, String link, String description})>[];
    final itemBlocks = RegExp(r'<item[\s>]([\s\S]*?)</item>', caseSensitive: false)
        .allMatches(body);
    for (final block in itemBlocks) {
      final chunk = block.group(1) ?? '';
      final title = _extractTag(chunk, 'title');
      var link = _extractTag(chunk, 'link');
      link ??= _extractTag(chunk, 'guid');
      final descRaw = _extractTag(chunk, 'description') ??
          _extractTag(chunk, 'content:encoded') ??
          '';
      if (title == null || title.trim().isEmpty) continue;
      final desc = _sanitizeArticlePlain(_cleanXml(descRaw));
      out.add((
        title: _cleanXml(title),
        link: link != null ? _cleanXml(link) : '',
        description: desc,
      ));
      if (out.length >= 12) break;
    }
    return out;
  }

  static String? _extractTag(String xml, String tag) {
    final cdata = RegExp(
      '<$tag[^>]*>\\s*<!\\[CDATA\\[([\\s\\S]*?)\\]\\]>\\s*</$tag>',
      caseSensitive: false,
    ).firstMatch(xml);
    if (cdata != null) return cdata.group(1);
    final plain = RegExp('<$tag[^>]*>([\\s\\S]*?)</$tag>', caseSensitive: false)
        .firstMatch(xml);
    return plain?.group(1);
  }

  static String _cleanXml(String s) {
    return _decodeHtmlEntities(
      s.replaceAll(RegExp(r'<[^>]+>'), ' '),
    ).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _decodeHtmlEntities(String s) {
    return s
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
          final code = int.tryParse(m.group(1) ?? '');
          if (code == null) return m.group(0) ?? '';
          return String.fromCharCode(code);
        })
        .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
          final code = int.tryParse(m.group(1) ?? '', radix: 16);
          if (code == null) return m.group(0) ?? '';
          return String.fromCharCode(code);
        });
  }

  static String _stripTags(String html) {
    var s = html;
    s = s.replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), ' ');
    s = s.replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ');
    s = s.replaceAll(RegExp(r'<noscript[\s\S]*?</noscript>', caseSensitive: false), ' ');
    s = s.replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ');
    s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'</p>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'</div>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'<[^>]+>'), ' ');
    s = _decodeHtmlEntities(s);
    s = s.replaceAll(RegExp(r'[ \t\f\v]+'), ' ');
    s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return s.trim();
  }

  /// Навигация/шапка сайтов новостей — не пускаем в пересказ.
  static final RegExp _chromeNoiseRe = RegExp(
    r'(?i)\b('
    r'подписка|газета|войти|регистрац|меню|главная|'
    r'реклама|cookie|cookies|политик[аы] конфиденциальности|'
    r'правила торговли|справочник компаний|справочник персон|'
    r'конференци|премия|форум|аналитика|фотогалере|'
    r'северо-запад|ведомости&|вместе для дикой природы|'
    r'макс|telegram|вконтакте|одноклассник'
    r')\b',
  );

  static bool _looksLikeChromeLine(String line) {
    final t = line.trim();
    if (t.length < 25) return true;
    if (_chromeNoiseRe.hasMatch(t) && t.length < 120) return true;
    // Много коротких «кнопочных» слов через пробел: «Подписка Газета MAX …»
    final words = t.split(RegExp(r'\s+'));
    if (words.length >= 8) {
      final short = words.where((w) => w.length <= 12).length;
      if (short / words.length > 0.85 && !t.contains('.')) return true;
    }
    return false;
  }

  static String _sanitizeArticlePlain(String raw) {
    final lines = raw
        .split(RegExp(r'[\n\r]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .where((e) => !_looksLikeChromeLine(e))
        .toList();
    if (lines.isEmpty) {
      // Одна длинная строка без переносов — режем по предложениям.
      final one = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (one.isEmpty) return '';
      final parts = one
          .split(RegExp(r'(?<=[.!?…])\s+'))
          .map((e) => e.trim())
          .where((e) => e.length >= 40 && !_looksLikeChromeLine(e))
          .toList();
      return parts.take(8).join(' ').trim();
    }
    return lines.take(12).join('\n\n').trim();
  }

  static String? _metaContent(String html, String nameOrProp) {
    final re = RegExp(
      '<meta[^>]+(?:name|property)=[\"\']$nameOrProp[\"\'][^>]+content=[\"\']([^\"\']+)[\"\']',
      caseSensitive: false,
    );
    final m = re.firstMatch(html);
    if (m != null) return _decodeHtmlEntities(m.group(1) ?? '').trim();
    final re2 = RegExp(
      '<meta[^>]+content=[\"\']([^\"\']+)[\"\'][^>]+(?:name|property)=[\"\']$nameOrProp[\"\']',
      caseSensitive: false,
    );
    final m2 = re2.firstMatch(html);
    return m2 == null ? null : _decodeHtmlEntities(m2.group(1) ?? '').trim();
  }

  static String _extractArticleBlocks(String html) {
    final chunks = <String>[];
    final patterns = <RegExp>[
      RegExp(
        r'''<div[^>]+class=["'][^"']*box-paragraph[^"']*["'][^>]*>([\s\S]*?)</div>''',
        caseSensitive: false,
      ),
      RegExp(
        r'''<div[^>]+class=["'][^"']*article(?:__|-)?(?:text|content|body|box)[^"']*["'][^>]*>([\s\S]*?)</div>''',
        caseSensitive: false,
      ),
      RegExp(
        r'<article[^>]*>([\s\S]*?)</article>',
        caseSensitive: false,
      ),
    ];
    for (final re in patterns) {
      for (final m in re.allMatches(html)) {
        final plain = _sanitizeArticlePlain(_stripTags(m.group(1) ?? ''));
        if (plain.length >= 60) chunks.add(plain);
        if (chunks.join('\n').length > 3500) break;
      }
      if (chunks.isNotEmpty) break;
    }
    return chunks.join('\n\n').trim();
  }

  /// Из HTML страницы — только текст статьи, без меню/тэгов сайта.
  static String _htmlToPlain(String html) {
    final meta = _metaContent(html, 'description');
    final og = _metaContent(html, 'og:description');
    final metaOk = (meta != null &&
            meta.length >= 60 &&
            !meta.toLowerCase().contains('подробности читайте') &&
            !_looksLikeChromeLine(meta))
        ? meta
        : null;
    final ogOk = (og != null &&
            og.length >= 60 &&
            !og.toLowerCase().contains('подробности читайте') &&
            !_looksLikeChromeLine(og))
        ? og
        : null;

    final fromBlocks = _extractArticleBlocks(html);
    if (fromBlocks.length >= 120) {
      // Meta часто хороший лид — ставим в начало, если ещё нет.
      if (metaOk != null && !fromBlocks.startsWith(metaOk.substring(0, 40))) {
        return _sanitizeArticlePlain('$metaOk\n\n$fromBlocks');
      }
      return fromBlocks;
    }
    if (metaOk != null) return metaOk;
    if (ogOk != null) return ogOk;
    return _sanitizeArticlePlain(_stripTags(html));
  }

  static String buildNewsTeaser(Car car, SharedPreferences prefs, {required bool onRequest}) {
    final dn =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final female = _isFemale(prefs, car);
    if (onRequest) {
      final lines = female
          ? [
              'Сейчас гляну свежие автоновости — интересное найдётся. Рассказать подробнее?',
              'По твоей просьбе загляну в автоленты. Хочешь, разверну новость?',
            ]
          : [
              'Сейчас гляну свежие автоновости — интересное найдётся. Рассказать подробнее?',
              'По твоей просьбе загляну в автоленты. Хочешь, разверну новость?',
            ];
      return '${lines[DateTime.now().millisecond % lines.length]}\n\n— $dn';
    }
    final lines = female
        ? [
            'В автолентах есть свежая заметка — выглядит интересно. Рассказать?',
            'Нашла в новостях авторынка кое-что любопытное. Хочешь подробнее?',
          ]
        : [
            'В автолентах есть свежая заметка — выглядит интересно. Рассказать?',
            'Нашёл в новостях авторынка кое-что любопытное. Хочешь подробнее?',
          ];
    return '${lines[DateTime.now().millisecond % lines.length]}\n\n— $dn';
  }

  /// Полный ответ после «Подробнее»: заголовок, текст, ссылка.
  static String buildNewsDetailText({
    required Car car,
    required String title,
    required String link,
    required String body,
  }) {
    final dn =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final buf = StringBuffer()
      ..writeln('📰 $title')
      ..writeln()
      ..writeln(body.trim());
    if (link.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('Источник: ${link.trim()}');
    }
    buf.writeln('\n— $dn');
    return buf.toString().trim();
  }

  static String excerptFallback(String title, String? excerpt) {
    final cleaned = excerpt == null ? '' : _sanitizeArticlePlain(excerpt.trim());
    if (cleaned.length >= 80 && !_looksLikeChromeLine(cleaned)) {
      if (cleaned.length <= 900) return cleaned;
      return '${cleaned.substring(0, 899)}…';
    }
    return 'Кратко: «$title». Полный текст — по ссылке ниже.';
  }

  /// Загрузка текста статьи по ссылке (для пересказа).
  static Future<String?> fetchArticleExcerpt(
    String url, {
    int maxChars = 3500,
    String? rssDescription,
  }) async {
    final fromRss = (rssDescription ?? '').trim();
    final u = url.trim();
    if (u.isEmpty || !u.startsWith('http')) {
      return fromRss.length >= 80 ? _sanitizeArticlePlain(fromRss) : null;
    }
    try {
      final res = await http
          .get(
            Uri.parse(u),
            headers: {
              ..._httpHeaders,
              'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
            },
          )
          .timeout(const Duration(seconds: 18));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return fromRss.length >= 80 ? _sanitizeArticlePlain(fromRss) : null;
      }
      var plain = _htmlToPlain(_decodeHttpBody(res));
      plain = _sanitizeArticlePlain(plain);
      if (plain.length < 80 && fromRss.length >= 80) {
        plain = _sanitizeArticlePlain(fromRss);
      }
      if (plain.length < 80) return null;
      if (plain.length <= maxChars) return plain;
      return '${plain.substring(0, maxChars)}…';
    } catch (_) {
      return fromRss.length >= 80 ? _sanitizeArticlePlain(fromRss) : null;
    }
  }

  static String _shorten(String title, {int max = 140}) {
    final t = title.trim();
    if (t.length <= max) return t;
    return '${t.substring(0, max - 1)}…';
  }

  static Future<({String title, String link, String feedId, String description})?>
      _pickFromFeeds({
    required SharedPreferences prefs,
    required int carId,
    required bool skipInterval,
    required bool allowAlreadyShown,
  }) async {
    if (!skipInterval) {
      final lastRaw = prefs.getString(_lastFetchKey(carId));
      final last = lastRaw != null ? DateTime.tryParse(lastRaw) : null;
      if (last != null) {
        final gap = CarEngagementPolicy.scaledInterval(
          prefs,
          carId,
          _minInterval,
        );
        if (DateTime.now().difference(last) < gap) {
          return null;
        }
      }
    }

    final shownRaw = prefs.getStringList(_shownKey(carId)) ?? <String>[];
    final shown = shownRaw.toSet();

    ({String title, String link, String feedId, String description})? firstAny;

    for (final feed in _feeds) {
      final body = await _fetchFeedBody(feed.url);
      if (body == null) continue;
      final items = _parseRssItems(body);
      if (items.isEmpty) continue;
      for (final it in items) {
        final key = '${feed.id}|${it.link.isNotEmpty ? it.link : it.title}';
        final candidate = (
          title: it.title,
          link: it.link,
          feedId: feed.id,
          description: it.description,
        );
        firstAny ??= candidate;
        if (!shown.contains(key) || allowAlreadyShown) {
          return candidate;
        }
      }
    }
    return allowAlreadyShown ? firstAny : firstAny;
  }

  static Future<void> _markShown(
    SharedPreferences prefs,
    int carId,
    String feedId,
    String title,
    String link,
  ) async {
    await prefs.setString(_lastFetchKey(carId), DateTime.now().toIso8601String());
    final key = '$feedId|${link.isNotEmpty ? link : title}';
    final shownRaw = prefs.getStringList(_shownKey(carId)) ?? <String>[];
    final nextShown = [...shownRaw, key];
    if (nextShown.length > _maxStoredShown) {
      nextShown.removeRange(0, nextShown.length - _maxStoredShown);
    }
    await prefs.setStringList(_shownKey(carId), nextShown);
  }

  /// Вызывать после успешной постановки новости в чат (проактив).
  static Future<void> markProactiveDelivered(
    SharedPreferences prefs,
    int carId,
  ) async {
    final pending = await loadPendingArticle(prefs, carId);
    if (pending == null) {
      await prefs.setString(_lastFetchKey(carId), DateTime.now().toIso8601String());
      return;
    }
    await _markShown(
      prefs,
      carId,
      pending.feedId,
      pending.title,
      pending.link,
    );
  }

  /// Промпт для AI: краткий пересказ от лица машины.
  static String buildDetailSummaryPrompt({
    required Car car,
    required String title,
    required String? articleExcerpt,
  }) {
    final name = car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final excerptBlock = (articleExcerpt != null && articleExcerpt.trim().length >= 80)
        ? '\n\nТекст материала (фрагмент):\n${articleExcerpt.trim()}'
        : '\n\nПолного текста статьи нет — опирайся на заголовок и общие знания, без выдуманных фактов.';
    return 'Ты — автомобиль «$name», говоришь с владельцем в приложении Car Soul. '
        'Перескажи автомобильную новость своими словами: 6–10 предложений, живо и по делу. '
        'Без markdown, без списков, без JSON, без тегов [emotion]. '
        'Не придумывай цифры и факты, которых нет в материале. '
        'Игнорируй меню сайта, пункты навигации, «Подписка», рубрики и прочий мусор страницы — '
        'пересказывай только суть новости.$excerptBlock\n\n'
        'Заголовок: «$title»';
  }

  /// Проактивная новость (интервал ~3 дня).
  static Future<CarEngagementMessage?> maybeBuildNewsMessage({
    required Car car,
    required SharedPreferences prefs,
  }) {
    return fetchNewsMessage(car: car, prefs: prefs, forceOnRequest: false);
  }

  /// Новость по запросу или проактивно.
  static Future<CarEngagementMessage?> fetchNewsMessage({
    required Car car,
    required SharedPreferences prefs,
    required bool forceOnRequest,
  }) async {
    if (car.id <= 0) return null;

    final picked = await _pickFromFeeds(
      prefs: prefs,
      carId: car.id,
      skipInterval: forceOnRequest,
      allowAlreadyShown: forceOnRequest,
    );
    if (picked == null) return null;

    await savePendingArticle(
      prefs,
      car.id,
      title: picked.title,
      link: picked.link,
      feedId: picked.feedId,
      description: picked.description,
    );

    // Интервал/«уже показано» фиксируем только после реальной доставки в чат.
    // Иначе при уровне уведомлений «Средний» или занятом слоте контента
    // таймер сгорал, а сообщение пользователь не видел.
    if (forceOnRequest) {
      await _markShown(prefs, car.id, picked.feedId, picked.title, picked.link);
    }

    final text = buildNewsTeaser(car, prefs, onRequest: forceOnRequest);

    return CarEngagementMessage(
      text: text,
      emotion: ChatMessageEmotion.neutral,
      actionLabel: actionLabelDetailMore,
      actionType: actionTypeDetailMore,
    );
  }

  /// Сообщение, если ленты недоступны.
  static CarEngagementMessage buildNewsUnavailableMessage(Car car, {required bool onRequest}) {
    final displayName =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final body = onRequest
        ? 'Сейчас не удалось загрузить свежие новости — проверь интернет и попробуй через минуту. Ленты: Drom, Ведомости Авто.'
        : 'Пока не получилось подтянуть автоновости. Загляни в чат позже.';
    return CarEngagementMessage(
      text: '$body\n\n— $displayName',
      emotion: ChatMessageEmotion.neutral,
    );
  }
}
