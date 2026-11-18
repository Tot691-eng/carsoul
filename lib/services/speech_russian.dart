import 'speech_numbers.dart';

/// Текст для озвучки: числа словами и марки латиницей по-русски.
class SpeechRussian {
  SpeechRussian._();

  static const _brands = <String, String>{
    'toyota': 'тойота',
    'camry': 'камри',
    'corolla': 'королла',
    'rav4': 'рав четыре',
    'rav-4': 'рав четыре',
    'land cruiser': 'ленд крузер',
    'prado': 'прадо',
    'highlander': 'хайлендер',
    'yaris': 'ярис',
    'prius': 'приус',
    'volkswagen': 'фольксваген',
    'passat': 'пассат',
    'polo': 'поло',
    'golf': 'гольф',
    'tiguan': 'тигуан',
    'touareg': 'туарег',
    'bmw': 'бэ эм вэ',
    'mercedes-benz': 'мерседес бенц',
    'mercedes': 'мерседес',
    'audi': 'ауди',
    'honda': 'хонда',
    'civic': 'сивик',
    'accord': 'аккорд',
    'cr-v': 'цэ эр ви',
    'hyundai': 'хёндай',
    'solaris': 'солярис',
    'creta': 'крета',
    'tucson': 'туссан',
    'santa fe': 'санта фе',
    'kia': 'киа',
    'rio': 'рио',
    'sportage': 'спортейдж',
    'cerato': 'церато',
    'optima': 'оптима',
    'sorento': 'соренто',
    'nissan': 'ниссан',
    'qashqai': 'кашкай',
    'x-trail': 'икс трейл',
    'patrol': 'патрол',
    'mazda': 'мазда',
    'cx-5': 'цэ икс пять',
    'cx-9': 'цэ икс девять',
    'ford': 'форд',
    'focus': 'фокус',
    'mondeo': 'мондео',
    'chevrolet': 'шевроле',
    'skoda': 'шкода',
    'octavia': 'октавия',
    'rapid': 'рапид',
    'kodiaq': 'кодиак',
    'superb': 'суперб',
    'renault': 'рено',
    'duster': 'дастер',
    'logan': 'логан',
    'kaptur': 'каптур',
    'arkana': 'аркана',
    'peugeot': 'пежо',
    'citroen': 'ситроен',
    'mitsubishi': 'митсубиси',
    'outlander': 'аутлендер',
    'pajero': 'паджиро',
    'lancer': 'лансер',
    'subaru': 'субару',
    'forester': 'форестер',
    'outback': 'аутбек',
    'lexus': 'лексус',
    'volvo': 'вольво',
    'land rover': 'ленд ровер',
    'range rover': 'рейндж ровер',
    'jeep': 'джип',
    'wrangler': 'рэнглер',
    'porsche': 'порше',
    'tesla': 'тесла',
    'suzuki': 'сузуки',
    'vitara': 'витара',
    'infiniti': 'инфинити',
    'genesis': 'генезис',
    'ssangyong': 'ссангйонг',
    'opel': 'опель',
    'astra': 'астра',
    'lada': 'лада',
    'vesta': 'веста',
    'granta': 'гранта',
    'niva': 'нива',
    'uaz': 'уаз',
    'patriot': 'патриот',
    'haval': 'хавал',
    'chery': 'чери',
    'tiggo': 'тигго',
    'geely': 'джили',
    'coolray': 'кулрей',
    'exeed': 'эксид',
    'omoda': 'омода',
    'changan': 'чанган',
    'tank': 'танк',
    'mini': 'мини',
    'fiat': 'фиат',
    'seat': 'сеат',
    'cupra': 'купра',
  };

  static const _abbr = <String, String>{
    'акб': 'аккумулятор',
    'осаго': 'о са го',
    'каско': 'каско',
    'гибдд': 'ги бэ дэ дэ',
    'стс': 'эс тэ эс',
    'птс': 'пэ тэ эс',
    'двс': 'двигатель',
    'эбу': 'блок управления',
    'кпп': 'коробка передач',
    'акпп': 'автоматическая коробка',
    'мкпп': 'механическая коробка',
    'грм': 'газораспределительный механизм',
    'гур': 'гидроусилитель',
    'эур': 'электроусилитель',
    'дтп': 'авария',
    'гбо': 'газобаллонное оборудование',
    'шрус': 'шрус',
    'ндс': 'эн дэ эс',
    'vin': 'вин',
    'abs': 'а бэ эс',
    'esp': 'е эс пэ',
    'ebd': 'е бэ дэ',
    'asr': 'а эс эр',
    'gps': 'джи пи эс',
    'glonass': 'глонасс',
    'obd': 'о бэ дэ',
    'usb': 'ю эс бэ',
    'led': 'светодиод',
    'cvt': 'вариатор',
    'dsg': 'дэ эс гэ',
    'awd': 'полный привод',
    '4wd': 'полный привод',
  };

