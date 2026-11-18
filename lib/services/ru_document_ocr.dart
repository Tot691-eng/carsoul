import '../models/car_document.dart';

/// Локальный OCR-разбор российских документов для «Всё под рукой».
class RuDocumentOcr {
  RuDocumentOcr._();

  /// Каноническое имя → варианты написания / частые OCR-опечатки.
  static const Map<String, List<String>> _insurerAliases = {
    'Т-Страхование': [
      'т-страхование',
      'т страхование',
      'тстрахование',
      'тинкофф',
      'тинькофф',
      'tinkoff',
      'т-страхов',
      'ат-страхов',
      'ат страхов',
      'тстрахов',
    ],
    'Ингосстрах': ['ингосстрах', 'ingos'],
    'РЕСО-Гарантия': ['ресо-гарантия', 'ресо гарантия', 'ресо'],
    'СОГАЗ': ['согаз'],
    'АльфаСтрахование': [
      'альфастрахование',
      'альфа страхование',
      'альфастрах',
      'alfastrah',
    ],
    'Росгосстрах': ['росгосстрах', 'ргс'],
    'ВСК': ['вск'],
    'СберСтрахование': ['сберстрахование', 'сбер страх'],
    'МАКС': ['макс'],
    'Энергогарант': ['энергогарант'],
    'Зетта': ['зетта', 'zetta'],
    'Согласие': ['согласие'],
    'Югория': ['югория'],
    'Астро-Волга': ['астро-волга', 'астроволга'],
    'Ренессанс': ['ренессанс', 'renessans'],
    'Абсолют': ['абсолют', 'absolut'],
    'Гелиос': ['гелиос'],
    'ОСК': ['оск'],
    'ПАРИ': ['пари'],
    'Чулпан': ['чулпан'],
  };

