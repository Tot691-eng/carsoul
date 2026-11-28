/// Тема поста в ленте «мира автомобиля». Пост ленты — это то же сообщение чата,
/// просто с темой, типом и приоритетом. Список тем расширяется добавлением строки.
class FeedTopic {
  FeedTopic._();

  static const String state = 'state';
  static const String needs = 'needs';
  static const String economy = 'economy';
  static const String trips = 'trips';
  static const String world = 'world';
  static const String history = 'history';
  static const String habits = 'habits';
  static const String music = 'music';
  static const String care = 'care';
  static const String safety = 'safety';
  static const String documents = 'documents';
  static const String control = 'control';
  static const String news = 'news';
  static const String travel = 'travel';
  static const String achievements = 'achievements';
  static const String tips = 'tips';
  static const String garage = 'garage';
  static const String day = 'day';
  static const String acquaintance = 'acquaintance';
  /// Обычный ответ в диалоге — без рубрики.
  static const String talk = 'talk';

  static const Map<String, String> _labels = <String, String>{
    state: 'Как я себя чувствую',
    needs: 'О чём попросить',
    economy: 'Деньги и расход',
    trips: 'Наши поездки',
    world: 'Вокруг нас',
    history: 'Что мы помним',
    habits: 'Наши привычки',
    music: 'Музыка',
    care: 'Забота обо мне',
    safety: 'Безопасность',
    documents: 'Документы',
    control: 'Управление',
    news: 'Автоновости',
    travel: 'Куда съездить',
    achievements: 'Наши достижения',
    tips: 'Что я умею',
    garage: 'Мой гараж',
    day: 'Как прошёл день',
    acquaintance: 'Знакомство',
    talk: '',
  };

  /// Все темы, которые видит пользователь (для настроек и тестов).
  static List<String> get all =>
      _labels.keys.where((k) => k != talk).toList(growable: false);

  static String label(String? topic) => _labels[topic ?? ''] ?? '';
}

/// Тип поста: от него зависят длительность показа и приоритет.
class FeedType {
  FeedType._();

  static const String criticalWarning = 'CRITICAL_WARNING';
  static const String warning = 'WARNING';
  static const String information = 'INFORMATION';
  static const String reminder = 'REMINDER';
  static const String education = 'EDUCATION';
  static const String proactive = 'PROACTIVE';
  static const String recommendation = 'RECOMMENDATION';
  static const String offer = 'OFFER';
  static const String memory = 'MEMORY';
  static const String achievement = 'ACHIEVEMENT';
  static const String interaction = 'INTERACTION';
  static const String dailyCare = 'DAILY_CARE';
  static const String preference = 'PREFERENCE';
  static const String prediction = 'PREDICTION';
  static const String event = 'EVENT';

  /// P0 — самое срочное, P7 — фон.
  static int defaultPriority(String? type) {
    switch (type) {
      case criticalWarning:
        return 0;
      case warning:
        return 1;
      case reminder:
        return 2;
      case interaction:
      case event:
        return 3;
      case dailyCare:
      case proactive:
      case prediction:
        return 4;
      case recommendation:
      case memory:
      case achievement:
        return 5;
      case information:
      case preference:
      case offer:
        return 6;
      case education:
        return 7;
    }
    return 6;
  }
}

/// Сколько держать пост на экране, пока лента листается сама.
class FeedTiming {
  FeedTiming._();

  static Duration showFor(String text, {String? type}) {
    if (type == FeedType.criticalWarning) {
      // Критичное не листается само: ждёт, пока его прочтут.
      return Duration.zero;
    }
    final n = text.trim().length;
    if (n <= 70) return const Duration(seconds: 6);
    if (n <= 160) return const Duration(seconds: 12);
    return const Duration(seconds: 18);
  }
}
