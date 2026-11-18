/// Числа словами с согласованием: «один километр», «две тысячи», «полтора литра».
/// Та же логика, что в car_soul_backend/app/services/tts_numbers.py.
class SpeechNumbers {
  SpeechNumbers._();

  static const _onesM = [
    '', 'один', 'два', 'три', 'четыре', 'пять', 'шесть', 'семь', 'восемь', 'девять',
  ];
  static const _onesF = [
    '', 'одна', 'две', 'три', 'четыре', 'пять', 'шесть', 'семь', 'восемь', 'девять',
  ];
  static const _teens = [
    'десять', 'одиннадцать', 'двенадцать', 'тринадцать', 'четырнадцать',
    'пятнадцать', 'шестнадцать', 'семнадцать', 'восемнадцать', 'девятнадцать',
  ];
  static const _tens = [
    '', '', 'двадцать', 'тридцать', 'сорок', 'пятьдесят',
    'шестьдесят', 'семьдесят', 'восемьдесят', 'девяносто',
  ];
  static const _hundreds = [
    '', 'сто', 'двести', 'триста', 'четыреста', 'пятьсот',
    'шестьсот', 'семьсот', 'восемьсот', 'девятьсот',
  ];

  static String plural(int n, String one, String few, String many) {
    final mod = n.abs() % 100;
    if (mod >= 11 && mod <= 14) return many;
    final last = mod % 10;
    if (last == 1) return one;
    if (last >= 2 && last <= 4) return few;
    return many;
  }

  static String _triplet(int n, bool feminine) {
    final ones = feminine ? _onesF : _onesM;
    final h = n ~/ 100;
    final t = (n ~/ 10) % 10;
    final o = n % 10;
    final parts = <String>[];
    if (h > 0) parts.add(_hundreds[h]);
    if (t == 1) {
      parts.add(_teens[o]);
    } else {
      if (t > 0) parts.add(_tens[t]);
      if (o > 0) parts.add(ones[o]);
    }
    return parts.join(' ');
  }

  static String spellInt(int n, {bool feminine = false}) {
    if (n == 0) return 'ноль';
    if (n < 0) return 'минус ${spellInt(-n, feminine: feminine)}';
    if (n >= 1000000000) {
      return n.toString().split('').map((d) => spellInt(int.parse(d))).join(' ');
    }
    final parts = <String>[];
    final millions = n ~/ 1000000;
    final thousands = (n ~/ 1000) % 1000;
    final rest = n % 1000;
    if (millions > 0) {
      parts.add(_triplet(millions, false));
      parts.add(plural(millions, 'миллион', 'миллиона', 'миллионов'));
    }
    if (thousands > 0) {
      parts.add(_triplet(thousands, true));
      parts.add(plural(thousands, 'тысяча', 'тысячи', 'тысяч'));
    }
    if (rest > 0) parts.add(_triplet(rest, feminine));
    return parts.where((p) => p.isNotEmpty).join(' ');
  }

  static final List<_Unit> _units = [
    _Unit(r'км/ч|километр(?:а|ов)? в час',
        ['километр в час', 'километра в час', 'километров в час'], 'километра в час'),
    _Unit(r'л\.\s?с\.?|лошадин(?:ая|ые|ых) сил[аы]?',
        ['лошадиная сила', 'лошадиные силы', 'лошадиных сил'], 'лошадиной силы',
        feminine: true),
    _Unit(r'км|километр(?:а|ов)?', ['километр', 'километра', 'километров'], 'километра'),
    _Unit(r'кг|килограмм(?:а|ов)?', ['килограмм', 'килограмма', 'килограммов'], 'килограмма'),
    _Unit(r'руб\.?|р\.|₽|рубл(?:ь|я|ей)', ['рубль', 'рубля', 'рублей'], 'рубля'),
    _Unit(r'коп\.?|копе(?:йка|йки|ек)', ['копейка', 'копейки', 'копеек'], 'копейки',
        feminine: true),
    _Unit(r'мин\.?|минут[аы]?', ['минута', 'минуты', 'минут'], 'минуты', feminine: true),
    _Unit(r'сек\.?|секунд[аы]?', ['секунда', 'секунды', 'секунд'], 'секунды', feminine: true),
    _Unit(r'ч\.?|час(?:а|ов)?', ['час', 'часа', 'часов'], 'часа'),
    _Unit(r'л|литр(?:а|ов)?', ['литр', 'литра', 'литров'], 'литра'),
    _Unit(r'%|процент(?:а|ов)?', ['процент', 'процента', 'процентов'], 'процента'),
    _Unit(r'°\s?[CС]?|градус(?:а|ов)?', ['градус', 'градуса', 'градусов'], 'градуса'),
    _Unit(r'вольт(?:а|ов)?', ['вольт', 'вольта', 'вольт'], 'вольта'),
  ];

