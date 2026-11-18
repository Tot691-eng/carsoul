/// Когда API занят телематикой, диагностика не доходит — приоритеты опроса.
class TelemetryPollGate {
  TelemetryPollGate._();

  static bool mapTabActive = false;
  static bool diagnosticInProgress = false;
  /// Приложение на переднем плане (не paused/detached).
  static bool appInForeground = true;

  /// Опрос координат на карте (только когда вкладка «Карта» открыта).
  static bool get allowMapLocationPoll =>
      mapTabActive && appInForeground && !diagnosticInProgress;

  /// Фоновые задачи карты (SOS, пробег) — только на активной вкладке.
  static bool get allowMapBackgroundWork =>
      mapTabActive && appInForeground && !diagnosticInProgress;

  /// Синхронизация одометра / трек (не во время диагностики).
  static bool get allowOdometerSync =>
      appInForeground && !diagnosticInProgress;

  /// Любой новый сетевой запрос телематики (кроме диагностики).
  static bool get allowTelemetryNetwork =>
      appInForeground && !diagnosticInProgress;
}
