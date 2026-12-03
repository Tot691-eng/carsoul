import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'services/car_documents_cloud_sync.dart';
import 'services/osago_calculation_job_service.dart';

class Session extends ChangeNotifier {
  Session({ApiClient? api}) : api = api ?? ApiClient() {
    this.api.onTokensUpdated = (access, refresh) async {
      this.api.accessToken = access;
      if (refresh != null && refresh.isNotEmpty) {
        this.api.refreshToken = refresh;
      }
      await _persist();
    };
  }

  final ApiClient api;
  bool ready = false;
  bool busy = false;
  String? error;
  List<Map<String, dynamic>> cars = const [];
  Map<String, dynamic>? selectedCar;
  Map<String, dynamic>? me;

  bool get isLoggedIn =>
      (api.accessToken != null && api.accessToken!.isNotEmpty);

  int? get selectedCarId {
    final id = selectedCar?['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  String get carTitle {
    final c = selectedCar;
    if (c == null) return 'Car Soul';
    final nick = (c['nickname'] ?? c['name'] ?? '').toString().trim();
    final brand = (c['brand'] ?? '').toString().trim();
    final model = (c['model'] ?? '').toString().trim();
    if (nick.isNotEmpty) return nick;
    final joined = '$brand $model'.trim();
    return joined.isEmpty ? 'Авто' : joined;
  }

  /// Только локальные prefs — без сети, чтобы UI не зависал на старте.
  Future<void> bootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 3));
      api.accessToken = prefs.getString('cs_web_access');
      api.refreshToken = prefs.getString('cs_web_refresh');
      final carId = prefs.getInt('cs_web_car_id');
      if (carId != null) {
        selectedCar = {'id': carId, 'nickname': 'Авто'};
      }
    } catch (_) {
      // prefs недоступны — просто покажем логин
    }
    ready = true;
    notifyListeners();
    if (isLoggedIn) {
      Future<void>(() async {
        try {
          await refreshCars();
          try {
            me = await api.me();
          } catch (_) {}
          notifyListeners();
        } catch (_) {
          // Попробуем refresh до logout.
          final ok = await api.refreshAccessToken();
          if (!ok) {
            await logout();
            return;
          }
          try {
            await refreshCars();
          } catch (_) {
            await logout();
          }
        }
      });
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (api.accessToken != null) {
      await prefs.setString('cs_web_access', api.accessToken!);
    } else {
      await prefs.remove('cs_web_access');
    }
    if (api.refreshToken != null) {
      await prefs.setString('cs_web_refresh', api.refreshToken!);
    } else {
      await prefs.remove('cs_web_refresh');
    }
    final id = selectedCar?['id'];
    if (id is int) {
      await prefs.setInt('cs_web_car_id', id);
    } else if (id != null) {
      await prefs.setInt('cs_web_car_id', int.tryParse('$id') ?? 0);
    }
  }

  Future<void> login(String email, String password) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await api.login(email, password);
      try {
        me = await api.me();
      } catch (_) {}
      await refreshCars();
      selectedCar = cars.isNotEmpty ? cars.first : null;
      await _persist();
      // После повторного входа (не только F5): поднять osago_bg_job_v1 + poll.
      unawaited(OsagoCalculationJobService.instance.restore(api: api));
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> register({
    required String email,
    required String password,
    required String code,
    String? name,
  }) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await api.register(
        email: email,
        password: password,
        code: code,
        name: name,
      );
      if (!isLoggedIn) {
        await api.login(email, password);
      }
      try {
        me = await api.me();
      } catch (_) {}
      await refreshCars();
      selectedCar = cars.isNotEmpty ? cars.first : null;
      await _persist();
      unawaited(OsagoCalculationJobService.instance.restore(api: api));
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshCars() async {
    cars = await api.cars().timeout(const Duration(seconds: 20));
    if (selectedCar != null) {
      final id = selectedCar!['id'];
      Map<String, dynamic>? found;
      for (final c in cars) {
        if (c['id'] == id || '${c['id']}' == '$id') {
          found = c;
          break;
        }
      }
      selectedCar = found ?? (cars.isNotEmpty ? cars.first : selectedCar);
    } else if (cars.isNotEmpty) {
      selectedCar = cars.first;
    }
    await _persist();
    notifyListeners();
  }

  Future<void> selectCar(Map<String, dynamic> car) async {
    selectedCar = car;
    await _persist();
    notifyListeners();
    final id = selectedCarId;
    if (id != null && id > 0 && isLoggedIn) {
      unawaited(CarDocumentsCloudSync.pullDocumentsIfNewer(api, id));
    }
  }

  /// После create/update: обновить список и выбрать авто без reload страницы.
  Future<void> refreshMe() async {
    try {
      me = await api.me();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> upsertAndSelectCar(Map<String, dynamic> car) async {
    final id = car['id'];
    final next = <Map<String, dynamic>>[];
    var replaced = false;
    for (final c in cars) {
      if (c['id'] == id || '${c['id']}' == '$id') {
        next.add(Map<String, dynamic>.from(car));
        replaced = true;
      } else {
        next.add(c);
      }
    }
    if (!replaced) next.insert(0, Map<String, dynamic>.from(car));
    cars = next;
    selectedCar = Map<String, dynamic>.from(car);
    await _persist();
    notifyListeners();
    // Подтянуть актуальный список с сервера (не блокируем UI при сбое).
    try {
      await refreshCars();
      if (id != null) {
        for (final c in cars) {
          if (c['id'] == id || '${c['id']}' == '$id') {
            selectedCar = c;
            await _persist();
            notifyListeners();
            break;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> logout() async {
    api.accessToken = null;
    api.refreshToken = null;
    cars = const [];
    selectedCar = null;
    me = null;
    await _persist();
    notifyListeners();
  }
}