  static const _mult = r'тыс\.?|тысяч[аи]?|млн\.?|миллион(?:а|ов)?';

  static final RegExp _number = RegExp(
    r'(?<![0-9A-Za-zА-Яа-яЁё_.,])(?<sign>[-−]|минус\s)?'
    r'(?<int>\d+)(?:[.,](?<frac>\d{1,2}))?(?![\d.,]\d)(?!\d)'
    '(?:\\s*(?<mult>$_mult)(?![а-яё]))?'
    '(?:\\s*(?<unit>${_units.map((u) => '(?:${u.pattern})').join('|')})(?![а-яёa-z]))?',
    caseSensitive: false,
  );

  static final RegExp _femNext = RegExp(
    r'^\s+(?:недел|минут|секунд|машин|поездк|поездок|заправк|ошибк|свеч|шин[аыу]?(?![а-яё])|'
    r'покрышк|двер|запис|поломк|детал|штук|тонн|ноч|тысяч|модел|услуг|заявк|скидк)',
    caseSensitive: false,
  );

  static _Unit? _unitOf(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim();
    for (final u in _units) {
      if (u.full.hasMatch(s)) return u;
    }
    return null;
  }

  static String _decimal(int whole, String frac, _Unit? unit) {
    final fem = unit?.feminine ?? false;
    final gen = unit?.genitive ?? '';
    if (frac == '5' || frac == '50') {
      if (whole == 0) {
        return unit != null ? 'пол $gen' : 'ноль целых пять десятых';
      }
      if (whole == 1) return '${fem ? 'полторы' : 'полтора'} $gen'.trim();
      final tail = unit != null ? unit.form(whole) : '';
      return '${spellInt(whole, feminine: fem)} с половиной $tail'.trim();
    }
    final f = int.parse(frac);
    if (f == 0) {
      final tail = unit != null ? unit.form(whole) : '';
      return '${spellInt(whole, feminine: fem)} $tail'.trim();
    }
    final tenths = frac.length == 1;
    final parts = [
      spellInt(whole, feminine: true),
      plural(whole, 'целая', 'целых', 'целых'),
      spellInt(f, feminine: true),
      tenths
          ? plural(f, 'десятая', 'десятых', 'десятых')
          : plural(f, 'сотая', 'сотых', 'сотых'),
      if (unit != null) gen,
    ];
    return parts.join(' ');
  }

  static String _numberRepl(RegExpMatch m, String source) {
    final sign = m.namedGroup('sign') != null ? 'минус ' : '';
    final digits = m.namedGroup('int')!;
    final frac = m.namedGroup('frac');
    final mult = (m.namedGroup('mult') ?? '').toLowerCase();
    final unit = _unitOf(m.namedGroup('unit'));
    if (digits.length > 9 && frac == null && mult.isEmpty) {
      final spelled = digits.split('').map((d) => spellInt(int.parse(d))).join(' ');
      return unit != null ? '$spelled ${unit.forms[2]}' : spelled;
    }
    final whole = int.parse(digits);
    if (mult.isNotEmpty) {
      final factor = mult.startsWith('млн') || mult.startsWith('миллион') ? 1000000 : 1000;
      final value = whole + (frac != null ? int.parse(frac) / _pow10(frac.length) : 0);
      final total = (value * factor).round();
      final tail = unit != null ? ' ${unit.forms[2]}' : '';
      return '$sign${spellInt(total)}$tail';
    }
    if (frac != null) return sign + _decimal(whole, frac, unit);
    if (unit != null) {
      return '$sign${spellInt(whole, feminine: unit.feminine)} ${unit.form(whole)}';
    }
    final fem = _femNext.hasMatch(source.substring(m.end));
    return sign + spellInt(whole, feminine: fem);
  }

