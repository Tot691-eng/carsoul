import '../utils/chat_intent.dart';
import 'route_path_commentary.dart';
import 'route_plan.dart';
import 'route_traffic_colors.dart';

/// Голосовые фразы навигации — без второго TTS-движка.
class NavigationVoice {
  NavigationVoice._();

  static bool looksLikeRouteRequest(String text) {
    final t = ChatIntent.norm(text);
    if (t.isEmpty) return false;
    if (ChatIntent.isEconomyEntryRequest(text)) return false;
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
    if (_has(t, ['до ', 'к ', 'на ']) && _hasPoiDestination(t)) {
      return true;
    }
    // Коротко: «заправка», «АЗС», «СТО рядом».
    if (_isBarePoiDestination(t)) return true;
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
        .replaceAll(RegExp(r'\b(пожалуйста|мне|давай)\b'), ' ')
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
    return '$name ищет адрес и строит маршрут.';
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
