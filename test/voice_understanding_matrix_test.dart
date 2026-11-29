import 'package:car_soul_flutter/models/car_document.dart';
import 'package:car_soul_flutter/navigation/navigation_voice.dart';
import 'package:car_soul_flutter/services/carsoul_command_registry.dart';
import 'package:car_soul_flutter/services/chat_message_router.dart';
import 'package:car_soul_flutter/services/conversation_intelligence.dart';
import 'package:car_soul_flutter/services/music_voice_query.dart';
import 'package:car_soul_flutter/services/voice_action_router.dart';
import 'package:car_soul_flutter/services/voice_dialog_context.dart';
import 'package:car_soul_flutter/services/voice_intent_resolver.dart';
import 'package:car_soul_flutter/utils/galileo_remote_command_local.dart';
import 'package:flutter_test/flutter_test.dart';

/// Таблица живых фраз: что машина должна понять из сказанного.
/// Голос и текст идут одним путём, поэтому проверяется разбор строки.

const _nav = ChatMessageRoute.navigationAsk;
const _music = ChatMessageRoute.musicControl;
const _remote = ChatMessageRoute.localRemoteCommand;
const _open = ChatMessageRoute.openScreen;
const _sos = ChatMessageRoute.sos;
const _trip = ChatMessageRoute.tripRecord;
const _weather = ChatMessageRoute.localWeather;
const _wear = ChatMessageRoute.localWear;
const _parts = ChatMessageRoute.partsSearch;
const _reports = ChatMessageRoute.localReports;
const _expense = ChatMessageRoute.localServiceExpense;
const _reminder = ChatMessageRoute.planReminder;
const _interval = ChatMessageRoute.serviceIntervalUpdate;
const _caps = ChatMessageRoute.appCapabilities;
const _telemetry = ChatMessageRoute.localTelemetry;

class _Case {
  const _Case(
    this.phrase,
    this.does, {
    this.dest,
    this.mode,
    this.app,
    this.talk = false,
    this.never = const [],
  });

  final String phrase;

  /// Дела по порядку. Пусто — чистый разговор, выполнять нечего.
  final List<ChatMessageRoute> does;

  /// Что должно уйти на карту и в геокодер.
  final String? dest;
  final NavAskMode? mode;

  /// Экран или переключатель, если дело — открыть раздел.
  final CarsoulAppAction? app;

  /// Рядом с делом есть разговор, на который тоже надо ответить.
  final bool talk;

  /// Маршруты, которые эта фраза запускать не должна.
  final List<ChatMessageRoute> never;
}

ChatRouteContext _ctx(String text) => ChatRouteContext(
      text: text,
      eveningAwaitingTripReply: false,
      hasPendingNewsArticle: false,
      inDiagnosticSession: false,
      carName: 'Птичка',
    );

const _talkRoutes = {
  ChatMessageRoute.aiAssistant,
  ChatMessageRoute.casualGreeting,
};

void _check(_Case c) {
  final plan = ChatMessageRouter.plan(_ctx(c.phrase));
  final did = plan.actionRoutes;

  if (c.does.isEmpty && c.never.isEmpty) {
    expect(did, isEmpty, reason: 'дел быть не должно');
    expect(_talkRoutes, contains(plan.primaryRoute));
    expect(plan.composite, isFalse);
    // Разговор не трогает ни карту, ни плеер, ни блок машины, ни экраны.
    expect(NavigationVoice.looksLikeRouteRequest(c.phrase), isFalse);
    expect(VoiceActionRouter.resolve(c.phrase).isMusic, isFalse);
    expect(ChatMessageRouter.mayBeVehicleCommand(c.phrase), isFalse);
    expect(CarsoulCommandRegistry.matchOpenOrAction(c.phrase), isNull);
    return;
  }
  for (final r in c.never) {
    expect(did, isNot(contains(r)), reason: 'лишнее дело $r');
    expect(plan.primaryRoute, isNot(r));
  }
  if (c.does.isEmpty) return;

  expect(did, c.does);
  expect(plan.primaryRoute, isNot(isIn(_talkRoutes)));
  expect(plan.talk.isNotEmpty, c.talk, reason: 'разговорная часть');
  if (c.does.length > 1 || c.talk) {
    expect(plan.composite, isTrue, reason: 'части выполняются по очереди');
  }

  if (c.dest != null) {
    final clause = plan.actions.firstWhere((a) => a.route == _nav);
    // На карту уходит только место — и из части фразы, и из фразы целиком.
    expect(NavigationVoice.taskQuery(clause.text), c.dest);
    expect(NavigationVoice.taskQuery(c.phrase), c.dest);
    if (c.mode != null) expect(clause.destination?.mode, c.mode);
  }
  if (c.app != null) {
    final clause = plan.actions.firstWhere((a) => a.route == _open);
    expect(CarsoulCommandRegistry.matchOpenOrAction(clause.text)?.app, c.app);
  }
}

