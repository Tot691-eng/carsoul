/// Эмоция AI-сообщения для цветового кодирования пузыря
enum ChatMessageEmotion {
  /// забота — бирюзовый градиент
  care,
  /// предупреждение — тёплый оранжевый
  warning,
  /// тревога — приглушённый красный
  alert,
  /// радость — солнечный жёлтый
  joy,
  /// нейтральный (по умолчанию)
  neutral,
}

/// Модель сообщения в чате
class ChatMessage {
  final String id;
  final String text;
  final bool isUserMessage;
  final DateTime timestamp;
  /// Эмоция для AI-сообщений (цвет пузыря)
  final ChatMessageEmotion? emotion;
  /// Гео-контекст: показывается как "📍 описание"
  final String? geoContext;
  /// Необязательная "кнопка" внутри сообщения (например, открыть Сервис)
  final String? actionLabel;
  /// Тип действия (обрабатывается UI чата)
  final String? actionType;
  /// URL для действий вроде «Заказать» (открытие ZZap)
  final String? actionUrl;
  /// Вторая кнопка (например, маршрут ко второму месту).
  final String? actionLabel2;
  final String? actionType2;
  final String? actionUrl2;
  /// Третья кнопка (например, «Пока рано»).
  final String? actionLabel3;
  final String? actionType3;
  final String? actionUrl3;
  /// Ответ на сообщение (ветка диалога)
  final String? replyToId;
  /// Краткая цитата для UI
  final String? replyPreviewText;

  // --- Лента «мира автомобиля»: пост ленты и сообщение чата — одна сущность. ---
  /// Тема (см. [FeedTopic]): «ЭКОНОМИКА», «НАШИ ПОЕЗДКИ»…
  final String? topic;
  /// Тип (см. [FeedType]): WARNING, DAILY_CARE, MEMORY…
  final String? feedType;
  /// Приоритет P0…P7; null — по типу.
  final int? priority;
  /// После этого момента пост не показывается в ленте (в чате остаётся).
  final DateTime? expiresAt;
  /// Откуда факт: telemetry, weather, trips, memory, documents, user…
  final String? source;
  /// Ключ связанного события: одно событие — один пост, а не дубликаты.
  final String? eventKey;
  /// Куда вести по тапу из ленты: chat, memory, map, service, economy…
  final String? deepLink;
  /// Сколько раз пост показан в ленте.
  int shownCount;
  DateTime? lastShownAt;
  /// Когда пользователь открыл пост.
  DateTime? readAt;
  /// Реакция владельца: confirmed, dismissed, later…
  String? reaction;

  ChatMessage({
    String? id,
    required this.text,
    required this.isUserMessage,
    DateTime? timestamp,
    this.emotion,
    this.geoContext,
    this.actionLabel,
    this.actionType,
    this.actionUrl,
    this.actionLabel2,
    this.actionType2,
    this.actionUrl2,
    this.actionLabel3,
    this.actionType3,
    this.actionUrl3,
    this.replyToId,
    this.replyPreviewText,
    this.topic,
    this.feedType,
    this.priority,
    this.expiresAt,
    this.source,
    this.eventKey,
    this.deepLink,
    this.shownCount = 0,
    this.lastShownAt,
    this.readAt,
    this.reaction,
  })  : id = id ?? _newId(),
        timestamp = timestamp ?? DateTime.now();

  static int _seq = 0;

  static String _newId() {
    _seq += 1;
    return '${DateTime.now().microsecondsSinceEpoch}_$_seq';
  }

  /// Создать сообщение пользователя
  factory ChatMessage.user(
    String text, {
    String? id,
    String? replyToId,
    String? replyPreviewText,
  }) {
    return ChatMessage(
      id: id,
      text: text,
      isUserMessage: true,
      replyToId: replyToId,
      replyPreviewText: replyPreviewText,
    );
  }

  /// Создать сообщение от AI (нейтральное)
  factory ChatMessage.ai(
    String text, {
    String? id,
    ChatMessageEmotion? emotion,
    String? geoContext,
    String? actionLabel,
    String? actionType,
    String? actionUrl,
    String? actionLabel2,
    String? actionType2,
    String? actionUrl2,
    String? actionLabel3,
    String? actionType3,
    String? actionUrl3,
    String? replyToId,
    String? replyPreviewText,
    String? topic,
    String? feedType,
    int? priority,
    DateTime? expiresAt,
    String? source,
    String? eventKey,
    String? deepLink,
  }) {
    return ChatMessage(
      id: id,
      text: text,
      isUserMessage: false,
      topic: topic,
      feedType: feedType,
      priority: priority,
      expiresAt: expiresAt,
      source: source,
      eventKey: eventKey,
      deepLink: deepLink,
      emotion: emotion ?? ChatMessageEmotion.neutral,
      geoContext: geoContext,
      actionLabel: actionLabel,
      actionType: actionType,
      actionUrl: actionUrl,
      actionLabel2: actionLabel2,
      actionType2: actionType2,
      actionUrl2: actionUrl2,
      actionLabel3: actionLabel3,
      actionType3: actionType3,
      actionUrl3: actionUrl3,
      replyToId: replyToId,
      replyPreviewText: replyPreviewText,
    );
  }

  /// Копия с другим текстом/эмоцией: метаданные ленты и счётчики сохраняются.
  ChatMessage copyWith({
    String? text,
    ChatMessageEmotion? emotion,
    DateTime? timestamp,
    String? topic,
    String? feedType,
    int? priority,
    DateTime? expiresAt,
    bool clearExpiresAt = false,
    String? eventKey,
    String? deepLink,
    String? reaction,
  }) {
    return ChatMessage(
      id: id,
      text: text ?? this.text,
      isUserMessage: isUserMessage,
      timestamp: timestamp ?? this.timestamp,
      emotion: emotion ?? this.emotion,
      geoContext: geoContext,
      actionLabel: actionLabel,
      actionType: actionType,
      actionUrl: actionUrl,
      actionLabel2: actionLabel2,
      actionType2: actionType2,
      actionUrl2: actionUrl2,
      actionLabel3: actionLabel3,
      actionType3: actionType3,
      actionUrl3: actionUrl3,
      replyToId: replyToId,
      replyPreviewText: replyPreviewText,
      topic: topic ?? this.topic,
      feedType: feedType ?? this.feedType,
      priority: priority ?? this.priority,
      expiresAt: clearExpiresAt ? null : (expiresAt ?? this.expiresAt),
      source: source,
      eventKey: eventKey ?? this.eventKey,
      deepLink: deepLink ?? this.deepLink,
      shownCount: shownCount,
      lastShownAt: lastShownAt,
      readAt: readAt,
      reaction: reaction ?? this.reaction,
    );
  }
}