  static const _yo = <String, String>{
    'еще': 'ещё',
    'ее': 'её',
    'мое': 'моё',
    'твое': 'твоё',
    'свое': 'своё',
    'колеса': 'колёса',
    'колесах': 'колёсах',
    'идет': 'идёт',
    'берет': 'берёт',
    'дает': 'даёт',
    'ждет': 'ждёт',
    'учет': 'учёт',
    'учета': 'учёта',
    'теплый': 'тёплый',
    'теплая': 'тёплая',
    'легкий': 'лёгкий',
    'черный': 'чёрный',
    'жесткий': 'жёсткий',
    'серьезно': 'серьёзно',
    'придется': 'придётся',
    'объем': 'объём',
    'подъем': 'подъём',
    'разъем': 'разъём',
    'трех': 'трёх',
    'четырех': 'четырёх',
    'счет': 'счёт',
    'расчет': 'расчёт',
    'надежный': 'надёжный',
  };

  // \b в Dart видит буквами только латиницу, для кириллицы нужны явные границы.
  static const _l = r'0-9A-Za-zА-Яа-яЁё';

  static String prepare(String text) {
    var t = text
        .replaceAll('ë', 'e')
        .replaceAll('Ë', 'E')
        .replaceAll('é', 'e')
        .replaceAll('É', 'E')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('ü', 'u')
        .replaceAll('ö', 'o')
        .replaceAll('ä', 'a')
        .replaceAll('ï', 'i');
    t = _restoreYo(_expandAbbr(t));
    t = t.replaceAllMapped(
      RegExp(r'(\d+(?:[.,]\d+)?)(?:\s?[Vv]|[Вв])(?![A-Za-zА-Яа-яЁё])'),
      (m) => '${m.group(1)} вольт',
    );
    t = _applyBrands(t);
    final kept = <String>[];
    const marks = 'abcdefghijklmnopqrstuvwxyz';
    t = t.replaceAllMapped(
      RegExp(r'(?<![A-Za-z0-9])([A-HJ-NPR-Za-hj-npr-z0-9]{17})(?![A-Za-z0-9])'),
      (m) {
        final token = m.group(1)!;
        if (!RegExp(r'[A-Za-z]').hasMatch(token) ||
            !RegExp(r'\d').hasMatch(token) ||
            kept.length >= marks.length) {
          return token;
        }
        kept.add(token);
        return ' vinhold${marks[kept.length - 1]} ';
      },
    );
    t = SpeechNumbers.say(t);
    t = t.replaceAllMapped(RegExp(r'\d+'), (m) {
      final n = int.tryParse(m.group(0)!);
      if (n == null) return m.group(0)!;
      return spellInt(n);
    });
    for (var i = 0; i < kept.length; i++) {
      t = t.replaceAll('vinhold${marks[i]}', kept[i]);
    }
    t = t.replaceAllMapped(RegExp(r'\b[A-Za-z][A-Za-z0-9\-]{1,24}\b'), (m) {
      final w = m.group(0)!;
      if (RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(w.toUpperCase())) return w;
      return _transliterate(w);
    });
    return t.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String spellInt(int n) => SpeechNumbers.spellInt(n);

  static String _expandAbbr(String text) {
    return text.replaceAllMapped(RegExp('(?<![$_l])[$_l]{2,8}(?![$_l])'), (m) {
      final token = m.group(0)!;
      final key = token.toLowerCase().replaceAll('ё', 'е');
      final known = _abbr[key];
      if (known != null) return known;
      if (key == 'то' && token == 'ТО') return 'тэ о';
      if (token == 'ОК' || token == 'OK') return 'окей';
      if (RegExp(r'^[А-ЯЁ]{2,6}$').hasMatch(token)) {
        final vowels = token.split('').where('АЕЁИОУЫЭЮЯ'.contains).length;
        if (token.length >= 4 && vowels >= 2) return token.toLowerCase();
        return token.split('').map(_cyrLetter).join(' ');
      }
      if (RegExp(r'^[A-Z]{2,5}$').hasMatch(token)) {
        return token.split('').map(_latLetter).join(' ');
      }
      return token;
    });
  }

  static String _cyrLetter(String ch) {
    const names = {
      'А': 'а', 'Б': 'бэ', 'В': 'вэ', 'Г': 'гэ', 'Д': 'дэ', 'Е': 'е', 'Ё': 'ё',
      'Ж': 'жэ', 'З': 'зэ', 'И': 'и', 'Й': 'и краткое', 'К': 'ка', 'Л': 'эль',
      'М': 'эм', 'Н': 'эн', 'О': 'о', 'П': 'пэ', 'Р': 'эр', 'С': 'эс', 'Т': 'тэ',
      'У': 'у', 'Ф': 'эф', 'Х': 'ха', 'Ц': 'цэ', 'Ч': 'че', 'Ш': 'ша', 'Щ': 'ща',
      'Ы': 'ы', 'Э': 'э', 'Ю': 'ю', 'Я': 'я',
    };
    return names[ch] ?? ch;
  }

  static String _latLetter(String ch) {
    const names = {
      'A': 'эй', 'B': 'би', 'C': 'си', 'D': 'ди', 'E': 'и', 'F': 'эф', 'G': 'джи',
      'H': 'эйч', 'I': 'ай', 'J': 'джей', 'K': 'кей', 'L': 'эль', 'M': 'эм',
      'N': 'эн', 'O': 'о', 'P': 'пи', 'Q': 'кью', 'R': 'ар', 'S': 'эс', 'T': 'ти',
      'U': 'ю', 'V': 'ви', 'W': 'дабл ю', 'X': 'икс', 'Y': 'уай', 'Z': 'зед',
    };
    return names[ch] ?? ch;
  }

  static String _restoreYo(String text) {
    return text.replaceAllMapped(RegExp('(?<![$_l])[А-Яа-яЁё]{2,}(?![$_l])'), (m) {
      final word = m.group(0)!;
      final yo = _yo[word.toLowerCase().replaceAll('ё', 'е')];
      if (yo == null) return word;
      if (word.startsWith(RegExp(r'[А-ЯЁ]'))) {
        return yo[0].toUpperCase() + yo.substring(1);
      }
      return yo;
    });
  }

  static String _applyBrands(String text) {
    final keys = _brands.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    var t = text;
    for (final key in keys) {
      final pattern = key
          .replaceAll('-', r'[\s\-]?')
          .replaceAll(' ', r'\s+');
      t = t.replaceAll(
        RegExp('\\b$pattern\\b', caseSensitive: false),
        _brands[key]!,
      );
    }
    return t;
  }

  static String _transliterate(String word) {
    final s = word.toLowerCase();
    const digraphs = <String, String>{
      'sch': 'щ',
      'sh': 'ш',
      'ch': 'ч',
      'th': 'т',
      'ph': 'ф',
      'ck': 'к',
      'ya': 'я',
      'ye': 'е',
      'yo': 'ё',
      'yu': 'ю',
      'zh': 'ж',
      'kh': 'х',
      'ts': 'ц',
      'oo': 'у',
      'ee': 'и',
    };
    const letters = <String, String>{
      'a': 'а', 'b': 'б', 'c': 'к', 'd': 'д', 'e': 'е', 'f': 'ф',
      'g': 'г', 'h': 'х', 'i': 'и', 'j': 'й', 'k': 'к', 'l': 'л',
      'm': 'м', 'n': 'н', 'o': 'о', 'p': 'п', 'q': 'к', 'r': 'р',
      's': 'с', 't': 'т', 'u': 'у', 'v': 'в', 'w': 'в', 'x': 'кс',
      'y': 'и', 'z': 'з',
    };
    final out = StringBuffer();
    var i = 0;
    while (i < s.length) {
      final ch = s[i];
      if (ch == '-' || ch == ' ') {
        out.write(' ');
        i++;
        continue;
      }
      if (RegExp(r'\d').hasMatch(ch)) {
        out.write(' ${spellInt(int.parse(ch))} ');
        i++;
        continue;
      }
      var hit = false;
      for (final d in digraphs.keys) {
        if (s.startsWith(d, i)) {
          out.write(digraphs[d]);
          i += d.length;
          hit = true;
          break;
        }
      }
      if (hit) continue;
      out.write(letters[ch] ?? '');
      i++;
    }
    return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
