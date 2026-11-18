import '../models/car.dart';
import '../utils/car_gender_grammar.dart';

/// Тексты для входа demo/demo: живые ответы по темам + допуски STT («карсовал», «корсал»).
class DemoModePrompt {
  DemoModePrompt._();

  static int _fallbackTurn = 0;

  static const demoCarBlurb =
      'Я демо-машина «Ласточка» — вымышленная Toyota Camry. Данные пробега, расходов и сервиса здесь для примера, не ваши.';

  static String welcomeMessage(Car car, {required bool female}) {
    final name = _name(car);
    return 'Привет! Я $name — демо-автомобиль в Car Soul.\n\n'
        'Car Soul — приложение-спутник: голосовой и текстовый диалог с машиной, '
        'сервис, расходы, документы, карта и экономика.\n\n'
        '$demoCarBlurb\n\n'
        'Спроси про пробег, масло, тормоза, аккумулятор, расходы, карту или голос — отвечу по демо-данным.';
  }

  static String _name(Car car) =>
      car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();

  static String _norm(String text) =>
      text.trim().toLowerCase().replaceAll('ё', 'е');

  /// Узнаём «Car Soul» даже при кривом STT: корсал, карсовал, кар соул, касол…
  static bool _mentionsCarSoul(String t) {
    return t.contains('carsoul') ||
        t.contains('car soul') ||
        t.contains('карсоул') ||
        t.contains('кар соул') ||
        t.contains('карсол') ||
        t.contains('корсал') ||
        t.contains('карсовал') ||
        t.contains('карсаул') ||
        t.contains('карсул') ||
        t.contains('касол');
  }

  static bool asksAboutDemoOrApp(String text) {
    final t = _norm(text);
    if (t.isEmpty) return false;
    if (_mentionsCarSoul(t)) return true;
    if (t.contains('зачем') &&
        (t.contains('приложен') ||
            t.contains('нужн') ||
            t.contains('это') ||
            t.length < 28)) {
      return true;
    }
    return t.contains('демо') ||
        t.contains('demo') ||
        t.contains('что ты умеешь') ||
        t.contains('что умеешь') ||
        t.contains('что можешь') ||
        t.contains('что здесь можно') ||
        t.contains('как пользоваться') ||
        t.contains('возможност') ||
        t.contains('покажи что') ||
        t.contains('о приложени');
  }

