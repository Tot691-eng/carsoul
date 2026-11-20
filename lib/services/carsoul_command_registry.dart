import '../models/car_document.dart';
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
  documents,
  achievements,
  osago,
  kasko,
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
  /// Специальные действия обрабатываются в [_handleVoiceOpenScreen] по [CarsoulFeatureId].
  openGarage,
  openTripHistory,
  openDocuments,
  /// Открыть прикреплённый файл (ОСАГО / права / …), не калькулятор.
  showDocumentFile,
  openAchievements,
  openOsago,
  openKasko,
  openParts,
  scanReceipt,
  scanWorkOrder,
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
    this.documentKind,
  });

  final CarsoulFeatureId id;
  final String title;
  final String blurb;
  final List<String> phrases;
  final CarsoulNavTarget nav;
  final CarsoulActionKind action;
  final String? discoveryText;
  final int? tabIndex;
  /// Для [CarsoulActionKind.showDocumentFile].
  final CarDocumentKind? documentKind;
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
        'давай экономить',
        'открой давай экономить',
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
        'покажи интервалы',
        'открой интервалы',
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
      blurb: 'История поездок с телефона (Phone GPS).',
      phrases: [
        'открой поездки',
        'покажи поездки',
        'покажи мои поездки',
        'открой историю поездок',
        'покажи историю поездок',
        'где я сегодня ездил',
        'покажи последнюю поездку',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.openTripHistory,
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
        'отсканируй чек',
        'открой сканирование чека',
        'сфотографируй чек',
        'хочу сфотографировать чек',
        'выбери чек из галереи',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.scanReceipt,
      discoveryText:
          'Можно просто сфотографировать чек за топливо или обслуживание — '
          'я помогу сохранить это в истории расходов.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.workOrders,
      title: 'Сканер заказ-наряда',
      blurb: 'Сканирование заказ-наряда камерой или из галереи.',
      phrases: [
        'отсканируй заказ-наряд',
        'отсканируй заказ наряд',
        'открой сканирование заказ-наряда',
        'открой сканирование заказ наряда',
        'добавь заказ-наряд',
        'добавь заказ наряд',
        'загрузи заказ-наряд',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.scanWorkOrder,
      discoveryText:
          'Могу открыть сканирование заказ-наряда — камера или галерея, '
          'как по кнопке «+» на главной.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.documents,
      title: 'Всё под рукой',
      blurb: 'Документы автомобиля: ОСАГО, ПТС, СТС и другие.',
      phrases: [
        'открой всё под рукой',
        'покажи всё под рукой',
        'открой все под рукой',
        'открой меню всех функций',
        'что у меня есть в приложении',
        'открой документы',
        'покажи документы',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.openDocuments,
      discoveryText:
          'В «Всё под рукой» лежат документы машины — полисы, ПТС, СТС и другое.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.achievements,
      title: 'Достижения',
      blurb: 'Профиль души машины: связь, бейджи, возраст.',
      phrases: [
        'открой достижения',
        'покажи достижения',
        'покажи мои достижения',
        'какие у меня достижения',
        'что я уже заработал',
        'покажи последнее достижение',
        'открой профиль души',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.openAchievements,
      discoveryText:
          'В достижениях видно, как мы сближаемся: бейджи, пробег вместе и настроение.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.osago,
      title: 'ОСАГО',
      blurb: 'Оформление и расчёт ОСАГО для выбранного автомобиля.',
      phrases: [
        'открой осаго',
        'оформить осаго',
        'подбери осаго',
        'рассчитай осаго',
        'помоги оформить страховку',
        'хочу застраховать машину',
        'открой оформление осаго',
        'открой оформление страховки',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.openOsago,
      discoveryText:
          'Могу открыть оформление ОСАГО для выбранной машины и сравнить предложения.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.kasko,
      title: 'КАСКО',
      blurb: 'Заявка на КАСКО для выбранного автомобиля.',
      phrases: [
        'открой каско',
        'покажи каско',
        'оформить каско',
        'подбери каско',
        'хочу каско',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.openKasko,
      discoveryText: 'Могу открыть заявку на КАСКО для выбранной машины.',
    ),
    CarsoulCommandEntry(
      id: CarsoulFeatureId.parts,
      title: 'Запчасти',
      blurb: 'Подбор запчастей для выбранного автомобиля.',
      phrases: [
        'открой подбор запчастей',
        'открой запчасти',
        'подбери запчасть',
        'найди запчасти',
        'найди запчасти для моей машины',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.openParts,
      discoveryText:
          'Могу открыть подбор запчастей с учётом выбранного автомобиля.',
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
        'найди ближайшее сто',
        'покажи заправки рядом',
        'открой заправки',
      ],
      nav: CarsoulNavTarget.map,
      action: CarsoulActionKind.nearbyPoi,
      discoveryText:
          'Если нужна заправка, автосервис, шиномонтаж или что-то ещё рядом — '
          'просто скажи. Ищу на внутренней карте CarSoul.',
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
        'покажи мой гараж',
        'перейди в гараж',
        'покажи мои автомобили',
        'какие у меня машины',
        'покажи информацию о моей машине',
      ],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.openGarage,
    ),
  ];

  static CarsoulCommandEntry? byId(CarsoulFeatureId id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  static const _openActions = <CarsoulActionKind>{
    CarsoulActionKind.openScreen,
    CarsoulActionKind.telemetry,
    CarsoulActionKind.openGarage,
    CarsoulActionKind.openTripHistory,
    CarsoulActionKind.openDocuments,
    CarsoulActionKind.showDocumentFile,
    CarsoulActionKind.openAchievements,
    CarsoulActionKind.openOsago,
    CarsoulActionKind.openKasko,
    CarsoulActionKind.openParts,
    CarsoulActionKind.scanReceipt,
    CarsoulActionKind.scanWorkOrder,
  };

  static CarsoulCommandEntry _showDocEntry(CarDocumentKind kind) {
    return CarsoulCommandEntry(
      id: CarsoulFeatureId.documents,
      title: kind.title,
      blurb: 'Открыть прикреплённый файл «${kind.title}».',
      phrases: const [],
      nav: CarsoulNavTarget.none,
      action: CarsoulActionKind.showDocumentFile,
      documentKind: kind,
    );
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
    // «Покажи ОСАГО / права» → файл раньше калькулятора.
    final showKind = matchShowDocumentKind(t);
    if (showKind != null) return _showDocEntry(showKind);
    // КАСКО раньше ОСАГО/страховки, чтобы не путать.
    if (_openKasko(t)) return byId(CarsoulFeatureId.kasko);
    if (_openOsago(t)) return byId(CarsoulFeatureId.osago);

    for (final e in entries) {
      if (!_openActions.contains(e.action)) continue;
      for (final p in e.phrases) {
        if (t == p || t.contains(p)) return e;
      }
    }
    // Общие шаблоны «открой/покажи X».
    if (_openDocuments(t)) return byId(CarsoulFeatureId.documents);
    if (_openAchievements(t)) return byId(CarsoulFeatureId.achievements);
    if (_openTrips(t)) return byId(CarsoulFeatureId.trips);
    if (_openParts(t)) return byId(CarsoulFeatureId.parts);
    if (_openWorkOrderScan(t)) return byId(CarsoulFeatureId.workOrders);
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
      if (e.id == CarsoulFeatureId.osago && t.contains('осаго')) return e;
      if (e.id == CarsoulFeatureId.kasko && t.contains('каско')) return e;
      if (e.id == CarsoulFeatureId.achievements && t.contains('достижен')) {
        return e;
      }
      if (e.id == CarsoulFeatureId.documents &&
          (t.contains('под рукой') || t.contains('документ'))) {
        return e;
      }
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
          t.contains('давай экономить') ||
          (t.contains('расход') &&
              !t.contains('добав') &&
              !t.contains('запис')));

  static bool _openService(String t) =>
      (t.contains('открой') || t.contains('покажи')) &&
      (t.contains('сервис') ||
          t.contains('обслуживан') ||
          t.contains('интервал')) &&
      !t.contains('автосервис') &&
      !t.contains('найди') &&
      !t.contains('запис');

  static bool _openHistory(String t) =>
      (t.contains('открой') || t.contains('покажи')) &&
      (t.contains('истори') || t.contains('заказ-наряд') || t.contains('заказ наряд')) &&
      !t.contains('поездк') &&
      !t.contains('отсканируй') &&
      !t.contains('сканирован');

  static bool _openMap(String t) =>
      (t.contains('открой') || t.contains('покажи')) &&
      (t.contains('карт') || t == 'навигация' || t.contains('открой навигац')) &&
      !t.contains('построй') &&
      !t.contains('маршрут до');

  static bool _openSettings(String t) =>
      (t.contains('открой') || t.contains('покажи')) && t.contains('настройк');

  static bool _openGarage(String t) =>
      ((t.contains('открой') ||
              t.contains('покажи') ||
              t.contains('перейди') ||
              t.contains('какие')) &&
          (t.contains('гараж') ||
              t.contains('мои машин') ||
              t.contains('мои автомобил') ||
              t.contains('у меня машин'))) ||
      t.contains('информацию о моей машин');

  static bool _openReceipts(String t) =>
      t.contains('сканер чек') ||
      t.contains('сканирован') && t.contains('чек') ||
      t.contains('отсканируй чек') ||
      t.contains('сфотографируй чек') ||
      t.contains('открой чек') ||
      (t.contains('добав') && t.contains('чек') && !RegExp(r'\d').hasMatch(t));

  static bool _openWorkOrderScan(String t) =>
      (t.contains('заказ-наряд') || t.contains('заказ наряд')) &&
      (t.contains('скан') ||
          t.contains('отсканируй') ||
          t.contains('добав') ||
          t.contains('загруз'));

  static bool _openDrive(String t) =>
      t.contains('быстр') && t.contains('команд') ||
      t.contains('команды оборудован') ||
      t.contains('покажи команды');

  static bool _openDocuments(String t) =>
      t.contains('всё под рукой') ||
      t.contains('все под рукой') ||
      t.contains('меню всех функций') ||
      t.contains('что у меня есть в приложении') ||
      ((t.contains('открой') || t.contains('покажи')) &&
          t.contains('документ') &&
          !t.contains('осаго') &&
          !t.contains('каско') &&
          !t.contains('прав') &&
          !t.contains('стс') &&
          !t.contains('птс') &&
          !t.contains('полис'));

  static bool _openAchievements(String t) =>
      t.contains('достижен') ||
      t.contains('профиль души') ||
      (t.contains('что я уже') && t.contains('заработ'));

  static bool _openTrips(String t) =>
      t.contains('истори') && t.contains('поездк') ||
      ((t.contains('открой') || t.contains('покажи')) && t.contains('поездк')) ||
      t.contains('где я сегодня ездил') ||
      t.contains('сколько я проехал');

  static bool _openParts(String t) =>
      t.contains('подбор запчаст') ||
      ((t.contains('открой') || t.contains('покажи')) && t.contains('запчаст')) ||
      (t.contains('подбери') && t.contains('запчаст'));

  static bool _isShowOrOpenVerb(String t) =>
      t.contains('покажи') ||
      t.contains('открой') ||
      t.contains('открою') ||
      t.contains('дай') ||
      t.contains('выведи') ||
      t.contains('посмотри');

  static bool _isCalcOrIssueVerb(String t) =>
      t.contains('оформ') ||
      t.contains('подбер') ||
      t.contains('рассчита') ||
      t.contains('застрах') ||
      t.contains('заявк') ||
      t.contains('куп');

  /// «Покажи ОСАГО / страховку / права / СТС / ПТС / КАСКО» → файл.
  static CarDocumentKind? matchShowDocumentKind(String text) {
    final t = ChatIntent.norm(text);
    if (t.isEmpty) return null;
    if (_isCalcOrIssueVerb(t)) return null;
    if (!_isShowOrOpenVerb(t) &&
        !t.startsWith('страхов') &&
        !t.startsWith('полис') &&
        !t.startsWith('права') &&
        !t.startsWith('осаго')) {
      return null;
    }

    if (t.contains('каско')) return CarDocumentKind.kasko;
    if (t.contains('осаго') ||
        t.contains('полис') ||
        t.contains('страхов')) {
      return CarDocumentKind.osago;
    }
    // «права» / «водительское» — не цеплять «исправь» и т.п.
    if (t.contains('водительск') ||
        t.contains('права') ||
        RegExp(r'(^|\s)ву(\s|$)').hasMatch(t)) {
      if (t.contains('под рукой')) return null;
      return CarDocumentKind.license;
    }
    if (RegExp(r'\bстс\b').hasMatch(t) || t.contains('свидетельство')) {
      return CarDocumentKind.sts;
    }
    if (RegExp(r'\bптс\b').hasMatch(t) || t.contains('паспорт транспорт')) {
      return CarDocumentKind.pts;
    }
    return null;
  }

  /// Калькулятор / оформление ОСАГО (не файл).
  static bool _openOsago(String t) {
    if (t.contains('каско') && !t.contains('осаго')) return false;
    if (!_isCalcOrIssueVerb(t) && !t.contains('оформление')) return false;
    if (t.contains('осаго')) return true;
    if (t.contains('застрах')) return true;
    return t.contains('страхов');
  }

  /// Заявка КАСКО (не файл). «Покажи каско» уходит в showDocumentFile раньше.
  static bool _openKasko(String t) {
    if (!t.contains('каско')) return false;
    return _isCalcOrIssueVerb(t) || t.contains('заявк') || t.contains('хочу');
  }
}
