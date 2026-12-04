/// Heuristic title → service component id (Android serviceComponentIds subset).
class ServiceComponentMap {
  ServiceComponentMap._();

  static const ids = <String>[
    'oil',
    'water_pump',
    'brakes_front',
    'brakes_rear',
    'brake_fluid',
    'tires',
    'air_filter',
    'cabin_filter',
    'fuel_filter',
    'spark_plugs',
    'atf',
    'coolant',
    'battery',
    'wipers',
  ];

  /// Первое совпадение по ключевым словам в title/note.
  static String? guessId(String title, {String note = ''}) {
    final t = '$title $note'.toLowerCase().replaceAll('ё', 'е');
    if (t.trim().isEmpty) return null;

    final rules = <String, List<String>>{
      'oil': ['масл двиг', 'масло двиг', 'замена масла', 'моторн масл', 'масл.'],
      'brakes_front': ['колодк перед', 'передн колод'],
      'brakes_rear': ['колодк зад', 'задн колод'],
      'brake_fluid': ['тормозн жидк', 'dot4', 'dot 4'],
      'spark_plugs': ['свеч', 'зажиган'],
      'air_filter': ['воздушн фильтр', 'фильтр воздуш'],
      'cabin_filter': ['салонн фильтр', 'фильтр салон'],
      'fuel_filter': ['топливн фильтр', 'фильтр топлив'],
      'tires': ['шин', 'резин', 'колёс', 'колес'],
      'coolant': ['антифриз', 'охлаждающ', 'ож '],
      'atf': ['масл кпп', 'atf', 'акпп', 'вариатор'],
      'battery': ['акб', 'аккумулятор'],
      'wipers': ['щетк', 'дворник'],
      'water_pump': ['помп'],
    };

    // Более специфичные сначала.
    for (final id in [
      'brakes_front',
      'brakes_rear',
      'brake_fluid',
      'cabin_filter',
      'air_filter',
      'fuel_filter',
      'spark_plugs',
      'water_pump',
      'coolant',
      'atf',
      'battery',
      'wipers',
      'tires',
      'oil',
    ]) {
      final keys = rules[id] ?? const [];
      for (final k in keys) {
        if (t.contains(k)) return id;
      }
    }
    // Общие колодки без стороны → передние.
    if (t.contains('колодк')) return 'brakes_front';
    if (t.contains('масл') && !t.contains('кпп')) return 'oil';
    return null;
  }

  static String todayLabel([DateTime? now]) {
    final n = now ?? DateTime.now();
    return '${n.day.toString().padLeft(2, '0')}.'
        '${n.month.toString().padLeft(2, '0')}.${n.year}';
  }
}
