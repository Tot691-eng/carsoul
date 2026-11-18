/// Предложение страховой из предрасчёта ОСАГО.
class PolisOsagoOffer {
  final String insuranceCode;
  final String name;
  final double? price;
  final bool isSuccess;
  final String? errorMessage;
  final Map<String, dynamic> raw;

  const PolisOsagoOffer({
    required this.insuranceCode,
    required this.name,
    this.price,
    this.isSuccess = false,
    this.errorMessage,
    this.raw = const {},
  });

  /// Русские названия по коду Polis (`polis_online_code`).
  static const Map<String, String> insurerTitlesRu = {
    'maks': 'МАКС',
    'absolut': 'Абсолют Страхование',
    'absolute': 'Абсолют Страхование',
    'alpha': 'АльфаСтрахование',
    'alfa': 'АльфаСтрахование',
    'energogarant': 'Энергогарант',
    'tinkoff': 'Т-Страхование',
    'tbank': 'Т-Страхование',
    'rgs': 'Росгосстрах',
    'ugoria': 'Югория',
    'soglasie': 'Согласие',
    'gelios': 'Гелиос',
    'liberty': 'Ренессанс (Liberty)',
    'renessans': 'Ренессанс Страхование',
    'renaissance': 'Ренессанс Страхование',
    'vsk': 'ВСК',
    'ingos': 'Ингосстрах',
    'ingosstrakh': 'Ингосстрах',
    'reso': 'РЕСО-Гарантия',
    'zetta': 'Зетта Страхование',
    'sber': 'СберСтрахование',
    'sberins': 'СберСтрахование',
    'astrovolga': 'Астро-Волга',
    'euroins': 'Евроинс',
    'sovcom': 'Совкомбанк Страхование',
    'osk': 'ОСК',
    'guide': 'Гайде',
    'gaide': 'Гайде',
    'intellis': 'Интеллис',
    'paritet': 'Паритет-СК',
    'chulpan': 'Чулпан',
    'acceptance': 'Акцепт',
    'bso': 'БСО',
    'sos': 'СОС',
  };

  /// Ключи ответа Polis, которые нельзя принимать за код СК / «оффер».
  static const Set<String> metaKeys = {
    'commission',
    'price',
    'premium',
    'amount',
    'payment',
    'issuccess',
    'complete',
    'errormessage',
    'error',
    'message',
    'reason',
    'description',
    'coefficients',
    'ispool',
    'crossproductblock',
    'upsale',
    'upsales',
    'option',
    'options',
    'result',
    'data',
    'offer',
    'calculation',
    'company',
    'name',
    'insurancename',
    'companyname',
    'title',
  };

  /// Минимальная разумная премия ОСАГО (отсекает кросс-продукты ~300–500 ₽).
  static const double minOsagoPremiumRub = 1200;

  static Map<String, dynamic> flattenItem(Map<String, dynamic> json) {
    var flat = Map<String, dynamic>.from(json);
    for (final nestKey in ['result', 'calculation', 'offer', 'data']) {
      final nested = flat[nestKey];
      if (nested is! Map) continue;
      final n = Map<String, dynamic>.from(nested);
      for (final e in n.entries) {
        final cur = flat[e.key];
        if (cur == null || _isBlank(cur)) {
          flat[e.key] = e.value;
        }
      }
    }
    for (final key in ['price', 'premium', 'amount', 'payment']) {
      final nested = flat[key];
      if (nested is! Map) continue;
      final m = Map<String, dynamic>.from(nested);
      for (final candidate in [
        'value',
        'amount',
        'total',
        'sum',
        'premium',
        'insurancePremium',
      ]) {
        final v = m[candidate];
        if (v != null && !_isBlank(v)) {
          flat[key] = v;
          break;
        }
      }
    }
    return flat;
  }

  static const _productCodes = {'osago', 'kasko', 'accident', 'mortgage'};

  static bool _isBlank(dynamic raw) {
    if (raw == null) return true;
    if (raw is bool) return true; // false/true — флаги, не текст и не цена
    final s = '$raw'.trim().toLowerCase();
    return s.isEmpty || s == 'false' || s == 'true' || s == 'null';
  }

  static bool isValidInsuranceCode(String code) {
    final c = code.trim().toLowerCase();
    if (c.isEmpty) return false;
    if (_productCodes.contains(c)) return false;
    if (metaKeys.contains(c)) return false;
    if (c.startsWith('insurer_')) return true;
    // Коды СК обычно латиница/цифры, без пробелов.
    return RegExp(r'^[a-z][a-z0-9_-]{1,40}$').hasMatch(c);
  }

