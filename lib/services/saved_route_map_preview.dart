import 'package:flutter/foundation.dart';

import '../models/geo_point.dart';
import '../models/saved_route.dart';

/// Сохранённый маршрут из списка «Маршруты» — линия на карте (не путать с записью GPS).
class SavedRouteMapPreview extends ChangeNotifier {
  SavedRouteMapPreview._();
  static final SavedRouteMapPreview instance = SavedRouteMapPreview._();

  String? _title;
  List<GeoPoint> _points = const [];

  bool get active => _points.length >= 2;
  String? get title => _title;
  List<GeoPoint> get points => _points;

  void show(SavedRoute route) {
    if (route.track.length < 2) return;
    _title = route.title;
    _points = List<GeoPoint>.from(route.track);
    notifyListeners();
  }

  void clear() {
    if (_points.isEmpty) return;
    _title = null;
    _points = const [];
    notifyListeners();
  }
}
