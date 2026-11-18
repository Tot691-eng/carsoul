/// Мост камеры MapScreen ↔ CarsoulLibreMap без GlobalKey на private State.
/// Методы регистрирует LibreMap в initState; MapScreen вызывает при zoom/orb.
class MapCameraBridge {
  Future<void> Function(double deltaZoom)? zoomBy;
  Future<void> Function({double bearingDelta, double tiltDelta})? nudgePose;
  Future<void> Function()? resetDrivePose;
  Future<void> Function()? resetNorth;
  double? Function()? currentZoom;
  double? Function()? currentBearing;
  double? Function()? currentTilt;

  void clear() {
    zoomBy = null;
    nudgePose = null;
    resetDrivePose = null;
    resetNorth = null;
    currentZoom = null;
    currentBearing = null;
    currentTilt = null;
  }
}
