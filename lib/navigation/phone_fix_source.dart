import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../services/phone_route_recorder.dart';
import '../utils/power_diagnostics.dart';
import 'drive_camera.dart';
import 'vehicle_position.dart';

/// Одна точка телефона для ведения. Пока пишется поездка, второй поток не открывается.
class PhoneFixSource extends ChangeNotifier {
  PhoneFixSource._() {
    PhoneRouteRecorder.instance.addListener(_onRecorder);
  }

  static final PhoneFixSource instance = PhoneFixSource._();

  GeoFix? _own;
  bool _wanted = false;
  StreamSubscription<Position>? _sub;

  GeoFix? get fix {
    final recorder = PhoneRouteRecorder.instance;
    final live = recorder.livePoint;
    if (recorder.recording && live != null) {
      return GeoFix(
        lat: live.lat,
        lon: live.lon,
        at: recorder.liveAtUtc ?? DateTime.now().toUtc(),
        source: PositionSourceKind.phone,
        accuracyM: recorder.liveAccuracyM,
        speedMps: recorder.liveSpeedMps,
        courseDeg: _course(recorder),
      );
    }
    return _own;
  }

  double? _course(PhoneRouteRecorder recorder) {
    if (recorder.points.length < 2) return null;
    final a = recorder.points[recorder.points.length - 2];
    final b = recorder.points.last;
    return DriveCamera.bearingDeg(a.lat, a.lon, b.lat, b.lon);
  }

  void setWanted(bool wanted) {
    if (_wanted == wanted) {
      _sync();
      return;
    }
    _wanted = wanted;
    _sync();
  }

  /// Разовая точка с кнопки «я», пока поток ещё не успел дать fix.
  void seed(GeoFix fix) {
    _own = fix;
    notifyListeners();
  }

  void _onRecorder() {
    _sync();
    notifyListeners();
  }

  void _sync() {
    if (!_wanted || PhoneRouteRecorder.instance.recording) {
      unawaited(_stop());
      return;
    }
    if (_sub != null) return;
    unawaited(_listen());
  }

  Future<void> _listen() async {
    if (_sub != null || !_wanted || PhoneRouteRecorder.instance.recording) {
      return;
    }
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      // high + 5 м: достаточно для map-match, меньше батареи чем bestForNavigation/3 м.
      PowerDiagnostics.noteGpsListenStart();
      _sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen((pos) {
        if (pos.accuracy > 50) return;
        final speed = pos.speed < 0 ? 0.0 : pos.speed;
        // Курс GPS на месте/ползком ненадёжен (часто 0 «заглушка») —
        // без него map-match не штрафует сегменты «против шерсти».
        final heading = pos.heading;
        final course =
            (heading >= 0 && speed >= 1.2) ? heading : null;
        _own = GeoFix(
          lat: pos.latitude,
          lon: pos.longitude,
          at: pos.timestamp.toUtc(),
          source: PositionSourceKind.phone,
          accuracyM: pos.accuracy,
          speedMps: speed,
          courseDeg: course,
        );
        PowerDiagnostics.noteGpsFix();
        notifyListeners();
      }, onError: (_) {});
    } catch (_) {
      await _stop();
    }
  }

  Future<void> _stop() async {
    final had = _sub != null;
    await _sub?.cancel();
    _sub = null;
    if (had) PowerDiagnostics.noteGpsListenStop();
  }
}
