/// Slim local expense write from Hub chat (Android ChatIntent subset).
class HubExpenseParse {
  const HubExpenseParse({
    required this.category,
    required this.amount,
    this.note = '',
    this.liters,
  });

  final String category;
  final int amount;
  final String note;
  final double? liters;
}

HubExpenseParse? parseHubExpenseChat(String text) {
  final t = text.trim().toLowerCase().replaceAll('ё', 'е');
  if (t.isEmpty) return null;

  final hasWrite = _containsAny(t, const [
    'запиши',
    'записать',
    'добавь',
    'внеси',
    'учти',
    'потратил',
    'потратила',
    'заправил',
    'заправила',
    'оплатил',
    'оплатила',
  ]);
  if (!hasWrite && !_looksLikeFuel(t) && !_looksLikeParking(t)) {
    return null;
  }

  final amount = _parseAmount(t);
  if (amount == null || amount <= 0) return null;

  if (_looksLikeFuel(t) || t.contains('заправ')) {
    return HubExpenseParse(
      category: 'топливо',
      amount: amount,
      note: 'из чата',
      liters: _parseLiters(t),
    );
  }
  if (_looksLikeParking(t)) {
    return HubExpenseParse(category: 'парковка', amount: amount, note: 'из чата');
  }
  if (_containsAny(t, const ['платн', 'дорог', 'toll', 'транспондер'])) {
    return HubExpenseParse(category: 'дороги', amount: amount, note: 'из чата');
  }
  if (_containsAny(t, const ['мойк'])) {
    return HubExpenseParse(category: 'мойка', amount: amount, note: 'из чата');
  }
  if (_containsAny(t, const ['штраф'])) {
    return HubExpenseParse(category: 'штрафы', amount: amount, note: 'из чата');
  }
  if (hasWrite) {
    return HubExpenseParse(category: 'обслуживание', amount: amount, note: 'из чата');
  }
  return null;
}

bool _looksLikeFuel(String t) =>
    _containsAny(t, const ['топлив', 'бензин', 'дизел', 'азс', 'литр']);

bool _looksLikeParking(String t) => _containsAny(t, const ['парков', 'стоянк']);

int? _parseAmount(String t) {
  final m = RegExp(
    r'(\d[\d\s]{0,8})\s*(?:руб|₽|р\b)|(?:на|за|сумма)\s*(\d[\d\s]{0,8})|(\d{2,7})\s*$',
  ).firstMatch(t);
  if (m == null) {
    final any = RegExp(r'\b(\d{2,7})\b').firstMatch(t);
    if (any == null) return null;
    return int.tryParse(any.group(1)!.replaceAll(' ', ''));
  }
  for (var i = 1; i <= m.groupCount; i++) {
    final g = m.group(i);
    if (g == null) continue;
    final n = int.tryParse(g.replaceAll(' ', ''));
    if (n != null && n > 0) return n;
  }
  return null;
}

double? _parseLiters(String t) {
  // Без \b после «л»: для кириллицы word-boundary в Dart ненадёжен.
  final m = RegExp(r'(\d+[.,]?\d*)\s*л(?:итр\w*)?(?:\s|$|[,.])').firstMatch(t);
  if (m == null) return null;
  return double.tryParse((m.group(1) ?? '').replaceAll(',', '.'));
}

bool _containsAny(String text, List<String> needles) {
  for (final n in needles) {
    if (text.contains(n)) return true;
  }
  return false;
}