  static String normalizeText(String s) {
    return s
        .replaceAll('\u00A0', ' ')
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _foldInsurerHaystack(String s) {
    var t = normalizeText(s).toLowerCase().replaceAll('ё', 'е');
    // Частые OCR-подмены в шапке полиса.
    t = t
        .replaceAll('акумунерн', 'акционерн')
        .replaceAll('ационерн', 'акционерн')
        .replaceAll('акциоиерн', 'акционерн')
        .replaceAll('общестао', 'общество')
        .replaceAll('обшество', 'общество');
    return t;
  }

  static String _compact(String s) =>
      s.toLowerCase().replaceAll('ё', 'е').replaceAll(RegExp(r'[\s\-«»"„“]'), '');

  static String latinizePlateChars(String s) {
    const map = <String, String>{
      'A': 'А',
      'B': 'В',
      'C': 'С',
      'E': 'Е',
      'H': 'Н',
      'K': 'К',
      'M': 'М',
      'O': 'О',
      'P': 'Р',
      'T': 'Т',
      'X': 'Х',
      'Y': 'У',
    };
    final out = StringBuffer();
    for (final ch in s.toUpperCase().split('')) {
      out.write(map[ch] ?? ch);
    }
    return out.toString();
  }

  static String normalizeVinCandidate(String s) {
    final up = s.toUpperCase().replaceAll(' ', '');
    final cleaned = up.replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return cleaned
        .replaceAll('I', '1')
        .replaceAll('O', '0')
        .replaceAll('Q', '0');
  }

  static String? extractVin(String text) {
    final t = normalizeText(text).toUpperCase();
    final vinRegex = RegExp(r'([A-HJ-NPR-Z0-9]{17})');
    for (final m in vinRegex.allMatches(t)) {
      final raw = m.group(1);
      if (raw == null) continue;
      final cand = normalizeVinCandidate(raw);
      if (cand.length == 17 && !cand.contains(RegExp(r'[IOQ]'))) return cand;
    }
    return null;
  }

  static String? extractPlateRu(String text) {
    final t = latinizePlateChars(normalizeText(text));
    final plateRegex = RegExp(
      r'([АВЕКМНОРСТУХ])\s*([0-9]{3})\s*([АВЕКМНОРСТУХ]{2})\s*([0-9]{2,3})',
    );
    final m = plateRegex.firstMatch(t);
    if (m == null) return null;
    return '${m.group(1)}${m.group(2)}${m.group(3)}${m.group(4)}';
  }

  /// Даты вида дд.мм.гггг / дд/мм/гггг / дд-мм-гггг.
  static List<String> extractDates(String text) {
    final re = RegExp(
      r'\b([0-3]?\d)[./\-]([01]?\d)[./\-]((?:19|20)\d{2})\b',
    );
    final out = <String>[];
    for (final m in re.allMatches(text)) {
      final d = (m.group(1) ?? '').padLeft(2, '0');
      final mo = (m.group(2) ?? '').padLeft(2, '0');
      final y = m.group(3) ?? '';
      final day = int.tryParse(d) ?? 0;
      final month = int.tryParse(mo) ?? 0;
      if (day < 1 || day > 31 || month < 1 || month > 12) continue;
      final formatted = '$d.$mo.$y';
      if (!out.contains(formatted)) out.add(formatted);
    }
    return out;
  }

  /// Приводит уже извлечённую строку СК к канону, если узнаём бренд.
  static String? canonicalizeInsurer(String? raw) {
    if (raw == null) return null;
    final s = raw.trim();
    if (s.isEmpty) return null;
    final hit = matchKnownInsurer(s);
    if (hit != null) return hit;
    if (_looksLikeGarbageInsurer(s)) return null;
    return s;
  }

  static bool _looksLikeGarbageInsurer(String s) {
    final rawLow = s.toLowerCase().replaceAll('ё', 'е');
    if (rawLow.contains('акумунерн')) return true;
    final low = _foldInsurerHaystack(s);
    if (RegExp(r'акционерн\w*\s+обществ').hasMatch(low) &&
        matchKnownInsurer(s) == null &&
        s.length > 24) {
      return true;
    }
    // Обрезанное «…СТРАХОВАН» без окончания.
    if (RegExp(r'страхован\s*$', caseSensitive: false).hasMatch(s) &&
        !RegExp(r'страхование', caseSensitive: false).hasMatch(s) &&
        matchKnownInsurer(s) == null) {
      return true;
    }
    return false;
  }

  static String? matchKnownInsurer(String text) {
    final folded = _foldInsurerHaystack(text);
    final compact = _compact(folded);
    for (final entry in _insurerAliases.entries) {
      final canonical = entry.key;
      final variants = <String>[canonical.toLowerCase(), ...entry.value];
      for (final v in variants) {
        final vv = v.toLowerCase().replaceAll('ё', 'е');
        if (folded.contains(vv)) return canonical;
        final vc = _compact(vv);
        if (vc.length >= 4 && compact.contains(vc)) return canonical;
      }
    }
    return null;
  }

  static String? extractInsurer(String text) {
    final known = matchKnownInsurer(text);
    if (known != null) return known;

    // Имя в кавычках рядом со «страхов…».
    for (final m in RegExp(
      r'«\s*([^»]{2,48})\s*»',
    ).allMatches(text)) {
      final inner = (m.group(1) ?? '').trim();
      final hit = matchKnownInsurer(inner) ?? matchKnownInsurer('«$inner»');
      if (hit != null) return hit;
    }

    final folded = _foldInsurerHaystack(text);
    final afterInsurer = RegExp(
      r'страхов(?:щик|ая|атель)?\s*[:\-]?\s*(.{3,80})',
      caseSensitive: false,
    ).firstMatch(folded);
    if (afterInsurer != null) {
      final chunk = (afterInsurer.group(1) ?? '').trim();
      final hit = matchKnownInsurer(chunk);
      if (hit != null) return hit;
      final quoted = RegExp(r'«\s*([^»]{2,48})\s*»').firstMatch(chunk);
      if (quoted != null) {
        final qHit = matchKnownInsurer(quoted.group(1)!);
        if (qHit != null) return qHit;
      }
    }

    return null;
  }

  static String? extractPolicyNumber(String text) {
    final t = normalizeText(text);
    final patterns = <RegExp>[
      // XXX № 0712188380 / ХХХ N 0712188380
      RegExp(
        r'(?:[XxХх]{2,3}|[А-ЯA-Z]{3})\s*[№N#]?\s*([0-9]{10})\b',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:полис|договор)\s*(?:осаго)?[^\d]{0,16}([0-9]{10})\b',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:полис|договор|№|N[oо]?\.?)[^\w]{0,8}([А-ЯA-Z]{3}\s?\d{10})',
        caseSensitive: false,
      ),
      RegExp(r'\b([А-ЯA-Z]{3}\s?\d{10})\b'),
      RegExp(
        r'(?:серия[:\s]*)([А-ЯA-Z0-9]{2,6})\s*(?:номер[:\s]*)?([0-9]{6,12})',
        caseSensitive: false,
      ),
      // Голый 10-значный номер рядом с «№»
      RegExp(r'№\s*([0-9]{10})\b'),
    ];
    for (final re in patterns) {
      final m = re.firstMatch(t);
      if (m == null) continue;
      if (m.groupCount >= 2 && m.group(2) != null) {
        return '${m.group(1)} ${m.group(2)}'.trim();
      }
      final v = (m.group(1) ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (v.length >= 6) return v;
    }
    return null;
  }

  static String? extractLicenseNumber(String text) {
    final m = RegExp(
      r'\b(\d{2}\s?\d{2})\s*([0-9]{6})\b',
    ).firstMatch(normalizeText(text));
    if (m != null) {
      return '${m.group(1)?.replaceAll(' ', '')} ${m.group(2)}';
    }
    final m2 = RegExp(r'\b(\d{4}\s?\d{6})\b').firstMatch(text);
    return m2?.group(1)?.replaceAll(RegExp(r'\s+'), ' ');
  }

  static String? extractCategories(String text) {
    final m = RegExp(
      r'(?:категор\w*[:\s]*)([A-ZА-Яa-zа-я0-9\s,\.]+)',
      caseSensitive: false,
    ).firstMatch(text);
    if (m != null) {
      final raw = (m.group(1) ?? '')
          .replaceAll(RegExp(r'[^A-Za-zА-Яа-я0-9\s,]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (raw.isNotEmpty && raw.length <= 40) return raw.toUpperCase();
    }
    final cats = RegExp(r'\b([ABCDMABE]{1,3}(?:\s*[ABCDMABE]{1,3}){0,6})\b')
        .firstMatch(text.toUpperCase());
    return cats?.group(1)?.trim();
  }

  static String? extractStsOrPtsNumber(String text) {
    final m = RegExp(
      r'\b(\d{2}\s?[А-ЯA-Z]{2})\s*(\d{6})\b',
      caseSensitive: false,
    ).firstMatch(normalizeText(text));
    if (m != null) {
      return '${m.group(1)?.replaceAll(' ', '')} ${m.group(2)}';
    }
    final m2 = RegExp(
      r'(?:серия[:\s]*)([0-9]{2}\s?[А-ЯA-Z]{2})\s*(?:номер[:\s]*)?([0-9]{6})',
      caseSensitive: false,
    ).firstMatch(text);
    if (m2 != null) {
      return '${m2.group(1)?.replaceAll(' ', '')} ${m2.group(2)}';
    }
    return null;
  }

  static String? extractOwner(String text) {
    // Обычный регистр + ЧАСТЫЙ OCR ЗАГЛАВНЫМИ на СТС.
    final patterns = <RegExp>[
      RegExp(
        r'(?:собственник|владелец|фио)[:\s]+([А-ЯЁ][а-яё]+(?:\s+[А-ЯЁ][а-яё]+){1,3})',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:СОБСТВЕННИК|ВЛАДЕЛЕЦ|ФИО)[:\s]+([А-ЯЁ]{2,}(?:\s+[А-ЯЁ]{2,}){1,3})',
      ),
      RegExp(
        r'(?:собственник|владелец|фио)[:\s]+([А-ЯЁа-яё]{2,}(?:\s+[А-ЯЁа-яё]{2,}){1,3})',
        caseSensitive: false,
      ),
    ];
    for (final re in patterns) {
      final m = re.firstMatch(text);
      final v = m?.group(1)?.trim();
      if (v != null && v.length >= 5) return v;
    }
    return null;
  }

  /// Срок ОСАГО: предпочитаем пару «с … по …», а не дату заключения.
  static void _applyOsagoDates(Map<String, String> fields, String text) {
    final range = RegExp(
      r'(?:срок\s+страхования|период\s+использования)[^\d]{0,40}'
      r'([0-3]?\d[./\-][01]?\d[./\-](?:19|20)\d{2})[^\d]{0,40}'
      r'([0-3]?\d[./\-][01]?\d[./\-](?:19|20)\d{2})',
      caseSensitive: false,
    ).firstMatch(text);
    if (range != null) {
      final a = extractDates(range.group(1)!);
      final b = extractDates(range.group(2)!);
      if (a.isNotEmpty) fields['validFrom'] = a.first;
      if (b.isNotEmpty) fields['validTo'] = b.first;
      return;
    }
    final dates = extractDates(text);
    if (dates.isNotEmpty) fields['validFrom'] = dates.first;
    if (dates.length >= 2) {
      fields['validTo'] = dates[1];
    } else if (dates.length == 1) {
      final toNear = RegExp(
        r'(?:по|до|действует\s*до)[^\d]{0,12}([0-3]?\d[./\-][01]?\d[./\-](?:19|20)\d{2})',
        caseSensitive: false,
      ).firstMatch(text);
      if (toNear != null) {
        final parsed = extractDates(toNear.group(1)!);
        if (parsed.isNotEmpty) fields['validTo'] = parsed.first;
      }
    }
  }

  static Map<String, String> parseFields({
    required CarDocumentKind kind,
    required String rawText,
  }) {
    final text = rawText;
    final fields = <String, String>{};

    switch (kind) {
      case CarDocumentKind.osago:
      case CarDocumentKind.kasko:
        final insurer = extractInsurer(text);
        final number = extractPolicyNumber(text);
        if (insurer != null) fields['insurer'] = insurer;
        if (number != null) fields['number'] = number;
        _applyOsagoDates(fields, text);
        break;
      case CarDocumentKind.license:
        final number = extractLicenseNumber(text);
        final cats = extractCategories(text);
        if (number != null) fields['number'] = number;
        if (cats != null) fields['categories'] = cats;
        final issued = RegExp(
          r'(?:дата\s+выдачи|выдано)[^\d]{0,12}([0-3]?\d[./\-][01]?\d[./\-](?:19|20)\d{2})',
          caseSensitive: false,
        ).firstMatch(text);
        final validTo = RegExp(
          r'(?:действует\s+до|срок\s+действия|годен\s+до)[^\d]{0,12}([0-3]?\d[./\-][01]?\d[./\-](?:19|20)\d{2})',
          caseSensitive: false,
        ).firstMatch(text);
        if (issued != null) {
          final d = extractDates(issued.group(1)!);
          if (d.isNotEmpty) fields['issuedAt'] = d.first;
        }
        if (validTo != null) {
          final d = extractDates(validTo.group(1)!);
          if (d.isNotEmpty) fields['validTo'] = d.first;
        }
        if (!fields.containsKey('issuedAt') || !fields.containsKey('validTo')) {
          final dates = extractDates(text);
          if (!fields.containsKey('issuedAt') && dates.isNotEmpty) {
            fields['issuedAt'] = dates.first;
          }
          if (!fields.containsKey('validTo') && dates.length >= 2) {
            fields['validTo'] = dates[1];
          }
        }
        break;
      case CarDocumentKind.sts:
        final dates = extractDates(text);
        final number = extractStsOrPtsNumber(text);
        final plate = extractPlateRu(text);
        final owner = extractOwner(text);
        final vin = extractVin(text);
        if (number != null) fields['number'] = number;
        if (plate != null) fields['plate'] = plate;
        if (owner != null) fields['owner'] = owner;
        if (vin != null) fields['vin'] = vin;
        if (dates.isNotEmpty) fields['issuedAt'] = dates.first;
        break;
      case CarDocumentKind.pts:
        final dates = extractDates(text);
        final number = extractStsOrPtsNumber(text);
        final vin = extractVin(text);
        final owner = extractOwner(text);
        if (number != null) fields['number'] = number;
        if (vin != null) fields['vin'] = vin;
        if (owner != null) fields['owner'] = owner;
        if (dates.isNotEmpty) fields['issuedAt'] = dates.first;
        break;
    }
    return fields;
  }
}
