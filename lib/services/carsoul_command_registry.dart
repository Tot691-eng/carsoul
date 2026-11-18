import '../utils/chat_intent.dart';

/// Идентификаторы возможностей CarSoul (для discovery и объяснений).
enum CarsoulFeatureId {
  chat,
  map,
  navigation,
  music,
  trips,
  sos,
  driveCommands,
  telemetry,
  economy,
  service,
  history,
  receipts,
  workOrders,
  nearbyOrgs,
  parts,
  garage,
  settings,
}

/// Куда вести владельца: вкладка MainScreen или спец-действие.
enum CarsoulNavTarget {
  hub, // 0
  map, // 1
  service, // 2
  history, // 3
  economy, // 4
  settings, // push
  none,
}

enum CarsoulActionKind {
  openScreen,
  explainFeature,
  tripStart,
  tripStop,
  sos,
  music,
  navigation,
  nearbyPoi,
  telemetry,
  reports,
  none,
}

/// Запись реестра: фразы → существующий экран / действие.
class CarsoulCommandEntry {
  const CarsoulCommandEntry({
    required this.id,
    required this.title,
    required this.blurb,
    required this.phrases,
    required this.nav,
    required this.action,
    this.discoveryText,
    this.tabIndex,
  });

  final CarsoulFeatureId id;
  final String title;
  final String blurb;
  final List<String> phrases;
  final CarsoulNavTarget nav;
  final CarsoulActionKind action;
  final String? discoveryText;
  final int? tabIndex;
}

/// Единый реестр команд поверх существующих экранов и сервисов.
/// Не второй голосовой движок — каталог для Intent + Discovery.
class CarsoulCommandRegistry {
  CarsoulCommandRegistry._();