const _navigation = <_Case>[
  _Case('поехали домой', [_nav], dest: 'домой', mode: NavAskMode.route),
  _Case('Поехали на работу', [_nav], dest: 'работа'),
  _Case('отвези меня на дачу', [_nav], dest: 'дача'),
  _Case('проложи маршрут к маме', [_nav], dest: 'мама'),
  _Case('давай домой', [_nav], dest: 'домой'),
  _Case('домой отвези', [_nav], dest: 'домой'),
  _Case('построй маршрут до улицы Ленина 5', [_nav], dest: 'улица Ленина 5'),
  _Case('поехали на Ленина 5', [_nav], dest: 'Ленина 5'),
  _Case('до Ленина 5 маршрут построй', [_nav], dest: 'Ленина 5'),
  _Case('на Садовую 12', [_nav], dest: 'Садовую 12', mode: NavAskMode.route),
  _Case(
    'улица Гагарина 12 корпус 2',
    [_nav],
    dest: 'улица Гагарина 12 корпус 2',
    mode: NavAskMode.find,
  ),
  _Case('улица шереметевская', [_nav], dest: 'улица шереметевская'),
  _Case('огородный проезд', [_nav], dest: 'огородный проезд'),
  _Case('проспект Мира, 10а', [_nav], dest: 'проспект Мира, 10а'),
  _Case('ул. Гагарина, д. 5', [_nav], dest: 'улица Гагарина, дом 5'),
  _Case(
    'найди адрес Садовая 12',
    [_nav],
    dest: 'Садовая 12',
    mode: NavAskMode.find,
  ),
  _Case(
    'покажи на карте улицу Пушкина 10',
    [_nav],
    dest: 'улица Пушкина 10',
    mode: NavAskMode.find,
  ),
  _Case(
    'где находится проспект Мира 10',
    [_nav],
    dest: 'проспект Мира 10',
    mode: NavAskMode.find,
  ),
  _Case(
    'отвези меня в аэропорт Шереметьево',
    [_nav],
    dest: 'аэропорт Шереметьево',
  ),
  _Case('как проехать к вокзалу', [_nav], dest: 'вокзалу'),
  _Case('хочу поехать в центр', [_nav], dest: 'центр'),
  _Case(
    'мне нужно в Казань на улицу Баумана 20',
    [_nav],
    dest: 'Казань, улица Баумана 20',
  ),
  _Case(
    'поехали в Москву, улица Тверская 7',
    [_nav],
    dest: 'Москву, улица Тверская 7',
  ),
  _Case(
    'построй маршрут до ближайшей заправки',
    [_nav],
    dest: 'ближайшей заправки',
  ),
  _Case(
    'построй маршрут до улицы Ленина 5, пожалуйста',
    [_nav],
    dest: 'улица Ленина 5',
  ),
  _Case(
    'Птичка, отвези меня домой, пожалуйста',
    [_nav],
    dest: 'домой',
  ),
  // Короткие просьбы о местах: текст уходит на карту как раньше.
  _Case('найди ближайшую заправку', [_nav]),
  _Case('заправка', [_nav]),
  _Case('отмени маршрут', [_nav]),
  _Case('сколько осталось ехать', [_nav]),
];

const _music_ = <_Case>[
  _Case('включи музыку', [_music]),
  _Case('поставь Rammstein', [_music]),
  _Case('Птичка, включи Rammstein', [_music]),
  _Case('пауза', [_music]),
  _Case('следующий трек', [_music]),
  _Case('сделай погромче', [_music]),
  _Case('выключи музыку', [_music]),
  _Case('включи музыку пожалуйста', [_music]),
];

