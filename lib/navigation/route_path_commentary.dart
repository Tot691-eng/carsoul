import 'route_plan.dart';

/// Короткий комментарий ассистента к выбранному маршруту
/// («через МКАД», «по городу», «в объезд»…).
class RoutePathCommentary {
  RoutePathCommentary._();

  static String forPlan(RoutePlan plan) {
    final blob = _blob(plan);
    if (blob.isEmpty) {
      return _byDistance(plan);
    }

    final viaRing = _matchAny(blob, const [
      'мкад',
      'мка д',
      'кольцев',
      'кад',
      'ск ',
      'ттк',
      'третье транспорт',
      'садовое',
    ]);
    final viaHighway = _matchAny(blob, const [
      'шоссе',
      'трасс',
      'автодор',
      'скоростн',
      'магистрал',
      'аэропорт',
    ]);
    final viaBypass = _matchAny(blob, const [
      'объезд',
      'окружн',
      'развязк',
      'дублёр',
      'дублер',
    ]);
    final viaCenter = _matchAny(blob, const [
      'центр',
      'кремл',
      'бульвар',
      'набережн',
      'переулок',
    ]);
    final viaCity = _matchAny(blob, const [
      'улиц',
      'проспект',
      'перекрёст',
      'перекрест',
      'район',
    ]);

    if (viaRing && viaBypass) return 'Едем в объезд по кольцу.';
    if (viaRing) return 'Едем через МКАД / кольцо.';
    if (viaBypass) return 'Едем в объезд.';
    if (viaHighway && !viaCity) return 'Едем по трассе.';
    if (viaCenter) return 'Едем через городской центр.';
    if (viaCity && viaHighway) return 'Смешанный путь: город и трасса.';
    if (viaCity) return 'Едем по городу.';
    return _byDistance(plan);
  }

  static String _byDistance(RoutePlan plan) {
    final km = plan.distanceM / 1000.0;
    if (km < 3) return 'Короткий городской участок.';
    if (km < 12) return 'В основном по городу.';
    if (km < 35) return 'Средний путь, смотри пробки.';
    return 'Дальний заезд — лучше не съезжать с основного.';
  }

  static String _blob(RoutePlan plan) {
    final b = StringBuffer();
    for (final m in plan.maneuvers) {
      b.write(' ');
      b.write(m.instruction.toLowerCase());
    }
    // Иногда в instruction пусто — подстрахуемся профилем.
    b.write(' ');
    b.write(plan.profile.toLowerCase());
    return b.toString();
  }

  static bool _matchAny(String text, List<String> keys) {
    for (final k in keys) {
      if (text.contains(k)) return true;
    }
    return false;
  }
}
