import 'dart:math' as math;

/// Поправка имён исполнителей после русской STT.
///
/// Google/Android ru_RU часто пишет английские имена кириллицей или
/// подменяет на похожие русские слова. Сверяем алиасы и нечёткий каталог.
class MusicArtistCorrector {
  MusicArtistCorrector._();

  /// Каноническое имя для поиска (латиница, как в Я.Музыке / VK).
  static String? correct(String raw) {
    final prepared = _prepare(raw);
    if (prepared.isEmpty || prepared.length < 2) return null;

    final alias = _aliases[prepared];
    if (alias != null) return alias;

    // Префиксные алиасы: «металлику», «лакримозы».
    for (final e in _aliases.entries) {
      if (prepared.startsWith(e.key) &&
          (prepared.length - e.key.length) <= 2 &&
          e.key.length >= 5) {
        return e.value;
      }
    }

    final stem = _stemRu(prepared);
    final aliasStem = _aliases[stem];
    if (aliasStem != null) return aliasStem;

    final latin = _toLatin(stem);
    if (latin.length >= 3) {
      final byLatin = _aliases[latin];
      if (byLatin != null) return byLatin;
    }

    // Нечёткий поиск по каталогу (кириллица и латиница).
    var bestName = '';
    var bestScore = 0.0;
    for (final name in _catalog) {
      final score = math.max(
        _similarity(stem, _prepare(name)),
        _similarity(latin, _prepare(name)),
      );
      // Также сравниваем с транслитом каталога → кириллица не нужна.
      if (score > bestScore) {
        bestScore = score;
        bestName = name;
      }
    }
    if (bestScore >= 0.78 && bestName.isNotEmpty) return bestName;

    // Уже латиница из каталога как есть.
    if (RegExp(r'^[a-z0-9 .&+\-]+$').hasMatch(prepared)) {
      for (final name in _catalog) {
        if (_prepare(name) == prepared) return name;
      }
    }
    return null;
  }

  /// STT совсем «поплыл»: не запускаем чужой поиск, лучше переспросить.
  static bool needsEnglishRepeat(String raw) {
    final n = _prepare(raw);
    if (n.isEmpty) return true;
    if (correct(n) != null) return false;
    // Уже латиница — отдаём в поиск как есть.
    if (RegExp(r'[a-z]').hasMatch(n)) return false;
    // Русские группы из каталога/алиасов уже покрыты correct().
    const garbage = {
      'я не ты',
      'янету',
      'не ты',
      'она',
      'они',
      'это',
      'вот так',
      'ну вот',
      'что то',
      'что-то',
    };
    if (garbage.contains(n)) return true;
    // Короткая кириллица без совпадения с каталогом — часто ошибка STT.
    final letters = n.replaceAll(RegExp(r'[^а-я]'), '');
    if (letters.length >= 4 && letters.length <= 12 && !_looksCyrillicBand(n)) {
      // Нет ни одного близкого совпадения — переспросить.
      final latin = _toLatin(_stemRu(n));
      var best = 0.0;
      for (final name in _catalog) {
        best = math.max(best, _similarity(latin, _prepare(name)));
      }
      if (best < 0.55) return true;
    }
    return false;
  }

  static bool _looksCyrillicBand(String n) {
    return n.contains('кино') ||
        n.contains('звери') ||
        n.contains('сплин') ||
        n.contains('шут') ||
        n.contains('ддт') ||
        n.contains('би-2') ||
        n.contains('би 2');
  }

  /// Правит поля запроса; если не узнали — возвращает исходный.
  static MusicArtistCorrection applyToQuery({
    required String query,
    String? artist,
    String? track,
  }) {
    final qFix = correct(query);
    final aFix = artist == null || artist.isEmpty ? null : correct(artist);
    final tFix = track == null || track.isEmpty ? null : correct(track);

    // Трек часто не в каталоге артистов — не ломаем.
    final nextArtist = aFix ?? (qFix != null && artist != null ? qFix : artist);
    final nextQuery = qFix ??
        (aFix != null && track == null
            ? aFix
            : (aFix != null && tFix == null
                ? '$aFix ${track ?? ''}'.trim()
                : query));
    final changed = (qFix != null && qFix.toLowerCase() != query.toLowerCase()) ||
        (aFix != null &&
            artist != null &&
            aFix.toLowerCase() != artist.toLowerCase());
    return MusicArtistCorrection(
      query: nextQuery.trim().isEmpty ? query : nextQuery.trim(),
      artist: nextArtist,
      track: track,
      changed: changed,
      canonical: qFix ?? aFix,
    );
  }

