import '../utils/constants.dart';
import 'parts_vocab.dart';

/// Какие компоненты обслуживания упомянуты в вопросе пользователя.
class ServiceComponentMatcher {
  ServiceComponentMatcher._();

  static String _norm(String s) => s.toLowerCase().replaceAll('ё', 'е');

  /// «ож» — отдельное слово. Иначе «пожалуйста» считается охлаждающей жидкостью.
  /// «шин» — начало слова «шины», но не кусок слова «машина».
  static bool _hasKeyword(String text, String keyword) {
    const whole = {'ож', 'гур', 'эур', 'акб', 'cvt', 'atf', 'грм', 'dot4'};
    if (whole.contains(keyword)) {
      return RegExp(
        '(?:^|[^0-9a-zа-яё])${RegExp.escape(keyword)}(?:\$|[^0-9a-zа-яё])',
      ).hasMatch(text);
    }
    if (keyword == 'шин') {
      return RegExp('(?:^|[^а-яё])шин').hasMatch(text);
    }
    return text.contains(keyword);
  }

  static const Map<String, List<String>> _keywords = {
    'oil_filter': ['маслян фильтр', 'фильтр масла'],
    'oil': ['масло двс', 'моторн масл', 'масло'],
    'brakes_front': ['передн колод', 'колодк перед'],
    'brakes_rear': ['задн колод', 'колодк зад'],
    'brake_discs_front': ['передн диск', 'диск перед'],
    'brake_discs_rear': ['задн диск', 'диск зад', 'задн барабан', 'барабан зад'],
    'brakes': ['тормозн колод', 'колодк'],
    'brake_discs': ['тормозн диск', 'диск тормоз'],
    'brake_fluid': ['тормозн жидк', 'dot4', 'dot 4'],
    'tires': ['шин', 'резин', 'покрыш'],
    'air_filter': ['воздушн фильтр'],
    'cabin_filter': ['салонн фильтр', 'кабин фильтр'],
    'fuel_filter': ['топливн фильтр'],
    'spark_plugs': ['свеч'],
    'atf': ['масло акпп', 'atf', 'вариатор', 'cvt', 'масло коробки', 'коробк передач'],
    'timing_belt': ['ремень грм', 'цепь грм', 'грм', 'ремни цепи', 'ролики грм'],
    'accessory_belt': ['ремень генератора', 'приводной ремень', 'ремень навес'],
    'coolant': ['антифриз', 'охлаждающ', 'тосол', 'ож'],
    'power_steering': ['гур', 'жидкость гур', 'эур'],
    'wipers': ['дворник', 'щетк', 'стеклоочист'],
    'battery': ['акб', 'аккумулятор'],
    'water_pump': ['помпа', 'водяной насос'],
    'alternator': ['генератор'],
    'starter': ['стартер'],
    'shock_absorber': ['амортизатор', 'стойк'],
    'wheel_bearing': ['ступич', 'подшипник ступ'],
    'clutch': ['сцеплен'],
    'radiator': ['радиатор'],
    'thermostat': ['термостат'],
    'oxygen_sensor': ['лямбда', 'датчик кислорода'],
    'gasket': ['прокладк'],
    'suspension_arm': ['рычаг подвеск', 'рычаг'],
  };

  /// Общий обзор по всему сервису («что по сервису», «следующее ТО»).
  static bool isGeneralOverview(String text) {
    final t = _norm(text);
    if (RegExp(
      r'все\s+компонент|по\s+всем|весь\s+сервис|'
      r'что\s+менять|что\s+по\s+сервису|'
      r'следующ(?:ее|ий)\s+то|техобслуж|плановое\s+то|'
      r'интервалы\s+замен|износ\s+все',
    ).hasMatch(t)) {
      return matchComponentIds(text).length <= 1;
    }
    return false;
  }

  static List<String> matchComponentIds(String text) {
    final t = _norm(text);
    final found = <String>[];

    if (t.contains('маслян') && t.contains('фильтр')) {
      found.add('oil_filter');
    } else if (RegExp(r'масл').hasMatch(t) && !t.contains('акпп')) {
      found.add('oil');
    }

    for (final e in _keywords.entries) {
      if (e.key == 'oil' || e.key == 'oil_filter') continue;
      if (e.value.any((k) => _hasKeyword(t, k))) {
        found.add(e.key);
      }
    }

    // Если есть конкретика перед/зад — убираем общие «колодки»/«диски».
    if (found.contains('brakes_front') || found.contains('brakes_rear')) {
      found.remove('brakes');
    }
    if (found.contains('brake_discs_front') || found.contains('brake_discs_rear')) {
      found.remove('brake_discs');
    }

    if (found.isEmpty) {
      final pv = PartsVocab.match(text);
      if (pv != null && AppConstants.serviceComponentIds.contains(pv.$1)) {
        found.add(pv.$1);
      }
    }

    return found.toSet().toList();
  }

