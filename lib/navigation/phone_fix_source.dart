import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../services/phone_route_recorder.dart';
import '../utils/power_diagnostics.dart';
import 'drive_camera.dart';
import 'phone_fix_filter.dart';
import 'vehicle_position.dart';

/// Одна точка телефона для ведения. Пока пишется поездка, второй поток не открывается.
///
/// Во время активной навигации — более частый/точный поток (bestForNavigation),
/// иначе — экономичный high + 5 м.
class PhoneFixSource extends ChangeNotifier {
  PhoneFixSource._() {
    PhoneRouteRecorder.instance.addListener(_onRecorder);
    PhoneRouteRecorder.instance.liveFix.addListener(_onRecorderFix);
  }

  static final PhoneFixSource instance = PhoneFixSource._();

  GeoFix? _own;
  bool _wanted = false;
  bool _navigationActive = false;
  StreamSubscription<Position>? _sub;
  bool _streamIsNavProfile = false;
  bool _wasRecording = false;

  /// Сглаживание своего потока; у записи поездки — свой фильтр.
  final PhoneFixFilter _filter = PhoneFixFilter(maxAccuracyM: 80);

  /// Последний принятый fix (для диагностики).
  GeoFix? get fix {
    final recorder = PhoneRouteRecorder.instance;
    if (recorder.recording) {
      // Запись отдаёт каждый сглаженный фикс, а не только сохранённые точки.
      final smooth = recorder.liveFix.value;
      if (smooth != null) return smooth;
    }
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

  /// Сброс сглаживания (после фона — иначе анти-телепорт держит старт).
  void resetFilter() => _filter.reset();

  /// Свежий замер (после фона / перед пересчётом). Не блокирует поток.
  ///
  /// [forResume]: не отдаём древний [_own] при ошибке/плохой точности —
  /// вызывающий делает hard-snap только по актуальному GPS.
  /// Сначала lastKnown (быстро), затем один getCurrentPosition с коротким
  /// таймаутом — без bestForNavigation, чтобы UI не ждал 6+ секунд.
  Future<GeoFix?> pollOnce({bool forResume = false}) async {
    if (forResume) _filter.reset();
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return forResume ? null : _own;
      }
      if (forResume) {
        final last = await Geolocator.getLastKnownPosition()
            .timeout(const Duration(milliseconds: 350), onTimeout: () => null);
        final quick = _fixFromPosition(last, accLimit: 150);
        if (quick != null) {
          final smooth = _filter.filter(quick) ?? quick;
          _own = smooth;
          notifyListeners();
          // Параллельно не ждём best — resume уже получил точку.
          unawaited(_refreshCurrentInBackground());
          return smooth;
        }
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          // Resume: high быстрее bestForNavigation и достаточно для snap.
          accuracy: (!forResume && _navigationActive)
              ? LocationAccuracy.bestForNavigation
              : LocationAccuracy.high,
          distanceFilter: 0,
        ),
      ).timeout(Duration(seconds: forResume ? 3 : 4));
      final accLimit = forResume ? 120.0 : 80.0;
      final fix = _fixFromPosition(pos, accLimit: accLimit);
      if (fix == null) {
        return forResume ? null : _own;
      }
      // После длинной паузы фильтр мог отвергнуть скачок — берём сырой фикс.
      final smooth = _filter.filter(fix) ?? fix;
      _own = smooth;
      notifyListeners();
      return smooth;
    } catch (_) {
      return forResume ? null : _own;
    }
  }

  GeoFix? _fixFromPosition(Position? pos, {required double accLimit}) {
    if (pos == null) return null;
    if (!pos.accuracy.isFinite || pos.accuracy > accLimit) return null;
    final speed = (pos.speed.isFinite && pos.speed >= 0) ? pos.speed : null;
    final heading = pos.heading;
    final course = (heading.isFinite && heading >= 0 && (speed ?? 0) >= 1.2)
        ? heading
        : null;
    return GeoFix(
      lat: pos.latitude,
      lon: pos.longitude,
      at: pos.timestamp.toUtc(),
      source: PositionSourceKind.phone,
      accuracyM: pos.accuracy,
      speedMps: speed,
      courseDeg: course,
    );
  }

  /// Дожимаем точность после быстрого lastKnown — без блокировки resume.
  Future<void> _refreshCurrentInBackground() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 0,
        ),
      ).timeout(const Duration(seconds: 4));
      final fix = _fixFromPosition(pos, accLimit: 120);
      if (fix == null) return;
      final smooth = _filter.filter(fix) ?? fix;
      _own = smooth;
      notifyListeners();
    } catch (_) {}
  }

  void _onRecorder() {
    _sync();
    // Секундный таймер записи не новый фикс — слушателей будим только
    // при старте/стопе записи; сами фиксы идут через [_onRecorderFix].
    final recording = PhoneRouteRecorder.instance.recording;
    if (recording == _wasRecording) return;
    _wasRecording = recording;
    if (!recording) _filter.reset();
    notifyListeners();
  }

  void _onRecorderFix() {
    if (!PhoneRouteRecorder.instance.recording) return;
    if (PhoneRouteRecorder.instance.liveFix.value == null) return;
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
      // Ведение: максимум частоты и точности, без порога по расстоянию —
      // стоянку и шум отсекает PhoneFixFilter, а не ОС.
      if (Platform.isAndroid) {
        return AndroidSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 0,
          intervalDuration: const Duration(milliseconds: 500),
        );
      }
      if (Platform.isIOS) {
        return AppleSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          activityType: ActivityType.automotiveNavigation,
          distanceFilter: 0,
          pauseLocationUpdatesAutomatically: false,
          // Маршрут активен — продолжаем GPS в фоне, чтобы после
          // возврата сразу быть на актуальной точке.
          allowBackgroundLocationUpdates: true,
        );
      }
      return const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
      );
    }
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
        intervalDuration: const Duration(seconds: 2),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 3,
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
        'distanceFilterM': nav ? 0 : 3,
      });
      _streamIsNavProfile = nav;
      _filter.reset();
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
        final double? speed =
            (pos.speed.isFinite && pos.speed >= 0) ? pos.speed : null;
        final heading = pos.heading;
        final course =
            (heading.isFinite && heading >= 0 && (speed ?? 0) >= 1.2)
                ? heading
                : null;
        // Калман по точности + отсев телепортов и дрейфа на стоянке.
        final smooth = _filter.filter(
          GeoFix(
            lat: pos.latitude,
            lon: pos.longitude,
            at: pos.timestamp.toUtc(),
            source: PositionSourceKind.phone,
            accuracyM: pos.accuracy,
            speedMps: speed,
            courseDeg: course,
          ),
        );
        if (smooth == null) {
          PowerDiagnostics.noteGpsRejected('filter');
          return;
        }
        _own = smooth;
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
