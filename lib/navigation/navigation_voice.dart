import '../services/carsoul_command_registry.dart';
import '../utils/chat_intent.dart';
import '../utils/voice_text.dart';
import 'route_path_commentary.dart';
import 'route_plan.dart';
import 'route_traffic_colors.dart';

/// Голосовые фразы навигации — без второго TTS-движка.
class NavigationVoice {
  NavigationVoice._();

  /// Просьба о маршруте или адресе в любой части фразы.
  static bool looksLikeRouteRequest(String text) {
    if (ChatIntent.norm(text).isEmpty) return false;
    // «Вчера построил маршрут», «не надо никуда ехать» — рассказ и отказ, не команда.
    for (final clause in VoiceText.meaningfulClauses(text)) {
      if (!VoiceText.isLive(clause)) continue;
      if (_clauseLooksLikeRoute(clause)) return true;
    }
    return false;
  }

  /// Только место назначения: без болтовни, вежливости и других команд.
  static NavDestination? destination(String text) {
    for (final clause in VoiceText.meaningfulClauses(text)) {
      if (!VoiceText.isLive(clause)) continue;
      final found = VoiceText.extractNavigation(clause);
      if (found != null) return found;
      if (!_clauseLooksLikeRoute(clause)) continue;
      final rest = VoiceText.stripNavLeadIn(clause);
      if (rest.trim().isEmpty) continue;
      final asksToFind = RegExp(r'^(найди|найти|поищи|покажи|где)(\s|$)')
          .hasMatch(ChatIntent.norm(clause));
      return NavDestination(
        destination: rest.trim(),
        mode: asksToFind ? NavAskMode.find : NavAskMode.route,
      );
    }
    final bare = ChatIntent.norm(text);
    if (looksLikePersonalPlaceQuery(bare)) {
      return NavDestination(destination: text.trim(), mode: NavAskMode.route);
    }
    if (looksLikeBarePlaceQuery(bare)) {
      return NavDestination(destination: text.trim(), mode: NavAskMode.find);
    }
    return null;
  }

  /// Что передать карте и геокодеру: только место назначения. Если точно
  /// выделить его не вышло — часть фразы с просьбой, без остальной болтовни.
  static String taskQuery(String text) {
    if (asksRemaining(text)) return text.trim();
    final precise = VoiceText.firstNavigation(text);
    if (precise != null) return precise.destination;
    for (final clause in VoiceText.meaningfulClauses(text)) {
      if (!VoiceText.isLive(clause)) continue;
      if (_clauseLooksLikeRoute(clause)) return clause.trim();
    }
    return text.trim();
  }