  static String componentTitle(String id, Map<String, dynamic> component) {
    final name = component['name']?.toString().trim();
    if (name != null && name.isNotEmpty) return name;
    return displayName(id);
  }

  /// Русское имя компонента по id (без сырых ключей вроде brake_discs_rear).
  static String displayName(String id) => _defaultNames[id] ?? id;

  /// Для фраз «пора менять …» — нижний регистр, где уместно.
  static String displayNameForNotice(String id) {
    if (id == 'oil') return 'масло';
    final n = displayName(id);
    if (n == id) return id;
    return n.toLowerCase();
  }

  static const _defaultNames = <String, String>{
    'oil': 'Масло ДВС',
    'brakes_front': 'Колодки передние',
    'brakes_rear': 'Колодки задние',
    'brake_discs_front': 'Диски передние',
    'brake_discs_rear': 'Диски/барабаны задние',
    'brakes': 'Тормозные колодки',
    'tires': 'Шины',
    'air_filter': 'Воздушный фильтр',
    'cabin_filter': 'Салонный фильтр',
    'fuel_filter': 'Топливный фильтр',
    'spark_plugs': 'Свечи зажигания',
    'atf': 'Масло коробки передач',
    'timing_belt': 'Ремни/цепи и ролики',
    'accessory_belt': 'Ремень навесного оборудования',
    'coolant': 'Охлаждающая жидкость',
    'power_steering': 'Жидкость ГУР',
    'wipers': 'Дворники',
    'battery': 'Аккумулятор',
    'brake_fluid': 'Тормозная жидкость',
    'brake_discs': 'Тормозные диски',
    'oil_filter': 'Масляный фильтр',
    'water_pump': 'Помпа (насос ОЖ)',
    'alternator': 'Генератор',
    'starter': 'Стартер',
    'shock_absorber': 'Амортизаторы',
    'wheel_bearing': 'Ступичный подшипник',
    'clutch': 'Сцепление',
    'radiator': 'Радиатор',
    'thermostat': 'Термостат',
    'oxygen_sensor': 'Датчик кислорода',
    'gasket': 'Прокладки',
    'suspension_arm': 'Рычаги подвески',
  };

  /// Падежи для живой речи. Именительный в базе не подставляется в «по замене».
  static const _forms = <String, Map<String, String>>{
    'oil': {
      'acc': 'моторное масло',
      'gen': 'моторного масла',
    },
    'brakes': {
      'acc': 'тормозные колодки',
      'gen': 'тормозных колодок',
    },
    'brakes_front': {
      'acc': 'передние колодки',
      'gen': 'передних колодок',
    },
    'brakes_rear': {
      'acc': 'задние колодки',
      'gen': 'задних колодок',
    },
    'brake_discs': {
      'acc': 'тормозные диски',
      'gen': 'тормозных дисков',
    },
    'brake_discs_front': {
      'acc': 'передние тормозные диски',
      'gen': 'передних тормозных дисков',
    },
    'brake_discs_rear': {
      'acc': 'задние тормозные диски',
      'gen': 'задних тормозных дисков',
    },
    'brake_fluid': {
      'acc': 'тормозную жидкость',
      'gen': 'тормозной жидкости',
    },
    'spark_plugs': {
      'acc': 'свечи зажигания',
      'gen': 'свечей зажигания',
    },
    'air_filter': {
      'acc': 'воздушный фильтр',
      'gen': 'воздушного фильтра',
    },
    'cabin_filter': {
      'acc': 'салонный фильтр',
      'gen': 'салонного фильтра',
    },
    'fuel_filter': {
      'acc': 'топливный фильтр',
      'gen': 'топливного фильтра',
    },
    'oil_filter': {
      'acc': 'масляный фильтр',
      'gen': 'масляного фильтра',
    },
    'battery': {
      'acc': 'аккумулятор',
      'gen': 'аккумулятора',
    },
    'timing_belt': {
      'acc': 'ремень ГРМ',
      'gen': 'ремня ГРМ',
    },
    'accessory_belt': {
      'acc': 'ремень генератора',
      'gen': 'ремня генератора',
    },
    'coolant': {
      'acc': 'охлаждающую жидкость',
      'gen': 'охлаждающей жидкости',
    },
    'atf': {
      'acc': 'масло коробки передач',
      'gen': 'масла коробки передач',
    },
    'tires': {
      'acc': 'шины',
      'gen': 'шин',
    },
    'wipers': {
      'acc': 'дворники',
      'gen': 'дворников',
    },
    'power_steering': {
      'acc': 'жидкость ГУР',
      'gen': 'жидкости ГУР',
    },
    'water_pump': {
      'acc': 'помпу',
      'gen': 'помпы',
    },
    'alternator': {
      'acc': 'генератор',
      'gen': 'генератора',
    },
    'starter': {
      'acc': 'стартер',
      'gen': 'стартера',
    },
    'shock_absorber': {
      'acc': 'амортизаторы',
      'gen': 'амортизаторов',
    },
    'wheel_bearing': {
      'acc': 'ступичный подшипник',
      'gen': 'ступичного подшипника',
    },
    'clutch': {
      'acc': 'сцепление',
      'gen': 'сцепления',
    },
    'radiator': {
      'acc': 'радиатор',
      'gen': 'радиатора',
    },
    'thermostat': {
      'acc': 'термостат',
      'gen': 'термостата',
    },
    'oxygen_sensor': {
      'acc': 'датчик кислорода',
      'gen': 'датчика кислорода',
    },
    'gasket': {
      'acc': 'прокладки',
      'gen': 'прокладок',
    },
    'suspension_arm': {
      'acc': 'рычаги подвески',
      'gen': 'рычагов подвески',
    },
  };

