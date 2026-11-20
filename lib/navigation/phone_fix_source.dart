import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../services/phone_route_recorder.dart';
import '../utils/power_diagnostics.dart';
import 'drive_camera.dart';
import 'vehicle_position.dart';

/// Одна точка телефона для ведения. Пока пишется поездка, второй поток не открывается.
///
/// Во время активной навигации — более частый/точный поток (bestForNavigation),
/// иначе — экономичный high + 5 м.
class PhoneFixSource extends ChangeNotifier {
  PhoneFixSource._() {
    PhoneRouteRecorder.instance.addListener(_onRecorder);
  }

  static final PhoneFixSource instance = PhoneFixSource._();

  GeoFix? _own;
  bool _wanted = false;
  bool _navigationActive = false;
  StreamSubscription<Position>? _sub;
  bool _streamIsNavProfile = false;

  /// Последний принятый fix (для диагностики).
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

  bool get navigationProfileActive => _navigationActive && _streamIsNavProfile;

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

  /// Активное ведение по маршруту — отдельный GPS-профиль (чаще / точнее).
  void setNavigationActive(bool active) {
    if (_navigationActive == active) return;
    _navigationActive = active;
    PowerDiagnostics.log('gps_nav_profile', {'active': active});
    // Перезапуск потока при смене профиля.
    unawaited(_restartIfNeeded());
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

  Future<void> _restartIfNeeded() async {
    if (!_wanted || PhoneRouteRecorder.instance.recording) {
      await _stop();
      return;
    }
    if (_sub != null && _streamIsNavProfile == _navigationActive) return;
    await _stop();
    await _listen();
  }

  void _sync() {
    if (!_wanted || PhoneRouteRecorder.instance.recording) {
      unawaited(_stop());
      return;
    }
    if (_sub != null && _streamIsNavProfile == _navigationActive) return;
    unawaited(_restartIfNeeded());
  }

  LocationSettings _settings() {
    if (_navigationActive) {
      if (Platform.isAndroid) {
        return AndroidSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 1,
          intervalDuration: const Duration(milliseconds: 800),
        );
      }
      return const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 1,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    );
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
      final nav = _navigationActive;
      PowerDiagnostics.noteGpsListenStart();
      PowerDiagnostics.log('gps_listen_profile', {
        'nav': nav,
        'accuracy': nav ? 'bestForNavigation' : 'high',
        'distanceFilterM': nav ? 1 : 5,
      });
      _streamIsNavProfile = nav;
      _sub = Geolocator.getPositionStream(
        locationSettings: _settings(),
      ).listen((pos) {
        // Навигация терпит чуть хуже accuracy; idle — жёстче.
        final maxAcc = _navigationActive ? 80.0 : 50.0;
        if (pos.accuracy > maxAcc) {
          PowerDiagnostics.noteGpsRejected('accuracy');
          return;
        }
        final age = DateTime.now().toUtc().difference(pos.timestamp.toUtc());
        if (age > const Duration(seconds: 8)) {
          PowerDiagnostics.noteGpsRejected('stale');
          return;
        }
        final speed = pos.speed < 0 ? 0.0 : pos.speed;
        final heading = pos.heading;
        final course = (heading >= 0 && speed >= 1.2) ? heading : null;
        _own = GeoFix(
          lat: pos.latitude,
          lon: pos.longitude,
          at: pos.timestamp.toUtc(),
          source: PositionSourceKind.phone,
          accuracyM: pos.accuracy,
          speedMps: speed,
          courseDeg: course,
        );
        PowerDiagnostics.noteGpsFix(
          accuracyM: pos.accuracy,
          ageMs: age.inMilliseconds,
        );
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
    _streamIsNavProfile = false;
    if (had) PowerDiagnostics.noteGpsListenStop();
  }
}