  static int _pow10(int n) {
    var r = 1;
    for (var i = 0; i < n; i++) {
      r *= 10;
    }
    return r;
  }

  static const _ordStem = <String, String>{
    'один': 'перв', 'два': 'втор', 'три': 'трет', 'четыре': 'четвёрт', 'пять': 'пят',
    'шесть': 'шест', 'семь': 'седьм', 'восемь': 'восьм', 'девять': 'девят',
    'десять': 'десят', 'одиннадцать': 'одиннадцат', 'двенадцать': 'двенадцат',
    'тринадцать': 'тринадцат', 'четырнадцать': 'четырнадцат', 'пятнадцать': 'пятнадцат',
    'шестнадцать': 'шестнадцат', 'семнадцать': 'семнадцат', 'восемнадцать': 'восемнадцат',
    'девятнадцать': 'девятнадцат', 'двадцать': 'двадцат', 'тридцать': 'тридцат',
    'сорок': 'сороков', 'пятьдесят': 'пятидесят', 'шестьдесят': 'шестидесят',
    'семьдесят': 'семидесят', 'восемьдесят': 'восьмидесят', 'девяносто': 'девяност',
    'сто': 'сот', 'двести': 'двухсот', 'триста': 'трёхсот', 'четыреста': 'четырёхсот',
    'пятьсот': 'пятисот', 'шестьсот': 'шестисот', 'семьсот': 'семисот',
    'восемьсот': 'восьмисот', 'девятьсот': 'девятисот',
  };
  static const _ordStressed = {'втор', 'шест', 'седьм', 'восьм', 'сороков'};

  /// [grammarCase]: nom (шестой), gen (шестого), prep (шестом).
  static String spellOrdinal(int n, String grammarCase) {
    if (n <= 0) return spellInt(n);
    String? stem;
    var words = <String>[];
    if (n % 1000 == 0) {
      stem = const {1000: 'тысячн', 2000: 'двухтысячн'}[n];
      if (stem == null) return spellInt(n);
    } else {
      words = spellInt(n).split(' ');
      stem = _ordStem[words.last];
      if (stem == null) return spellInt(n);
      words = words.sublist(0, words.length - 1);
    }
    final String word;
    if (stem == 'трет') {
      word = const {'nom': 'третий', 'gen': 'третьего', 'prep': 'третьем'}[grammarCase]!;
    } else {
      final end = grammarCase == 'nom'
          ? (_ordStressed.contains(stem) ? 'ой' : 'ый')
          : grammarCase == 'gen'
              ? 'ого'
              : 'ом';
      word = stem + end;
    }
    return [...words, word].join(' ');
  }

  static const _monthList = [
    'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
    'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
  ];
  static final _yearRe = RegExp(
    r'(?<!\d)(?<pre>(?<![А-Яа-яЁё])в\s+)?(?<y>\d{4})\s*(?<w>году|года|год|г\.?)(?![а-яё])',
    caseSensitive: false,
  );
  static final _dateRe = RegExp(
    '(?<!\\d)(\\d{1,2})\\s+(${_monthList.join('|')})',
    caseSensitive: false,
  );
  static final _dmyRe = RegExp(r'(?<![\d.])(\d{1,2})\.(\d{1,2})\.(\d{4})(?![\d.]\d)');
  static final _timeRe = RegExp(r'(?<![\d:])([01]?\d|2[0-3]):([0-5]\d)(?![\d:])');
  static final _rangeRe = RegExp(r'(\d)\s*[-–]\s*(?=\d)');
  static final _thousandsRe = RegExp('(\\d)[ \u00a0\u202f\u2009](?=\\d{3}(?!\\d))');
  static final _perRe = RegExp(r'(?<=[а-яёa-z.])\s*/\s*(?=\d)', caseSensitive: false);

