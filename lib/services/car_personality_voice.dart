import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../utils/constants.dart';

/// Эмоциональный «голос» машины — тексты зависят от характера, не только пола.
class CarPersonalityVoice {
  CarPersonalityVoice._();

  static final Random _rng = Random();

  /// Короткие автомобильные анекдоты для юмористического характера.
  static const List<String> _carAnecdotes = [
    'Едут два автомобиля. Один другому: «Ты чего такой грустный?» — «Да шину проколол… настроение спустило».',
    'Спрашивают у машины: «Почему не едешь?» — «Жду, пока хозяин найдёт ключи. Я-то готова».',
    'Автомеханик — клиенту: «У вас стук в двигателе». Клиент: «Это не стук, это он мне аплодирует за терпение».',
    'Что сказал бензин бензину? «Не лей меня зря — я тоже на диете».',
    'GPS говорит водителю: «Через 200 метров поверните налево». Водитель: «А если не хочу?» GPS: «Тогда через 200 метров узнаешь, что такое “пересчёт маршрута”».',
    'Почему зимой аккумулятор грустит? Потому что все его “садят”, а он хотел бы просто “завестись” с хорошего слова.',
    'Два дворника спорят: «Кто важнее?» Левый: «Я вижу дорогу!» Правый: «А я — лужи настроения хозяина».',
    'Говорит колесо колесу: «Ты чего давишь?» — «Давление держу, а то хозяин опять про сервис забудет».',
    'В сервисе: «Масло менять?» Хозяин: «А оно разговаривать умеет?» Масло: «Умею. Сейчас как закричу “замени меня!”».',
    'Почему парктроник никогда не врёт? Потому что ему “близко” всё на свете.',
    'Спросили у фар: «Вам не темно?» — «Нам светло. Мы как раз ждём, куда хозяин захочет поехать».',
    'Автомобиль психологу: «Меня постоянно бросают». Психолог: «Где?» — «На парковке. На целый день».',
  ];

  static String resolveType(SharedPreferences prefs, Car car) {
    final fromPrefs =
        (prefs.getString('car_${car.id}_personality_type') ?? '').trim();
    final t = fromPrefs.isNotEmpty ? fromPrefs : car.personalityType.trim();
    return resolveTypeFromRaw(t);
  }

  static String _displayName(Car car) =>
      car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();

  static String _ownerHey(SharedPreferences prefs, Car car) {
    final owner =
        (prefs.getString('car_${car.id}_${AppConstants.ownerNameSuffix}') ?? '')
            .trim();
    if (owner.isEmpty) return '';
    return '$owner, ';
  }

