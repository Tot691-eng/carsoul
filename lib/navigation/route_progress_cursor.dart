import 'route_remaining.dart';

/// Монотонный прогресс по ленте: не откатываем trim назад из‑за шума GPS.
class RouteProgressCursor {
  int _segmentIndex = 0;
  double _t = 0;
  bool _has = false;
  List<({double lat, double lon})>? _lastPoints;

  void reset() {
    _segmentIndex = 0;
    _t = 0;
    _has = false;
    _lastPoints = null;
  }

  List<({double lat, double lon})> trimForward({
    required List<({double lat, double lon})> geometry,
    required double lat,
    required double lon,
    double maxSnapM = 90,
  }) {
    final detail = RouteRemaining.trimDetail(
      geometry: geometry,
      lat: lat,
      lon: lon,
      maxSnapM: maxSnapM,
    );
    if (!detail.snapped) {
      _lastPoints = detail.points;
      return detail.points;
    }

    if (_has) {
      final wentBack = detail.segmentIndex < _segmentIndex ||
          (detail.segmentIndex == _segmentIndex && detail.t + 0.02 < _t);
      if (wentBack) {
        final prev = _lastPoints;
        if (prev != null && prev.length >= 2) {
          final kept = <({double lat, double lon})>[
            (lat: lat, lon: lon),
            ...prev.skip(1),
          ];
          _lastPoints = kept;
          return kept;
        }
      }
    }

    _segmentIndex = detail.segmentIndex;
    _t = detail.t;
    _has = true;
    _lastPoints = detail.points;
    return detail.points;
  }
}
