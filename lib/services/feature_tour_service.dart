import 'package:shared_preferences/shared_preferences.dart';

import '../models/feature_tour_step.dart';
import '../utils/constants.dart';

/// Хранение состояния и сценарий обучения по приложению.
class FeatureTourService {
  static List<FeatureTourStep> steps() {
    return [
      FeatureTourStep(
        id: 'welcome',
        tabIndex: 0,
        target: FeatureTourTarget.hubCar,
        title: 'Это ваш автомобиль',
        description:
            'На главном экране машина со своим настроением. Настроение меняет её выражение и то, как она с вами говорит.',
        highlight:
            'CarSoul — окно в мир твоего автомобиля, а не набор кнопок.',
      ),
      FeatureTourStep(
        id: 'wave',
        tabIndex: 0,
        target: FeatureTourTarget.hubWave,
        title: 'Голос автомобиля',
        description:
            'Красная волна под настроением — это голос. Нажмите её, чтобы поговорить. Волна слушает вас и откликается, когда машина отвечает.',
      ),
      FeatureTourStep(
        id: 'chat',
        tabIndex: 0,
        target: FeatureTourTarget.hubChat,
        title: 'Последнее сообщение',
        description:
            'Карточка под волной — приветствие или последняя реплика автомобиля. Нажмите её, чтобы открыть полную переписку.',
      ),
      FeatureTourStep(
        id: 'composer',
        tabIndex: 0,
        target: FeatureTourTarget.hubComposer,
        title: 'Спросите прямо здесь',
        description:
            'Поле «Спроси…» отправляет текст в тот же чат. Микрофон справа распознаёт речь и тоже отправляет её в эту переписку.',
      ),
      FeatureTourStep(
        id: 'plus',
        tabIndex: 0,
        target: FeatureTourTarget.hubPlus,
        title: 'Кнопка «+»',
        description:
            'Здесь карта, сервис, экономика, история, достижения, «Давай экономить» и сканирование чека или заказ-наряда. Это те же разделы, просто вход один.',
      ),
      FeatureTourStep(
        id: 'dock',
        tabIndex: 0,
        target: FeatureTourTarget.hubDock,
        title: 'Три кнопки внизу',
        description:
            'Слева «Всё под рукой» — документы. По центру «Старт»: поговорить, запись поездки, SOS и быстрые команды. Справа «Мой гараж» — выбор автомобиля.',
        highlight:
            '«Старт» и «+» — разные меню. Поездка и SOS остаются в «Старте».',
      ),
      FeatureTourStep(
        id: 'settings',
        tabIndex: 0,
        target: FeatureTourTarget.appBarSettings,
        title: 'Настройки',
        description:
            'Иконка шестерёнки вверху: тема, карта, пробег. Здесь же можно пройти обучение ещё раз.',
      ),
      FeatureTourStep(
        id: 'finish',
        tabIndex: 0,
        title: 'Ваш автомобиль на связи',
        description:
            'Car Soul — живой автомобиль-помощник: знает себя и помогает через чат, сервис, расходы и карту.',
        highlight:
            'Один вопрос в чат — и вы почувствуете, что машина действительно с вами.',
        isLast: true,
      ),
    ];
  }

  static const _firstOfferMsPrefix = 'feature_tour_first_offer_ms_';
  static const _softTimeout = Duration(days: 3);

  /// Показывать обучение этому пользователю (новый аккаунт на том же телефоне — снова да).
  /// Soft-timeout: через 3 дня без завершения тур не блокирует routine/casual.
  static Future<bool> shouldShow({int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    if (userId == null || userId <= 0) {
      return !(prefs.getBool(AppConstants.featureTourCompletedKey) ?? false);
    }

    final doneUid = prefs.getInt(AppConstants.featureTourCompletedUserIdKey);
    if (doneUid == userId) return false;
    // Не наследуем «пройдено» от другого аккаунта на этом устройстве.
    final key = '$_firstOfferMsPrefix$userId';
    final firstMs = prefs.getInt(key);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (firstMs == null || firstMs <= 0) {
      await prefs.setInt(key, nowMs);
      return true;
    }
    if (nowMs - firstMs >= _softTimeout.inMilliseconds) {
      return false;
    }
    return true;
  }

  static Future<void> markCompleted({int? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.featureTourCompletedKey, true);
    if (userId != null && userId > 0) {
      await prefs.setInt(AppConstants.featureTourCompletedUserIdKey, userId);
    }
  }

  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.featureTourCompletedKey);
    await prefs.remove(AppConstants.featureTourCompletedUserIdKey);
  }
}
