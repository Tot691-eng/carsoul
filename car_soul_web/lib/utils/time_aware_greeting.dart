/// Приветствия по локальному времени (паритет Android TimeAwareGreeting).
class TimeAwareGreeting {
  TimeAwareGreeting._();

  static int _hour(DateTime now) => now.toLocal().hour;

  static bool isMorning(DateTime now) {
    final h = _hour(now);
    return h >= 5 && h < 12;
  }

  static String shortGreeting(DateTime now) {
    final h = _hour(now);
    if (h >= 5 && h < 12) return 'Доброе утро.';
    if (h >= 12 && h < 18) return 'Добрый день.';
    if (h >= 18 && h < 23) return 'Добрый вечер.';
    return 'Привет.';
  }

  static String chatReply(String carName, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final h = _hour(n);
    final name = carName.trim().isEmpty ? 'я' : carName.trim();
    if (h >= 5 && h < 12) return 'Доброе утро, я $name. Чем помочь?';
    if (h >= 12 && h < 18) return 'Добрый день! Я $name. Чем помочь?';
    if (h >= 18 && h < 23) return 'Добрый вечер! Я $name. Чем помочь?';
    return 'Привет! Я $name. Чем помочь?';
  }
}