const _car = <_Case>[
  _Case('заведи машину', [_remote]),
  _Case('запусти двигатель', [_remote]),
  _Case('включи прогрев', [_remote]),
  _Case('заглуши двигатель', [_remote]),
  _Case('прогрей салон до 20 градусов', [_remote]),
  _Case('закрой двери', [_remote]),
  _Case('открой двери', [_remote]),
  _Case('заблокируй двигатель', [_remote]),
  _Case('запуск двигателя', [_remote]),
  _Case('Птичка, заглуши двигатель, пожалуйста', [_remote]),
  _Case('вызови SOS', [_sos]),
  _Case('привет, срочно вызови sos', [_sos]),
  _Case('начни запись поездки', [_trip]),
  _Case('заверши поездку', [_trip]),
];

const _screens = <_Case>[
  _Case('открой карту', [_open]),
  _Case('открой экономику', [_open]),
  _Case('покажи сервис', [_open]),
  _Case('открой историю', [_open]),
  _Case('открой настройки', [_open]),
  _Case('открой мой гараж', [_open]),
  _Case('покажи достижения', [_open]),
  _Case('покажи мои поездки', [_open]),
  _Case('открой всё под рукой', [_open]),
  _Case('открой быстрые команды', [_open]),
  _Case('открой подбор запчастей', [_open]),
  _Case('покажи ОСАГО', [_open]),
  _Case('покажи права', [_open]),
  _Case('покажи стс', [_open]),
  _Case('покажи птс', [_open]),
  _Case('рассчитай осаго', [_open]),
  _Case('подбери каско', [_open]),
  _Case('отсканируй чек', [_open]),
  _Case('отсканируй заказ-наряд', [_open]),
  // Экраны и переключатели, у которых раньше была только кнопка.
  _Case('давай экономить', [_open], app: CarsoulAppAction.economySaveMenu),
  _Case('покажи цены на бензин', [_open], app: CarsoulAppAction.fuelDeals),
  _Case('где дешевле заправиться', [_open], app: CarsoulAppAction.fuelDeals),
  _Case('сравни страховки', [_open], app: CarsoulAppAction.insuranceDeals),
  _Case(
    'открой калькулятор осаго',
    [_open],
    app: CarsoulAppAction.osagoCalculator,
  ),
  _Case('покажи экономию', [_open], app: CarsoulAppAction.savings),
  _Case('открой историю заправок', [_open], app: CarsoulAppAction.fuelDetail),
  _Case(
    'покажи расходы на ремонт',
    [_open],
    app: CarsoulAppAction.maintenanceExpenses,
  ),
  _Case(
    'покажи расходы на парковку',
    [_open],
    app: CarsoulAppAction.expenseParking,
  ),
  _Case(
    'покажи платные дороги',
    [_open],
    app: CarsoulAppAction.expenseTollRoads,
  ),
  _Case('покажи налоги', [_open], app: CarsoulAppAction.expenseTaxes),
  _Case('покажи расходы на мойку', [_open], app: CarsoulAppAction.expenseWash),
  _Case('покажи штрафы', [_open], app: CarsoulAppAction.expenseFines),
  _Case(
    'покажи расходы на страховку',
    [_open],
    app: CarsoulAppAction.expenseInsurance,
  ),
  _Case('запиши меня на СТО', [_open], app: CarsoulAppAction.serviceStations),
  _Case(
    'хочу пройти техосмотр',
    [_open],
    app: CarsoulAppAction.inspectionStations,
  ),
  _Case('вызови эвакуатор', [_open], app: CarsoulAppAction.evacuator),
  _Case('смени машину', [_open], app: CarsoulAppAction.carSelection),
  _Case('переключись на Ниву', [_open], app: CarsoulAppAction.carSelection),
  _Case('добавь новую машину', [_open], app: CarsoulAppAction.addCar),
  _Case('открой данные автомобиля', [_open], app: CarsoulAppAction.carDetails),
  _Case('открой семейный доступ', [_open], app: CarsoulAppAction.familyAccess),
  _Case('открой наш путь', [_open], app: CarsoulAppAction.ourPath),
  _Case(
    'покажи возможности трекера',
    [_open],
    app: CarsoulAppAction.trackerBenefits,
  ),
  _Case('покажи друзей', [_open], app: CarsoulAppAction.garageFriends),
  _Case('открой чаты гаража', [_open], app: CarsoulAppAction.garageChats),
  _Case('открой личный кабинет', [_open], app: CarsoulAppAction.userAccount),
  _Case('заполни осаго', [_open], app: CarsoulAppAction.editDocument),
  _Case('на главную', [_open], app: CarsoulAppAction.homeHub),
  _Case('открой чат', [_open], app: CarsoulAppAction.openChat),
  _Case('очисти чат', [_open], app: CarsoulAppAction.clearChat),
  _Case('закрой день', [_open], app: CarsoulAppAction.closeDay),
  _Case('обнови пробег', [_open], app: CarsoulAppAction.odometerEntry),
  _Case('открой меню sos', [_open], app: CarsoulAppAction.sosSheet),
  _Case('закрой плеер', [_open], app: CarsoulAppAction.musicClose),
  _Case('открой сканер', [_open], app: CarsoulAppAction.scanChooser),
  _Case('включи озвучку', [_open], app: CarsoulAppAction.voiceReplyOn),
  _Case('отвечай текстом', [_open], app: CarsoulAppAction.voiceReplyOff),
  _Case(
    'включи голосовой режим',
    [_open],
    app: CarsoulAppAction.voiceDialogOn,
  ),
  _Case('хватит слушать', [_open], app: CarsoulAppAction.voiceDialogOff),
  _Case('включи голос навигатора', [_open], app: CarsoulAppAction.navVoiceOn),
  _Case(
    'выключи голосовые подсказки',
    [_open],
    app: CarsoulAppAction.navVoiceOff,
  ),
  _Case('включи тёмную тему', [_open], app: CarsoulAppAction.themeDark),
  _Case('поставь светлую тему', [_open], app: CarsoulAppAction.themeLight),
  _Case(
    'поставь тему как в системе',
    [_open],
    app: CarsoulAppAction.themeSystem,
  ),
  _Case('показывай пробег в милях', [_open], app: CarsoulAppAction.unitsMiles),
  _Case('переключи на километры', [_open], app: CarsoulAppAction.unitsKm),
  _Case(
    'включи все уведомления',
    [_open],
    app: CarsoulAppAction.notificationsAll,
  ),
  _Case(
    'оставь только важные уведомления',
    [_open],
    app: CarsoulAppAction.notificationsMedium,
  ),
  _Case('выключи уведомления', [_open], app: CarsoulAppAction.notificationsOff),
  _Case('включи уведомления sos', [_open], app: CarsoulAppAction.sosNotifyOn),
  _Case('я правша', [_open], app: CarsoulAppAction.buttonsRight),
  _Case('кнопки под левую руку', [_open], app: CarsoulAppAction.buttonsLeft),
  _Case('переключи карту на яндекс', [_open], app: CarsoulAppAction.mapYandex),
  _Case('переключи карту на 2гис', [_open], app: CarsoulAppAction.map2gis),
  _Case('поставь карту osm', [_open], app: CarsoulAppAction.mapOsm),
  _Case('включи 3d карту', [_open], app: CarsoulAppAction.map3dOn),
  _Case('выключи 3д карту', [_open], app: CarsoulAppAction.map3dOff),
  _Case(
    'включи усиленный контроль',
    [_open],
    app: CarsoulAppAction.enhancedControlOn,
  ),
  _Case('проверь обновления', [_open], app: CarsoulAppAction.appUpdate),
  _Case('поделись приложением', [_open], app: CarsoulAppAction.shareApp),
  _Case(
    'повтори знакомство с приложением',
    [_open],
    app: CarsoulAppAction.featureTour,
  ),
  _Case(
    'открой политику конфиденциальности',
    [_open],
    app: CarsoulAppAction.privacyPolicy,
  ),
  _Case('открой фазы разработки', [_open], app: CarsoulAppAction.phases),
  _Case('выйди из аккаунта', [_open], app: CarsoulAppAction.logout),
  _Case('смени пароль', [_open], app: CarsoulAppAction.settingsPassword),
  _Case('напиши в поддержку', [_open], app: CarsoulAppAction.settingsSupport),
  _Case('хочу оставить отзыв', [_open], app: CarsoulAppAction.settingsFeedback),
  _Case(
    'открой подписку',
    [_open],
    app: CarsoulAppAction.settingsSubscription,
  ),
  _Case('смени голос', [_open], app: CarsoulAppAction.settingsVoice),
  _Case(
    'открой экстренные контакты',
    [_open],
    app: CarsoulAppAction.settingsSosContacts,
  ),
];