  static bool _clauseLooksLikeRoute(String text) {
    final t = ChatIntent.norm(text);
    if (t.isEmpty) return false;
    if (ChatIntent.isEconomyEntryRequest(text)) return false;
    if (VoiceText.extractNavigation(text) != null) return true;
    // «Какой маршрут мы вчера проехали» — вопрос о прошлом, ехать не просят.
    if (VoiceText.mentionsPast(text) &&
        !VoiceText.startsWithCommand(text) &&
        !VoiceText.endsWithCommand(text)) {
      return false;
    }
    // Экран или настройка («расходы на мойку», «запиши на СТО»,
    // «голос навигатора») и отчёт о тратах — не маршрут.
    if (CarsoulCommandRegistry.matchAppAction(text) != null) return false;
    if (ChatIntent.isExpenseReportQuery(text)) return false;
    // «открой сервис» — вкладка CarSoul, не маршрут до СТО.
    if ((t.contains('открой') || t.contains('открыть')) &&
        t.contains('сервис') &&
        !t.contains('автосервис') &&
        !t.contains('маршрут') &&
        !t.contains('азс') &&
        !t.contains('заправ')) {
      return false;
    }
    if (_has(t, ['отмени навига', 'останови навига', 'выключи навига'])) {
      return true;
    }
    if (_has(t, ['сколько осталось ехать', 'сколько осталось еха'])) return true;
    if (_has(t, ['альтернативн']) && _has(t, ['маршрут'])) return true;
    if (_has(t, ['маршрут', 'навигац', 'отвези', 'довези'])) return true;
    if (_has(t, ['поехали', 'поехать', 'поедем']) &&
        _has(t, ['домой', 'до дома', 'до работы'])) {
      return true;
    }
    if (_has(t, ['построй', 'проложи', 'проложить', 'построить', 'веди', 'съезди']) &&
        _has(t, ['до ', ' к ', ' на ', 'домой', 'заправ', 'азс', 'сто'])) {
      return true;
    }
    // «ближайшая заправка / АЗС / СТО» без слова «маршрут».
    if (_has(t, ['ближайш', 'рядом', 'поблизости', 'недалеко']) &&
        _hasPoiDestination(t)) {
      return true;
    }
    // Предлог — отдельным словом: «сколько » и «машина » кончаются на «к » и «на ».
    if (VoiceText.hasWord(t, 'до|к|ко|на') && _hasPoiDestination(t)) {
      return true;
    }
    // Коротко: «заправка», «АЗС», «СТО рядом».
    if (_isBarePoiDestination(t)) return true;
    // «найди адрес / улицу / проезд …» без POI-слов.
    if (_has(t, ['найди', 'найти', 'поищи', 'покажи', 'где']) &&
        _has(t, [
          'адрес',
          'улиц',
          'проезд',
          'проспект',
          'переул',
          'шоссе',
          'набереж',
          'бульвар',
        ])) {
      return true;
    }
    // Голый адрес без глагола: «улица Шереметьевская», «Огородный проезд».
    if (looksLikeBarePlaceQuery(t)) return true;
    // Ярлык из «Мои места»: «дом Бутова», «домой Каскады».
    if (looksLikePersonalPlaceQuery(t)) return true;
    return false;
  }

  /// Сохранённое место: «дом …», «домой …», «работа …» — не музыка и не чат.
  static bool looksLikePersonalPlaceQuery(String text) {
    final t = ChatIntent.norm(text);
    if (t.length < 3 || t.length > 90) return false;
    if (_has(t, ['музык', 'песн', 'трек', 'альбом', 'плейлист'])) {
      return false;
    }
    // «дом Бутова», «домой Южное», «дома Каскады».
    if (RegExp(
      r'^(?:домой|дом|дома|дому)\s+\S',
    ).hasMatch(t)) {
      return true;
    }
    // «работа Центр», «на работу Бутово».
    if (RegExp(
      r'^(?:на\s+работу|работу|работа|работы|офис)\s+\S',
    ).hasMatch(t)) {
      return true;
    }
    return false;
  }

  /// Короткий адрес/улица без «найди/поехали» — всё равно на карту, не в LLM.
  static bool looksLikeBarePlaceQuery(String text) {
    final t = ChatIntent.norm(text);
    if (t.length < 5 || t.length > 90) return false;
    final words = t.split(' ').where((e) => e.isNotEmpty).toList();
    if (words.isEmpty || words.length > 10) return false;
    if (looksLikePersonalPlaceQuery(t)) return true;
    if (_has(t, [
      'музык',
      'песн',
      'трек',
      'погод',
      'масло',
      'расскаж',
      'привет',
      'как дела',
      'заправ',
      'штраф',
      'осаго',
      // Климат / температура — не адрес («прогрей салон до 20», «на улице 5°»).
      'градус',
      'температур',
      'прогре',
      'салон',
      'обогрев',
      'печк',
    ])) {
      return false;
    }
    // Как VoiceText._streetStart: без предложного «улице» (погода, не адрес).
    final street = RegExp(
      r'(?:^|\s)(?:улица|улицу|ул\.?|проезд|пр-?д|проспект|пр-?т|'
      r'переул[ое]к|пер\.?|шоссе|набережн\w*|бульвар|б-?р)(?:\s|$|\.)',
    ).hasMatch(t);
    final house = RegExp(
      r'(?:^|\s)\d{1,4}[а-яa-z]?(?:\s*(?:к|корп|корпус|стр|строение)\.?\s*\d+)?(?:\s|$)',
    ).hasMatch(t);
    if (street) return true;
    // «Ленина 12» / «Садовая 5к1» — короткий топоним + дом.
    if (house && words.length <= 5) return true;
    return false;
  }

