import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/geo_point.dart';
import 'gpx_service.dart';

/// Запись поездки GPS телефона. Точки пишутся на диск, закрытие приложения
/// поездку не завершает: при следующем запуске запись продолжается.
class PhoneRouteRecorder extends ChangeNotifier {
  PhoneRouteRecorder._();
  static final PhoneRouteRecorder instance = PhoneRouteRecorder._();

  static const _fileName = 'phone_trip_active.json';

  bool _recording = false;
  int? carId;
  final List<GeoPoint> _points = [];
  final List<int> _times = [];
  final List<double> _speeds = [];
  final List<double> _accuracies = [];
  double _distanceM = 0;
  DateTime? _startedAt;
  GeoPoint? parkedAt;
  StreamSubscription<Position>? _sub;
  Timer? _flushTimer;
  Timer? _clockTimer;
  bool _restored = false;

  bool get recording => _recording;

  /// Точка идущей записи. Карта берёт её и не открывает второй GPS.
  GeoPoint? get livePoint =>
      _recording && _points.isNotEmpty ? _points.last : null;

  DateTime? get liveAtUtc {
    if (!_recording || _times.isEmpty) return null;
    return DateTime.fromMillisecondsSinceEpoch(_times.last, isUtc: true);
  }

  /// Последняя принятая скорость, м/с. В буфере она хранится в км/ч.
  double? get liveSpeedMps {
    if (!_recording || _speeds.isEmpty) return null;
    return _speeds.last / 3.6;
  }

  double? get liveAccuracyM {
    if (!_recording || _accuracies.isEmpty) return null;
    return _accuracies.last;
  }
  double get distanceKm => _distanceM / 1000.0;
  int get pointCount => _points.length;
  Duration get elapsed => _startedAt == null
      ? Duration.zero
      : DateTime.now().difference(_startedAt!);
  List<GeoPoint> get points => List.unmodifiable(_points);
  DateTime? get startedAt => _startedAt;

  Future<void> restoreIfActive() async {
    if (_restored || _recording) return;
    _restored = true;
    final file = await _storageFile();
    if (!await file.exists()) return;
    Map<String, dynamic> map;
    try {
      map = Map<String, dynamic>.from(jsonDecode(await file.readAsString()) as Map);
    } catch (_) {
      return;
    }
    if (map['recording'] != true) return;
    carId = (map['carId'] as num?)?.toInt();
    _startedAt = DateTime.tryParse('${map['startedAt'] ?? ''}');
    _distanceM = (map['distanceM'] as num?)?.toDouble() ?? 0;
    _points
      ..clear()
      ..addAll(_decodePoints(map['points']));
    _times
      ..clear()
      ..addAll(_decodeDoubles(map['times']).map((e) => e.round()));
    _speeds
      ..clear()
      ..addAll(_decodeDoubles(map['speeds']));
    _accuracies
      ..clear()
      ..addAll(_decodeDoubles(map['accuracies']));
    if (_points.isNotEmpty) parkedAt = _points.last;
    _recording = true;
    notifyListeners();
    await _listen();
  }

