/// Канал дистрибуции: Play Store vs своя APK-раздача.
///
/// Сборка Play:
/// `flutter build appbundle --flavor play --dart-define=CARSOUL_DIST=play`
///
/// Sideload (как сейчас через api.ewaz-m.ru):
/// `flutter build apk --flavor sideload --dart-define=CARSOUL_DIST=sideload`
class CarsoulDistribution {
  CarsoulDistribution._();

  static const String channel =
      String.fromEnvironment('CARSOUL_DIST', defaultValue: 'sideload');

  static bool get isPlayStore => channel == 'play';

  /// Свой APK-апдейтер и REQUEST_INSTALL_PACKAGES — только вне Play.
  static bool get allowSideloadUpdates => !isPlayStore;

  /// Подсказку demo/demo на логине в витрине Play не показываем
  /// (учётку ревьюеру дают в Console, не на экране).
  static bool get showDemoLoginHint => !isPlayStore;
}
