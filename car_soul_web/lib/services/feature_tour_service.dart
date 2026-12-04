import 'package:shared_preferences/shared_preferences.dart';

import '../models/feature_tour_step.dart';

/// Интерактивный тур по хабу (slim Android FeatureTourService).
class FeatureTourService {
  FeatureTourService._();

  static const completedKey = 'app_feature_tour_completed_v4';
  static const completedUserIdKey = 'app_feature_tour_completed_uid_v2';

  static List<FeatureTourStep> steps() => const [
        FeatureTourStep(
          id: 'welcome',
          target: FeatureTourTarget.hubCar,
          title: 'Это ваш автомобиль',
          description:
              'На главном экране машина со своим настроением. Настроение меняет то, как она с вами говорит.',
          highlight: 'CarSoul — окно в мир твоего автомобиля.',
        ),
        FeatureTourStep(
          id: 'wave',
          target: FeatureTourTarget.hubWave,
          title: 'Голос автомобиля',
          description:
              'Красная волна — голос. Нажмите её, чтобы поговорить. На Web STT зависит от браузера (BROWSER_LIMIT).',
        ),
        FeatureTourStep(
          id: 'chat',
          target: FeatureTourTarget.hubChat,
          title: 'Сообщения',
          description:
              'Карточка под волной — приветствие или последняя реплика. Можно открыть полную переписку.',
        ),
        FeatureTourStep(
          id: 'composer',
          target: FeatureTourTarget.hubComposer,
          title: 'Спросите прямо здесь',
          description:
              'Поле «Спроси…» отправляет текст в чат. Можно записать расход: «заправил 2500».',
        ),
        FeatureTourStep(
          id: 'plus',
          target: FeatureTourTarget.hubPlus,
          title: 'Кнопка «+»',
          description:
              'Карта, сервис, экономика, история, достижения и сканер — один вход.',
        ),
        FeatureTourStep(
          id: 'dock',
          target: FeatureTourTarget.hubDock,
          title: 'Три кнопки внизу',
          description:
              'Документы · Старт (поездка/SOS) · Мой гараж. «Старт» и «+» — разные меню.',
        ),
        FeatureTourStep(
          id: 'settings',
          target: FeatureTourTarget.appBarSettings,
          title: 'Настройки',
          description:
              'Шестерёнка: тема, подписка, пробег. Здесь же можно пройти обучение снова.',
        ),
        FeatureTourStep(
          id: 'finish',
          title: 'Ваш автомобиль на связи',
          description:
              'Car Soul помогает через чат, сервис, расходы и карту — без выдуманных данных.',
          isLast: true,
        ),
      ];

  static Future<bool> shouldShow({int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    if (userId != null && userId > 0) {
      // Новый аккаунт на том же устройстве — тур снова.
      return prefs.getInt(completedUserIdKey) != userId;
    }
    return !(prefs.getBool(completedKey) ?? false);
  }

  static Future<void> markCompleted({int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(completedKey, true);
    if (userId != null && userId > 0) {
      await prefs.setInt(completedUserIdKey, userId);
    }
  }

  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(completedKey);
    await prefs.remove(completedUserIdKey);
  }
}