const _questionsAndEntries = <_Case>[
  _Case('какая погода завтра', [_weather]),
  _Case('когда менять масло', [_wear]),
  _Case('привет, когда менять масло?', [_wear]),
  _Case('включено ли зажигание?', [_telemetry]),
  _Case('найди колодки', [_parts]),
  _Case('какой у нас средний расход топлива за неделю', [_reports]),
  _Case('Запиши заправку', [_expense]),
  _Case('Напомни поменять масло', [_reminder]),
  _Case('поставь интервал масла на 7000', [_interval]),
  _Case('что ты умеешь', [_caps]),
];

const _smallTalk = <_Case>[
  _Case('привет', []),
  _Case('как дела?', []),
  _Case('спасибо', []),
  _Case('доброе утро, Птичка', []),
  _Case('вчера музыка была классная', []),
  _Case('я вчера слушал Rammstein', []),
  _Case('не включай музыку', []),
  _Case('какую музыку ты любишь?', []),
  _Case('я живу на Ленина, кстати', []),
  _Case('я живу на Ленина, кстати, а ты как?', []),
  _Case('не надо никуда ехать', []),
  _Case('вчера ездил на дачу, устал', []),
  _Case('мы вчера поехали домой поздно', []),
  _Case('жена сказала: поехали домой', []),
  _Case('мне нравится эта улица', []),
  _Case('двигатель вчера странно завёлся', []),
  _Case('не заводи машину', []),
  _Case('вчера заводил машину на морозе', []),
  _Case('я сегодня работаю до 20', []),
  _Case('права я забыл дома', []),
  _Case('вчера открывал карту и ничего не нашёл', []),
  _Case('не надо открывать настройки', []),
  _Case('мне сегодня грустно', []),
  _Case('ты у меня самая лучшая', []),
];