  static const entries = <CarsoulCommandEntry>[
    CarsoulCommandEntry(
      id: CarsoulFeatureId.economy,
      title: 'Экономика',
      blurb: 'Учёт расходов: топливо, парковки, штрафы, страховки.',
      phrases: [
        'открой экономику',
        'покажи расходы',
        'открой расходы',
        'покажи экономику',
        'сколько стоит содержание',
      ],
      nav: CarsoulNavTarget.economy,
      action: CarsoulActionKind.openScreen,
      tabIndex: 4,
      discoveryText:
          'Я умею вести учёт расходов на себя. Заправки, обслуживание и другие '
          'затраты можно сохранять, чтобы ты всегда знал, сколько обходится моё содержание.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.service,
      title: 'Сервис',
      blurb: 'Износ, ТО, напоминания, запись работ.',
      phrases: [
        'открой сервис',
        'покажи обслуживание',
        'открой обслуживание',
        'когда то',
      ],
      nav: CarsoulNavTarget.service,
      action: CarsoulActionKind.openScreen,
      tabIndex: 2,
      discoveryText:
          'Я могу вести историю обслуживания. Замены масла, фильтров, ремонты '
          'и другие работы сохраняются, чтобы мы ничего не забыли.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.history,
      title: 'История',
      blurb: 'Ремонты и обслуживание, которые уже сделаны.',
      phrases: [
        'открой историю',
        'покажи историю',
        'история обслуживания',
        'открой заказ-наряды',
        'покажи заказ-наряды',
      ],
      nav: CarsoulNavTarget.history,
      action: CarsoulActionKind.openScreen,
      tabIndex: 3,
      discoveryText:
          'В истории хранятся ремонты и заказ-наряды — можно посмотреть, '
          'что уже делали со мной.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.map,
      title: 'Карта',
      blurb: 'Место, маршруты, объекты на карте.',
      phrases: [
        'открой карту',
        'покажи карту',
        'открой навигацию',
      ],
      nav: CarsoulNavTarget.map,
      action: CarsoulActionKind.openScreen,
      tabIndex: 1,
      discoveryText:
          'Я помогаю строить маршруты, показывать варианты дороги и находить '
          'полезные места по пути.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.trips,
      title: 'Поездки',
      blurb: 'Запись маршрута с телефона (Phone GPS).',
      phrases: [
        'открой поездки',
        'покажи поездки',
        'покажи последнюю поездку',
      ],
      nav: CarsoulNavTarget.map,
      action: CarsoulActionKind.openScreen,
      tabIndex: 1,
      discoveryText:
          'Я умею записывать наши поездки. Можно посмотреть маршруты, '
          'расстояние и историю передвижений.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.receipts,
      title: 'Сканер чеков',
      blurb: 'Добавление расходов по чеку в экономику.',
      phrases: [
        'открой сканер чеков',
        'сканер чеков',
        'добавь чек',
        'давай добавим чек',
      ],
      nav: CarsoulNavTarget.economy,
      action: CarsoulActionKind.openScreen,
      tabIndex: 4,
      discoveryText:
          'Можно просто сфотографировать чек за топливо или обслуживание — '
          'я помогу сохранить это в истории расходов.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.telemetry,
      title: 'Состояние автомобиля',
      blurb: 'Телеметрия: место, скорость, напряжение.',
      phrases: [
        'открой состояние автомобиля',
        'покажи состояние автомобиля',
        'состояние машины',
      ],
      nav: CarsoulNavTarget.hub,
      action: CarsoulActionKind.telemetry,
      tabIndex: 0,
      discoveryText:
          'Спроси «где ты сейчас?», «какая скорость?» или «напряжение» — '
          'отвечу по телематике, если блок на связи.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.driveCommands,
      title: 'Быстрые команды',
      blurb: 'Удалённые команды оборудования (если доступны).',
      phrases: [
        'покажи быстрые команды',
        'открой быстрые команды',
        'команды оборудования',
      ],
      nav: CarsoulNavTarget.hub,
      action: CarsoulActionKind.openScreen,
      tabIndex: 0,
      discoveryText:
          'Если подключён блок управления, доступны быстрые команды — '
          'запуск, прогрев и другие действия по тарифу и оборудованию.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.sos,
      title: 'SOS',
      blurb: 'Экстренный сигнал друзьям на карте.',
      phrases: [
        'вызови sos',
        'отправь sos',
        'включи sos',
        'экстренный вызов',
        'мне нужна помощь',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.sos,
      discoveryText:
          'У меня есть SOS: в экстренной ситуации могу отправить сигнал '
          'с координатами друзьям на карте. Это не развлечение — только когда '
          'действительно нужна помощь.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.nearbyOrgs,
      title: 'Организации рядом',
      blurb: 'АЗС, СТО, шиномонтаж и другие места поблизости.',
      phrases: [
        'найди ближайшую заправку',
        'найди автосервис',
        'найди шиномонтаж',
      ],
      nav: CarsoulNavTarget.map,
      action: CarsoulActionKind.nearbyPoi,
      discoveryText:
          'Если нужна заправка, автосервис, шиномонтаж или что-то ещё рядом — '
          'просто скажи. Попробую найти подходящие варианты.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.music,
      title: 'Музыка',
      blurb: 'Управление плеером телефона (MediaSession).',
      phrases: [
        'включи музыку',
        'останови музыку',
        'следующий трек',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.music,
      discoveryText:
          'Могу управлять музыкой на телефоне: включить, пауза, следующий трек — '
          'если разрешён доступ к уведомлениям медиа.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.settings,
      title: 'Настройки',
      blurb: 'Настройки приложения и карты.',
      phrases: [
        'открой настройки',
        'покажи настройки',
      ],
      nav: CarsoulNavTarget.settings,
      action: CarsoulActionKind.openScreen,
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.garage,
      title: 'Мой гараж',
      blurb: 'Список автомобилей и выбор машины.',
      phrases: [
        'открой мой гараж',
        'открой гараж',
        'покажи гараж',
      ],
      nav: CarsoulNavTarget.hub,
      action: CarsoulActionKind.openScreen,
      tabIndex: 0,
    ),
  ];

  static CarsoulCommandEntry? byId(CarsoulFeatureId id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// Совпадение фразы открытия экрана / действия (не запись расхода).
  static CarsoulCommandEntry? matchOpenOrAction(String text) {
    final t = ChatIntent.norm(text);
    if (t.isEmpty || t.length > 120) return null;
    // Не перехватывать запись («добавь заправку 3000»).
    if (ChatIntent.isEconomyEntryRequest(text) &&
        ChatIntent.hasExpenseWriteVerb(text)) {
      return null;
    }
    for (final e in entries) {
      if (e.action != CarsoulActionKind.openScreen &&
          e.action != CarsoulActionKind.telemetry) {
        continue;
      }
      for (final p in e.phrases) {
        if (t == p || t.contains(p)) return e;
      }
    }
    // Общие шаблоны «открой/покажи X».
    if (_openEconomy(t)) return byId(CarsoulFeatureId.economy);
    if (_openService(t)) return byId(CarsoulFeatureId.service);
    if (_openHistory(t)) return byId(CarsoulFeatureId.history);
    if (_openMap(t)) return byId(CarsoulFeatureId.map);
    if (_openSettings(t)) return byId(CarsoulFeatureId.settings);
    if (_openGarage(t)) return byId(CarsoulFeatureId.garage);
    if (_openReceipts(t)) return byId(CarsoulFeatureId.receipts);
    if (_openDrive(t)) return byId(CarsoulFeatureId.driveCommands);
    return null;
  }

  static CarsoulCommandEntry? matchExplain(String text) {
    final t = ChatIntent.norm(text);
    if (t.isEmpty) return null;
    final asks = t.contains('расскажи') ||
        t.contains('как работ') ||
        t.contains('что так') ||
        t.contains('зачем') ||
        t.contains('как пользова') ||
        t.contains('как записа') ||
        t.contains('как добав') ||
        (t.contains('про ') && t.length < 80);
    if (!asks && !t.startsWith('что такое')) return null;
    for (final e in entries) {
      final key = e.title.toLowerCase().replaceAll('ё', 'е');
      if (t.contains(key)) return e;
      if (e.id == CarsoulFeatureId.economy &&
          (t.contains('экономик') || t.contains('расход'))) {
        return e;
      }
      if (e.id == CarsoulFeatureId.trips && t.contains('поездк')) return e;
      if (e.id == CarsoulFeatureId.receipts && t.contains('чек')) return e;
      if (e.id == CarsoulFeatureId.sos && t.contains('sos')) return e;
      if (e.id == CarsoulFeatureId.navigation &&
          (t.contains('навигац') || t.contains('маршрут'))) {
        return e;
      }
      if (e.id == CarsoulFeatureId.music && t.contains('музык')) return e;
    }
    return null;
  }

  static bool isTripStart(String text) {
    final t = ChatIntent.norm(text);
    if (t.contains('уже запис')) return false;
    return (t.contains('начни запись') ||
            t.contains('начинаем поездк') ||
            t.contains('начинай поездк') ||
            t.contains('записывай маршрут') ||
            t.contains('начать запись поезд') ||
            t.contains('начни поездк') ||
            (t.contains('запись поезд') &&
                (t.contains('нач') || t.contains('старт')))) &&
        !t.contains('останов') &&
        !t.contains('заверш') &&
        !t.contains('стоп');
  }

  static bool isTripStop(String text) {
    final t = ChatIntent.norm(text);
    return t.contains('останови запись') ||
        t.contains('заверши поездк') ||
        t.contains('закончи поездк') ||
        t.contains('стоп запись') ||
        t.contains('остановить запись поезд') ||
        (t.contains('запись') &&
            (t.contains('останов') || t.contains('заверш')));
  }

  static bool isSos(String text) {
    final t = ChatIntent.norm(text);
    if (t.contains('расскажи') && t.contains('sos')) return false;
    return t.contains('вызови sos') ||
        t.contains('отправь sos') ||
        t.contains('отправь сигнал sos') ||
        t.contains('запусти sos') ||
        t.contains('включи sos') ||
        t.contains('экстренный вызов') ||
        t.contains('экстренн') && t.contains('помощь') ||
        t == 'sos' ||
        t == 'сое' ||
        (t.contains('мне нужна помощь') && t.length < 40);
  }

  static String explainReply(CarsoulCommandEntry e, String carName) {
    final openHint = e.tabIndex != null
        ? ' Могу открыть раздел «${e.title}» — скажи «открой ${e.title.toLowerCase()}».'
        : '';
    return '${e.blurb}$openHint\n\n— $carName';
  }

  static bool _openEconomy(String t) =>
      (t.contains('открой') || t.contains('покажи') || t.contains('зайди')) &&
      (t.contains('экономик') ||
          (t.contains('расход') && !t.contains('добав') && !t.contains('запис')));

  static bool _openService(String t) =>
      (t.contains('открой') || t.contains('покажи')) &&
      (t.contains('сервис') || t.contains('обслуживан')) &&
      !t.contains('автосервис') &&
      !t.contains('найди');

  static bool _openHistory(String t) =>
      (t.contains('открой') || t.contains('покажи')) &&
      (t.contains('истори') || t.contains('заказ-наряд') || t.contains('заказ наряд'));

  static bool _openMap(String t) =>
      (t.contains('открой') || t.contains('покажи')) &&
      (t.contains('карт') || t == 'навигация' || t.contains('открой навигац')) &&
      !t.contains('построй') &&
      !t.contains('маршрут до');

  static bool _openSettings(String t) =>
      (t.contains('открой') || t.contains('покажи')) && t.contains('настройк');

  static bool _openGarage(String t) =>
      (t.contains('открой') || t.contains('покажи')) &&
      (t.contains('гараж') || t.contains('мои машин'));

  static bool _openReceipts(String t) =>
      t.contains('сканер чек') ||
      t.contains('открой чек') ||
      (t.contains('добав') && t.contains('чек') && !RegExp(r'\d').hasMatch(t));

  static bool _openDrive(String t) =>
      t.contains('быстр') && t.contains('команд') ||
      t.contains('команды оборудован') ||
      t.contains('покажи команды');
}