  static final _loneUnits = <RegExp, String>{
    RegExp(r'(?<![а-яёa-z])км/ч(?![а-яёa-z])', caseSensitive: false): 'километров в час',
    RegExp(r'(?<![а-яёa-z])км(?![а-яёa-z])', caseSensitive: false): 'километров',
    RegExp(r'(?<![а-яёa-z])л\.\s?с\.?', caseSensitive: false): 'лошадиных сил',
    RegExp(r'(?<![а-яёa-z])руб\.?(?![а-яё])', caseSensitive: false): 'рублей',
    RegExp('₽'): 'рублей',
    RegExp(r'(?<![а-яёa-z])тыс\.(?![а-яё])', caseSensitive: false): 'тысяч',
    RegExp('%'): 'процентов',
  };

  static String say(String text) {
    var t = text;
    // Коды ошибок читаем по цифрам: P0301 — не «триста один».
    t = t.replaceAllMapped(
      RegExp(r'([PCBU])(\d{4})', caseSensitive: false),
      (m) => '${m.group(1)} ${m.group(2)!.split('').join(' ')}',
    );
    var prev = '';
    while (prev != t) {
      prev = t;
      t = t.replaceAllMapped(_thousandsRe, (m) => m.group(1)!);
    }
    t = t.replaceAllMapped(_perRe, (_) => ' на ');
    t = t.replaceAllMapped(_dmyRe, (m) {
      final d = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final y = int.parse(m.group(3)!);
      if (d < 1 || d > 31 || mo < 1 || mo > 12) return m.group(0)!;
      return '${spellOrdinal(d, 'gen')} ${_monthList[mo - 1]} ${spellOrdinal(y, 'gen')} года';
    });
    t = t.replaceAllMapped(_yearRe, (match) {
      final m = match as RegExpMatch;
      final y = int.parse(m.namedGroup('y')!);
      var w = m.namedGroup('w')!.toLowerCase();
      final pre = m.namedGroup('pre') ?? '';
      if (w != 'год' && w != 'году' && w != 'года') {
        w = pre.isNotEmpty ? 'году' : 'года';
      }
      final c = w == 'году' ? 'prep' : (w == 'года' ? 'gen' : 'nom');
      return '$pre${spellOrdinal(y, c)} $w';
    });
    t = t.replaceAllMapped(
      _dateRe,
      (m) => '${spellOrdinal(int.parse(m.group(1)!), 'gen')} ${m.group(2)}',
    );
    t = t.replaceAllMapped(_timeRe, (m) {
      final h = spellInt(int.parse(m.group(1)!));
      final mm = m.group(2)!;
      if (mm == '00') return '$h ноль ноль';
      if (mm.startsWith('0')) return '$h ноль ${spellInt(int.parse(mm))}';
      return '$h ${spellInt(int.parse(mm))}';
    });
    t = t.replaceAllMapped(_rangeRe, (m) => '${m.group(1)}, ');
    final source = t;
    t = t.replaceAllMapped(_number, (m) => _numberRepl(m as RegExpMatch, source));
    _loneUnits.forEach((rx, word) {
      t = t.replaceAll(rx, word);
    });
    return t;
  }
}

class _Unit {
  _Unit(this.pattern, this.forms, this.genitive, {this.feminine = false})
      : full = RegExp('^(?:$pattern)\$', caseSensitive: false);

  final String pattern;
  final List<String> forms;
  final String genitive;
  final bool feminine;
  final RegExp full;

  String form(int n) => SpeechNumbers.plural(n, forms[0], forms[1], forms[2]);
}
