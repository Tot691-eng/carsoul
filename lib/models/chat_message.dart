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
  }) {
    return ChatMessage(
      id: id,
      text: text,
      isUserMessage: false,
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
}
