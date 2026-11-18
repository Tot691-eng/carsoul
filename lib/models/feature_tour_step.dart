/// Цель подсветки в обучении (актуально под хаб-главную).
enum FeatureTourTarget {
  none,
  /// Крупный автомобиль и плашка настроения.
  hubCar,
  /// Звуковая волна под настроением.
  hubWave,
  /// Карточка сообщения.
  hubChat,
  /// Поле «Спроси…», микрофон.
  hubComposer,
  /// Кнопка «+» с картой, сервисом, экономикой и сканером.
  hubPlus,
  /// Три нижние кнопки: документы, Старт, гараж.
  hubDock,
  /// Старые цели секций — оставлены, чтобы прошлые шаги не ломались.
  hubMap,
  hubService,
  hubHistory,
  hubEconomy,
  /// Поле ввода в открытом чате.
  chatInput,
  appBarSettings,
}

/// Один шаг интерактивного обучения.
class FeatureTourStep {
  const FeatureTourStep({
    required this.id,
    required this.title,
    required this.description,
    this.tabIndex,
    this.target = FeatureTourTarget.none,
    this.highlight,
    this.isLast = false,
    this.openChat = false,
  });

  final String id;
  final String title;
  final String description;
  final String? highlight;
  /// Индекс экрана (0 = хаб/чат, 1 карта…). Для шагов хаба обычно 0.
  final int? tabIndex;
  final FeatureTourTarget target;
  final bool isLast;
  /// Открыть чат (поле ввода видно только там).
  final bool openChat;
}