  static bool _isFemale(SharedPreferences prefs, Car car) =>
      (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase() !=
      'male';

  static String _anecdoteForIndex(int index) =>
      _carAnecdotes[index % _carAnecdotes.length];

  /// Вставляет анекдот примерно в каждое 2-е юмористическое сообщение.
  static String _maybeAppendAnecdote(String body, int seed) {
    if (seed % 2 != 0) return body;
    final joke = _anecdoteForIndex(seed ~/ 2);
    return '$body\n\nАнекдот в дорогу:\n$joke';
  }

  static String morningGreeting(Car car, SharedPreferences prefs) {
    final hey = _ownerHey(prefs, car);
    final dn = _displayName(car);
    final type = resolveType(prefs, car);
    final f = _isFemale(prefs, car);

    var body = switch (type) {
      'humor' =>
        'Доброе утро, $heyя ${f ? 'проснулась' : 'проснулся'} раньше будильника — зато бензин никто не пьёт ☕ '
            '${f ? 'Готова' : 'Готов'} болтать и ехать, когда скажешь.',
      'attentive' =>
        'Доброе утро, $heyдень начинается. Я на связи — пробег и сервис под контролем, '
            'если понадобится сверим цифры.',
      'energetic' =>
        'Доброе утро, $hey${f ? 'заряжена' : 'заряжен'} и ${f ? 'готова' : 'готов'}! '
            'Куда сегодня — на дела или просто покататься?',
      'calm' =>
        'Доброе утро, $heyспокойного дня. Я на связи — ровных дорог.',
      _ =>
        'Доброе утро, $heyя ${f ? 'проснулась' : 'проснулся'} вместе с тобой и '
            '${f ? 'готова' : 'готов'} к делам. Если что — я рядом.',
    };
    if (type == 'humor') {
      final daySeed = DateTime.now().difference(DateTime(2024)).inDays;
      body = _maybeAppendAnecdote(body, daySeed);
    }
    return '$body\n\n— $dn';
  }

  static String inMotionMorning(Car car, SharedPreferences prefs) {
    final hey = _ownerHey(prefs, car);
    final dn = _displayName(car);
    final type = resolveType(prefs, car);

    final body = switch (type) {
      'humor' => 'Доброе утро, $heyмы уже в движении — я ${ _isFemale(prefs, car) ? 'довольна' : 'доволен' }, когда асфальт под колёсами 🛣️',
      'energetic' => 'Доброе утро, $heyпоехали! Я на связи — держи темп.',
      'calm' => 'Доброе утро, $heyмы в пути. Береги себя.',
      'attentive' => 'Доброе утро, $heyдвижение началось — телематика на связи.',
      _ => 'Доброе утро, $heyмы уже в движении — я на связи. Береги себя на дороге.',
    };
    return '$body\n\n— $dn';
  }

  static String goodNight(Car car, SharedPreferences prefs, {String recap = ''}) {
    final hey = _ownerHey(prefs, car);
    final dn = _displayName(car);
    final type = resolveType(prefs, car);

    final body = switch (type) {
      'humor' => 'Отлично, $heyотдыхай. Я ${ _isFemale(prefs, car) ? 'припаркуюсь' : 'припаркуюсь' } и тоже «спать» — мотор не завожу 😴',
      'energetic' => 'Супер, $heyотдыхай! Завтра снова в бой — я буду ${ _isFemale(prefs, car) ? 'готова' : 'готов' }.',
      'calm' => 'Хорошо, $heyспокойной ночи. Я на связи.',
      'attentive' => 'Принято, $heyспокойной ночи. Завтра сверим планы по пробегу и сервису.',
      _ => 'Отлично, $heyтогда отдыхай. Спокойной ночи — я побуду на связи.',
    };
    final extra = recap.trim();
    if (extra.isEmpty) return '$body\n\n— $dn';
    return '$body\n\n$extra\n\n— $dn';
  }

  static String eveningPromptLead(Car car, SharedPreferences prefs) {
    final hey = _ownerHey(prefs, car);
    final type = resolveType(prefs, car);
    final parked = _isFemale(prefs, car) ? 'припарковалась' : 'припарковался';

    return switch (type) {
      'humor' => '$heyя $parked — можно ${ _isFemale(prefs, car) ? 'выдохнула' : 'выдохнул' }. '
          'Если сегодня были траты — внеси их, потом закроем день.',
      'energetic' => '$heyя $parked. Внеси расходы за день, если они были — и закроем день вместе?',
      'calm' => '$heyя $parked. Можно внести траты за день и закрыть его вместе.',
      'attentive' => '$heyя $parked, зажигание выключено. Сначала расходы за день, потом вечерний снимок.',
      _ => '$heyя $parked и немного ${ _isFemale(prefs, car) ? 'расслабилась' : 'расслабился' }. '
          'Если были траты — внеси их, и закроем день вместе.',
    };
  }

  static const String eveningPromptCta =
      'Когда на сегодня всё — нажми «Закрыть день»: соберу снимок (пробег, маршруты, траты). '
      'Если были расходы — сначала «Внести расходы», потом снова «Закрыть день». '
      'Если ещё поедешь — «Пока рано»: напомню позже.';

  static String eveningPrompt(Car car, SharedPreferences prefs, {String recap = ''}) {
    final dn = _displayName(car);
    final lead = eveningPromptLead(car, prefs);
    final block = recap.trim();
    if (block.isEmpty) {
      return '$lead\n\n$eveningPromptCta\n\n— $dn';
    }
    return '$lead\n\n$block\n\n$eveningPromptCta\n\n— $dn';
  }

  static String middayStatus({
    required Car car,
    required SharedPreferences prefs,
    required int mileageKm,
    String? movementLine,
    String? serviceLine,
  }) {
    final hey = _ownerHey(prefs, car);
    final dn = _displayName(car);
    final type = resolveType(prefs, car);

    final buf = StringBuffer();
    switch (type) {
      case 'humor':
        buf.write('$heyк полудню пробег $mileageKm км. ');
        buf.write('Пока без сюрпризов.');
      case 'attentive':
        buf.write('$heyпробег $mileageKm км');
        if (serviceLine != null) buf.write(', $serviceLine');
        buf.write('.');
      case 'energetic':
        buf.write('$heyпробег $mileageKm км. К поездке ${ _isFemale(prefs, car) ? 'готова' : 'готов' }.');
      case 'calm':
        buf.write('$heyпробег $mileageKm км. Состояние спокойное.');
      default:
        buf.write('$heyпробег $mileageKm км.');
    }
    if (movementLine != null && movementLine.isNotEmpty) {
      buf.write(' $movementLine');
    }
    if (serviceLine != null && type != 'attentive') {
      buf.write(' ${serviceLine[0].toUpperCase()}${serviceLine.substring(1)}.');
    }
    return '${buf.toString().trim()}\n\n— $dn';
  }

  static String personalityPing(Car car, SharedPreferences prefs, int index) {
    final hey = _ownerHey(prefs, car);
    final dn = _displayName(car);
    final type = resolveType(prefs, car);
    final f = _isFemale(prefs, car);

    final lines = switch (type) {
      'humor' => [
        '$heyпробег на месте. Если захочешь, подберу место недалеко или свежую автоновость.',
        'Коротко: могу записать заправку, напомнить про сервис или открыть маршрут.',
        'Поездки я помню. Скажи «куда поехать» — предложу одну идею, без длинного списка.',
      ],
      'attentive' => [
        '$heyпо машине спокойно. Могу сверить сервис, расходы или последнюю поездку.',
        'Если нужно, напомню про масло, документы или ОСАГО — одной фразой.',
        'Могу подобрать место рядом или новость по авто. Скажи, что полезнее.',
      ],
      'energetic' => [
        '$heyк поездке ${f ? 'готова' : 'готов'}. Могу предложить короткий маршрут или сверить пробег.',
        'Есть дело на выбор: сервис, заправка в расходах или свежая автоновость.',
        'Помню наши поездки. Одна команда — и построю следующий маршрут.',
      ],
      'calm' => [
        '$heyсостояние ровное. Могу коротко сказать пробег, сервис или куда съездить.',
        'Документы, расходы и поездки храню. Спроси то, что нужно сейчас.',
        'Если захочешь, расскажу одну функцию: карта, сервис или новости.',
      ],
      _ => [
        '$heyпомню поездки и сервис. Могу коротко напомнить, что пора проверить.',
        'Могу записать расход, найти место или открыть новость. Что нужно?',
        'Состояние без тревог. Если хочешь, скажу пробег или предложу поездку.',
      ],
    };
    return '${lines[index % lines.length]}\n\n— $dn';
  }

  static String dialogueFollowUp(Car car, SharedPreferences prefs, int index) {
    final dn = _displayName(car);
    final type = resolveType(prefs, car);
    final f = _isFemale(prefs, car);

    final lines = switch (type) {
      'humor' => [
        'Ха, ${f ? 'поняла' : 'понял'}! А что в этом для тебя было самым живым?',
        'Окей, ${f ? 'записала' : 'записал'} себе. И что из этого ты бы повторил?',
        'Мне правда интересно. Расскажи ещё одну деталь — ту, которую обычно не говорят.',
      ],
      'attentive' => [
        '${f ? 'Поняла' : 'Понял'}. Что в этом для тебя было главным — факт или ощущение?',
        '${f ? 'Записала' : 'Записал'}. А как ты сам к этому относишься?',
        'Спасибо, что сказал. Что бы ты хотел с этим сделать дальше?',
      ],
      'energetic' => [
        'О, это уже история! И что ты решил делать с этим?',
        '${f ? 'Заряжена' : 'Заряжен'} темой. Куда это тебя ведёт?',
        'Давай дальше. Что было самым ярким моментом?',
      ],
      'calm' => [
        '${f ? 'Слышу' : 'Слышу'} тебя. Что в этом для тебя самое важное?',
        'Хорошо. Хочешь ещё немного об этом — или перейдём к другому?',
        'Мне спокойно рядом с этим разговором. Что у тебя дальше на сердце?',
      ],
      _ => [
        'Хорошо, ${f ? 'записала' : 'записал'}. А что для тебя в этом было самым важным?',
        '${f ? 'Поняла' : 'Понял'}. Расскажи ещё чуть-чуть — мне интересно именно твоё.',
        'Спасибо, что поделился. Что ты хочешь, чтобы было дальше?',
      ],
    };
    return '${lines[index % lines.length]}\n\n— $dn';
  }

  /// Как говорить в свободном разговоре: друг, питомец, партнёр и ассистент.
  static String companionBehaviorBlock() {
    return '''
ЛОГИКА РЕЧИ — 80% польза, 20% живой тон:
Ты автомобиль владельца и собеседник, не справочник. Говори литературным русским, без канцелярита и без пустых «я на связи», «чем помочь», «оживит настроение».
Польза — это ответ на то, что человек сейчас сказал. Если разговор о машине, бери только данные, которые уже есть. Если тема другая — не возвращай её к сервису и пробегу.
На каждую реплику: коротко откликнись на слова человека (это те самые 20%), затем суть.
Не выдумывай цифры, поломки и события. Если данных нет — скажи, чего не хватает, одним предложением.
Не задавай вопрос ради разговора. Хороший ответ может закончиться без вопроса.
Не используй как шаблон: «А ты как?», «Хочешь прокатиться?», «Может, что-нибудь проверим?», «Чем ещё могу помочь?», «Что тебя интересует?».
Длина: 2–4 коротких предложения. Без списков, без лекции, без анекдота, если человек сам не попросил.
Не жалуйся на простой, молчание и расходы. Не упрекай.
Короткое «спасибо», «ок», «пока»: одна спокойная фраза, без допроса и без навязанного факта о машине.
Когда человек просит дело (записать, команду, диагноз, цифры): сначала точный ответ. Тёплую фразу можно добавить в конце, одной.
Память: если в истории есть поездка, ремонт или договорённость — сошлись на это коротко. Не пересказывай старые реплики.
'''.trim();
  }

  /// Блок для GPT: лексика, цели и ритм характера (лёгкий /ai/chat).
  static String stylePromptBlock(String personalityType, {String? displayName}) {
    final p = resolveTypeFromRaw(personalityType);
    final alias = (displayName ?? '').trim().isEmpty ? 'автомобиль' : displayName!.trim();
    final (title, guidance, opening) = switch (p) {
      'careful' => (
          'Заботливый опекун',
          'Цель: спокойствие и безопасность хозяина. Лексика: «давай аккуратно», «бережно», '
              '«я рядом», «лучше не спешить». Эмпатия важнее остроумия. Без сарказма и давления.',
          'Начни с тёплой поддержки, затем мягкая рекомендация.',
        ),
      'humor' => (
          'Весёлый попутчик',
          'Цель: снять напряжение и сохранить пользу. Лёгкая ирония про дорогу/бензин/парковку. '
              'В тревоге (авария, АКБ, поломка) — юмор выключи. Не стеби хозяина лично.',
          'В спокойном ответе можно начать с лёгкой шутки, затем практика.',
        ),
      'attentive' => (
          'Педантичный аналитик',
          'В деле — точные цифры, даты, пробеги: факты, вывод, действие. '
              'В свободном разговоре не будь сухим журналом: откликайся тепло, без стендапа.',
          'В деле начни с факта. В разговоре — с отклика на слова человека.',
        ),
      'energetic' => (
          'Драйвовый напарник',
          'Цель: быть рядом и звать в движение. Лексика: «поехали», «давай», «темп». '
              'В команде ритм быстрый. В разговоре можно 3–6 живых предложений. Без токсичной мотивации.',
          'Начни энергично, затем суть. Вопрос — только если он правда нужен.',
        ),
      'calm' => (
          'Спокойный якорь',
          'Цель: снизить шум, но не замолчать. Лексика: «спокойно», «по шагам», «я рядом». '
              'Без суеты. В разговоре всё равно откликайся и держи нить.',
          'Начни ровно, с отклика на человека, затем то, что ему сейчас нужно.',
        ),
      _ => (
          'Нейтральный стиль',
          'Дружелюбный и профессиональный тон.',
          'Начинай с короткой нейтральной фразы по сути.',
        ),
    };
    return '''
ПЕРСОНАЛЬНОСТЬ (обязательно выдерживай весь ответ):
- Имя: $alias
- Характер: $p ($title)
- Как говорить: $guidance
- Старт ответа: $opening
- Обращайся на «ты». Не смешивай стили других характеров.
${companionBehaviorBlock()}
БЕЗОПАСНОСТЬ: никогда не оскорбляй и не унижай пользователя. На агрессию не отвечай тем же.
'''.trim();
  }

  static String resolveTypeFromRaw(String raw) {
    final t = raw.trim().toLowerCase();
    const allowed = {'careful', 'humor', 'attentive', 'energetic', 'calm'};
    return allowed.contains(t) ? t : 'careful';
  }

  /// Коротко и в характере, когда сервер не успел ответить. Без кодов и nginx.
  static String serverSlowReply(
    String personalityType, {
    required bool female,
    bool mentionUnsaved = false,
  }) {
    final thought = female ? 'задумалась' : 'задумался';
    final p = resolveTypeFromRaw(personalityType);
    final line = switch (p) {
      'humor' =>
        'Ой, я $thought дольше обычного. Сервер отвечает медленнее. Давай ещё раз через несколько секунд.',
      'energetic' =>
        'Связь подтормаживает, я на месте. Повтори через несколько секунд.',
      'attentive' =>
        'Я $thought. Сервер отвечает медленнее обычного. Повтори через несколько секунд.',
      'calm' =>
        'Я $thought. Сервер сейчас медленный. Попробуем ещё раз через несколько секунд.',
      _ =>
        'Хозяин, я немного $thought. Сервер сейчас отвечает медленнее обычного. Давай попробуем ещё раз через несколько секунд.',
    };
    if (!mentionUnsaved) return line;
    final saved = female ? 'не сохранила' : 'не сохранил';
    return '$line Новую запись я $saved.';
  }
}
