import 'galileo_remote_command_local.dart';
import 'parts_vocab.dart';
import 'telemetry_chat_reply.dart';
import '../services/car_travel_ideas_service.dart';

/// Распознавание намерения в чате без `\b` (в Dart он плохо работает с кириллицей).
class ChatIntent {
  ChatIntent._();

  static String norm(String text) =>
      text.toLowerCase().replaceAll('ё', 'е').trim();

  /// «Спасибо», «ок», «понял» — не симптом и не продолжение диагностики.
  static bool isCasualAcknowledgement(String text) {
    final t = norm(text);
    if (t.isEmpty) return false;
    if (t.length > 80) return false;
    if (isRemoteCommand(text) ||
        hasExplicitPartsSearch(text) ||
        isEconomyEntryRequest(text) ||
        isExpenseReportQuery(text) ||
        isWearOrMaintenanceQuery(text)) {
      return false;
    }
    if (RegExp(
      r'^(?:'
      r'спасиб(?:о|ую|ки|s)?|'
      r'благодар(?:ю|им|ность|ствую|очк)?|'
      r'спс|thx|thanks|thank\s+you|'
      r'ок(?:ей)?|okay|'
      r'понял(?:а)?|ясно|'
      r'супер|отлично|круто|класс|'
      r'хорошо|ладно|'
      r'за\s+помощь|'
      r'всё\s+понятно|все\s+понятно'
      r')(?:[\s!.?,]|$)',
    ).hasMatch(t)) {
      return true;
    }
    if (t.length <= 35 &&
        _containsAny(text, [
          'спасибо',
          'благодар',
          'спс ',
          'thanks',
        ])) {
      return true;
    }
    return false;
  }

  static bool _containsAny(String text, List<String> needles) {
    final t = norm(text);
    for (final n in needles) {
      if (n.isNotEmpty && t.contains(norm(n))) return true;
    }
    return false;
  }

  static bool _startsWithVerb(String text) {
    final t = norm(text);
    const verbs = [
      'заведи',
      'запусти',
      'заглуши',
      'останови',
      'прогрей',
      'прогревай',
      'прогреть',
      'заглушить',
      'завести',
      'запустить',
      'остановить',
      'открой',
      'закрой',
      'разблокируй',
      'заблокируй',
    ];
    for (final v in verbs) {
      if (t.startsWith(v) || t.contains(' $v') || t.contains('$v,')) {
        return true;
      }
    }
    return false;
  }

  /// Глаголы записи расхода / визита («добавь», «внеси», «оплатил»…).
  static bool hasExpenseWriteVerb(String text) => _containsAny(text, [
        'добав',
        'запиш',
        'внес',
        'отмет',
        'потратил',
        'потратила',
        'оплатил',
        'оплатила',
        'заплатил',
        'заплатила',
        'в расход',
      ]);

  /// Напоминание или план. Это ещё не сделанная работа и не расход.
  static bool isPlanOrReminder(String text) {
    final t = norm(text);
    if (t.isEmpty) return false;
    return t.contains('напомн') ||
        t.contains('запланир') ||
        t.contains('не забудь');
  }

