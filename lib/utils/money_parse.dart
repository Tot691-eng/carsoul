/// Разбор суммы в рублях с копейками и округлением до целого рубля.
/// 1499,90 / 1 499.90 / 1499 руб 90 коп → 1500.
/// «1.000» и «1 000» как тысячи → 1000.
int? parseRubRounded(String? raw) {
  if (raw == null) return null;
  var s = raw
      .replaceAll('\u00A0', ' ')
      .replaceAll('\u202F', ' ')
      .trim();
  if (s.isEmpty) return null;

  final kopPair = RegExp(
    r'(\d[\d\s]*)(?:[.,]|руб\.?|₽)?\s*(\d{1,2})\s*коп',
    caseSensitive: false,
  ).firstMatch(s);
  if (kopPair != null) {
    final rub =
        int.tryParse((kopPair.group(1) ?? '').replaceAll(RegExp(r'\s'), ''));
    final kop = int.tryParse(kopPair.group(2) ?? '');
    if (rub != null && kop != null) {
      return (rub + kop / 100.0).round();
    }
  }

  s = s.replaceAll(RegExp(r'[^\d.,]'), '');
  if (s.isEmpty) return null;

  final lastComma = s.lastIndexOf(',');
  final lastDot = s.lastIndexOf('.');
  if (lastComma >= 0 && lastDot >= 0) {
    if (lastComma > lastDot) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (lastComma >= 0) {
    final frac = s.length - lastComma - 1;
    s = frac == 3 ? s.replaceAll(',', '') : s.replaceAll(',', '.');
  } else if (lastDot >= 0) {
    final frac = s.length - lastDot - 1;
    if (frac == 3) s = s.replaceAll('.', '');
  }

  final v = double.tryParse(s);
  if (v == null || v.isNaN) return null;
  return v.round();
}

/// Сумма расхода из фразы чата.
///
/// Порядок:
/// 1) число рядом с «руб» / «₽» (в т.ч. «1.000 руб»);
/// 2) «на/за …», но не литры («на 15 л» суммой не считается);
/// 3) последнее число в фразе, если оно не относится к литрам.
///
/// Пример: «заправку вот 1.000 руб на 15 л» → 1000.
int? extractExpenseAmountRubFromText(String text) {
  final lower = text
      .toLowerCase()
      .replaceAll('\u00A0', ' ')
      .replaceAll('\u202F', ' ')
      .replaceAll('ё', 'е')
      .trim();
  if (lower.isEmpty) return null;

  const numToken = r'(\d{1,3}(?:[ .]\d{3})+|\d+(?:[.,]\d{1,2})?)';
  // После кириллицы «л» \b в Dart ненадёжен — режем по следующему символу.
  const litersUnit = r'(?:л(?![а-яa-z])|l(?![a-z])|литр)';

  // (?!\\d) — не откусывать префикс («на 1» из «на 15 л» из‑за отката lookahead).
  final withCurrency = RegExp(
    '$numToken(?!\\d)\\s*(?:руб(?:\\.|ля|лей)?|₽)',
    caseSensitive: false,
  ).firstMatch(lower);
  if (withCurrency != null) {
    final v = parseRubRounded(withCurrency.group(1));
    if (v != null && v > 0) return v;
  }

  for (final m in RegExp(
    '(?:на|за)\\s*$numToken(?!\\d)(?!\\s*$litersUnit)',
    caseSensitive: false,
  ).allMatches(lower)) {
    final v = parseRubRounded(m.group(1));
    if (v != null && v > 0) return v;
  }

  final litersSpans = RegExp(
    '$numToken\\s*$litersUnit',
    caseSensitive: false,
  ).allMatches(lower).toList();
  bool overlapsLiters(int start, int end) {
    for (final lit in litersSpans) {
      if (start < lit.end && end > lit.start) return true;
    }
    return false;
  }

  int? fallback;
  for (final m in RegExp(numToken).allMatches(lower)) {
    if (overlapsLiters(m.start, m.end)) continue;
    final v = parseRubRounded(m.group(1));
    if (v != null && v > 0) fallback = v;
  }
  return fallback;
}
