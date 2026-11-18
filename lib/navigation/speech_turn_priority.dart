/// Пока говорит навигация, обычная реплика не забирает голос и не обрывает её.
class SpeechTurnPriority {
  DateTime? quietUntil;

  void hold(Duration length, {DateTime? now}) {
    final until = (now ?? DateTime.now()).add(length);
    final current = quietUntil;
    if (current == null || until.isAfter(current)) quietUntil = until;
  }

  bool blocksCasual({bool navigation = false, DateTime? now}) {
    if (navigation) return false;
    final until = quietUntil;
    if (until == null) return false;
    return (now ?? DateTime.now()).isBefore(until);
  }
}