  /// Короткое «а что ещё?» — продолжение темы, не новая команда.
  static bool isShortServiceFollowUp(String text) {
    final t = norm(text)
        .replaceAll(RegExp(r'[?!.,]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.isEmpty || t.length > 48) return false;
    return t == 'а ещё' ||
        t == 'а еще' ||
        t == 'что ещё' ||
        t == 'что еще' ||
        t.contains('что ещё нуж') ||
        t.contains('что еще нуж') ||
        t.contains('что ещё провер') ||
        t.contains('что еще провер');
  }

  /// Человек возвращается к отложенной записи, а не начинает новую тему.
  static bool wantsDraftResume(String text) {
    final t = norm(text);
    if (t.contains('вернем')) return true;
    return t.contains('продолж') &&
        (t.contains('заправ') || t.contains('запис') || t.contains('оформ'));
  }

  /// Новая самостоятельная просьба. Короткий ответ вроде «сорок» сюда не входит.
  static bool isNewTopic(String text) {
    if (text.trim().isEmpty) return false;
    if (isPlanOrReminder(text) ||
        hasExpenseWriteVerb(text) ||
        isPastHistoryQuery(text) ||
        isShortServiceFollowUp(text)) {
      return true;
    }
    if (isWearOrMaintenanceQuery(text) || isExpenseReportQuery(text)) {
      return true;
    }
    final t = norm(text);
    return t.contains('?') && t.split(RegExp(r'\s+')).length >= 3;
  }

  /// Уже случившееся: последние заправки, ремонты, замены. Не путать с «когда менять».
  static bool isPastHistoryQuery(String text) {
    if (text.trim().isEmpty ||
        hasExpenseWriteVerb(text) ||
        isPlanOrReminder(text)) {
      return false;
    }
    final t = norm(text);
    final past = t.contains('когда менял') ||
        t.contains('когда меняли') ||
        (t.contains('когда') &&
            t.contains('заправ') &&
            !t.contains('менять')) ||
        t.contains('последн') ||
        t.contains('истори') ||
        t.contains('покажи') ||
        t.contains('что происходило');
    if (!past) return false;
    return t.contains('заправ') ||
        t.contains('ремонт') ||
        t.contains('обслуж') ||
        t.contains('расход') ||
        t.contains('поезд') ||
        t.contains('замен') ||
        t.contains('масл') ||
        t.contains('колод') ||
        t.contains('фильтр');
  }

  /// Заправка / АЗС / литры (не топливный фильтр).
  static bool isFuelEntryContext(String text) {
    final t = norm(text);
    if ((t.contains('топлив') && t.contains('фильтр')) ||
        t.contains('fuel_filter')) {
      return false;
    }
    if (_containsAny(text, [
      'заправ',
      ' азс',
      'азс',
      'бензин',
      'дизел',
      'лукойл',
      'газпром',
      'роснефть',
      'shell',
      'татнефть',
      'bp',
    ])) {
      return true;
    }
    return RegExp(r'\d{1,3}(?:[.,]\d{1,2})?\s*л\b').hasMatch(t) ||
        RegExp(r'\d+\s*литр').hasMatch(t);
  }

  /// Категория экономики по ключевым словам (кроме обслуживания/замен).
  static String? economyCategoryFromText(String text) {
    if (_containsAny(text, ['мойк', 'химчист', 'детейл', 'detail'])) {
      return 'wash';
    }
    if (isFuelEntryContext(text)) return 'fuel';
    if (_containsAny(text, ['штраф', 'гибдд', 'пдд'])) return 'fines';
    if (_containsAny(text, ['осаго', 'каско', 'страхов', 'полис'])) {
      return 'insurance';
    }
    if (_containsAny(text, ['парков', 'стоянк'])) return 'parking';
    if (_containsAny(text, [
      'платн дорог',
      'платной дорог',
      'транспонд',
      'toll',
      'платка',
    ])) {
      return 'toll_roads';
    }
    if (_containsAny(text, ['налог', 'транспортный сбор'])) return 'taxes';
    return null;
  }

  /// Запись в экономику / сервис («внеси заправку», «штраф 5000», «замена масла 3000»).
  static bool isServiceMaintenanceEntry(String text) {
    if (isPlanOrReminder(text)) return false;
    final hasWrite = hasExpenseWriteVerb(text);
    final hasMoney = RegExp(r'\d').hasMatch(norm(text));
    // Чистый вопрос «когда менять масло?» — не запись в журнал.
    if (!hasWrite && !hasMoney) return false;
    if (!hasWrite &&
        !_containsAny(text, ['замен', 'поменял', 'сменил', 'обслуж', 'ремонт'])) {
      return false;
    }
    if (isFuelEntryContext(text)) return false;
    final econOnly = economyCategoryFromText(text);
    if (econOnly != null && econOnly != 'fuel') return false;
    return _containsAny(text, [
      'сервис',
      ' сто',
      'ремонт',
      'обслуж',
      'замен',
      'поменял',
      'сменил',
      'колодк',
      'масл',
      'фильтр',
      'свеч',
      'шин',
      'акпп',
      'грм',
      'антифриз',
      'кпп',
    ]) ||
        (hasExpenseWriteVerb(text) && PartsVocab.match(text) != null);
  }

  static bool isEconomyEntryRequest(String text) {
    if (text.trim().isEmpty || isRemoteCommand(text)) return false;
    if (isPlanOrReminder(text)) return false;
    // «сколько потратил…» — отчёт, не новая запись.
    if (isExpenseReportQuery(text)) return false;
    final t = norm(text);
    final hasWrite = hasExpenseWriteVerb(text);
    final hasMoney = RegExp(r'\d').hasMatch(t);

    // «открой расходы» — экран, не запись.
    final openish = _containsAny(text, ['открой', 'покажи', 'зайди', 'где ']);

    if (hasWrite && isFuelEntryContext(text)) return true;
    if (hasWrite && economyCategoryFromText(text) != null) return true;
    if (isServiceMaintenanceEntry(text) && (hasWrite || hasMoney)) return true;

    if (isFuelEntryContext(text) && hasMoney) return true;
    if (hasMoney &&
        economyCategoryFromText(text) != null &&
        (hasWrite || _containsAny(text, ['руб', '₽']))) {
      return true;
    }
    // «запиши расходы / внеси трату» без категории — всё равно ввод расхода.
    // Не используем короткий «трат»: он ловит «потратил» в вопросах.
    if (!openish &&
        hasWrite &&
        (t.contains('расход') ||
            t.contains('трату') ||
            t.contains('траты') ||
            t.contains('трата') ||
            t.contains('затрат'))) {
      return true;
    }
    return false;
  }

  /// Вопросы об уже записанных расходах / пробеге / работах.
  static bool isExpenseReportQuery(String text) {
    if (text.trim().isEmpty || isRemoteCommand(text)) return false;
    final t = norm(text);

    final isMoneyTop = t.contains('на что') &&
        (t.contains('больше') || t.contains('больше всего')) &&
        (t.contains('денег') || t.contains('трат') || t.contains('расход'));
    final isMileage = t.contains('сколько') &&
        (t.contains('проехал') ||
            t.contains('проехали') ||
            t.contains('пробег'));
    final isFuelSpent = t.contains('сколько') &&
        (t.contains('потрати') || t.contains('трат')) &&
        (t.contains('бензин') ||
            t.contains('топлив') ||
            t.contains('заправ'));
    final isFuelCost = t.contains('на бензин') ||
        t.contains('на топливо') ||
        (t.contains('сколько') &&
            t.contains('потрати') &&
            (t.contains('бензин') || t.contains('топлив')));
    final isWorks = (t.contains('какие') || t.contains('что')) &&
        (t.contains('делал') ||
            t.contains('делали') ||
            t.contains('работ')) &&
        (t.contains('месяц') ||
            t.contains('недел') ||
            t.contains('год') ||
            t.contains('за '));
    final isCategorySpend = (t.contains('потрач') ||
            t.contains('расход') ||
            t.contains('трат') ||
            t.contains('ушло') ||
            t.contains('потрати')) &&
        (t.contains('категор') ||
            t.contains('топлив') ||
            t.contains('обслуж') ||
            t.contains('штраф') ||
            t.contains('страхов') ||
            t.contains('парков') ||
            t.contains('налог') ||
            t.contains('за месяц') ||
            t.contains('за недел') ||
            t.contains('за год') ||
            t.contains('за период'));
    final isTotalSpend = t.contains('сколько') &&
        (t.contains('потрач') || t.contains('трат') || t.contains('ушло')) &&
        (t.contains('всего') ||
            t.contains('итого') ||
            t.contains('за ') ||
            t.contains('месяц') ||
            t.contains('недел') ||
            t.contains('год'));
    final isAvgFuel = (t.contains('средн') && t.contains('расход')) ||
        (t.contains('расход') &&
            t.contains('топлив') &&
            (t.contains('недел') ||
                t.contains('месяц') ||
                t.contains('год') ||
                t.contains('за '))) ||
        (t.contains('л') && t.contains('100') && t.contains('км'));

    return isMoneyTop ||
        isMileage ||
        isFuelSpent ||
        isFuelCost ||
        isWorks ||
        isCategorySpend ||
        isTotalSpend ||
        isAvgFuel ||
        isPastHistoryQuery(text);
  }

  /// «Что ты умеешь?» — про функции приложения, не про прогрев/запуск.
  static bool isAppCapabilitiesQuestion(String text) {
    final t = norm(text)
        .replaceAll(RegExp(r'[?!.,]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.isEmpty || t.length > 96) return false;
    if (RegExp(r'прогр|завест|запуст|заглуш|заведи|открой|закрой|разблок|заблок')
        .hasMatch(t)) {
      return false;
    }
    if (RegExp(r'что\s+(ты\s+)?умеешь(?:\s+делать)?$').hasMatch(t)) return true;
    if (RegExp(r'что\s+умеет\s+(машина|автомобиль|авто|ты|приложение)')
        .hasMatch(t)) {
      return true;
    }
    if (RegExp(r'что\s+(ты\s+)?можешь(?:\s+делать)?$').hasMatch(t)) return true;
    if (RegExp(r'(какие|твои)\s+(у\s+тебя\s+)?(функци|возможност)').hasMatch(t)) {
      return true;
    }
    if (RegExp(r'чем\s+(ты\s+)?можешь\s+помочь').hasMatch(t)) return true;
    if (t.contains('возможности приложения') ||
        t.contains('что умеет приложение') ||
        t.contains('что есть в приложении')) {
      return true;
    }
    return false;
  }

  /// Удалённая команда (завести, прогреть, открыть и т.д.) — не запчасти и не диагностика.
  /// «Запусти поиск автосервиса», «останови запись» — глагол как у команды
  /// машине, но речь о другом, и самой машины во фразе нет.
  static bool _verbAboutOtherThing(String text) {
    final t = norm(text).replaceAll('ё', 'е');
    final aboutCar = RegExp(
      r'двиг|мотор|машин|прогр|салон|двер|замк|замок|багажн|блокир|'
      r'заблок|разблок|зажиган|автозапуск|'
      r'(?:^|\s)авто(?:мобил[а-я]*)?(?=\s|$)',
    ).hasMatch(t);
    if (aboutCar) return false;
    return RegExp(
      r'поиск|навигац|маршрут|музык|трек|песн|плеер|плейлист|радио|запис|'
      r'таймер|приложен|сканер|диагностик|обновлен|знакомств|сервис|мойк|'
      r'видео|камер|отчет|расчет|подбор',
    ).hasMatch(t);
  }

  static bool isRemoteCommand(String text) {
    if (text.trim().isEmpty) return false;
    if (isAppCapabilitiesQuestion(text)) return false;
    if (_verbAboutOtherThing(text)) return false;
    if (PartsVocab.isVehicleControlContext(text)) return true;
    if (GalileoRemoteCommandLocal.isVehicleControlRequest(text)) return true;
    if (GalileoRemoteCommandLocal.isInformationalVehicleQuestion(text)) {
      return false;
    }
    final lower = norm(text).replaceAll(',', ' ');
    final resolved = GalileoRemoteCommandLocal.resolve(lower);
    if (resolved != null) return true;

    if (!_startsWithVerb(text) &&
        !_containsAny(text, [
          'удаленный старт',
          'удалённый старт',
          'автозапуск',
        ])) {
      return false;
    }

    // «купи мотор» / «найди мотор» — запчасти, не команда.
    if (_containsAny(text, [
      'купи',
      'купить',
      'найди',
      'найти',
      'подбери',
      'подобрать',
      'закажи',
      'артикул',
      'запчаст',
    ])) {
      return false;
    }

    // «авто» — отдельным словом: «автосервис» и «автомойка» — не машина.
    if (_containsAny(text, ['двиг', 'мотор', 'машин', 'прогрев', 'салон']) ||
        RegExp(r'(?:^|\s)авто(?:мобил[а-я]*|запуск[а-я]*)?(?=\s|$)')
            .hasMatch(lower)) {
      return true;
    }
    return _containsAny(text, [
      'заведи',
      'запусти',
      'заглуши',
      'останови',
      'прогрей',
    ]);
  }

  static bool hasExplicitPartsSearch(String text) => _containsAny(text, [
        'запчаст',
        'артикул',
        'номер детали',
        'номер запчаст',
        'zzap',
        'ззап',
        'подобрать',
        'подбери',
        'подбер',
        'найди',
        'найти',
        'купи',
        'купить',
        'закажи',
        'заказать',
        'больше вариант',
        'можешь найти',
        'сможешь найти',
      ]);

  static bool _isWearKeywordQuery(String text) {
    final t = norm(text);
    if (RegExp(
      r'когда.{0,28}(масл|колодк|шин|фильтр|свеч|ремн|антифриз|тормоз|дворник)',
    ).hasMatch(t)) {
      return true;
    }
    if (RegExp(r'когда.{0,28}(менять|замен)').hasMatch(t)) {
      return true;
    }
    if (RegExp(
      r'(масл|колодк|шин|фильтр|свеч).{0,28}(менять|замен)',
    ).hasMatch(t)) {
      return true;
    }
    final scheduleCue = _containsAny(text, [
      'износ',
      'изношен',
      'осталось',
      'когда менять',
      'когда замен',
      'когда менял',
      'когда меняли',
      'когда масло',
      'когда колодк',
      'когда шин',
      'когда фильтр',
      'когда свеч',
      'когда то',
      'когда обслуж',
      'пора менять',
      'ресурс',
      'скоро менять',
      'состояние колод',
      'состояние шин',
      'состояние масл',
      'сколько осталось',
      'до замены',
      'последн замен',
      'дата замен',
      'следующее то',
      'следующ то',
      'техобслуж',
      'интервал замен',
      'срок замен',
      'плановое то',
      'по сервису',
      'про сервис',
      'регламент',
    ]);
    final componentCue = _containsAny(text, [
      'масл',
      'колодк',
      'шин',
      'фильтр',
      'свеч',
      'ремн',
      'антифриз',
      'тормоз',
      'дворник',
      'аккум',
      'батаре',
      'акпп',
      'грм',
      'сервис',
      'обслуживан',
      'то ',
    ]);
    if (scheduleCue && componentCue) return true;
    if (scheduleCue && t.contains('?')) return true;
    return _containsAny(text, [
      'износ',
      'изношен',
      'осталось',
      'когда менять',
      'когда замен',
      'когда менял',
      'когда меняли',
      'пора менять',
      'ресурс',
      'скоро менять',
      'состояние колод',
      'состояние шин',
      'состояние масл',
      'сколько осталось',
      'до замены',
      'последн замен',
      'дата замен',
      'следующее то',
      'следующ то',
      'техобслуж',
      'интервал замен',
      'срок замен',
      'плановое то',
    ]);
  }

  static bool _isDiagnosticSymptom(String text) {
    if (CarTravelIdeasService.looksLikeTravelRequest(text)) return false;
    if (PartsVocab.isVehicleControlContext(text) ||
        GalileoRemoteCommandLocal.isVehicleControlRequest(text)) {
      return false;
    }
    return _containsAny(text, [
      'почему',
      'не работ',
      'не крут',
      'не завод',
      'не запуск',
      'плохо',
      'стуч',
      'грем',
      'скрип',
      'троит',
      'дерга',
      'вибрац',
      'течет',
      'течёт',
      'горит',
      'ошибк',
      'код p',
      'check',
      'чек',
      'диагност',
      'поломк',
      'неисправ',
      'что случилось',
      'что не так',
      'что с ',
      'сломал',
      'сломалось',
      'перегрев',
      'перегревается',
      'проблем',
      'симптом',
      'что может',
      'какие проблем',
      'могут быть',
      'тормоз',
      'тормож',
      'колодк',
      'биен',
      'бьет',
      'бьёт',
      'ухудш',
      'стало хуже',
      'при тормож',
      'при разгон',
      'на холост',
      'помоги',
      'подскаж',
      'посовет',
      'что делать',
      'как быть',
      'вариант 1',
      'вариант 2',
      'вариант 3',
      'скорее перв',
      'скорее втор',
      'на скорост',
      'на кочк',
      'при тормож',
      'при разгон',
      'как провер',
      'как смотр',
      'как посмотр',
    ]);
  }

  /// «Как осмотреть / проверить» в диалоге диагностики.
  static bool isDiagnosticHowTo(String text) {
    final t = text.trim();
    if (t.isEmpty || t.length > 140) return false;
    return RegExp(
      r'как\s+(?:\S+\s+){0,5}(?:осмотр|смотр|провер|посмотр|снять|диагност|сделать|потрогать)|'
      r'как\s+(?:их|это|там|диск|колодк)|'
      r'что\s+делать|что\s+дальше|что\s+теперь|как\s+быть|пошагово',
      caseSensitive: false,
    ).hasMatch(t);
  }

  /// Короткий ответ в диалоге диагностики (уточнение / выбор варианта).
  static bool isDiagnosticFollowUp(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;
    if (isDiagnosticHowTo(t)) return true;
    if (t.length > 100) return false;
    if (_containsAny(t, [
      'вариант 1',
      'вариант 2',
      'вариант 3',
      'вариант №',
      'как провер',
      'как смотр',
      'как посмотр',
      'как проверить',
      'что делать',
      'на скорост',
      'на кочк',
      'при тормож',
      'при разгон',
      'на холост',
      'в поворот',
      'скорее перв',
      'скорее втор',
    ])) {
      return true;
    }
    return RegExp(r'^(?:[123]|вариант\s*[123])\s*$', caseSensitive: false)
        .hasMatch(t);
  }

  /// Жалоба / «почему не работает» — диагностика, не поиск запчастей.
  static bool isDiagnostic(String text) {
    if (text.trim().isEmpty) return false;
    if (CarTravelIdeasService.looksLikeTravelRequest(text)) return false;
    if (isCasualAcknowledgement(text)) return false;
    if (isRemoteCommand(text)) return false;
    if (hasExplicitPartsSearch(text)) return false;
    if (isEconomyEntryRequest(text) || isExpenseReportQuery(text)) {
      return false;
    }
    if (isWearOrMaintenanceQuery(text)) return false;
    // «подскажи катушку» / название детали без жалобы — не диагностика.
    if (isPartsSearch(text) && !_hasStrongDiagnosticComplaint(text)) {
      return false;
    }

    if (_isDiagnosticSymptom(text)) return true;
    if (isDiagnosticFollowUp(text)) return true;

    final t = norm(text);
    if (t.contains('?') && !hasExplicitPartsSearch(text)) {
      if (isWeatherQuery(text)) return false;
      if (_containsAny(text, [
        'сколько потрат',
        'сколько трат',
        'сколько проехал',
        'когда менять',
        'когда замен',
        'когда менял',
        'ресурс',
        'износ',
        'нормально',
        'можно ли',
        'нужно ли',
        'стоит ли',
      ])) {
        return false;
      }
      return _containsAny(text, [
        'почему',
        'не ',
        'плохо',
        'что не так',
        'что с ',
        'сломал',
        'ошибк',
        'горит',
        'стуч',
        'скрип',
        'течет',
        'течёт',
        'дерга',
        'вибрац',
        'симптом',
        'поломк',
      ]);
    }
    return false;
  }

  /// Вопрос «почему / что может быть» или «как проверить ток утечки» —
  /// к GPT, не к сырой телематике и не к failure-DB.
  static bool isAdviceOrWhyQuery(String text) {
    if (text.trim().isEmpty || isRemoteCommand(text)) return false;
    if (TelemetryChatReply.looksLikeAdviceNotStatus(text)) return true;
    return isTechnicalHowToAdvice(text);
  }

  /// «Как проверить/измерить …» по АКБ, утечке, зарядке — инструкция через GPT.
  static bool isTechnicalHowToAdvice(String text) {
    final t = norm(text);
    if (t.isEmpty || t.length > 180) return false;
    final asksHow = RegExp(
      r'как\s+(?:\S+\s+){0,8}(?:провер|измер|помер|померить|снять|посмотр|сделать)|'
      r'как\s+(?:это|её|ее|его)\s+(?:провер|измер|помер)|'
      r'пошагово|мультиметр|амперметр',
    ).hasMatch(t);
    if (!asksHow && !t.contains('померить') && !t.contains('измерить')) {
      return false;
    }
    return _containsAny(text, [
          'акб',
          'аккумулятор',
          'утечк',
          'ток утеч',
          'тока утеч',
          'паразитн',
          'напряжен',
          'заряд',
          'генератор',
          'клемм',
          'массу',
          'массы',
          'разряд',
          'бортсет',
          'потреблен',
          'ток покоя',
          'паразитн ток',
        ]) ||
        RegExp(r'ток\s+утеч').hasMatch(t);
  }

  /// «Как проверить…» вне сессии 🔧 — не в failure-DB.
  static bool isStandaloneHowToOutsideDiagnostic(String text) {
    if (!isDiagnosticHowTo(text)) return false;
    if (isPartsSearch(text) || isRemoteCommand(text)) return false;
    if (isEconomyEntryRequest(text) || isExpenseReportQuery(text)) return false;
    return true;
  }

  /// Напряжение, адрес, скорость — актуальная телематика, не AI.
  static bool isTelemetryStatusQuery(String text) {
    if (text.trim().isEmpty || isRemoteCommand(text)) return false;
    // Подбор детали важнее статуса телематики («катушка зажигания»).
    // «Найди аккумулятор» — запчасть. «Какое напряжение АКБ» — показание.
    if (isPartsSearch(text) &&
        (hasExplicitPartsSearch(text) ||
            TelemetryChatReply.detectAspects(text).isEmpty)) {
      return false;
    }
    // «Почему разряжается АКБ» — не «какое напряжение».
    if (isAdviceOrWhyQuery(text) && !isDiagnostic(text)) return false;
    return TelemetryChatReply.detectAspects(text).isNotEmpty;
  }

  /// Вопрос о погоде у машины / в точке стоянки.
  static bool isWeatherQuery(String text) {
    if (text.trim().isEmpty) return false;
    if (isRemoteCommand(text)) return false;
    return _containsAny(text, [
      'погод',
      'температур',
      'градус',
      'сколько градус',
      'дожд',
      'снег',
      'ветер',
      'мороз',
      'жара',
      'прогноз',
      'холодно',
      'тепло ли',
      'замерз',
    ]);
  }

  static String? nearbyPoiKind(String text) {
    final t = norm(text);
    final asksNearby = _containsAny(t, [
      'ближайш',
      'рядом',
      'поблизости',
      'недалеко',
      'найди',
      'покажи',
      'где',
      'открой',
    ]);
    if (!asksNearby) return null;
    if (_containsAny(t, [
      'азс',
      'заправ',
      'бензин',
      'топливо',
      'лукойл',
      'роснефт',
      'газпром',
      'татнефт',
      'shell',
    ])) {
      return 'fuel';
    }
    if (_containsAny(t, ['техосмотр', 'пто', 'пункт техосмотр'])) {
      return 'inspection';
    }
    if (_containsAny(t, ['шиномонтаж', 'шиномонт'])) {
      return 'tire';
    }
    if (_containsAny(t, ['автомойк', 'мойк'])) {
      return 'wash';
    }
    if (_containsAny(t, ['парковк', 'паркинг'])) {
      return 'parking';
    }
    if (_containsAny(t, ['эвакуатор'])) {
      return 'tow';
    }
    if (_containsAny(t, ['зарядн', 'электрозаправ', 'ev '])) {
      return 'ev';
    }
    if (_containsAny(t, [
          'магазин автозапчаст',
          'автозапчаст',
          'магазин запчаст',
        ]) ||
        (t.contains('запчаст') && t.contains('магазин'))) {
      return 'parts_shop';
    }
    if (_containsAny(t, [
      'сто',
      'сервис',
      'автосервис',
    ])) {
      return 'service';
    }
    return null;
  }

  /// Подпись и запрос для внутреннего поиска на карте.
  static (String query, String title)? nearbyMapSearch(String text) {
    final kind = nearbyPoiKind(text);
    if (kind == null) return null;
    return switch (kind) {
      'fuel' => ('АЗС', 'заправки'),
      'service' => ('СТО', 'СТО'),
      'inspection' => ('техосмотр', 'пункты техосмотра'),
      'tire' => ('шиномонтаж', 'шиномонтажи'),
      'wash' => ('автомойка', 'автомойки'),
      'parking' => ('парковка', 'парковки'),
      'tow' => ('эвакуатор', 'эвакуаторы'),
      'ev' => ('зарядная станция', 'зарядные станции'),
      'parts_shop' => ('автозапчасти', 'магазины автозапчастей'),
      _ => null,
    };
  }

  /// Сеть/бренд для геокодера («найди ближайший Лукойл»), не чистый адрес.
  static bool isNearestBrandOrPlaceQuery(String text) {
    final t = norm(text);
    if (t.isEmpty) return false;
    if (isRemoteCommand(text)) return false;
    // Музыка / артист после «найди» — не POI.
    if (_containsAny(t, ['музык', 'песн', 'трек', 'альбом', 'плейлист'])) {
      return false;
    }
    final asksNearby = _containsAny(t, [
      'ближайш',
      'рядом',
      'поблизости',
      'недалеко',
      'найди',
      'покажи',
    ]);
    if (!asksNearby) return false;
    // Адресные маркеры → обычный geocode без brand-intent.
    if (_containsAny(t, [
      'ул.',
      'улиц',
      'просп',
      'переул',
      'шоссе',
      'бульвар',
      'дом ',
      'д.',
    ])) {
      return false;
    }
    if (nearbyPoiKind(text) != null) return true;
    // Нужен явный «ближайший/рядом» или известный POI-бренд —
    // голое «найди X» без этого ловит артистов («найди Rammstein»).
    final hasNearbyCue = _containsAny(t, [
      'ближайш',
      'рядом',
      'поблизости',
      'недалеко',
    ]);
    if (!hasNearbyCue) return false;
    // Короткое имя после очистки префиксов.
    var q = t;
    for (final p in [
      'найди',
      'найти',
      'покажи',
      'ближайший',
      'ближайшую',
      'ближайшее',
      'рядом',
      'где',
    ]) {
      q = q.replaceAll(p, ' ');
    }
    q = q.replaceAll(RegExp(r'\s+'), ' ').trim();
    final tokens = q.split(' ').where((e) => e.isNotEmpty).toList();
    return tokens.isNotEmpty && tokens.length <= 4;
  }

  static bool isNearbyPoiQuery(String text) => nearbyPoiKind(text) != null;

  /// Износ, «когда менять», ресурс компонентов, ТО.
  static bool isWearOrMaintenanceQuery(String text) {
    if (text.trim().isEmpty) return false;
    if (isRemoteCommand(text) ||
        isEconomyEntryRequest(text) ||
        isExpenseReportQuery(text) ||
        hasExplicitPartsSearch(text)) {
      return false;
    }
    return _isWearKeywordQuery(text);
  }

  /// Нужен полный /ai/command с actions и всеми вкладками.
  /// Голые «добавь/отметь» без расходного контекста — не сюда
  /// («добавь Metallica», «отметь на карте»).
  static bool needsFullAiCommand(String text) {
    if (isPlanOrReminder(text)) return false;
    if (isEconomyEntryRequest(text)) return true;
    final l = norm(text);
    final write = l.contains('запиши') ||
        l.contains('добавь') ||
        l.contains('внеси') ||
        l.contains('отметь');
    if (!write) {
      if (RegExp(r'\d').hasMatch(l) &&
          (l.contains('руб') ||
              l.contains('₽') ||
              l.contains('литр') ||
              l.contains(' заправ'))) {
        return true;
      }
      return false;
    }
    // Музыка / карта / плейлист — не расход.
    if (_containsAny(text, [
      'плейлист',
      'музык',
      'песн',
      'трек',
      'альбом',
      'на карте',
      'на карту',
      'маршрут',
      'точку',
      'метку',
    ])) {
      return false;
    }
    // Нужен расходный/сервисный контекст или сумма.
    if (isFuelEntryContext(text) ||
        economyCategoryFromText(text) != null ||
        isServiceMaintenanceEntry(text) ||
        l.contains('расход') ||
        l.contains('трату') ||
        l.contains('траты') ||
        l.contains('трата') ||
        (RegExp(r'\d').hasMatch(l) &&
            (l.contains('руб') || l.contains('₽') || l.contains('литр')))) {
      return true;
    }
    return false;
  }

  static bool _hasPartsSearchContext(String text) => _containsAny(text, [
        'ищу',
        'поиск',
        'нужн',
        'подобр',
        'цена',
        'стоимость',
        'сколько стоит',
        'прайс',
      ]);

  /// Вопрос про оформление / расчёт ОСАГО (не запись расхода).
  static bool isOsagoHelp(String text) {
    final t = norm(text);
    if (t.isEmpty) return false;
    // «запиши осаго 8000» — это расход, не калькулятор.
    if (hasExpenseWriteVerb(text) && RegExp(r'\d').hasMatch(t)) return false;
    if (!t.contains('осаго') &&
        !(t.contains('полис') && t.contains('автострах')) &&
        !(t.contains('страхов') &&
            (t.contains('оформ') ||
                t.contains('расчет') ||
                t.contains('рассчит') ||
                t.contains('предложен')))) {
      return false;
    }
    return true;
  }

  /// Жалоба/симптом (без мягких «помоги/подскажи» — они часто про запчасти).
  static bool _hasStrongDiagnosticComplaint(String text) {
    return _containsAny(text, [
      'почему',
      'не работ',
      'не крут',
      'не завод',
      'не запуск',
      'плохо',
      'стуч',
      'грем',
      'скрип',
      'троит',
      'дерга',
      'вибрац',
      'течет',
      'течёт',
      'горит',
      'ошибк',
      'код p',
      'check',
      'чек',
      'диагност',
      'поломк',
      'неисправ',
      'что случилось',
      'что не так',
      'сломал',
      'перегрев',
      'проблем',
      'симптом',
      'биен',
      'бьет',
      'бьёт',
      'ухудш',
      'стало хуже',
    ]);
  }

  /// Поиск / покупка запчасти.
  static bool isPartsSearch(String text) {
    if (text.trim().isEmpty) return false;
    if (isRemoteCommand(text)) return false;
    if (isDiagnosticHowTo(text)) return false;
    if (isEconomyEntryRequest(text) || isExpenseReportQuery(text)) return false;
    if (_isWearKeywordQuery(text)) return false;

    if (hasExplicitPartsSearch(text)) return true;

    final part = PartsVocab.match(text);
    final partHit = part != null;
    // «мотор» и «двигатель» без «найди/купи» — не запчасть.
    // Иначе обрывок фразы «заведи мотор» открывает каталог.
    final engineAlone = part != null &&
        part.$1 == 'engine' &&
        !hasExplicitPartsSearch(text);
    // «подскажи катушку» — запчасти, не диагностика.
    if (_isDiagnosticSymptom(text) &&
        !(partHit && !_hasStrongDiagnosticComplaint(text))) {
      return false;
    }

    final writeVerb = hasExpenseWriteVerb(text);
    final searchCtx = _hasPartsSearchContext(text);
    final serviceRecord = isServiceMaintenanceEntry(text);

    if (serviceRecord) return false;

    if (!writeVerb || searchCtx) {
      if (_containsAny(text, [
        'ищу',
        'поиск',
        'колодк',
        'тормозн диск',
        'фильтр',
        'свеч',
        'катуш',
        'подшипник',
        'ремень грм',
        'маслян',
        'антифриз',
        'амортизатор',
        'стойк',
        'рычаг',
        'шаров',
        'сайлент',
        'ступич',
        'сцеплен',
        'помпа',
        'генератор',
        'стартер',
      ])) {
        return true;
      }
    }

    final short = norm(text).length <= 60;
    if (short && partHit && !engineAlone) {
      if (writeVerb && !searchCtx && !hasExplicitPartsSearch(text)) return false;
      if (isFuelEntryContext(text)) return false;
      return true;
    }
    return false;
  }

  /// Похоже на ответ про литры или сумму, а не на новую тему.
  static bool looksLikeQuantityAttempt(String text) {
    if (!parseQuantity(text).isEmpty) return true;
    final t = norm(text);
    if (t.isEmpty || t.length > 32) return false;
    return RegExp(
      r'\d|литр|руб|сорок|двадц|тридц|пятьдес|шест|сем|восем|девян|сто\b|тысяч|полтин|бак',
    ).hasMatch(t);
  }

  /// Литры, рубли или голое число из короткой реплики. «Сорок» → 40.
  static ChatQuantity parseQuantity(String text) {
    final t = norm(text);
    double? liters;
    int? rubles;
    final literMatch =
        RegExp(r'(\d+(?:[.,]\d+)?)\s*(?:л\b|литр)').firstMatch(t);
    if (literMatch != null) {
      liters = double.tryParse(literMatch.group(1)!.replaceAll(',', '.'));
    }
    final rubMatch = RegExp(r'(\d+)\s*(?:руб|₽)').firstMatch(t);
    if (rubMatch != null) rubles = int.tryParse(rubMatch.group(1)!);
    if (rubles == null && liters == null) {
      final onSum = RegExp(r'\bна\s+(\d{2,7})\b').firstMatch(t);
      if (onSum != null && !t.contains('литр')) {
        rubles = int.tryParse(onSum.group(1)!);
      }
    }
    if (rubles == null) {
      final rubWord = RegExp(r'руб|₽').firstMatch(t);
      if (rubWord != null) {
        rubles = _spokenBeforeUnit(t.substring(0, rubWord.start));
      }
    }
    if (liters == null) {
      final literWord = RegExp(r'литр|(?:^|\s)л(?:\s|$)').firstMatch(t);
      if (literWord != null) {
        final spokenLiters = _spokenBeforeUnit(t.substring(0, literWord.start));
        if (spokenLiters != null) liters = spokenLiters.toDouble();
      }
    }
    int? bare;
    if (liters == null && rubles == null) {
      bare = spokenInt(t);
      if (bare == null) {
        final only = RegExp(r'^\s*(\d+(?:[.,]\d+)?)\s*$').firstMatch(t);
        if (only != null) {
          final n = double.tryParse(only.group(1)!.replaceAll(',', '.'));
          if (n != null && n == n.roundToDouble()) {
            bare = n.round();
          } else {
            liters = n;
          }
        }
      }
    }
    return ChatQuantity(liters: liters, rubles: rubles, bare: bare);
  }

  /// Число сразу перед «рублей» или «литров», даже если вокруг команда «запиши заправку».
  static int? _spokenBeforeUnit(String prefix) {
    final tokens =
        _spokenPrep(prefix).split(' ').where((word) => word.isNotEmpty).toList();
    for (var i = 0; i < tokens.length; i++) {
      final n = _spokenIntCore(tokens.sublist(i).join(' '));
      if (n != null) return n;
    }
    return null;
  }

  static const Map<String, int> _spokenWords = {
    'ноль': 0,
    'один': 1,
    'одна': 1,
    'два': 2,
    'две': 2,
    'три': 3,
    'четыре': 4,
    'пять': 5,
    'шесть': 6,
    'семь': 7,
    'восемь': 8,
    'девять': 9,
    'десять': 10,
    'одиннадцать': 11,
    'двенадцать': 12,
    'тринадцать': 13,
    'четырнадцать': 14,
    'пятнадцать': 15,
    'шестнадцать': 16,
    'семнадцать': 17,
    'восемнадцать': 18,
    'девятнадцать': 19,
    'двадцать': 20,
    'тридцать': 30,
    'сорок': 40,
    'пятьдесят': 50,
    'шестьдесят': 60,
    'семьдесят': 70,
    'восемьдесят': 80,
    'девяносто': 90,
    'сто': 100,
    'двести': 200,
    'триста': 300,
    'четыреста': 400,
    'пятьсот': 500,
    'шестьсот': 600,
    'семьсот': 700,
    'восемьсот': 800,
    'девятьсот': 900,
  };

  static const _spokenUnits = {
    'рубль',
    'рубля',
    'рублей',
    'руб',
    'р',
    'литр',
    'литра',
    'литров',
    'литре',
    'литры',
    'л',
  };

  static String _spokenPrep(String text) => norm(text)
      .replaceAll(RegExp(r'[^а-я0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Целое из цифр или разговорного числительного. Иначе null.
  /// «Тысячу рублей» и «две с половиной тысячи» тоже числа, не пустая фраза.
  static int? spokenInt(String text) {
    final t = _spokenPrep(text);
    if (t.isEmpty) return null;
    if (RegExp(r'^\d+$').hasMatch(t)) return int.tryParse(t);
    final direct = _spokenIntCore(t);
    if (direct != null) return direct;
    final tokens = t.split(' ');
    int? best;
    var bestLen = 0;
    for (var i = 0; i < tokens.length; i++) {
      for (var len = tokens.length - i; len >= 1; len--) {
        if (len < bestLen) break;
        final n = _spokenIntCore(tokens.sublist(i, i + len).join(' '));
        if (n == null) continue;
        if (len > bestLen) {
          best = n;
          bestLen = len;
        }
        break;
      }
    }
    return best;
  }

  static int? _spokenIntCore(String text) {
    var tokens = text
        .split(' ')
        .where((word) => word.isNotEmpty && !_spokenUnits.contains(word))
        .toList();
    if (tokens.isNotEmpty && tokens.first == 'на') {
      tokens = tokens.sublist(1);
    }
    if (tokens.isEmpty) return null;
    var t = tokens.join(' ');
    if (RegExp(r'^\d+$').hasMatch(t)) return int.tryParse(t);

    final halfThou = RegExp(
      r'^полтор[аы]\s+тысяч[аиу]?(?:\s+(.+))?$',
    ).firstMatch(t);
    if (halfThou != null) {
      final tail = halfThou.group(1);
      if (tail == null || tail.trim().isEmpty) return 1500;
      final extra = _spokenIntCore(tail);
      if (extra == null) return null;
      return 1500 + extra;
    }

    var half = false;
    final halfRe = RegExp(r'(?:^|\s)с\s+половиной(?:\s|$)');
    if (halfRe.hasMatch(t)) {
      half = true;
      t = t.replaceFirst(halfRe, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    }

    final thou = RegExp(
      r'^(?:(одна|две|два|три|четыре|пять|шесть|семь|восемь|девять)\s+)?тысяч[аиу]?(?:\s+(.+))?$',
    ).firstMatch(t);
    if (thou != null) {
      final head = thou.group(1);
      final mult = head == null || head == 'одна' ? 1 : _spokenWords[head];
      if (mult == null) return null;
      final tail = thou.group(2);
      var extra = 0;
      if (tail != null && tail.trim().isNotEmpty) {
        final parsed = _spokenIntCore(tail);
        if (parsed == null) return null;
        extra = parsed;
      }
      return mult * 1000 + extra + (half ? 500 : 0);
    }
    if (half) return null;

    final parts = t.split(' ');
    if (parts.length > 4) return null;
    var sum = 0;
    var prev = 1000000;
    for (final part in parts) {
      final value = _spokenWords[part];
      if (value == null || value >= prev) return null;
      sum += value;
      prev = value;
    }
    return sum;
  }
}

/// Литры, рубли или число без единицы из одной реплики.
class ChatQuantity {
  const ChatQuantity({this.liters, this.rubles, this.bare});

  final double? liters;
  final int? rubles;
  final int? bare;

  bool get isEmpty => liters == null && rubles == null && bare == null;
}
