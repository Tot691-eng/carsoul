import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/car.dart';

/// Поиск референс-фото машины в Wikipedia / Wikimedia по данным авто.
class CarReferenceImageService {
  CarReferenceImageService._();

  /// Прямые wiki-заголовки (EN/RU) для известных кличек и моделей.
  static const _exactPages = <String, List<String>>{
    'птичка': [
      'Citroën C4',
      'Citroën C4 (2004–2010)',
      'Citroën C4 (first generation)',
      'Citroen C4',
    ],
    'пташка': [
      'Citroën C4',
      'Citroën C4 (2004–2010)',
      'Citroen C4',
    ],
    'ласточка': ['Citroën C4', 'Citroen C4'],
  };

  static const _wikiHosts = ['en.wikipedia.org', 'ru.wikipedia.org'];

  /// Скачивает JPEG/PNG с Wikimedia. Возвращает null, если ничего не найдено.
  static Future<Uint8List?> fetchForCar(Car car) async {
    // 1) Точные страницы по кличке / марке+модели.
    for (final host in _wikiHosts) {
      for (final title in _exactTitlesFor(car)) {
        final url = await _pageImageUrl(host: host, title: title);
        if (url == null) continue;
        final bytes = await _downloadImage(url);
        if (bytes != null && bytes.length > 8_000) return bytes;
      }
    }

    // 2) Поиск с жёстким скорингом модели.
    final queries = _buildQueries(car);
    for (final host in _wikiHosts) {
      for (final query in queries) {
        final url = await _findThumbnailUrl(
          host: host,
          query: query,
          brand: car.brand,
          model: car.model,
        );
        if (url == null) continue;
        final bytes = await _downloadImage(url);
        if (bytes != null && bytes.length > 8_000) return bytes;
      }
    }
    return null;
  }

  static List<String> _exactTitlesFor(Car car) {
    final out = <String>[];
    final nick = car.nickname.trim().toLowerCase();
    final mapped = _exactPages[nick];
    if (mapped != null) out.addAll(mapped);

    final brand = car.brand.trim();
    final model = car.model.trim();
    if (brand.isNotEmpty && model.isNotEmpty) {
      out.add('$brand $model');
      out.add('${_asciiBrand(brand)} $model');
      // Первое поколение C4 (2004–2010) — отдельная EN-страница.
      if (_isCitroen(brand) && _normalizeModel(model) == 'c4') {
        out.addAll(const [
          'Citroën C4',
          'Citroën C4 (2004–2010)',
          'Citroen C4',
        ]);
      }
    }
    final seen = <String>{};
    return out.where((t) => seen.add(t.toLowerCase())).toList();
  }

  static List<String> _buildQueries(Car car) {
    final out = <String>[];
    final brand = car.brand.trim();
    final model = car.model.trim();
    final gen = car.generation.trim();
    final year = car.year;

    if (_isCitroen(brand) && _normalizeModel(model) == 'c4') {
      out.addAll(const [
        'Citroën C4 hatchback 2004',
        'Citroen C4 first generation',
        'Citroën C4 (2004–2010)',
      ]);
      if (year != null && year <= 2010) {
        out.add('Citroën C4 $year');
      }
    }

    if (brand.isNotEmpty && model.isNotEmpty) {
      out.add('$brand $model');
      if (gen.isNotEmpty) out.add('$brand $model $gen');
      if (year != null) out.add('$brand $model $year');
    }

    final seen = <String>{};
    return out.where((q) => seen.add(q.toLowerCase())).toList();
  }

  static bool _isCitroen(String brand) {
    final b = brand.toLowerCase().replaceAll('ë', 'e').replaceAll('é', 'e');
    return b.contains('citroen') || b.contains('ситроен');
  }

  static String _asciiBrand(String brand) =>
      brand.replaceAll('ë', 'e').replaceAll('é', 'e').replaceAll('Ë', 'E');

  static String _normalizeModel(String model) =>
      model.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static Future<String?> _pageImageUrl({
    required String host,
    required String title,
  }) async {
    final uri = Uri.https(host, '/w/api.php', {
      'action': 'query',
      'titles': title,
      'prop': 'pageimages',
      'piprop': 'thumbnail',
      'pithumbsize': '1000',
      'format': 'json',
      'origin': '*',
    });
    try {
      final resp = await http.get(uri).timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return null;
      final json = jsonDecode(resp.body);
      if (json is! Map) return null;
      final pages = (json['query'] as Map?)?['pages'];
      if (pages is! Map) return null;
      for (final page in pages.values) {
        if (page is! Map) continue;
        if (page['missing'] != null) continue;
        final thumb = (page['thumbnail'] as Map?)?['source'] as String?;
        if (thumb != null && thumb.isNotEmpty) return thumb;
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _findThumbnailUrl({
    required String host,
    required String query,
    required String brand,
    required String model,
  }) async {
    final uri = Uri.https(host, '/w/api.php', {
      'action': 'query',
      'generator': 'search',
      'gsrsearch': query,
      'gsrlimit': '12',
      'prop': 'pageimages',
      'piprop': 'thumbnail',
      'pithumbsize': '1000',
      'format': 'json',
      'origin': '*',
    });
    try {
      final resp = await http.get(uri).timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return null;
      final json = jsonDecode(resp.body);
      if (json is! Map) return null;
      final pages = (json['query'] as Map?)?['pages'];
      if (pages is! Map) return null;

      String? best;
      var bestScore = -999;
      final brandN = _normalizeModel(_asciiBrand(brand));
      final modelN = _normalizeModel(model);
      for (final page in pages.values) {
        if (page is! Map) continue;
        final title = (page['title'] as String? ?? '').toLowerCase();
        final titleN = _normalizeModel(title);
        final thumb = (page['thumbnail'] as Map?)?['source'] as String?;
        if (thumb == null || thumb.isEmpty) continue;

        var score = 0;
        if (modelN.isNotEmpty && titleN.contains(modelN)) score += 20;
        if (brandN.isNotEmpty && titleN.contains(brandN)) score += 10;
        if (title.contains('c4') && modelN == 'c4') score += 15;
        // Штраф за чужие модели того же бренда.
        if (modelN == 'c4') {
          for (final wrong in const ['c3', 'c5', 'c6', 'c2', 'c1', 'c-elysee', 'berlingo', 'xsara']) {
            if (titleN.contains(wrong) && !titleN.contains('c4')) score -= 40;
          }
        }
        if (title.contains('disambiguation') || title.contains('значения')) {
          score -= 50;
        }
        if (score > bestScore) {
          bestScore = score;
          best = thumb;
        }
      }
      return bestScore >= 15 ? best : null;
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _downloadImage(String url) async {
    try {
      final resp = await http.get(
        Uri.parse(url),
        headers: const {'User-Agent': 'CarSoulApp/1.0 (avatar reference)'},
      ).timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) return null;
      final bytes = resp.bodyBytes;
      if (bytes.length < 8_000) return null;
      // JPEG / PNG magic — content-type у Wikimedia бывает неточным.
      final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      final isPng = bytes.length > 4 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E &&
          bytes[3] == 0x47;
      if (!isJpeg && !isPng) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }
}