  static Future<String> localExplainerReply(Car car, String text) async {
    final female = await CarGenderGrammar.isCarFemaleForVoice(car);
    final she = female;
    final t = _norm(text);
    final name = _name(car);

    if (_mentionsCarSoul(t) ||
        t.contains('зачем') ||
        t.contains('для чего') ||
        t.contains('что такое')) {
      return she
          ? 'Car Soul нужен, чтобы машина была на связи: я напоминаю про ТО и страховку, '
              'веду расходы и заправки, храню документы и показываю машину на карте. '
              'Сейчас ты в демо со мной, $name — можешь спросить про пробег, масло, тормоза или траты.'
          : 'Car Soul связывает тебя с автомобилем: сервис, расходы, документы, карта и голос. '
              'В демо со мной, $name, можно проверить все разделы и спросить про пробег или ТО.';
    }

    if (asksAboutDemoOrApp(text)) {
      return welcomeMessage(car, female: female);
    }

    if (t.contains('голос') || t.contains('озвуч') || t.contains('говори')) {
      return she
          ? 'Это мой собственный голос, и он не меняется! Женский или мужской, зависит от пола машины в разделе «Данные автомобиля». '
              'Нажми на волну на главной, и просто болтай со мной.'
          : 'Это мой голос, и он всегда один и тот же! Пол настраивается в разделе «Данные автомобиля». '
              'Нажми на волну на главной, и поговорим.';
    }

    if (t.contains('пробег') || t.contains('одометр') || t.contains('сколько проех')) {
      return 'У меня на одометре 87 450 км, и я ещё ${she ? 'полна' : 'полон'} сил! В реальном профиле пробег приходит с трекера или обновляется в чате, а от него я считаю, когда пора на ТО.';
    }

    if (t.contains('масл') || t.contains('то ') || t.endsWith(' то') || t.contains('сервис') || t.contains('обслуж')) {
      return she
          ? 'В демо масло меняли около 6 200 км назад, интервал — 10 000 км, так что запас ещё есть. '
              'Загляни во вкладку «Сервис» — там видна вся шкала износа узлов.'
          : 'До замены масла в демо ещё около 3 800 км при интервале 10 000 км. '
              'Подробности — на вкладке «Сервис».';
    }

    if (t.contains('колодк') || t.contains('тормоз') || t.contains('диск')) {
      return 'В демо-примере тормозные колодки в норме, но скоро плановая проверка. В разделе «Сервис» можно нажать на любой узел и обновить замену.';
    }

    if (t.contains('аккум') || t.contains('акб') || t.contains('напряж') || t.contains('заряд') || t.contains('завед')) {
      return she
          ? 'Сейчас по демо-телематике 12.6 В — аккумулятор бодрый, заведусь спокойно. На главной сверху всегда видно напряжение.'
          : 'Напряжение в демо 12.6 В — норма. С реальным трекером я предупрежу, если заряд начнёт проседать.';
    }

    if (t.contains('расход') || t.contains('бенз') || t.contains('топлив') || t.contains('заправ') || t.contains('эконом') || t.contains('деньг') || t.contains('трат')) {
      return 'Во вкладке «Экономика» в демо уже лежат примеры заправок и расходов. Плюс через кнопку «Давай экономить» можно посмотреть скидки на топливо и ОСАГО.';
    }

    if (t.contains('карт') || t.contains('где ты') || t.contains('маршрут') || t.contains(' геолокац') || t.contains('сто ')) {
      return 'На вкладке «Карта» я показываю демо-позицию, постройку маршрута и поиск СТО рядом.';
    }

    if (t.contains('документ') || t.contains('осаго') || t.contains('стс') || t.contains('птс') || t.contains('права')) {
      return 'Кнопка «Всё под рукой» внизу открывает СТС, ПТС, права и полисы — их можно отсканировать камерой.';
    }

    if (_looksLikeCasualSmallTalk(t)) {
      return she
          ? 'На связи! Я $name, чувствую себя отлично — 12.6 В, к поездке готова. О чём поговорим: пробег, сервис, расходы или возможности приложения?'
          : 'На связи! Я $name, всё в норме. Спрашивай про пробег, ТО, расходы или вкладки приложения.';
    }

    final variants = she
        ? <String>[
            'В демо я отвечаю без облачного ИИ, но знаю свои демо-данные: 87 450 км пробега, 12.6 В на АКБ, порядок по маслу. Спроси про сервис, расходы, карту или зачем нужен Car Soul!',
            'Сейчас демо-режим, поэтому сложные свободные темы я не гуглю. Зато могу рассказать про пробег, масло, тормоза, экономику или как устроен Car Soul.',
            'Я $name в демо-версии. Попробуй спросить: «какой пробег?», «что по маслу?», «зачем Car Soul?» или открой вкладки Сервис и Экономика.',
          ]
        : <String>[
            'В демо я без облачного ИИ, но знаю демо-параметры: 87 450 км, 12.6 В, статус ТО. Спроси про пробег, сервис, траты или зачем нужен Car Soul.',
            'Это витрина без облачного чата. Спроси про масло, колодки, аккумулятор, расходы или возможности Car Soul — отвечу по делу.',
            'Я $name в демо-режиме. Спроси: «какой пробег?», «что с ТО?» или «зачем приложение?».',
          ];
    final pick = variants[_fallbackTurn % variants.length];
    _fallbackTurn++;
    return pick;
  }

  static bool _looksLikeCasualSmallTalk(String t) {
    return t.contains('привет') ||
        t.contains('здравств') ||
        t.contains('добрый') ||
        t.contains('доброе') ||
        t.contains('как дела') ||
        t.contains('как ты') ||
        t.contains('как жизнь') ||
        t.contains('что делаешь') ||
        t.contains('спасибо') ||
        t == 'ок' ||
        t == 'ага' ||
        t == 'хорошо' ||
        t == 'понятно';
  }

  static Future<String> localChatReply(Car car, String text) =>
      localExplainerReply(car, text);
}
