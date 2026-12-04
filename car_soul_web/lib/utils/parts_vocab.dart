/// Универсальный словарь деталей/узлов с разговорными синонимами.
///
/// Цель: единый источник распознавания для:
/// - записи расходов/сервиса через чат,
/// - распознавания упоминаний компонентов,
/// - нормализации поиска запчастей.
class PartsVocab {
  /// Канонический id -> (человекочитаемое имя, список синонимов).
  ///
  /// Примечание: список намеренно короткий на старте и легко расширяемый.
  static const Map<String, (String title, List<String> aliases)> items = {
    // Тормоза
    'brakes_front': (
      'Колодки передние',
      ['колодки перед', 'передние колодки', 'передние тормозные колодки', 'pads front', 'front pads']
    ),
    'brakes_rear': (
      'Колодки задние',
      ['колодки зад', 'задние колодки', 'задние тормозные колодки', 'pads rear', 'rear pads']
    ),
    'brake_discs_front': (
      'Диски передние',
      ['диски перед', 'передние диски', 'передние тормозные диски', 'front disc', 'front rotor']
    ),
    'brake_discs_rear': (
      'Диски/барабаны задние',
      ['диски зад', 'задние диски', 'барабан зад', 'задние барабаны', 'задние тормозные диски', 'rear disc', 'rear rotor', 'rear drum']
    ),
    'brakes': (
      'Тормозные колодки',
      ['колодки', 'колодк', 'тормозные колодки', 'pads', 'brake pads']
    ),
    'brake_discs': (
      'Тормозные диски',
      ['диски', 'диск тормоз', 'тормозной диск', 'тормозн диск', 'brake disc', 'rotor']
    ),
    'brake_caliper': (
      'Тормозной суппорт',
      ['суппорт', 'тормозной суппорт', 'caliper']
    ),
    'brake_hose': (
      'Тормозной шланг',
      ['тормозной шланг', 'шланг тормоз', 'brake hose']
    ),
    'brake_fluid': (
      'Тормозная жидкость',
      ['тормозная жидкость', 'тормозн жидк', 'brake fluid', 'dot4', 'dot 4']
    ),

    // Двигатель / охлаждение
    'oil': ('Масло двигателя', ['масло', 'масл', 'oil', 'двс масло', 'моторное масло']),
    'oil_filter': ('Масляный фильтр', ['масляный фильтр', 'фильтр масла', 'oil filter']),
    'air_filter': ('Воздушный фильтр', ['воздушный фильтр', 'воздушн фильтр', 'air filter']),
    'cabin_filter': ('Салонный фильтр', ['салонный фильтр', 'салонн фильтр', 'кабин фильтр', 'cabin filter']),
    'fuel_filter': ('Топливный фильтр', ['топливный фильтр', 'топливн фильтр', 'fuel filter']),
    'spark_plugs': (
      'Свечи',
      [
        'свечи',
        'свеча',
        'свечу',
        'свечей',
        'свечам',
        'spark plug',
        'свечи зажигания',
        'свечу зажигания',
      ],
    ),
    'ignition_coil': (
      'Катушка зажигания',
      [
        'катушка',
        'катушку',
        'катушки',
        'катушкой',
        'катушке',
        'катушка зажигания',
        'катушку зажигания',
        'катушки зажигания',
        'coil',
        'ignition coil',
      ],
    ),
    'injector': ('Форсунки', ['форсунка', 'форсунки', 'инжектор', 'injector']),
    'fuel_pump': ('Топливный насос', ['бензонасос', 'топливный насос', 'fuel pump']),
    'coolant': ('Антифриз / ОЖ', ['антифриз', 'охлаждающая жидкость', 'ож', 'тосол', 'coolant']),
    'radiator': ('Радиатор', ['радиатор', 'radiator']),
    'water_pump': ('Помпа (насос ОЖ)', ['помпа', 'помп', 'водяной насос', 'насос ож', 'насос охлажд', 'water pump']),
    'thermostat': ('Термостат', ['термостат', 'thermostat']),
    'timing_belt': ('Ремни/цепи и ролики', ['ремень грм', 'цепь грм', 'грм', 'timing belt', 'цепь', 'ролики грм']),
    'accessory_belt': ('Ремень навесного', ['ремень генератора', 'ремень навес', 'приводной ремень', 'поликлиновый', 'serpentine belt']),
    'tensioner': ('Натяжитель / ролики', ['натяжитель', 'ролик', 'ролики', 'обводной', 'tensioner', 'idler']),
    'engine_mount': ('Подушка двигателя', ['подушка двигателя', 'опора двигателя', 'engine mount']),
    'gasket': ('Прокладки', ['прокладка', 'прокладки', 'gasket']),
    'head_gasket': ('Прокладка ГБЦ', ['прокладка гбц', 'гбц прокладка', 'head gasket']),
    'valve_cover_gasket': ('Прокладка клапанной крышки', ['прокладка клапанной', 'клапанная крышка прокладка']),

    // Трансмиссия
    'atf': ('Масло коробки передач', ['atf', 'масло акпп', 'масло коробки', 'коробка передач', 'вариатор', 'cvt', 'dsg', 'трансмис', 'мкпп']),
    'clutch': ('Сцепление', ['сцепление', 'корзина', 'диск сцепления', 'выжимной', 'clutch']),
    'cv_joint': ('ШРУС', ['шрус', 'граната', 'cv joint', 'cv']),

    // Подвеска / рулевое
    'tires': ('Шины', ['шины', 'резина', 'покрышка', 'покрышки', 'шин']),
    'shock_absorber': ('Амортизаторы', ['амортизатор', 'амортизаторы', 'стойка', 'стойки', 'shock absorber']),
    'strut_mount': ('Опора стойки', ['опора стойки', 'опорник', 'опорный подшипник', 'strut mount']),
    'spring': ('Пружины', ['пружина', 'пружины', 'spring']),
    'wheel_bearing': ('Ступичный подшипник', ['ступичный', 'ступич', 'подшипник ступ', 'wheel bearing']),
    'suspension_arm': ('Рычаг подвески', ['рычаг', 'рычаг подвески', 'arm', 'control arm']),
    'ball_joint': ('Шаровая', ['шаровая', 'шарнир', 'ball joint']),
    'silentblock': ('Сайлентблоки', ['сайлент', 'сайлентблок', 'bushing']),
    'stabilizer_link': ('Стойки стабилизатора', ['стойка стабилизатора', 'стабилизатор', 'косточка', 'яйца', 'link']),
    'tie_rod_end': ('Наконечник рулевой', ['наконечник', 'рулевой наконечник', 'tie rod end']),
    'steering_rack': ('Рулевая рейка', ['рулевая рейка', 'рейка', 'steering rack']),
    'power_steering': ('Жидкость ГУР', ['гур', 'жидкость гур', 'power steering fluid']),

    // Электрика
    'battery': ('Аккумулятор', ['акб', 'аккумулятор', 'battery']),
    'alternator': ('Генератор', ['генератор', 'alternator']),
    'starter': ('Стартер', ['стартер', 'starter']),
    'lamp': ('Лампы', ['лампа', 'лампочка', 'h7', 'h4', 'd1s', 'ксенон', 'led']),

    // Выхлоп / датчики
    'oxygen_sensor': ('Лямбда-зонд', ['лямбда', 'датчик кислорода', 'o2 sensor', 'oxygen sensor']),
    'maf_sensor': ('ДМРВ', ['дмрв', 'maf', 'датчик расхода воздуха']),
    'map_sensor': ('ДАД', ['дад', 'map', 'датчик давления']),
    'egr': ('EGR', ['egr', 'егр', 'клапан egr']),
    'catalyst': ('Катализатор', ['катализатор', 'кат', 'catalyst']),
    'dpf': ('Сажевый фильтр', ['сажевый', 'dpf', 'fap']),
    'muffler': ('Глушитель', ['глушитель', 'банка', 'muffler']),

    // Прочее
    'wiper_motor': (
      'Мотор стеклоочистителя',
      [
        'мотор стеклоочистител',
        'мотор стеклоочист',
        'мотор дворник',
        'двигатель стеклоочист',
        'двигатель дворник',
        'электродвигатель стеклоочист',
        'wiper motor',
      ],
    ),
    'wipers': ('Дворники', ['дворники', 'щетки', 'щётк', 'стеклоочист', 'wiper']),
    'belt': ('Ремень', ['ремень']),
    'sensor': ('Датчик', ['датчик']),

    // ===== Расширение: подвеска / рулевое (основные) =====
    'wheel_hub': ('Ступица', ['ступица', 'ступичный узел', 'hub']),
    'stabilizer_bar': ('Стабилизатор', ['стабилизатор', 'поперечный стабилизатор', 'anti-roll bar', 'sway bar']),
    'bushings': ('Втулки', ['втулка', 'втулки', 'bushing', 'bush']),
    'subframe': ('Подрамник', ['подрамник', 'subframe']),
    'rear_beam': ('Балка', ['балка', 'задняя балка', 'beam']),
    'control_arm_front_lower': ('Рычаг нижний', ['нижний рычаг', 'рычаг нижний', 'lower arm']),
    'control_arm_front_upper': ('Рычаг верхний', ['верхний рычаг', 'рычаг верхний', 'upper arm']),
    'steering_column': ('Рулевая колонка', ['рулевая колонка', 'steering column']),
    'steering_u_joint': ('Карданчик рулевой', ['карданчик', 'карданчик рулевой', 'u-joint']),
    'power_steering_pump': ('Насос ГУР', ['насос гур', 'гур насос', 'power steering pump']),
    'power_steering_hose': ('Шланг ГУР', ['шланг гур', 'шланги гур', 'power steering hose']),
    'axle_shaft': ('Привод', ['привод', 'приводной вал', 'полуось', 'axle shaft', 'drive shaft']),
    'driveshaft': ('Кардан', ['кардан', 'карданный вал', 'propshaft', 'driveshaft']),
    'diff': ('Редуктор', ['редуктор', 'дифференциал', 'diff']),

    // ===== Двигатель (основные) =====
    'engine': ('Двигатель', ['двигатель', 'двс', 'мотор', 'engine']),
    'engine_oil': ('Масло двигателя', ['моторное масло', 'масло двс', 'масло двигателя']),
    'oil_pan_gasket': ('Прокладка поддона', ['прокладка поддона', 'поддон прокладка', 'oil pan gasket']),
    'valve_cover': ('Клапанная крышка', ['клапанная крышка', 'valve cover']),
    'intake_manifold': ('Впускной коллектор', ['впуск', 'впускной коллектор', 'intake manifold']),
    'throttle_body': ('Дроссель', ['дроссель', 'дроссельная заслонка', 'throttle body']),
    'idle_air_control': ('Регулятор холостого хода', ['рхх', 'регулятор холостого хода', 'iac']),
    'pcv_valve': ('Клапан PCV', ['pcv', 'клапан pcv', 'вентиляция картера']),
    'turbo': ('Турбина', ['турбина', 'турбо', 'turbo', 'турбокомпрессор']),
    'intercooler': ('Интеркулер', ['интеркулер', 'intercooler']),
    'vacuum_pump': ('Вакуумный насос', ['вакуумный насос', 'vacuum pump']),
    'engine_chain': ('Цепь ГРМ', ['цепь грм', 'грм цепь', 'timing chain']),
    'timing_set': ('Комплект ГРМ', ['комплект грм', 'грм комплект', 'timing kit']),
    'camshaft_sensor': ('Датчик распредвала', ['датчик распредвала', 'датчик фаз', 'cam sensor']),
    'crankshaft_sensor': ('Датчик коленвала', ['датчик коленвала', 'дпкв', 'crank sensor']),
    'knock_sensor': ('Датчик детонации', ['датчик детонации', 'knock sensor']),
    'coolant_temp_sensor': ('Датчик температуры ОЖ', ['датчик температуры ож', 'датчик температуры', 'cts']),
    'oil_pressure_sensor': ('Датчик давления масла', ['датчик давления масла', 'oil pressure sensor']),
    'oil_level_sensor': ('Датчик уровня масла', ['датчик уровня масла', 'oil level sensor']),
    'engine_breather': ('Сапун / вентиляция картера', ['сапун', 'breather', 'вентиляция картера']),

    // ===== Навесное / привод агрегатов =====
    'alternator_pulley': ('Шкив генератора', ['шкив генератора', 'муфта генератора', 'pulley alternator']),
    'crank_pulley': ('Шкив коленвала', ['шкив коленвала', 'демпфер', 'crank pulley', 'harmonic balancer']),
    'ac_compressor': ('Компрессор кондиционера', ['компрессор кондиционера', 'компрессор кондея', 'ac compressor']),
    'ac_clutch': ('Муфта компрессора', ['муфта компрессора', 'муфта кондиционера', 'ac clutch']),
    'ac_radiator': ('Радиатор кондиционера', ['радиатор кондиционера', 'конденсер', 'condensor', 'condenser']),
    'power_steering_belt': ('Ремень ГУР', ['ремень гур', 'ремень насоса гур']),
    'water_pump_belt': ('Ремень помпы', ['ремень помпы']),
    'engine_mount_left': ('Опора двигателя (левая)', ['левая опора двигателя', 'подушка двигателя левая']),
    'engine_mount_right': ('Опора двигателя (правая)', ['правая опора двигателя', 'подушка двигателя правая']),

    // ===== Электрика / электроника =====
    'fuse': ('Предохранитель', ['предохранитель', 'fuse']),
    'relay': ('Реле', ['реле', 'relay']),
    'ecu': ('ЭБУ', ['эбу', 'блок управления', 'ecu', 'ecm']),
    'abs_unit': ('Блок ABS', ['abs', 'блок abs', 'насос abs', 'abs unit']),
    'abs_sensor': ('Датчик ABS', ['датчик abs', 'датчик абс', 'abs sensor']),
    'starter_relay': ('Реле стартера', ['реле стартера']),
    'battery_terminal': ('Клеммы АКБ', ['клемма', 'клеммы', 'клеммы акб', 'terminal']),
    'wiring': ('Проводка', ['проводка', 'жгут', 'wiring']),
    'ground_cable': ('Масса', ['масса', 'минусовой провод', 'ground', 'ground cable']),
    'sensor_oil': ('Датчик (масло)', ['датчик масла']),
    'spark_plug_wires': ('Высоковольтные провода', ['вв провода', 'высоковольтные провода', 'spark wires']),
    'immobilizer': ('Иммобилайзер', ['иммобилайзер', 'иммо', 'immobilizer']),
    'key_fob': ('Брелок', ['брелок', 'ключ', 'key fob']),
    'alarm': ('Сигнализация', ['сигнализация', 'охрана', 'alarm']),
    'door_lock_actuator': ('Замок двери / актуатор', ['актуатор', 'замок двери', 'центральный замок', 'door lock']),
    'window_regulator': ('Стеклоподъёмник', ['стеклоподъемник', 'стеклоподъёмник', 'window regulator']),

    // ===== Разговорные “суперчастые” =====
    'bone': ('Стойка стабилизатора', ['косточка', 'косточки', 'яйца', 'линк']),
    'grenade': ('ШРУС', ['граната', 'гранаты']),
  };

