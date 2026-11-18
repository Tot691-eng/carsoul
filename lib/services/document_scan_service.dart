import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../models/car_document.dart';
import 'ru_document_ocr.dart';

/// Позиция заказ-наряда / чека с опциональной стоимостью.
class ScannedLineItem {
  final String name;
  final String? amountRub;

  const ScannedLineItem({required this.name, this.amountRub});
}

/// Результат OCR чека АЗС или заказ-наряда.
class ScannedDocumentResult {
  final String rawText;
  final String? title;
  final String? address;
  final String? phone;
  final String? amountRub;
  final String? liters;
  final String? fuelType;
  final List<String> workItems;
  final List<String> parts;
  final List<ScannedLineItem> workLineItems;
  final List<ScannedLineItem> partLineItems;
  final Map<String, String> carDocumentFields;

  const ScannedDocumentResult({
    required this.rawText,
    this.title,
    this.address,
    this.phone,
    this.amountRub,
    this.liters,
    this.fuelType,
    this.workItems = const [],
    this.parts = const [],
    this.workLineItems = const [],
    this.partLineItems = const [],
    this.carDocumentFields = const {},
  });
}

enum DocumentScanKind { fuelReceipt, workOrder, carDocument }

class DocumentScanService {
  DocumentScanService._();

  static Future<File?> pickImage({required ImageSource source}) async {
    final x = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2800,
      maxHeight: 2800,
      imageQuality: 95,
    );
    if (x == null) return null;
    return File(x.path);
  }

  static ScannedDocumentResult mergeWithGptFields(
    ScannedDocumentResult base,
    Map<String, dynamic> gptResponse,
    DocumentScanKind kind,
  ) {
    final fieldsRaw = gptResponse['fields'];
    if (fieldsRaw is! Map) return base;
    final gpt = fieldsRaw.map(
      (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
    );

    if (kind == DocumentScanKind.carDocument) {
      final merged = Map<String, String>.from(base.carDocumentFields);
      final gptRaw = (gptResponse['raw_text'] as String?)?.trim() ?? '';
      final combinedText = [
        base.rawText,
        gptRaw,
        ...gpt.values,
      ].where((s) => s.trim().isNotEmpty).join('\n');

      for (final e in gpt.entries) {
        final v = e.value.trim();
        if (v.isEmpty) continue;
        if (e.key == 'insurer') {
          final canonical = RuDocumentOcr.canonicalizeInsurer(v) ??
              RuDocumentOcr.extractInsurer(combinedText);
          if (canonical != null) {
            merged['insurer'] = canonical;
          } else if (RuDocumentOcr.canonicalizeInsurer(
                merged['insurer'],
              ) !=
              null) {
            // Локально уже узнали СК — не затираем GPT-мусором.
          } else {
            merged['insurer'] = v;
          }
        } else {
          merged[e.key] = v;
        }
      }

      // Финальный проход: если страховщик всё ещё мусор/пуст — вытащим из OCR.
      final fixed = RuDocumentOcr.extractInsurer(combinedText) ??
          RuDocumentOcr.canonicalizeInsurer(merged['insurer']);
      if (fixed != null) merged['insurer'] = fixed;

      if ((merged['number'] ?? '').trim().isEmpty) {
        final n = RuDocumentOcr.extractPolicyNumber(combinedText);
        if (n != null) merged['number'] = n;
      }

      return ScannedDocumentResult(
        rawText: gptRaw.isNotEmpty ? gptRaw : base.rawText,
        carDocumentFields: merged,
      );
    }

    if (kind == DocumentScanKind.fuelReceipt) {
      return ScannedDocumentResult(
        rawText: base.rawText,
        title: _pick(gpt['title'], base.title),
        address: _pick(gpt['address'], base.address),
        phone: _pick(gpt['phone'], base.phone),
        amountRub: _pickFuelAmount(gpt['amount_rub'], base.amountRub),
        liters: _pickFuelLiters(gpt['liters'], base.liters),
        fuelType: _pickFuelType(gpt['fuel_type'], base.fuelType),
      );
    }

    final workRaw = gpt['work_items'] ?? '';
    final partsRaw = gpt['parts'] ?? '';
    final workItems = workRaw.trim().isNotEmpty
        ? workRaw
            .split(';')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty && !e.startsWith('{'))
            .toList()
        : base.workItems;
    final parts = partsRaw.trim().isNotEmpty
        ? partsRaw
            .split(';')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty && !e.startsWith('{'))
            .toList()
        : base.parts;

    return ScannedDocumentResult(
      rawText: base.rawText,
      title: _pick(gpt['title'], base.title),
      address: _pick(gpt['address'], base.address),
      phone: _pick(gpt['phone'], base.phone),
      amountRub: _pickFuelAmount(gpt['amount_rub'], base.amountRub),
      workItems: workItems.isNotEmpty ? workItems : base.workItems,
      parts: parts.isNotEmpty ? parts : base.parts,
      workLineItems: base.workLineItems.isNotEmpty
          ? base.workLineItems
          : _lineItemsFromGpt(gpt['work_items'], base.workLineItems),
      partLineItems: base.partLineItems.isNotEmpty
          ? base.partLineItems
          : _lineItemsFromGpt(gpt['parts'], base.partLineItems),
    );
  }

  static List<ScannedLineItem> _lineItemsFromGpt(
    dynamic raw,
    List<ScannedLineItem> fallback,
  ) {
    if (raw is List) {
      final out = <ScannedLineItem>[];
      for (final item in raw) {
        if (item is Map) {
          final name = (item['name'] ?? item['title'] ?? '').toString().trim();
          final amount = (item['amount_rub'] ?? item['amount'] ?? '').toString().trim();
          if (name.isNotEmpty) {
            out.add(ScannedLineItem(
              name: name,
              amountRub: amount.isEmpty ? null : amount,
            ));
          }
        } else {
          final name = item.toString().trim();
          if (name.isNotEmpty) out.add(ScannedLineItem(name: name));
        }
      }
      if (out.isNotEmpty) return out;
    }
    return fallback;
  }

  static String? _pick(String? gptVal, String? localVal) {
    final g = (gptVal ?? '').trim();
    if (g.isNotEmpty) return g;
    final l = (localVal ?? '').trim();
    return l.isEmpty ? null : l;
  }

  static double? _asPositiveDouble(String? raw) {
    final s = (raw ?? '').trim().replaceAll(' ', '').replaceAll(',', '.');
    if (s.isEmpty) return null;
    return double.tryParse(s);
  }

  /// Итог чека: не даём GPT/локальному «цене за литр» (~40–90) затереть нормальную сумму.
  static String? _pickFuelAmount(String? gptVal, String? localVal) {
    final g = (gptVal ?? '').trim();
    final l = (localVal ?? '').trim();
    if (g.isEmpty) return l.isEmpty ? null : l;
    if (l.isEmpty) return g;
    final gd = _asPositiveDouble(g);
    final ld = _asPositiveDouble(l);
    if (gd == null) return l;
    if (ld == null) return g;
    if (gd < 150 && ld >= 150) return l;
    if (ld < 150 && gd >= 150) return g;
    return g;
  }

  static String? _pickFuelLiters(String? gptVal, String? localVal) {
    final g = (gptVal ?? '').trim();
    final l = (localVal ?? '').trim();
    if (g.isEmpty) return l.isEmpty ? null : l;
    if (l.isEmpty) return g;
    final gd = _asPositiveDouble(g);
    final ld = _asPositiveDouble(l);
    bool plausible(double? v) => v != null && v >= 1 && v <= 200;
    if (plausible(ld) && !plausible(gd)) return l;
    if (plausible(gd) && !plausible(ld)) return g;
    return g;
  }

  static String? _pickFuelType(String? gptVal, String? localVal) {
    final g = (gptVal ?? '').trim();
    final l = (localVal ?? '').trim();
    if (g.isEmpty) return l.isEmpty ? null : l;
    // GPT иногда повторяет мусор вроде «магазин» из OCR.
    final low = g.toLowerCase();
    if (low.contains('магазин') || low.length > 24) {
      return l.isEmpty ? null : l;
    }
    return g;
  }

  static String docTypeForApi({
    required DocumentScanKind kind,
    CarDocumentKind? carDocumentKind,
  }) {
    if (kind == DocumentScanKind.fuelReceipt) return 'fuel_receipt';
    if (kind == DocumentScanKind.workOrder) return 'work_order';
    return (carDocumentKind ?? CarDocumentKind.sts).id;
  }

  static Future<ScannedDocumentResult> recognize(
    File file, {
    required DocumentScanKind kind,
    CarDocumentKind? carDocumentKind,
  }) async {
    final input = InputImage.fromFile(file);
    // Latin-модель ML Kit лучше тянет смешанные RU/EN документы.
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognized = await recognizer.processImage(input);
      final text = recognized.text.trim();
      if (kind == DocumentScanKind.fuelReceipt) {
        return _parseFuel(text);
      }
      if (kind == DocumentScanKind.carDocument) {
        final docKind = carDocumentKind ?? CarDocumentKind.sts;
        return ScannedDocumentResult(
          rawText: text,
          carDocumentFields: RuDocumentOcr.parseFields(
            kind: docKind,
            rawText: text,
          ),
        );
      }
      return _parseWorkOrder(text);
    } finally {
      await recognizer.close();
    }
  }

  static ScannedDocumentResult _parseFuel(String text) {
    final lines = _normalizeLines(text);
    final joined = text.replaceAll('\n', ' ');

    String? amount = _extractTotal(joined);
    if (amount == null) {
      // Не берём суммы рядом с «руб/л» / «за л» — это цена литра.
      final any = <String>[];
      for (final m in RegExp(
        r'(\d{2,6}[.,]\d{2})\s*(?:руб|₽|RUB)?',
        caseSensitive: false,
      ).allMatches(joined)) {
        final start = m.start;
        final end = m.end;
        final window = joined
            .substring(start, (end + 12).clamp(0, joined.length))
            .toLowerCase();
        final before = joined
            .substring((start - 12).clamp(0, start), start)
            .toLowerCase();
        if (window.contains('/л') ||
            window.contains('за л') ||
            before.contains('цена') && window.contains('л')) {
          continue;
        }
        any.add(m.group(1)!.replaceAll(',', '.'));
      }
      if (any.isNotEmpty) {
        // Предпочитаем похожее на итог (>= 150), иначе последнее.
        final totals = any.where((a) {
          final v = double.tryParse(a);
          return v != null && v >= 150;
        }).toList();
        amount = (totals.isNotEmpty ? totals : any).last;
      }
    }

    String? liters = _extractFuelLiters(joined);
    final fuel = _extractFuelType(joined);

    return ScannedDocumentResult(
      rawText: text,
      title: _guessOrgTitle(lines),
      address: _guessAddress(lines),
      phone: _extractPhone(joined),
      amountRub: amount,
      liters: liters,
      fuelType: fuel,
    );
  }

  static String? _extractFuelLiters(String joined) {
    final re = RegExp(
      r'(\d+[.,]?\d*)\s*(?:л(?![а-яa-z])|литр(?:а|ов)?)',
      caseSensitive: false,
    );
    double? best;
    for (final m in re.allMatches(joined)) {
      final v = double.tryParse((m.group(1) ?? '').replaceAll(',', '.'));
      if (v == null || v < 1 || v > 200) continue;
      // Берём наибольший правдоподобный объём (часто итог заправки).
      if (best == null || v > best) best = v;
    }
    if (best == null) return null;
    return best == best.roundToDouble()
        ? '${best.toInt()}'
        : best.toStringAsFixed(2);
  }

  static String? _extractFuelType(String joined) {
    final low = joined.toLowerCase().replaceAll('ё', 'е');
    final patterns = <(RegExp, String)>[
      (RegExp(r'аи[-\s]?98'), 'АИ-98'),
      (RegExp(r'аи[-\s]?95'), 'АИ-95'),
      (RegExp(r'аи[-\s]?92'), 'АИ-92'),
      (RegExp(r'аи[-\s]?100'), 'АИ-100'),
      // Границы: не «магазин» (газ внутри), не кусок слова вокруг «дт».
      (RegExp(r'(?<![а-яa-z])дт(?![а-яa-z])'), 'ДТ'),
      (RegExp(r'(?<![а-яa-z])дизель(?![а-яa-z])'), 'ДТ'),
      (RegExp(r'(?<![а-яa-z])пропан(?![а-яa-z])'), 'пропан'),
      (RegExp(r'(?<![а-яa-z])метан(?![а-яa-z])'), 'метан'),
      (RegExp(r'(?<![а-яa-z])газ(?![а-яa-z])'), 'газ'),
    ];
    for (final pair in patterns) {
      if (pair.$1.hasMatch(low)) return pair.$2;
    }
    return null;
  }

  static ScannedDocumentResult _parseWorkOrder(String text) {
    final lines = _normalizeLines(text);
    final joined = text.replaceAll('\n', ' ');

    final workItems = <ScannedLineItem>[];
    final partItems = <ScannedLineItem>[];
    var mode = 'none';

    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final low = line.toLowerCase();

      if (_isWorkSectionHeader(low)) {
        mode = 'work';
        continue;
      }
      if (_isPartsSectionHeader(low)) {
        mode = 'part';
        continue;
      }
      if (_isSkipLine(low)) {
        if (low.contains('итого') || low.contains('к оплате') || low.contains('всего')) {
          mode = 'none';
        }
        continue;
      }

      final item = _parsePricedLine(line);
      if (item == null) continue;

      if (mode == 'work') {
        workItems.add(item);
      } else if (mode == 'part') {
        partItems.add(item);
      } else if (_looksLikePart(low)) {
        partItems.add(item);
      } else if (_looksLikeWork(low)) {
        workItems.add(item);
      } else if (item.amountRub != null && item.name.length >= 4) {
        // Без секции: строки с ценой чаще работы/услуги.
        workItems.add(item);
      }
    }

    // Если секции не нашлись — эвристика по всем строкам с ценой.
    if (workItems.isEmpty && partItems.isEmpty) {
      for (final line in lines) {
        final item = _parsePricedLine(line);
        if (item == null || item.amountRub == null) continue;
        final low = item.name.toLowerCase();
        if (_isSkipLine(low) || _isWorkSectionHeader(low) || _isPartsSectionHeader(low)) {
          continue;
        }
        if (_looksLikePart(low)) {
          partItems.add(item);
        } else {
          workItems.add(item);
        }
      }
    }

    return ScannedDocumentResult(
      rawText: text,
      title: _guessOrgTitle(lines),
      address: _guessAddress(lines),
      phone: _extractPhone(joined),
      amountRub: _extractTotal(joined),
      workItems: workItems.map((e) => e.name).take(30).toList(),
      parts: partItems.map((e) => e.name).take(30).toList(),
      workLineItems: workItems.take(30).toList(),
      partLineItems: partItems.take(30).toList(),
    );
  }

  static List<String> _normalizeLines(String text) {
    return text
        .split(RegExp(r'[\r\n]+'))
        .map((e) => e.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static String? _extractPhone(String joined) {
    final ph = RegExp(
      r'(?:\+7|8)[\s\-]?\(?\d{3}\)?[\s\-]?\d{3}[\s\-]?\d{2}[\s\-]?\d{2}',
    ).firstMatch(joined);
    return ph?.group(0);
  }

  static String? _extractTotal(String joined) {
    final withKop = RegExp(
      r'(?:итого|сумма|к\s*оплате|всего\s*к\s*оплате|total)[^\d]{0,24}'
      r'(\d[\d\s]*)(?:[.,]|руб\.?|₽)?\s*(\d{1,2})\s*коп',
      caseSensitive: false,
    ).firstMatch(joined);
    if (withKop != null) {
      final rub = (withKop.group(1) ?? '').replaceAll(RegExp(r'\s'), '');
      final kop = withKop.group(2) ?? '0';
      return '$rub.$kop';
    }
    final money = RegExp(
      r'(?:итого|сумма|к\s*оплате|всего\s*к\s*оплате|total)[^\d]{0,20}(\d[\d\s.,]{1,14})',
      caseSensitive: false,
    ).firstMatch(joined);
    if (money == null) return null;
    return money.group(1)?.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.');
  }

  static String? _guessAddress(List<String> lines) {
    for (final line in lines.take(20)) {
      final low = line.toLowerCase();
      if (low.contains('ул.') ||
          low.contains('улица') ||
          low.contains('пр-кт') ||
          low.contains('проспект') ||
          low.contains('пер.') ||
          low.contains('ш.') ||
          low.contains('шоссе') ||
          RegExp(r'\bг\.?\s*[а-яёa-z]', caseSensitive: false).hasMatch(line) ||
          RegExp(r'\d{6}').hasMatch(line) &&
              (low.contains('г ') || low.contains('область') || low.contains('край'))) {
        if (line.length >= 8) return line;
      }
    }
    return null;
  }

  static String? _guessOrgTitle(List<String> lines) {
    final skip = RegExp(
      r'заказ.?наряд|наряд.?заказ|акт\b|квитанц|счет|счёт|чек|invoice|work\s*order|дата|время|инн|кпп|огрн',
      caseSensitive: false,
    );
    for (final line in lines.take(12)) {
      if (line.length < 3 || line.length > 80) continue;
      if (skip.hasMatch(line)) continue;
      if (RegExp(r'^\d+([.,]\d+)?$').hasMatch(line)) continue;
      if (_extractPhone(line) != null) continue;
      return line;
    }
    return lines.isNotEmpty ? lines.first : null;
  }

  static bool _isWorkSectionHeader(String low) {
    return RegExp(
      r'(выполненн\w*\s+работ|список\s+работ|работы\s*:|услуги\s*:|^\s*работ[аы]\b|^\s*услуг[аи]\b|labor|services)',
      caseSensitive: false,
    ).hasMatch(low);
  }

  static bool _isPartsSectionHeader(String low) {
    return RegExp(
      r'(запчаст|материал|расходник|детал|товар|номенклатур|parts|materials)',
      caseSensitive: false,
    ).hasMatch(low);
  }

  static bool _isSkipLine(String low) {
    return RegExp(
      r'(заказ.?наряд|инн|кпп|огрн|банк|б\.?и\.?к|р/?с|к/?с|стр\.|страница|подпись|мастер\s*:|клиент\s*:|автомобиль\s*:|гос\.?\s*номер|vin|пробег|итого|ндс|скидк|к\s*оплате|всего)',
      caseSensitive: false,
    ).hasMatch(low);
  }

  static bool _looksLikePart(String low) {
    return RegExp(
      r'(фильтр|колодк|диск|свеч|масл|ремень|ролик|подшипник|сальник|прокладк|амортизатор|стойк|шаров|наконечник|рад[иа]атор|помп|термостат|катушк|датчик|фара|ламп|аккумулятор|арт\.|артикул|oem|шт\b)',
      caseSensitive: false,
    ).hasMatch(low);
  }

  static bool _looksLikeWork(String low) {
    return RegExp(
      r'(замен|ремонт|диагност|регулир|прокач|сход.?развал|шиномонтаж|балансир|чистка|промыв|развал|установк|снятие|то\b|обслуживан|работ[аы]\b)',
      caseSensitive: false,
    ).hasMatch(low);
  }

  /// "Замена масла 2500" / "Фильтр масляный 1 450,00" / "Колодки - 3200 руб"
  static ScannedLineItem? _parsePricedLine(String line) {
    if (line.length < 3) return null;
    final money = RegExp(
      r'(?:^|[\s\-–—:])(\d{1,3}(?:[\s\u00A0]\d{3})+|\d+)([.,]\d{1,2})?\s*(?:руб\.?|₽|rur|rub)?\s*$',
      caseSensitive: false,
    ).firstMatch(line);
    if (money != null) {
      final rawAmt =
          '${money.group(1)}${money.group(2) ?? ''}'.replaceAll(RegExp(r'[\s\u00A0]'), '');
      final name = line.substring(0, money.start).replaceAll(RegExp(r'[\-–—:\s]+$'), '').trim();
      if (name.length < 2) return null;
      final whole = rawAmt.split(RegExp(r'[.,]')).first;
      return ScannedLineItem(name: name, amountRub: whole);
    }
    // Без цены, но осмысленная строка позиции.
    if (line.length >= 4 &&
        !RegExp(r'^\d+$').hasMatch(line) &&
        !_isWorkSectionHeader(line.toLowerCase()) &&
        !_isPartsSectionHeader(line.toLowerCase())) {
      return ScannedLineItem(name: line);
    }
    return null;
  }
}