  static String prettyInsurerTitle(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return 'Страховая';
    final mapped = insurerTitlesRu[s.toLowerCase()];
    if (mapped != null) return mapped;
    if (RegExp(r'[А-Яа-яЁё]').hasMatch(s)) return s;
    return s
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .map((p) {
          final lower = p.toLowerCase();
          return '${lower[0].toUpperCase()}${lower.length > 1 ? lower.substring(1) : ''}';
        })
        .join(' ');
  }

  static String displayNameForCode(String code) {
    final c = code.trim();
    if (c.isEmpty) return 'Страховая';
    return prettyInsurerTitle(c);
  }

  static String _resolveInsuranceCode(Map<String, dynamic> flat, {String? fallbackCode}) {
    for (final key in [
      'polis_online_code',
      'polisOnlineCode',
      'insurance',
      'insuranceCode',
      'companyCode',
    ]) {
      final v = (flat[key] ?? '').toString().trim();
      if (isValidInsuranceCode(v)) return v;
    }
    final fb = (fallbackCode ?? '').trim();
    if (isValidInsuranceCode(fb)) return fb;
    final code = (flat['code'] ?? '').toString().trim();
    if (isValidInsuranceCode(code)) return code;
    return '';
  }

  static double? _parsePrice(dynamic raw) {
    if (raw == null || raw is bool) return null;
    if (raw is num) {
      final v = raw.toDouble();
      return v > 0 ? v : null;
    }
    final s = '$raw'.trim().toLowerCase();
    if (s.isEmpty || s == 'false' || s == 'true' || s == 'null') return null;
    final parsed = double.tryParse(
      s.replaceAll(RegExp(r'[^\d.,]'), '').replaceAll(',', '.'),
    );
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  static bool _parseBool(dynamic raw) {
    if (raw is bool) return raw;
    final s = '$raw'.trim().toLowerCase();
    return s == 'true' || s == '1' || s == 'yes';
  }

  static String? _parseError(Map<String, dynamic> flat) {
    for (final key in [
      'errorMessage',
      'error',
      'message',
      'reason',
      'description',
    ]) {
      final v = flat[key];
      if (_isBlank(v)) continue;
      if (v is Map || v is List) continue;
      final s = '$v'.trim();
      if (s.length < 3) continue;
      return s;
    }
    return null;
  }

  static String _resolveName(Map<String, dynamic> flat, String code) {
    for (final key in [
      'companyName',
      'insuranceName',
      'companyTitle',
      'title',
      'company',
      'name',
    ]) {
      final v = flat[key];
      if (_isBlank(v)) continue;
      if (v is bool || v is num || v is Map || v is List) continue;
      final s = '$v'.trim();
      // Не брать технический код как «имя», если есть словарь.
      if (s.toLowerCase() == code.toLowerCase()) continue;
      if (metaKeys.contains(s.toLowerCase())) continue;
      return prettyInsurerTitle(s);
    }
    return displayNameForCode(code);
  }

  factory PolisOsagoOffer.fromJson(Map<String, dynamic> json, {String? fallbackCode}) {
    final flat = flattenItem(json);
    final code = _resolveInsuranceCode(flat, fallbackCode: fallbackCode);
    final name = _resolveName(flat, code);
    final priceRaw = flat['price'] ??
        flat['premium'] ??
        flat['totalPrice'] ??
        flat['total_price'] ??
        flat['fullPrice'] ??
        flat['finalPrice'] ??
        flat['priceTotal'] ??
        flat['insurancePremium'] ??
        flat['amount'] ??
        flat['payment'];
    final price = _parsePrice(priceRaw) ??
        _parsePrice(flat['priceValue']) ??
        _parsePrice(flat['price_value']);
    final err = _parseError(flat);
    final ok = _parseBool(flat['isSuccess']) ||
        _parseBool(flat['complete']) ||
        (price != null && price > 0 && (err == null || err.isEmpty));
    return PolisOsagoOffer(
      insuranceCode: code,
      name: name,
      price: price,
      isSuccess: ok,
      errorMessage: err,
      raw: flat,
    );
  }

  /// Можно выбрать для финального расчёта и оплаты.
  bool get isSelectable =>
      isValidInsuranceCode(insuranceCode) &&
      price != null &&
      price! >= minOsagoPremiumRub &&
      isSuccess;

  String get displayTitle => prettyInsurerTitle(
        name.isNotEmpty ? name : insuranceCode,
      );

  String get displayPrice {
    if (price == null || price! <= 0) return '—';
    final rub = price!.round();
    final s = rub.abs().toString();
    if (s.length <= 3) return '$rub ₽';
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('\u202f');
      buf.write(s[i]);
    }
    return '${buf.toString()} ₽';
  }
}