  /// Винительный: «менять тормозные колодки», «менять тормозную жидкость».
  static String accusative(String id) =>
      _forms[id]?['acc'] ?? displayNameForNotice(id);

  /// Родительный: «замена тормозных колодок», «по замене моторного масла».
  static String genitive(String id) =>
      _forms[id]?['gen'] ?? displayNameForNotice(id);

  /// Три живые конструкции на каждый известный узел.
  static List<String> grammarSamples() {
    final out = <String>[];
    for (final id in _forms.keys) {
      final acc = accusative(id);
      final gen = genitive(id);
      out.add('Когда пора менять $acc?');
      out.add('По замене $gen у нас пока нет записи.');
      out.add('Я рекомендую проверить состояние $gen.');
    }
    return out;
  }

  static String? formatComponentLine(
    Map<String, dynamic> component,
    int mileage,
  ) {
    final id = component['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    final acc = accusative(id);
    final gen = genitive(id);
    final interval = (component['interval_km'] as num?)?.toInt() ?? 0;
    final lastKm = component['last_replaced_km'];
    final lastDate = component['last_replaced_date']?.toString().trim();

    if (lastKm is int && interval > 0) {
      final left = interval - (mileage - lastKm);
      final nextAt = lastKm + interval;
      if (left <= 0) {
        var line =
            'Нам уже пора обновить $acc — наш интервал ~$interval км пройден '
            '(последний раз меняли на ~$lastKm км, сейчас ~$mileage км). '
            'Мне будет спокойнее после сервиса.';
        if (lastDate != null && lastDate.isNotEmpty) {
          line += ' Дата прошлой замены: $lastDate.';
        }
        return line;
      }
      var line =
          'Нам скоро понадобится замена $gen — примерно через ~$left км '
          '(интервал $interval км, в прошлый раз на ~$lastKm км, ориентир ~$nextAt км).';
      if (lastDate != null && lastDate.isNotEmpty) {
        line += ' Дата прошлой замены: $lastDate.';
      }
      return line;
    }

    if (interval > 0) {
      return 'По замене $gen у нас пока нет записи — мне сложно понять, когда нам пора. '
          'Ориентир для нас: каждые ~$interval км. Отметь замену во вкладке «Сервис», если уже меняли — и я буду точнее.';
    }
    return 'По замене $gen у меня нет данных. Отметь во вкладке «Сервис», если меняли — '
        'тогда я подскажу, когда нам снова пора.';
  }

  /// Текст ответа только по запрошенным компонентам.
  static String buildWearReply({
    required String userText,
    required int mileage,
    required List<Map<String, dynamic>> components,
  }) {
    final asked = matchComponentIds(userText);
    final general = isGeneralOverview(userText);

    List<Map<String, dynamic>> selected;
    if (general) {
      selected = components;
    } else if (asked.isNotEmpty) {
      final idSet = asked.toSet();
      selected = components
          .where((c) => idSet.contains(c['id']?.toString()))
          .toList();
    } else {
      return 'Уточни, про что именно нам подумать: масло, колодки, шины, фильтры… '
          'Или спроси «что по сервису» — расскажу, что нам скоро понадобится.';
    }

    final lines = <String>[];
    for (final c in selected) {
      if (c is! Map) continue;
      final line = formatComponentLine(Map<String, dynamic>.from(c), mileage);
      if (line != null) lines.add(line);
    }

    if (lines.isEmpty) {
      return 'Не нашёл в сервисе то, о чём ты спрашиваешь. Загляни во вкладку «Сервис» — '
          'там наши общие записи.';
    }
    if (lines.length == 1) {
      return 'Сейчас у нас пробег ~$mileage км.\n\n${lines.single}';
    }
    return 'Сейчас у нас пробег ~$mileage км. Вот что нам важно по сервису:\n\n'
        '${lines.map((l) => '• $l').join('\n')}';
  }
}
