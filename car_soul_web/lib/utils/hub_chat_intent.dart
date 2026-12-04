/// Slim Hub chat intents beyond parts (Android ChatIntent subset).
enum HubChatIntent {
  economy,
  parking,
  sto,
  service,
  mapHome,
  mapWork,
  none,
}

HubChatIntent detectHubChatIntent(String text) {
  final t = text.trim().toLowerCase().replaceAll('ё', 'е');
  if (t.isEmpty) return HubChatIntent.none;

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
  ])) {
    return HubChatIntent.service;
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
