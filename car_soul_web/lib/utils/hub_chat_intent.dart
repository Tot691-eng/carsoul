import 'parts_vocab.dart';

/// Slim Hub chat intents beyond parts (Android ChatIntent subset).
enum HubChatIntent {
  economy,
  parking,
  sto,
  service,
  mapHome,
  mapWork,
  driveControl,
  wearQuery,
  telemetryQuery,
  documents,
  routes,
  scan,
  repairs,
  achievements,
  none,
}

HubChatIntent detectHubChatIntent(String text) {
  final t = text.trim().toLowerCase().replaceAll('ё', 'е');
  if (t.isEmpty) return HubChatIntent.none;

  if (PartsVocab.isVehicleControlContext(text)) {
    return HubChatIntent.driveControl;
  }

  if (_containsAny(t, const ['парков', 'стоянк', 'где припарков'])) {
    return HubChatIntent.parking;
  }
  if (_containsAny(t, const [
        'сто рядом',
        'автосервис',
        'записаться на сто',
        'сервис рядом',
        'ближайшее сто',
        'ближайшие сто',
      ]) ||
      (t.contains('сто') && t.contains('ближайш'))) {
    return HubChatIntent.sto;
  }
  if (_containsAny(t, const [
    'обслуживан',
    'что по сервису',
    'когда менять',
    'график замен',
    'компонент',
    'износ',
    'ресурс',
    'до замены',
    'техобслуж',
    'регламент',
  ])) {
    return HubChatIntent.wearQuery;
  }
  if (_containsAny(t, const [
    'напряжен',
    'сколько вольт',
    'где ты',
    'где сейчас',
    'скорост',
    'зажиган',
    'телемат',
  ])) {
    return HubChatIntent.telemetryQuery;
  }
  if (_containsAny(t, const [
    'домой',
    'на дом',
    'маршрут домой',
    'поеду домой',
  ])) {
    return HubChatIntent.mapHome;
  }
  if (_containsAny(t, const [
    'на работу',
    'к работе',
    'маршрут на работу',
  ])) {
    return HubChatIntent.mapWork;
  }
  if (_containsAny(t, const [
    'экономик',
    'расход',
    'потратил',
    'заправил',
    'запиши',
    'чек',
    'сколько потратил',
    'платн дорог',
    'toll',
  ])) {
    return HubChatIntent.economy;
  }
  if (_containsAny(t, const [
    'открой сервис',
    'вкладка сервис',
    'экран сервис',
  ])) {
    return HubChatIntent.service;
  }
  if (_containsAny(t, const [
    'документ',
    'осаго',
    'каско',
    'права',
    'стс',
    'всё под рукой',
    'все под рукой',
  ])) {
    return HubChatIntent.documents;
  }
  if (_containsAny(t, const [
    'мои маршруты',
    'сохраненные маршруты',
    'сохранённые маршруты',
    'открой маршруты',
    'библиотека маршрутов',
  ])) {
    return HubChatIntent.routes;
  }
  if (_containsAny(t, const [
    'скан',
    'сканер',
    'распознай чек',
    'распознать документ',
    'ocr',
  ])) {
    return HubChatIntent.scan;
  }
  if (_containsAny(t, const [
    'ремонт',
    'заказ-наряд',
    'заказ наряд',
    'история ремонтов',
  ])) {
    return HubChatIntent.repairs;
  }
  if (_containsAny(t, const [
    'достижен',
    'ачивк',
    'наш путь',
    'бейдж',
  ])) {
    return HubChatIntent.achievements;
  }
  return HubChatIntent.none;
}

String hubChatIntentReply(HubChatIntent intent) {
  switch (intent) {
    case HubChatIntent.economy:
      return 'Открываю Экономику — расходы и категории. Без демо-цифр.';
    case HubChatIntent.parking:
      return 'Ищу ближайшие парковки (OSM, радиус 5 км).';
    case HubChatIntent.sto:
      return 'Открываю ближайшие СТО (OSM, радиус 10 км).';
    case HubChatIntent.service:
      return 'Открываю Сервис — график замен и рекомендации.';
    case HubChatIntent.mapHome:
      return 'Открываю карту. Точка «Дом» — из сохранённых мест, если есть.';
    case HubChatIntent.mapWork:
      return 'Открываю карту. Точка «Работа» — из сохранённых мест, если есть.';
    case HubChatIntent.driveControl:
      return 'Открываю пульт: завести, заглушить, двери — только реальные команды трекера.';
    case HubChatIntent.wearQuery:
      return ''; // локальный ответ в HubScreen
    case HubChatIntent.telemetryQuery:
      return ''; // локальный ответ в HubScreen
    case HubChatIntent.documents:
      return 'Открываю «Всё под рукой» — документы авто.';
    case HubChatIntent.routes:
      return 'Открываю сохранённые маршруты.';
    case HubChatIntent.scan:
      return 'Открываю сканер чеков и заказ-нарядов.';
    case HubChatIntent.repairs:
      return 'Открываю историю ремонтов.';
    case HubChatIntent.achievements:
      return 'Открываю достижения и «наш путь».';
    case HubChatIntent.none:
      return '';
  }
}

bool _containsAny(String text, List<String> needles) {
  for (final n in needles) {
    if (text.contains(n)) return true;
  }
  return false;
}