  static bool _hasPoiDestination(String t) {
    return t.contains('азс') ||
        t.contains('заправ') ||
        t.contains('бензоколон') ||
        t.contains('автосервис') ||
        t.contains('шиномонтаж') ||
        t.contains('автомойк') ||
        t.contains('мойк') ||
        t.contains('парковк') ||
        RegExp(r'(^|\s)сто(\s|$)').hasMatch(t) ||
        (t.contains('сервис') &&
            !t.contains('интервал') &&
            !(t.contains('открой') && !t.contains('авто')));
  }

  static bool _isBarePoiDestination(String t) {
    final s = t
        // `\b` в Dart не видит кириллицу — границы слова задаём явно.
        .replaceAll(VoiceText.word('пожалуйста|мне|давай'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s == 'азс' ||
        s == 'заправка' ||
        s == 'заправку' ||
        s == 'заправки' ||
        s == 'сто' ||
        s == 'автосервис' ||
        s == 'шиномонтаж' ||
        s == 'автомойка' ||
        s == 'мойка' ||
        s == 'парковка' ||
        s == 'парковку';
  }

  static bool cancels(String text) {
    final t = ChatIntent.norm(text);
    return _has(t, [
      'отмени навига',
      'останови навига',
      'выключи навига',
      'выключи маршрут',
      'отмени маршрут',
    ]);
  }

  /// Закрыть список найденных объектов без выбора (не стоп навигации).
  static bool dismissesSearchResults(String text) {
    final t = ChatIntent.norm(text);
    if (t.isEmpty) return false;
    if (cancels(text)) return false;
    // Не перехватывать «закрой музыку / экран …».
    if (t.contains('музык') ||
        t.contains('экран') ||
        t.contains('навига') ||
        t.contains('маршрут')) {
      return false;
    }
    if (t == 'отмена' ||
        t == 'отменить' ||
        t == 'не нужно' ||
        t == 'передумал' ||
        t == 'передумала') {
      return true;
    }
    return _has(t, [
      'закрой список',
      'закрыть список',
      'закрой результаты',
      'закрыть результаты',
      'отмени поиск',
      'отмена поиска',
      'не надо',
    ]);
  }

  static bool asksRemaining(String text) {
    final t = ChatIntent.norm(text);
    return _has(t, ['сколько осталось']);
  }

  /// Краткий ответ до построения (чат / ожидание геокодера).
  static String reply({required String text, required String carName}) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    if (cancels(text)) {
      return '$name останавливает навигацию.';
    }
    if (asksRemaining(text)) {
      return '$name пока считает дорогу — минутку.';
    }
    final dest = destination(text);
    if (dest == null) return '$name ищет адрес и строит маршрут.';
    // Называем место вслух: владелец слышит, что понято именно оно.
    if (dest.mode == NavAskMode.find) {
      return '$name ищет адрес на карте: ${dest.destination}.';
    }
    return '$name ищет адрес и строит маршрут: ${dest.destination}.';
  }

  /// После успешного построения маршрута.
  static String routeBuiltSpeech({
    required String carName,
    required RoutePlan selected,
    List<RoutePlan> alternatives = const [],
    String? destinationLabel,
  }) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    final mins = (selected.etaSeconds / 60).round().clamp(1, 9999);
    final dest = (destinationLabel ?? '').trim();
    final destPart = dest.isEmpty ? '' : ' до «$dest»';
    final n = alternatives.isNotEmpty ? alternatives.length : 1;
    final parts = <String>[];

    if (n >= 2) {
      parts.add(
        'Хозяин, я нашла $n ${_variantWord(n)}$destPart. '
        'Первый быстрее — примерно ${_etaPhrase(mins)}.',
      );
      final slower = _longerAlternative(selected, alternatives);
      if (slower != null) {
        final path = RoutePathCommentary.forPlan(slower);
        parts.add(
          'Второй немного длиннее${path.isEmpty ? '' : ': $path'}.',
        );
      }
      parts.add('Какой выбираем? Нажми вариант ещё раз, чтобы поехать.');
    } else {
      parts.add(
        'Маршрут$destPart построен. В пути примерно ${_etaPhrase(mins)}.',
      );
    }

    if (!selected.hasProviderTrafficColors) {
      parts.add('Данные о пробках по участкам временно недоступны.');
    } else if (RouteTrafficColors.hasSevereOrHeavy(selected)) {
      final hint = RouteTrafficColors.jamRoadHint(selected);
      if (hint != null && hint.isNotEmpty) {
        parts.add('На пути есть сильный затор: $hint.');
      } else {
        parts.add('На пути есть сильный затор.');
      }
    }

    return '$name: ${parts.join(' ')}';
  }