  Future<bool> start({int? forCarId}) async {
    if (_recording) return true;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return false;
    }
    carId = forCarId ?? carId;
    _points.clear();
    _times.clear();
    _speeds.clear();
    _accuracies.clear();
    _distanceM = 0;
    _startedAt = DateTime.now();
    parkedAt = null;
    _recording = true;
    notifyListeners();
    await _persist();
    await _listen();
    return true;
  }

  LocationSettings _settings() {
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 8,
        intervalDuration: const Duration(seconds: 4),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'CarSoul записывает поездку',
          notificationText: 'Маршрут сохранится, даже если свернуть приложение',
          notificationChannelName: 'Запись поездки',
          enableWakeLock: true,
        ),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 8,
    );
  }

  Future<void> _listen() async {
    await _sub?.cancel();
    try {
      _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(
        _onPosition,
        onError: (_) {},
      );
    } catch (_) {
      _sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 8,
        ),
      ).listen(_onPosition, onError: (_) {});
    }
    _flushTimer?.cancel();
    _flushTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_recording) unawaited(_persist());
    });
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_recording) return;
      notifyListeners();
    });
  }

  void _onPosition(Position pos) {
    if (!_recording) return;
    if (pos.accuracy > 50) return;
    final p = GeoPoint(pos.latitude, pos.longitude);
    if (_points.isNotEmpty) {
      final prev = _points.last;
      final d = Geolocator.distanceBetween(prev.lat, prev.lon, p.lat, p.lon);
      if (d < 8) return;
      final dt = _times.isEmpty
          ? null
          : (pos.timestamp.millisecondsSinceEpoch - _times.last) / 1000.0;
      if (dt != null && dt > 0 && (d / dt) > 70) return;
      _distanceM += d;
    }
    _points.add(p);
    _times.add(pos.timestamp.toUtc().millisecondsSinceEpoch);
    _speeds.add(pos.speed < 0 ? 0 : pos.speed * 3.6);
    _accuracies.add(pos.accuracy);
    parkedAt = p;
    unawaited(_rememberCarFix(p, isStart: _points.length == 1));
    notifyListeners();
    if (_points.length % 5 == 0) unawaited(_persist());
  }

  Future<void> _rememberCarFix(GeoPoint p, {required bool isStart}) async {
    final id = carId;
    if (id == null || id <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('map_${id}_car_lat', p.lat);
    await prefs.setDouble('map_${id}_car_lon', p.lon);
    final prefix = isStart ? 'trip_start' : 'trip_end';
    await prefs.setDouble('map_${id}_${prefix}_lat', p.lat);
    await prefs.setDouble('map_${id}_${prefix}_lon', p.lon);
    if (isStart) {
      await prefs.setDouble('map_${id}_trip_end_lat', p.lat);
      await prefs.setDouble('map_${id}_trip_end_lon', p.lon);
    }
  }

  Future<({List<GeoPoint> track, List<int> times, double km, int? carId, DateTime? startedAt})?>
      stop() async {
    if (!_recording) return null;
    _recording = false;
    await _sub?.cancel();
    _sub = null;
    _flushTimer?.cancel();
    _clockTimer?.cancel();
    _clockTimer = null;
    if (_points.isNotEmpty) {
      parkedAt = _points.last;
      await _rememberCarFix(_points.last, isStart: false);
    }
    notifyListeners();
    await _deleteFile();
    if (_points.length < 2) {
      _clearBuffers();
      notifyListeners();
      return null;
    }
    final km = GpxService.trackLengthKm(_points);
    final out = (
      track: List<GeoPoint>.from(_points),
      times: List<int>.from(_times),
      km: km,
      carId: carId,
      startedAt: _startedAt,
    );
    _clearBuffers();
    notifyListeners();
    return out;
  }

  void cancel() {
    _recording = false;
    _sub?.cancel();
    _sub = null;
    _flushTimer?.cancel();
    _clockTimer?.cancel();
    _clockTimer = null;
    _clearBuffers();
    unawaited(_deleteFile());
    notifyListeners();
  }

  void _clearBuffers() {
    _points.clear();
    _times.clear();
    _speeds.clear();
    _accuracies.clear();
    _distanceM = 0;
    _startedAt = null;
  }

  Future<File> _storageFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  Future<void> _persist() async {
    if (!_recording) return;
    final file = await _storageFile();
    final body = jsonEncode({
      'recording': true,
      'carId': carId,
      'startedAt': _startedAt?.toIso8601String(),
      'distanceM': _distanceM,
      'points': _points.map((p) => [p.lat, p.lon]).toList(),
      'times': _times,
      'speeds': _speeds,
      'accuracies': _accuracies,
    });
    await file.writeAsString(body, flush: true);
  }

  Future<void> _deleteFile() async {
    final file = await _storageFile();
    if (await file.exists()) await file.delete();
  }

  List<GeoPoint> _decodePoints(dynamic raw) {
    if (raw is! List) return const [];
    final out = <GeoPoint>[];
    for (final e in raw) {
      try {
        out.add(GeoPoint.fromJson(e));
      } catch (_) {}
    }
    return out;
  }

  List<double> _decodeDoubles(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map((e) => (e as num?)?.toDouble() ?? 0).toList();
  }
}