  static String _prepare(String raw) {
    var t = raw
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[«»"“”„]'), ' ')
        .replaceAll(RegExp(r'[.,!?;:…]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Частые STT-связки перед именем.
    t = t.replaceFirst(
      RegExp(r'^(группы|группу|исполнителя|артиста|песн[юи]|трек)\s+'),
      '',
    );
    return t;
  }

  static String _stemRu(String s) {
    if (s.length < 5) return s;
    // Падежи иностранных имён в русской речи: Металлику / Металлики.
    final stemmed = s.replaceFirst(
      RegExp(r'(ами|ями|ов|ев|ой|ей|ом|ем|ую|юю|ая|яя|ые|ие|у|ю|а|я|е|и|ы)$'),
      '',
    );
    return stemmed.length >= 4 ? stemmed : s;
  }

  /// Грубая транслитерация для сверки «металлика» ↔ metallica.
  static String _toLatin(String cyr) {
    const map = <String, String>{
      'а': 'a',
      'б': 'b',
      'в': 'v',
      'г': 'g',
      'д': 'd',
      'е': 'e',
      'ж': 'zh',
      'з': 'z',
      'и': 'i',
      'й': 'y',
      'к': 'k',
      'л': 'l',
      'м': 'm',
      'н': 'n',
      'о': 'o',
      'п': 'p',
      'р': 'r',
      'с': 's',
      'т': 't',
      'у': 'u',
      'ф': 'f',
      'х': 'h',
      'ц': 'ts',
      'ч': 'ch',
      'ш': 'sh',
      'щ': 'sch',
      'ъ': '',
      'ы': 'y',
      'ь': '',
      'э': 'e',
      'ю': 'yu',
      'я': 'ya',
    };
    final buf = StringBuffer();
    for (final r in cyr.runes) {
      final ch = String.fromCharCode(r);
      buf.write(map[ch] ?? ch);
    }
    return buf.toString().replaceAll(' ', '');
  }

  static double _similarity(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0;
    if (a == b) return 1;
    final na = a.replaceAll(' ', '');
    final nb = b.replaceAll(' ', '');
    if (na == nb) return 1;
    if (na.contains(nb) || nb.contains(na)) {
      final shorter = math.min(na.length, nb.length);
      final longer = math.max(na.length, nb.length);
      return 0.82 + 0.18 * (shorter / longer);
    }
    final dist = _lev(na, nb);
    final maxLen = math.max(na.length, nb.length);
    return 1.0 - dist / maxLen;
  }

  static int _lev(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;
    final m = s.length;
    final n = t.length;
    var prev = List<int>.generate(n + 1, (j) => j);
    var curr = List<int>.filled(n + 1, 0);
    for (var i = 1; i <= m; i++) {
      curr[0] = i;
      for (var j = 1; j <= n; j++) {
        final cost = s.codeUnitAt(i - 1) == t.codeUnitAt(j - 1) ? 0 : 1;
        curr[j] = math.min(
          math.min(curr[j - 1] + 1, prev[j] + 1),
          prev[j - 1] + cost,
        );
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[n];
  }

  /// Фонетические / частые STT-формы → канон.
  static const Map<String, String> _aliases = {
    // Metallica
    'metallica': 'Metallica',
    'металлика': 'Metallica',
    'металика': 'Metallica',
    'металлик': 'Metallica',
    'металик': 'Metallica',
    'металлику': 'Metallica',
    'металлики': 'Metallica',
    // Lacrimosa
    'lacrimosa': 'Lacrimosa',
    'лакримоза': 'Lacrimosa',
    'локримоза': 'Lacrimosa',
    'лакримозу': 'Lacrimosa',
    'лакримозы': 'Lacrimosa',
    'лакримос': 'Lacrimosa',
    'локримос': 'Lacrimosa',
    // Diary of Dreams
    'diary of dreams': 'Diary of Dreams',
    'diary of dream': 'Diary of Dreams',
    'дайри оф дримс': 'Diary of Dreams',
    'дайри оф дрим': 'Diary of Dreams',
    'дайре оф дримс': 'Diary of Dreams',
    'диари оф дримс': 'Diary of Dreams',
    'диэри оф дримс': 'Diary of Dreams',
    // Frequent English/rock
    'rammstein': 'Rammstein',
    'рамштайн': 'Rammstein',
    'рамштейн': 'Rammstein',
    'linkin park': 'Linkin Park',
    'линкин парк': 'Linkin Park',
    'линкинпарк': 'Linkin Park',
    'nirvana': 'Nirvana',
    'нирвана': 'Nirvana',
    'queen': 'Queen',
    'квин': 'Queen',
    'куин': 'Queen',
    'the beatles': 'The Beatles',
    'битлз': 'The Beatles',
    'битлес': 'The Beatles',
    'ac/dc': 'AC/DC',
    'acdc': 'AC/DC',
    'эйсидиси': 'AC/DC',
    'эй си ди си': 'AC/DC',
    'pink floyd': 'Pink Floyd',
    'пинк флойд': 'Pink Floyd',
    'deep purple': 'Deep Purple',
    'дип перпл': 'Deep Purple',
    'led zeppelin': 'Led Zeppelin',
    'лед зеппелин': 'Led Zeppelin',
    'лед зепелин': 'Led Zeppelin',
    'iron maiden': 'Iron Maiden',
    'айрон мейден': 'Iron Maiden',
    'айрон мэйден': 'Iron Maiden',
    'black sabbath': 'Black Sabbath',
    'блэк саббат': 'Black Sabbath',
    'блэк сэббат': 'Black Sabbath',
    'slayer': 'Slayer',
    'слейер': 'Slayer',
    'слейр': 'Slayer',
    'megadeth': 'Megadeth',
    'мегадет': 'Megadeth',
    'мегадэт': 'Megadeth',
    'nightwish': 'Nightwish',
    'найтвиш': 'Nightwish',
    'найтиш': 'Nightwish',
    'epica': 'Epica',
    'эпика': 'Epica',
    'within temptation': 'Within Temptation',
    'визин темптейшн': 'Within Temptation',
    'витин темптейшн': 'Within Temptation',
    'the cure': 'The Cure',
    'кьюр': 'The Cure',
    'depeche mode': 'Depeche Mode',
    'депеш мод': 'Depeche Mode',
    'депешмод': 'Depeche Mode',
    'radiohead': 'Radiohead',
    'радиохед': 'Radiohead',
    'muse': 'Muse',
    'мьюз': 'Muse',
    'coldplay': 'Coldplay',
    'колдплей': 'Coldplay',
    'imagine dragons': 'Imagine Dragons',
    'имеджин драгнс': 'Imagine Dragons',
    'имеджин драгонс': 'Imagine Dragons',
    'twenty one pilots': 'Twenty One Pilots',
    'твенти ван пайлотс': 'Twenty One Pilots',
    'the weeknd': 'The Weeknd',
    'уикенд': 'The Weeknd',
    'weeknd': 'The Weeknd',
    'billie eilish': 'Billie Eilish',
    'билли айлиш': 'Billie Eilish',
    'taylor swift': 'Taylor Swift',
    'тейлор свифт': 'Taylor Swift',
    'ariana grande': 'Ariana Grande',
    'ариана гранде': 'Ariana Grande',
    'drake': 'Drake',
    'дрейк': 'Drake',
    'eminem': 'Eminem',
    'эминем': 'Eminem',
    'киш': 'Король и Шут',
    'король и шут': 'Король и Шут',
    'кино': 'Кино',
    'ддт': 'ДДТ',
    'би 2': 'Би-2',
    'би-2': 'Би-2',
    'звери': 'Звери',
    'сплин': 'Сплин',
    'noize mc': 'Noize MC',
    'нойз мс': 'Noize MC',
    'нойз mc': 'Noize MC',
    'oxxxymiron': 'Oxxxymiron',
    'оксимирон': 'Oxxxymiron',
    'окси': 'Oxxxymiron',
  };

  static const List<String> _catalog = [
    'Metallica',
    'Lacrimosa',
    'Diary of Dreams',
    'Rammstein',
    'Linkin Park',
    'Nirvana',
    'Queen',
    'The Beatles',
    'AC/DC',
    'Pink Floyd',
    'Deep Purple',
    'Led Zeppelin',
    'Iron Maiden',
    'Black Sabbath',
    'Slayer',
    'Megadeth',
    'Nightwish',
    'Epica',
    'Within Temptation',
    'The Cure',
    'Depeche Mode',
    'Radiohead',
    'Muse',
    'Coldplay',
    'Imagine Dragons',
    'Twenty One Pilots',
    'The Weeknd',
    'Billie Eilish',
    'Taylor Swift',
    'Ariana Grande',
    'Drake',
    'Eminem',
    'Scorpions',
    'Bon Jovi',
    'Guns N Roses',
    'System of a Down',
    'Slipknot',
    'Korn',
    'Tool',
    'Opeth',
    'Anathema',
    'Paradise Lost',
    'Type O Negative',
    'HIM',
    'The 69 Eyes',
    'London After Midnight',
    'Clan of Xymox',
    'Fields of the Nephilim',
    'Sisters of Mercy',
    'Bauhaus',
    'Joy Division',
    'New Order',
    'Kraftwerk',
    'Daft Punk',
    'Dead Can Dance',
    'Therion',
    'Tristania',
    'Theatre of Tragedy',
    'Leaves Eyes',
    'After Forever',
    'Delain',
    'Kamelot',
    'Blind Guardian',
    'Helloween',
    'Gamma Ray',
    'Accept',
    'Judas Priest',
    'Ozzy Osbourne',
    'Blackmore Night',
    'Король и Шут',
    'Кино',
    'ДДТ',
    'Би-2',
    'Звери',
    'Сплин',
    'Noize MC',
    'Oxxxymiron',
  ];
}

class MusicArtistCorrection {
  const MusicArtistCorrection({
    required this.query,
    required this.changed,
    this.artist,
    this.track,
    this.canonical,
  });

  final String query;
  final String? artist;
  final String? track;
  final bool changed;
  final String? canonical;
}
