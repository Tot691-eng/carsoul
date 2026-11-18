import '../utils/constants.dart';

/// Yandex MapKit camera helpers for CarSoul primary 2D/3D.
///
/// MapKit accepts tilt in degrees (0 = top-down). Empirically the SDK clamps
/// near **60°** — values above that are not a true steeper pitch and must not
/// be faked in UI. Libre/MapLibre remains the reserve engine for deeper tilt
/// (~82°) when the tile provider is OSM/2GIS.
class YandexMapCamera {
  YandexMapCamera._();

  /// Hard SDK-safe ceiling; do not request higher.
  static const double maxTiltDeg = 60.0;

  /// Drive / «3D» default under the ceiling (headroom for orb nudge).
  static const double driveTiltDeg = 55.0;

  /// Flat map.
  static const double flatTiltDeg = 0.0;

  /// Smooth enter/leave 3D on the same Yandex PlatformView.
  static const double tiltAnimSeconds = 0.55;

  static bool isYandexProvider(String mapProvider) =>
      mapProvider == AppConstants.mapProviderYandex;

  /// Primary path: Yandex MapKit with perspective tilt (same widget as 2D).
  static bool usesYandex3d({
    required bool show3d,
    required String mapProvider,
  }) =>
      show3d && isYandexProvider(mapProvider);

  /// Reserve path: CarsoulLibreMap (OpenFreeMap / MapLibre).
  static bool usesLibre3d({
    required bool show3d,
    required String mapProvider,
  }) =>
      show3d && !isYandexProvider(mapProvider);

  static double clampTilt(double tiltDeg) =>
      tiltDeg.clamp(flatTiltDeg, maxTiltDeg);

  static double targetTilt({
    required bool show3d,
    required bool manualPose,
    required double manualTiltDeg,
  }) {
    if (!show3d) return flatTiltDeg;
    if (manualPose) return clampTilt(manualTiltDeg);
    return driveTiltDeg;
  }
}