  static String musicOfferSpeech(String carName) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    return '$name: хозяин, маршрут построен. Может, включим музыку?';
  }

  static String musicAlreadySpeech(String carName) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    return '$name: музыка уже играет. Хочешь переключить композицию?';
  }

  static String musicNeedAccessSpeech(String carName) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    return '$name: чтобы управлять музыкой, сначала сними ограничение в карточке '
        'приложения, потом включи доступ к уведомлениям.';
  }

  static String musicNoAppsSpeech(String carName) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    return '$name: не вижу музыкальных приложений на телефоне.';
  }

  static String addressNotFound(String query, {required String carName}) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    final q = query.trim();
    return '$name не нашёл адрес «${q.isEmpty ? '…' : q}». Уточни улицу и дом '
        'или выбери вариант из списка.';
  }

  static String pickAddress(String carName) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    return '$name нашёл несколько похожих адресов. Выбери нужный.';
  }

  /// После подтверждения выбранного варианта маршрута.
  static String routeChosenSpeech({
    required String carName,
    required RoutePlan selected,
    String? destinationLabel,
  }) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    final mins = (selected.etaSeconds / 60).round().clamp(1, 9999);
    final km = selected.distanceM / 1000.0;
    final kmStr = km >= 100
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1).replaceAll('.', ',');
    final dest = (destinationLabel ?? '').trim();
    final destPart = dest.isEmpty ? '' : ' до «$dest»';
    final path = RoutePathCommentary.forPlan(selected);
    return '$name: хорошо, хозяин, поедем этим маршрутом$destPart. '
        '${path.isEmpty ? '' : '$path '} '
        'Около $kmStr километра, примерно ${_etaPhrase(mins)}. '
        'Я буду следить за дорогой.';
  }

  static String divergenceWarningSpeech({
    required String carName,
    required int meters,
  }) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    return '$name: машина далеко от телефона — примерно $meters метров. '
        'Веду по GPS владельца; машинку по маршруту не двигаю.';
  }

  /// Прибытие в конец маршрута — текст панели и голос.
  static String arrivedSpeech({
    required String carName,
    String? destinationLabel,
  }) {
    final name = carName.trim().isEmpty ? 'Я' : carName.trim();
    final dest = (destinationLabel ?? '').trim();
    if (dest.isEmpty) {
      return '$name: хозяин, мы на месте. Маршрут пройден.';
    }
    return '$name: хозяин, мы приехали к «$dest». Маршрут пройден.';
  }

  static RoutePlan? _longerAlternative(
    RoutePlan selected,
    List<RoutePlan> all,
  ) {
    RoutePlan? best;
    for (final r in all) {
      if (identical(r, selected)) continue;
      if (r.etaSeconds > selected.etaSeconds + 30) {
        if (best == null || r.etaSeconds < best.etaSeconds) best = r;
      }
    }
    if (best != null) return best;
    for (final r in all) {
      if (!identical(r, selected)) return r;
    }
    return null;
  }

  static String _variantWord(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'вариант';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'варианта';
    }
    return 'вариантов';
  }

  static String _etaPhrase(int mins) {
    if (mins < 60) return '$mins ${_minWord(mins)}';
    final h = mins ~/ 60;
    final m = mins % 60;
    if (m == 0) return '$h ${_hourWord(h)}';
    return '$h ${_hourWord(h)} $m ${_minWord(m)}';
  }

  static String _minWord(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'минуту';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'минуты';
    }
    return 'минут';
  }

  static String _hourWord(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'час';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'часа';
    }
    return 'часов';
  }

  static bool _has(String text, List<String> parts) {
    for (final part in parts) {
      if (text.contains(part)) return true;
    }
    return false;
  }
}
