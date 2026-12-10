import 'route_plan.dart';

/// Локальный пересчёт remaining distance / ETA по прогрессу на кешированном маршруте.
/// Без сетевых запросов — только геометрия + исходный ETA плана + скорость.
class NavigationProgress {
  NavigationProgress._();

  static double remainingDistanceM({
    required double routeLengthM,
    required double progressM,
    double? planDistanceM,
  }) {
    final total = routeLengthM > 1 ? routeLengthM : (planDistanceM ?? 0);
    if (total <= 0) return 0;
    return (total - progressM).clamp(0.0, total);
  }

  /// Секунды до прибытия по оставшейся длине.
  /// Смешиваем долю исходного ETA (с пробками) и оценку по текущей скорости.
  static int remainingEtaSeconds({
    required RoutePlan plan,
    required double routeLengthM,
    required double progressM,
    double? speedMps,
  }) {
    final total = routeLengthM > 1 ? routeLengthM : plan.distanceM;
    final rem = remainingDistanceM(
      routeLengthM: total,
      progressM: progressM,
      planDistanceM: plan.distanceM,
    );
    // Уже на финише — 0, не «1 мин» при 0,0 км.
    if (total <= 1 || rem < 5) return 0;

    final frac = (rem / total).clamp(0.0, 1.0);
    final scaled = plan.etaSeconds * frac;

    final speed = (speedMps ?? 0).clamp(0.0, 50.0);
    if (speed >= 1.2) {
      final bySpeed = rem / speed;
      // Больше веса у исходного traffic ETA, скорость подтягивает динамику.
      return (scaled * 0.62 + bySpeed * 0.38).round().clamp(1, 99999);
    }
    // Стоим / ползём — не обнуляем ETA до нуля по скорости.
    return scaled.round().clamp(1, 99999);
  }

  static DateTime? etaClock({required int remainingSeconds}) {
    if (remainingSeconds <= 0) return DateTime.now();
    return DateTime.now().add(Duration(seconds: remainingSeconds));
  }

  /// Порог «мы на месте»: остаток ленты или близость к точке назначения.
  static const double arrivalRemainMeters = 40;
  static const double arrivalDestMeters = 55;

  static bool isArrived({
    required double remainingM,
    required double progressM,
    required double routeLengthM,
    double? distanceToDestinationM,
    double remainThresholdM = arrivalRemainMeters,
    double destThresholdM = arrivalDestMeters,
  }) {
    if (remainingM.isFinite && remainingM <= remainThresholdM) return true;
    if (routeLengthM > 1 &&
        progressM.isFinite &&
        progressM >= routeLengthM - remainThresholdM) {
      return true;
    }
    final d = distanceToDestinationM;
    if (d != null && d.isFinite && d <= destThresholdM) return true;
    return false;
  }
}