const _nearMiss = <_Case>[
  _Case('завтра поедем на дачу', [], never: [_nav]),
  _Case('на улице 5 градусов', [], never: [_nav]),
  _Case('устал ехать в пробке', [], never: [_nav]),
  _Case('расскажи про улицу Ленина', [], never: [_nav]),
  _Case('сколько стоит мойка', [], never: [_nav]),
  _Case('покажи расходы за 2024 год', [], never: [_nav]),
  _Case('какой маршрут мы вчера проехали', [], never: [_nav]),
  _Case('ты умеешь включать музыку?', [], never: [_music]),
  _Case('включи тёмную тему', [_open], never: [_music]),
  _Case('включи прогрев', [_remote], never: [_music]),
  _Case('выключи музыку в машине', [_music], never: [_remote]),
  _Case('старт продаж перенесли', [], never: [_remote]),
  _Case('проверь стартер', [], never: [_remote]),
  _Case('запусти поиск автосервиса', [], never: [_remote]),
  _Case('почему вчера не завёлся двигатель?', [], never: [_remote]),
  _Case('когда техосмотр', [], never: [_open]),
  _Case('я потерял права', [], never: [_open]),
  _Case('Покажи последние заправки', [_reports], never: [_open]),
];

const _mixed = <_Case>[
  _Case('привет, включи музыку', [_music]),
  _Case('спасибо, теперь открой настройки', [_open]),
  _Case(
    'я так устал сегодня, включи музыку и поехали домой',
    [_music, _nav],
    dest: 'домой',
    talk: true,
  ),
  _Case(
    'слушай, день был тяжёлый, отвези меня домой',
    [_nav],
    dest: 'домой',
    talk: true,
  ),
  _Case('включи музыку, а то скучно', [_music], talk: true),
  _Case('открой карту и включи музыку', [_open, _music]),
  _Case(
    'заведи машину и поехали на работу',
    [_remote, _nav],
    dest: 'работа',
  ),
  _Case(
    'привет, как дела? построй маршрут до аэропорта',
    [_nav],
    dest: 'аэропорта',
    talk: true,
  ),
  _Case(
    'поехали на Ленина 5, а по дороге включи музыку',
    [_nav, _music],
    dest: 'Ленина 5',
  ),
  _Case(
    'включи музыку и запиши заправку на 2000 рублей',
    [_music, _expense],
  ),
  _Case(
    'вчера ездил на дачу, а сегодня отвези меня на работу',
    [_nav],
    dest: 'работа',
    talk: true,
  ),
  _Case(
    'не надо музыку, просто поехали домой',
    [_nav],
    dest: 'домой',
    talk: true,
    never: [_music],
  ),
  _Case(
    'открой экономику, покажи штрафы и включи тёмную тему',
    [_open, _open, _open],
  ),
  _Case('какая погода завтра и поехали домой', [_weather, _nav], dest: 'домой'),
  _Case(
    'привет! найди адрес улица Баумана 20 и включи музыку',
    [_nav, _music],
    dest: 'улица Баумана 20',
    mode: NavAskMode.find,
  ),
  _Case(
    'что-то холодно сегодня, включи прогрев',
    [_remote],
    talk: true,
  ),
  _Case(
    'мы сегодня едем к бабушке, построй маршрут до улицы Мира 3',
    [_nav],
    dest: 'улица Мира 3',
    talk: true,
  ),
  _Case(
    'знаешь, я вчера был на Садовой 12, а сейчас поехали на Ленина 5',
    [_nav],
    dest: 'Ленина 5',
    talk: true,
  ),
  _Case(
    'заглуши двигатель и закрой двери',
    [_remote, _remote],
  ),
  _Case(
    'покажи штрафы, а потом включи музыку',
    [_open, _music],
    app: CarsoulAppAction.expenseFines,
  ),
];

