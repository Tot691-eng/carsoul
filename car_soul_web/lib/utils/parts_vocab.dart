/// Узкий словарь синонимов (slim Android PartsVocab) для чата и подбора.
class PartsVocab {
  PartsVocab._();

  static String _norm(String s) =>
      s.toLowerCase().replaceAll('ё', 'е').trim();

  static const Map<String, (String title, List<String> aliases)> items = {
    'brakes_front': (
      'Колодки передние',
      ['колодки перед', 'передние колодки', 'передн тормозн колод'],
    ),
    'brakes_rear': (
      'Колодки задние',
      ['колодки зад', 'задние колодки'],
    ),
    'brakes': (
      'Тормозные колодки',
      ['колодки', 'колодк', 'тормозные колодки', 'brake pads'],
    ),
    'oil': (
      'Масло двигателя',
      ['масло', 'масл', 'моторное масло', 'масло двс'],
    ),
    'oil_filter': (
      'Масляный фильтр',
      ['масляный фильтр', 'фильтр масла'],
    ),
    'air_filter': (
      'Воздушный фильтр',
      ['воздушный фильтр', 'воздушн фильтр'],
    ),
    'cabin_filter': (
      'Салонный фильтр',
      ['салонный фильтр', 'салонн фильтр'],
    ),
    'fuel_filter': (
      'Топливный фильтр',
      ['топливный фильтр', 'топливн фильтр'],
    ),
    'spark_plugs': (
      'Свечи зажигания',
      ['свечи', 'свеча', 'свечу', 'spark plug'],
    ),
    'tires': ('Шины', ['шины', 'шин', 'резина', 'покрыш']),
    'wipers': ('Дворники', ['дворник', 'щетк', 'щётк', 'стеклоочист']),
    'battery': ('Аккумулятор', ['акб', 'аккумулятор', 'battery']),
    'atf': (
      'Масло КПП',
      ['акпп', 'atf', 'вариатор', 'масло кпп', 'масло коробки'],
    ),
    'coolant': (
      'Охлаждающая жидкость',
      ['антифриз', 'охлаждающ', 'тосол', 'ож'],
    ),
    'brake_fluid': (
      'Тормозная жидкость',
      ['тормозная жидкость', 'тормозн жидк', 'dot4'],
    ),
    'water_pump': ('Помпа', ['помпа', 'водяной насос']),
  };

  static bool isVehicleControlContext(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
    if (RegExp(
      r'прогр(?:ей|еть|евать|ев|и)|'
      r'заведи|завест|запусти|запуст|'
      r'заглуш|глуш|останов|'
      r'открой|закрой|разблок|заблок|'
      r'удаленн\w*\s+старт|удалённ\w*\s+старт|автозапуск',
    ).hasMatch(t)) {
      return true;
    }
    if (RegExp(
      r'(можешь|можно|сможешь|умеешь).{0,24}'
      r'(прогр|завест|запуст|заглуш|останов|откр|закр)',
    ).hasMatch(t)) {
      return true;
    }
    return false;
  }

  static (String id, String title)? match(String text) {
    if (isVehicleControlContext(text)) return null;
    final t = _norm(text);
    (String, String)? best;
    var bestScore = 0;
    for (final e in items.entries) {
      for (final a in e.value.$2) {
        final al = _norm(a);
        if (al.isEmpty || !t.contains(al)) continue;
        final score = al.length;
        if (score > bestScore) {
          bestScore = score;
          best = (e.key, e.value.$1);
        }
      }
    }
    return best;
  }

  static String canonicalQuery(String text) {
    final m = match(text);
    return m?.$2 ?? text.trim();
  }
}