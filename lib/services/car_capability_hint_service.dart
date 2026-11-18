import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import 'car_engagement_policy.dart';
import 'car_life_engagement_service.dart';
import 'car_personality_voice.dart';

/// Раз в неделю — подсказка о возможностях; один раз — про виджет.
class CarCapabilityHintService {
  CarCapabilityHintService._();

  /// Ответ на «что ты умеешь?» — функции приложения, не дистанционный прогрев.
  static String appFeaturesReply({
    required Car car,
  }) {
    final dn = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();
    return 'Я живу в приложении Car Soul — вот что умею:\n\n'
        '• Чат: спросить, где я, какая скорость, напряжение, погода у машины.\n'
        '• Карта: место, маршруты, заправки, СТО, парковки, «мои места».\n'
        '• Сервис: износ по пробегу, напоминания, запись на СТО, подбор запчастей.\n'
        '• История: ремонты и обслуживание, которые мы уже сделали.\n'
        '• Экономика: топливо, парковки, штрафы, страховки — можно писать в чат, например «заправка 3000».\n'
        '• Если подключён блок управления — по отдельной команде могу завести, прогреть или открыть двери.\n\n'
        'Напиши, что нужно — и я подскажу следующий шаг.\n\n'
        '— $dn';
  }

  static String _hintLastKey(int carId) => 'car_${carId}_capability_hint_last';
  static String _hintIndexKey(int carId) => 'car_${carId}_capability_hint_idx';
  static String _widgetHintKey(int carId) => 'car_${carId}_widget_hint_shown';

  static const _hints = [
    (
      title: 'parts',
      text:
          'Кстати, я умею подбирать запчасти по VIN или модели — просто напиши '
          '«найди колодки» или «нужен фильтр».',
      actionLabel: 'Пример запроса',
      actionType: 'capability_hint_parts',
    ),
    (
      title: 'news',
      text:
          'Если интересно, что нового в мире авто — спроси «новости» или «что нового». '
          'Я сам подтяну свежие заголовки.',
      actionLabel: null,
      actionType: null,
    ),
    (
      title: 'travel',
      text:
          'Хочешь куда-нибудь съездить — напиши «куда поехать» или «интересные места». '
          'Подберу идею и построю маршрут.',
      actionLabel: null,
      actionType: null,
    ),
    (
      title: 'economy',
      text:
          'Могу записывать расходы и заправки прямо в чате: «заправка 3000 ₽» или '
          '«парковка 200». Всё попадёт в экономику.',
      actionLabel: 'Открыть экономику',
      actionType: 'open_economy',
    ),
    (
      title: 'service',
      text:
          'Слежу за износом масла, колодок и фильтров. Загляни в «Сервис» — '
          'или спроси «когда менять масло?»',
      actionLabel: 'Открыть сервис',
      actionType: 'open_service',
    ),
    (
      title: 'diagnostic',
      text:
          'Если что-то стучит или светится лампа — опиши симптом в чате. '
          'Помогу разобраться по базе неисправностей.',
      actionLabel: null,
      actionType: null,
    ),
    (
      title: 'osago',
      text:
          'Могу помочь с ОСАГО — расчёт и напоминания. Напиши «осаго» или '
          'загляни в экономику → страховки.',
      actionLabel: 'ОСАГО',
      actionType: 'open_osago',
    ),
    (
      title: 'telemetry',
      text:
          'Спроси «где ты сейчас?», «какая скорость?» или «напряжение» — '
          'ответлю по телематике, если блок на связи.',
      actionLabel: null,
      actionType: null,
    ),
  ];

  static String _wrap(Car car, SharedPreferences prefs, String body) {
    final dn = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();
    final type = CarPersonalityVoice.resolveType(prefs, car);
    final intro = switch (type) {
      'humor' => 'Между делом — маленький лайфхак от меня:',
      'energetic' => 'Коротко о том, что я умею:',
      'calm' => 'На заметку:',
      _ => 'Коротко о функции:',
    };
    return '$intro $body\n\n— $dn';
  }

  /// Раз в ~7 дней — одна подсказка о возможностях.
  static Future<CarEngagementMessage?> maybeBuildWeeklyHint({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    if (!CarEngagementPolicy.intervalElapsed(
      prefs: prefs,
      carId: car.id,
      prefKey: _hintLastKey(car.id),
      minInterval: CarEngagementPolicy.capabilityHintInterval,
    )) {
      return null;
    }

    var idx = prefs.getInt(_hintIndexKey(car.id)) ?? 0;
    final hint = _hints[idx % _hints.length];
    idx = (idx + 1) % _hints.length;

    await prefs.setInt(_hintIndexKey(car.id), idx);
    await CarEngagementPolicy.markIntervalNow(prefs, _hintLastKey(car.id));

    return CarEngagementMessage(
      text: _wrap(car, prefs, hint.text),
      emotion: ChatMessageEmotion.joy,
      actionLabel: hint.actionLabel,
      actionType: hint.actionType,
    );
  }

  /// Один раз — рекомендация поставить виджет (через ~5 дней после первого запуска).
  static Future<CarEngagementMessage?> maybeBuildWidgetHint({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    if (prefs.getBool(_widgetHintKey(car.id)) == true) return null;

    final firstOpenRaw = prefs.getString('car_${car.id}_first_open_ts');
    final firstOpen = firstOpenRaw != null ? DateTime.tryParse(firstOpenRaw) : null;
    if (firstOpen == null) {
      await prefs.setString(
        'car_${car.id}_first_open_ts',
        DateTime.now().toIso8601String(),
      );
      return null;
    }
    if (DateTime.now().difference(firstOpen) < const Duration(days: 5)) {
      return null;
    }

    await prefs.setBool(_widgetHintKey(car.id), true);

    final dn = car.nickname.trim().isNotEmpty
        ? car.nickname.trim()
        : car.getDisplayName();
    final type = CarPersonalityVoice.resolveType(prefs, car);
    final body = switch (type) {
      'humor' =>
        'Хочешь, буду «сидеть» прямо на главном экране? Добавь виджет Car Soul — '
            'пробег, статус и мои короткие реплики без лишних тапов. '
            'Долгое нажатие на рабочий стол → Виджеты → Car Soul.',
      'energetic' =>
        'Совет: поставь виджет Car Soul на главный экран — пробег и статус всегда на виду! '
            'Долгое нажатие на рабочий стол → Виджеты → Car Soul.',
      _ =>
        'Если удобно — добавь виджет Car Soul на главный экран: пробег, статус машины '
            'и важные сообщения без открытия приложения. '
            'Долгое нажатие на рабочий стол → Виджеты → Car Soul.',
    };

    return CarEngagementMessage(
      text: '$body\n\n— $dn',
      emotion: ChatMessageEmotion.care,
    );
  }
}