void _group(String name, List<_Case> cases) {
  group(name, () {
    for (final c in cases) {
      test(c.phrase, () => _check(c));
    }
  });
}

void main() {
  _group('навигация и адреса', _navigation);
  _group('музыка', _music_);
  _group('машина, SOS, запись поездки', _car);
  _group('экраны и переключатели', _screens);
  _group('вопросы и записи', _questionsAndEntries);
  _group('просто разговор', _smallTalk);
  _group('похоже на команду, но нет', _nearMiss);
  _group('несколько дел и разговор в одной фразе', _mixed);

  test('в таблице не меньше 120 фраз', () {
    final total = _navigation.length +
        _music_.length +
        _car.length +
        _screens.length +
        _questionsAndEntries.length +
        _smallTalk.length +
        _nearMiss.length +
        _mixed.length;
    expect(total, greaterThanOrEqualTo(120));
  });

  group('разбор фразы на части', () {
    test('приветствие, музыка и маршрут — три части', () {
      expect(
        VoiceText.splitClauses('Привет, включи музыку и поехали домой'),
        ['Привет', 'включи музыку', 'поехали домой'],
      );
    });

    test('адрес с запятой и корпусом не рвётся', () {
      expect(
        VoiceText.splitClauses('поехали на проспект Мира, 10а, корпус 2'),
        hasLength(1),
      );
    });

    test('название с союзом не рвётся', () {
      expect(VoiceText.splitClauses('включи Король и Шут'), hasLength(1));
    });

    test('придаточное остаётся с просьбой', () {
      expect(
        VoiceText.splitClauses('скажи, когда менять масло'),
        hasLength(1),
      );
    });

    test('команды без союза и запятых', () {
      expect(
        VoiceText.splitClauses('я устал поехали домой включи музыку'),
        ['я устал', 'поехали домой', 'включи музыку'],
      );
    });

    test('отказ и рассказ командой не считаются', () {
      expect(VoiceText.isNegated('не надо никуда ехать'), isTrue);
      expect(VoiceText.isNegated('не включай музыку'), isTrue);
      expect(VoiceText.isNarrative('вчера музыка была классная'), isTrue);
      expect(VoiceText.isNarrative('я живу на Ленина'), isTrue);
      expect(VoiceText.isNarrative('покажи, где я вчера ездил'), isFalse);
      expect(VoiceText.isLive('поехали домой'), isTrue);
    });
  });

  group('место назначения', () {
    test('в рассказе адрес не извлекается', () {
      expect(VoiceText.extractNavigation('я живу на Ленина 5'), isNull);
      expect(VoiceText.extractNavigation('вчера был на Садовой 12'), isNull);
      expect(VoiceText.extractNavigation('не надо на Ленина 5'), isNull);
    });

    test('«найди» и «поехали» различаются', () {
      expect(
        VoiceText.extractNavigation('найди адрес Ленина 5')?.mode,
        NavAskMode.find,
      );
      expect(
        VoiceText.extractNavigation('поехали на Ленина 5')?.mode,
        NavAskMode.route,
      );
    });

    test('число в конце — не всегда дом', () {
      expect(VoiceText.extractNavigation('найди колодки на 5 тысяч'), isNull);
      expect(VoiceText.extractNavigation('на громкость 5'), isNull);
    });

    test('ответ называет понятое место', () {
      final reply = NavigationVoice.reply(
        text: 'я устал, поехали на Ленина 5',
        carName: 'Птичка',
      );
      expect(reply, contains('Ленина 5'));
      expect(reply, isNot(contains('устал')));
    });
  });

  group('границы кириллических слов', () {
    test('СТС и ПТС узнаются как документы', () {
      expect(
        CarsoulCommandRegistry.matchShowDocumentKind('покажи стс'),
        CarDocumentKind.sts,
      );
      expect(
        CarsoulCommandRegistry.matchShowDocumentKind('покажи птс'),
        CarDocumentKind.pts,
      );
    });

    test('«старт» и «запуск» — только как короткая команда машине', () {
      expect(GalileoRemoteCommandLocal.resolve('старт'), 'start');
      expect(GalileoRemoteCommandLocal.resolve('запуск двигателя'), 'start');
      expect(GalileoRemoteCommandLocal.resolve('старт продаж'), isNull);
      expect(GalileoRemoteCommandLocal.resolve('проверь стартер'), isNull);
      expect(
        GalileoRemoteCommandLocal.resolve('запусти поиск автосервиса'),
        isNull,
      );
    });

    test('вежливость убирается из запроса музыки', () {
      final q = MusicVoiceParse.stripAddressAndPolite(
        'включи пожалуйста Кино',
      );
      expect(q, isNot(contains('пожалуйста')));
      expect(
        MusicVoiceParse.stripAddressAndPolite('будь добра включи Кино'),
        isNot(contains('добра')),
      );
    });

    test('приветствие узнаётся и без пробела после слова', () {
      expect(MusicVoiceParse.looksLikeGeneralConversation('привет'), isTrue);
      expect(MusicVoiceParse.looksLikeGeneralConversation('Привет!'), isTrue);
    });

    test('короткая просьба о месте с «мне» и «пожалуйста»', () {
      expect(
        NavigationVoice.looksLikeRouteRequest('мне заправку пожалуйста'),
        isTrue,
      );
    });

    test('команда приложению не запоминается как факт о владельце', () {
      expect(
        ConversationIntelligence.extractNote('запиши заправка сегодня утром'),
        isNull,
      );
    });
  });

  group('безопасность команд машине', () {
    const stories = [
      'двигатель вчера странно завёлся',
      'вчера заводил машину на морозе',
      'не заводи машину',
      'не надо глушить двигатель',
      'сосед вчера заблокировал машину во дворе',
      'я сегодня работаю до 20',
      'старт продаж перенесли',
    ];
    for (final s in stories) {
      test('«$s» блоку не отправляется', () {
        expect(GalileoRemoteCommandLocal.resolve(s.toLowerCase()), isNull);
        expect(ChatMessageRouter.isDriveCommand(s), isFalse);
        expect(ChatMessageRouter.mayBeVehicleCommand(s), isFalse);
        expect(
          ChatMessageRouter.resolve(_ctx(s)),
          isNot(ChatMessageRoute.localRemoteCommand),
        );
      });
    }

    test('SOS в любой части фразы остаётся SOS', () {
      final plan = ChatMessageRouter.plan(
        _ctx('включи музыку и вызови sos'),
      );
      expect(plan.primaryRoute, ChatMessageRoute.sos);
      expect(plan.composite, isFalse);
    });
  });

  group('уточнения не мешают понятным просьбам', () {
    late VoiceDialogContext ctx;
    setUp(() => ctx = VoiceDialogContext.instance..clear());
    tearDown(() => ctx.clear());

    for (final p in ['покажи штрафы', 'найди колодки', 'покажи права']) {
      test('«$p» — без вопроса «музыку или информацию?»', () {
        final r = VoiceIntentResolver.resolve(p, context: ctx);
        expect(r.kind, isNot(VoiceIntentKind.needsClarification));
        expect(ctx.hasPending, isFalse);
      });
    }

    test('рассказ со словом «что-то» не вызывает уточнение', () {
      final r = VoiceIntentResolver.resolve(
        'я вчера что-то включил и забыл выключить',
        context: ctx,
      );
      expect(r.kind, VoiceIntentKind.conversation);
      expect(ctx.hasPending, isFalse);
    });
  });
}
