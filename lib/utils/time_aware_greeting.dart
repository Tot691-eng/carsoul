/// Приветствия по локальному времени пользователя.
class TimeAwareGreeting {
  TimeAwareGreeting._();

  static int _hour(DateTime now) => now.toLocal().hour;

  /// Утро для «доброе утро» — 05:00–11:59.
  static bool isMorning(DateTime now) {
    final h = _hour(now);
    return h >= 5 && h < 12;
  }

  static bool isWeekend(DateTime now) {
    final w = now.toLocal().weekday;
    return w == DateTime.saturday || w == DateTime.sunday;
  }

  /// Начало окна отложенного утреннего сообщения (минуты от полуночи).
  /// Будни: 08:30–10:00; выходные: 09:30–11:00.
  static int scheduledMorningStartMinute(DateTime now) =>
      isWeekend(now) ? (9 * 60 + 30) : (8 * 60 + 30);

  /// Конец окна (исключительно), минуты от полуночи.
  static int scheduledMorningEndMinute(DateTime now) =>
      isWeekend(now) ? (11 * 60) : (10 * 60);

  /// Длина окна в минутах.
  static int scheduledMorningSpanMinutes(DateTime now) =>
      scheduledMorningEndMinute(now) - scheduledMorningStartMinute(now);

  /// Окно отложенного утреннего сообщения (будни 08:30–10:00, выходные 09:30–11:00).
  static bool inScheduledMorningWindow(DateTime now) {
    final local = now.toLocal();
    final mins = local.hour * 60 + local.minute;
    return mins >= scheduledMorningStartMinute(local) &&
        mins < scheduledMorningEndMinute(local);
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
    if (h >= 5 && h < 12) {
      return 'Доброе утро, я $name. Чем помочь?';
    }
    if (h >= 12 && h < 18) {
      return 'Добрый день! Я $name. Чем помочь?';
    }
    if (h >= 18 && h < 23) {
      return 'Добрый вечер! Я $name. Чем помочь?';
    }
    return 'Привет! Я $name. Чем помочь?';
  }
}