  static String _norm(String s) => s.toLowerCase().replaceAll('ё', 'е');

  static bool _isCyrillicOrLatinLetter(String ch) {
    if (ch.isEmpty) return false;
    final c = ch.codeUnitAt(0);
    return (c >= 0x41 && c <= 0x5A) ||
        (c >= 0x61 && c <= 0x7A) ||
        (c >= 0x410 && c <= 0x44F) ||
        c == 0x401 ||
        c == 0x451;
  }

  /// Совпадение синонима как отдельного слова (не «шин» внутри «машину»).
  static bool _aliasAtWordBoundary(String text, String alias) {
    final al = _norm(alias);
    if (al.isEmpty) return false;
    final t = _norm(text);
    var idx = 0;
    while (true) {
      final at = t.indexOf(al, idx);
      if (at < 0) return false;
      final before = at > 0 ? t[at - 1] : ' ';
      final after = at + al.length < t.length ? t[at + al.length] : ' ';
      if (!_isCyrillicOrLatinLetter(before) && !_isCyrillicOrLatinLetter(after)) {
        return true;
      }
      idx = at + al.length;
    }
  }

  /// Запрос на дистанционное управление — не поиск запчасти.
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

  /// Ищет наиболее вероятный компонент по тексту.
  /// Возвращает (id, title) или null.
  static (String id, String title)? match(String text) {
    if (isVehicleControlContext(text)) return null;
    final t = _norm(text);
    (String, String)? best;
    var bestScore = 0;
    for (final e in items.entries) {
      final id = e.key;
      final title = e.value.$1;
      for (final a in e.value.$2) {
        final al = _norm(a);
        if (al.isEmpty) continue;
        if (!_aliasAtWordBoundary(t, al)) continue;
        final score = al.length;
        if (score > bestScore) {
          bestScore = score;
          best = (id, title);
        }
      }
    }
    return best == null ? null : (best.$1, best.$2);
  }

  /// Если в тексте есть сленг/синоним, добавляет уточнение в конце.
  /// Помогает ассистенту и диагностике, не ломая оригинальную фразу пользователя.
  static String annotateForAssistant(String text) {
    final hit = match(text);
    if (hit == null) return text;
    final title = hit.$2;
    final t = _norm(text);
    if (_norm(title).isNotEmpty && t.contains(_norm(title))) return text;
    return '$text\n\n(Деталь: $title)';
  }

  /// Быстрый индикатор: текст похож на запрос про запчасти.
  static bool looksLikePartsText(String text) {
    if (isVehicleControlContext(text)) return false;
    final t = _norm(text);
    if (t.contains('артикул') || t.contains('запчаст') || t.contains('zzap') || t.contains('ззап')) {
      return true;
    }
    final hit = match(t);
    return hit != null;
  }

  /// Канонический запрос для поиска запчастей (title из словаря).
  static String canonicalQuery(String text) {
    final m = match(text);
    return m?.$2 ?? text.trim();
  }
}

