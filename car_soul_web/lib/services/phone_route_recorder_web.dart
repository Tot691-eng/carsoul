import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Foreground-only запись трека (BROWSER_LIMIT: нет фона как на Android).
class PhoneRouteRecorderWeb {
  PhoneRouteRecorderWeb._();

  static const _prefsKey = 'web_phone_route_recording_v1';
  static StreamSubscription<Position>? _sub;
  static final List<({double lat, double lon, int ms})> _points = [];
  static bool _active = false;

  static bool get isActive => _active;
  static List<({double lat, double lon, int ms})> get points =>
      List.unmodifiable(_points);

  static Future<bool> start() async {
    if (_active) return true;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return false;
    }
    if (!await Geolocator.isLocationServiceEnabled()) return false;

    _points.clear();
    _active = true;
    await _persist();
    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 8,
      ),
    ).listen((pos) {
      _points.add((
        lat: pos.latitude,
        lon: pos.longitude,
        ms: DateTime.now().millisecondsSinceEpoch,
      ));
      unawaited(_persist());
    });
    return true;
  }

  static Future<List<({double lat, double lon})>> stop() async {
    await _sub?.cancel();
    _sub = null;
    _active = false;
    final out = [for (final p in _points) (lat: p.lat, lon: p.lon)];
    _points.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    return out;
  }

  static Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'active': _active,
        'points': [
          for (final p in _points) {'lat': p.lat, 'lon': p.lon, 'ms': p.ms},
        ],
      }),
    );
  }
}
