import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../services/app_context_service.dart';
import '../services/car_fcm_service.dart';
import '../services/feature_tour_service.dart';
import '../services/chat_persistence_service.dart';
import '../utils/constants.dart';

/// Провайдер для управления аутентификацией
class AuthProvider with ChangeNotifier {
  final ApiService _apiService = ApiService();
  String? _token;
  bool _isLoading = false;
  String? _error;
  String? _email;
  String? _phone;
  String? _fullName;
  int? _userId;
  bool _previewWhitelist = false;
  String? _subscriptionStatus;
  int? _subscriptionDaysLeft;
  bool _subscriptionActive = true;
  bool _subscriptionBlocked = false;
  String? _paidUntil;
  String? _subscriptionPayUrl;
  double? _subscriptionAmountRub;
  String? _subscriptionTariffKey;
  String? _subscriptionTariffName;

  static const _previewWhitelistKey = 'user_preview_whitelist_v1';

  bool get isAuthenticated => _token != null;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get email => _email;
  String? get userPhone => _phone;
  String? get userFullName => _fullName;
  int? get userId => _userId;

  /// Белый список тестировщиков (полное приложение). По умолчанию false.
  bool get previewWhitelist => _previewWhitelist;

  String? get subscriptionStatus => _subscriptionStatus;
  int? get subscriptionDaysLeft => _subscriptionDaysLeft;
  bool get subscriptionActive => _subscriptionActive;
  bool get subscriptionBlocked => _subscriptionBlocked;
  String? get paidUntil => _paidUntil;

  /// Тариф Free (ежедневник без трекера).
  bool get isFreeTier {
    final k = (_subscriptionTariffKey ?? '').trim().toLowerCase();
    return k == 'free';
  }

  String get subscriptionPayUrl {
    var u = (_subscriptionPayUrl ?? '').trim();
    // Старый маркетинг / HTTPS sslip → рабочий HTTP pay page.
    if (u.contains('ewaz-m.ru/car_soul/app') && !u.contains('/billing/pay')) {
      u = '';
    }
    if (u.startsWith('https://194-156-116-118.sslip.io')) {
      u = 'http://${u.substring('https://'.length)}';
    }
    if (u.isNotEmpty) return u;
    final id = _userId;
    final mail = (_email ?? '').trim();
    final base = AppConstants.subscriptionPayLandingUrl;
    if (id == null) return base;
    final tariff = (_subscriptionTariffKey ?? '').trim().toLowerCase();
    final q = StringBuffer('uid=$id');
    if (mail.isNotEmpty) q.write('&email=${Uri.encodeComponent(mail)}');
    if (tariff.isNotEmpty) q.write('&tariff=${Uri.encodeComponent(tariff)}');
    return '$base?$q';
  }
  double? get subscriptionAmountRub => _subscriptionAmountRub;
  String? get subscriptionTariffKey => _subscriptionTariffKey;
  String? get subscriptionTariffName => _subscriptionTariffName;

  /// Отдельный id, чтобы демо-маршруты не смешивались с чужим аккаунтом.
  static const int demoLocalUserId = 910001;

  bool get isDemoAccount => _email == 'demo';
  bool get isTestAccount => _email == 'test@carsoul.com';
  bool get isTest2Account => _email == 'test2';

  /// Локальные/демо-аккаунты: без тяжёлой синхронизации телематики и одометра.
  bool get isOfflineStyleAccount =>
      isDemoAccount || isTestAccount || isTest2Account;

  /// Публичный доступ к ApiService для других экранов
  ApiService get apiService => _apiService;

  AuthProvider() {
    _apiService.onSessionTokensUpdated = _persistTokensAfterRefresh;
  }

  Future<void> _persistTokensAfterRefresh(String access, String? refresh) async {
    _token = access;
    _apiService.setToken(access);
    if (refresh != null && refresh.isNotEmpty) {
      _apiService.setRefreshToken(refresh);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConstants.tokenKey, access);
      if (refresh != null && refresh.isNotEmpty) {
        await prefs.setString(AppConstants.refreshTokenKey, refresh);
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _setPreviewWhitelist(bool value, {SharedPreferences? prefs}) async {
    _previewWhitelist = value;
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      await p.setBool(_previewWhitelistKey, value);
    } catch (_) {}
  }

  /// Загрузить сохранённые токены и email (после перезапуска процесса / сплэша).
  Future<void> loadStoredSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _token = prefs.getString(AppConstants.tokenKey);
      _email = prefs.getString(AppConstants.userEmailKey);
      _phone = prefs.getString(AppConstants.userPhoneKey);
      _fullName = prefs.getString('user_full_name');
      _userId = prefs.getInt('user_id_v1');
      _previewWhitelist = prefs.getBool(_previewWhitelistKey) ?? false;
      final refresh = prefs.getString(AppConstants.refreshTokenKey);
      if (_token != null) {
        _apiService.setToken(_token);
      }
      _apiService.setRefreshToken(refresh);
      // Локальные тестовые аккаунты всегда видят полный UI.
      if (isDemoAccount || isTestAccount || isTest2Account) {
        _previewWhitelist = true;
      }
      if (isDemoAccount) {
        _userId = demoLocalUserId;
        await prefs.setInt('user_id_v1', demoLocalUserId);
        await prefs.setInt(AppConstants.userIdKey, demoLocalUserId);
      }
      notifyListeners();
    } catch (e) {
      _error = 'Ошибка загрузки токена: $e';
      notifyListeners();
    }
    if (_token != null && !isOfflineStyleAccount) {
      unawaited(refreshUserProfile());
    }
  }

  /// Сбросить JWT без затирания чата и выбранной машины (истёкшая сессия).
  Future<void> _clearAuthOnly() async {
    _token = null;
    _phone = null;
    _fullName = null;
    _userId = null;
    _previewWhitelist = false;
    _apiService.setToken(null);
    _apiService.setRefreshToken(null);

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.tokenKey);
    await prefs.remove(AppConstants.refreshTokenKey);
    await prefs.remove(AppConstants.userEmailKey);
    await prefs.remove('user_id_v1');
    await prefs.remove(AppConstants.userIdKey);
    await prefs.remove('user_full_name');
    await prefs.remove(AppConstants.userPhoneKey);
    await prefs.remove(_previewWhitelistKey);
    notifyListeners();
  }

  static bool _isMissingUserOnServer(Object e) {
    final s = e.toString();
    return s.contains('Пользователь не найден') ||
        (s.contains('404') && s.contains('/auth/me'));
  }

  /// Загрузить телефон, имя и флаги UI с сервера.
  Future<bool> refreshUserProfile() async {
    if (_token == null || isOfflineStyleAccount) return true;
    try {
      final profile = await _apiService.getAuthMe();
      _phone = (profile['phone'] ?? '').toString().trim();
      _fullName = (profile['full_name'] ?? '').toString().trim();
      final idRaw = profile['id'];
      _userId = idRaw is int ? idRaw : int.tryParse('$idRaw');
      final prefs = await SharedPreferences.getInstance();
      if (_userId != null) {
        await prefs.setInt('user_id_v1', _userId!);
        await prefs.setInt(AppConstants.userIdKey, _userId!);
      }
      if (_phone != null && _phone!.isNotEmpty) {
        await prefs.setString(AppConstants.userPhoneKey, _phone!);
      }
      if (_fullName != null && _fullName!.isNotEmpty) {
        await prefs.setString('user_full_name', _fullName!);
      }
      await _setPreviewWhitelist(
        profile['preview_whitelist'] == true,
        prefs: prefs,
      );
      await _applySubscriptionFromProfile(profile, prefs: prefs);
      notifyListeners();
      return true;
    } on ApiUnauthorizedException {
      await _clearAuthOnly();
      _error =
          'Сессия устарела (старый сервер). Войдите снова или demo/demo для демо.';
      notifyListeners();
      return false;
    } catch (e) {
      if (_isMissingUserOnServer(e)) {
        await _clearAuthOnly();
        _error =
            'Аккаунта на новом сервере нет. Зарегистрируйтесь или войдите demo/demo.';
        notifyListeners();
        return false;
      }
      return true;
    }
  }

  Future<void> rememberYookassaPaymentId(String paymentId) async {
    final id = paymentId.trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.lastYookassaPaymentIdKey, id);
  }

  /// После оплаты ЮKassa webhook может не успеть — спрашиваем статус платежа на бэкенде.
  Future<void> syncYookassaAndRefresh({int attempts = 1}) async {
    if (_token == null || isDemoAccount || isTestAccount || isTest2Account) return;
    final prefs = await SharedPreferences.getInstance();
    final pid =
        (prefs.getString(AppConstants.lastYookassaPaymentIdKey) ?? '').trim();
    for (var i = 0; i < attempts; i++) {
      try {
        final data = await _apiService.post('/billing/sync-payment', {
          if (pid.isNotEmpty) 'payment_id': pid,
        });
        await _applySubscriptionFromProfile(data, prefs: prefs);
        notifyListeners();
        final status = (data['payment_status'] ?? data['status'] ?? '')
            .toString()
            .toLowerCase();
        if (status == 'succeeded' ||
            status == 'canceled' ||
            status == 'cancelled' ||
            data['days_left'] != null) {
          await refreshUserProfile();
          if (status == 'succeeded' ||
              status == 'canceled' ||
              status == 'cancelled') {
            return;
          }
        }
      } catch (_) {
        await refreshUserProfile();
      }
      if (i + 1 < attempts) {
        await Future<void>.delayed(Duration(seconds: 2 + i));
      }
    }
  }

  Future<void> _applySubscriptionFromProfile(
    Map<String, dynamic> profile, {
    SharedPreferences? prefs,
  }) async {
    prefs ??= await SharedPreferences.getInstance();
    if (profile.containsKey('subscription_status')) {
      _subscriptionStatus = profile['subscription_status']?.toString();
    }
    if (profile.containsKey('subscription_days_left') ||
        profile.containsKey('days_left')) {
      final daysRaw =
          profile['subscription_days_left'] ?? profile['days_left'];
      _subscriptionDaysLeft =
          daysRaw is int ? daysRaw : int.tryParse('$daysRaw');
    }
    if (profile.containsKey('subscription_is_active') ||
        profile.containsKey('is_active')) {
      _subscriptionActive =
          (profile['subscription_is_active'] ?? profile['is_active']) != false;
    }
    if (profile.containsKey('subscription_is_blocked') ||
        profile.containsKey('is_blocked')) {
      _subscriptionBlocked =
          (profile['subscription_is_blocked'] ?? profile['is_blocked']) == true;
    }
    _paidUntil = profile['paid_until']?.toString();
    var payUrl = (profile['subscription_pay_url'] ??
            profile['pay_url']?.toString() ??
            '')
        .toString()
        .trim();
    if (payUrl.contains('ewaz-m.ru/car_soul/app') &&
        !payUrl.contains('/billing/pay')) {
      payUrl = '';
    }
    _subscriptionPayUrl = payUrl.isEmpty ? null : payUrl;
    final amountRaw = profile['subscription_amount_rub'];
    _subscriptionAmountRub = amountRaw is num
        ? amountRaw.toDouble()
        : double.tryParse('$amountRaw');
    _subscriptionTariffKey = profile['subscription_tariff_key']?.toString();
    _subscriptionTariffName = profile['subscription_tariff_name']?.toString();
    if (isFreeTier) {
      _subscriptionActive = true;
      _subscriptionBlocked = false;
      _subscriptionStatus = 'free';
    }

    await prefs.setString(
      AppConstants.subscriptionStatusKey,
      _subscriptionStatus ?? '',
    );
    if (_subscriptionDaysLeft != null) {
      await prefs.setInt(
        AppConstants.subscriptionDaysLeftKey,
        _subscriptionDaysLeft!,
      );
    } else {
      await prefs.remove(AppConstants.subscriptionDaysLeftKey);
    }
    await prefs.setBool(
      AppConstants.subscriptionActiveKey,
      _subscriptionActive,
    );
    await prefs.setBool(
      AppConstants.subscriptionBlockedKey,
      _subscriptionBlocked,
    );
    await prefs.setString(
      AppConstants.subscriptionPaidUntilKey,
      _paidUntil ?? '',
    );
    await prefs.setString(
      AppConstants.subscriptionPayUrlKey,
      _subscriptionPayUrl ?? subscriptionPayUrl,
    );
    if (_subscriptionAmountRub != null) {
      await prefs.setDouble(
        AppConstants.subscriptionAmountKey,
        _subscriptionAmountRub!,
      );
    }
    await prefs.setString(
      AppConstants.subscriptionTariffKeyKey,
      _subscriptionTariffKey ?? '',
    );
    await prefs.setString(
      AppConstants.subscriptionTariffNameKey,
      _subscriptionTariffName ?? '',
    );
  }

  /// Вход в систему
  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    // Не смешивать refresh с Beget и токен с Selectel.
    _apiService.setToken(null);
    _apiService.setRefreshToken(null);

    // Локальный тестовый аккаунт №2 без запроса к серверу
    if (email == 'test2' && password == 'test2') {
      try {
        _token = 'test2_token';
        _email = email;
        _previewWhitelist = true;
        _apiService.setToken(_token);
        _apiService.setRefreshToken(null);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(AppConstants.tokenKey, _token!);
        await prefs.setString(AppConstants.userEmailKey, email);
        await prefs.remove(AppConstants.refreshTokenKey);
        await prefs.setBool(_previewWhitelistKey, true);
        _isLoading = false;
        notifyListeners();
        return true;
      } catch (e) {
        _error = 'Ошибка локального входа test2: $e';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    }

    // Локальный демо-аккаунт без запроса к серверу
    if (email == 'demo' && password == 'demo') {
      try {
        _token = 'demo_token';
        _email = email;
        _previewWhitelist = true;
        _apiService.setToken(_token);
        _apiService.setRefreshToken(null);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(AppConstants.tokenKey, _token!);
        await prefs.setString(AppConstants.userEmailKey, email);
        await prefs.remove(AppConstants.refreshTokenKey);
        await prefs.setBool(_previewWhitelistKey, true);
        _userId = demoLocalUserId;
        await prefs.setInt('user_id_v1', demoLocalUserId);
        await prefs.setInt(AppConstants.userIdKey, demoLocalUserId);
        // Демо-логин должен каждый раз открываться как свежая яркая витрина.
        await prefs.setBool('is_first_launch_900001', true);
        await prefs.setInt(AppConstants.selectedCarIdKey, 900001);
        // Сносим старые флаги сида, чтобы перезалить Ласточку (не Jeep/Малыш).
        await prefs.remove('demo_seeded_v5_car_900001');
        await prefs.remove('demo_seeded_v4_car_900001');
        await prefs.remove('demo_seeded_v3_car_900001');
        await prefs.remove('demo_seeded_v2_car_900001');
        await prefs.remove('demo_seeded_car_900001');
        await prefs.remove('demo_seeded_v5_car_1');
        await prefs.remove('demo_seeded_v4_car_1');
        await prefs.remove('demo_seeded_v3_car_1');
        await prefs.remove('demo_seeded_v2_car_1');
        await prefs.remove('demo_seeded_car_1');
        // Убираем демо-перепробеги с реального Малыша (старый demo id=1).
        await AppContextService.clearLegacyDemoPollutionOnCarId1();
        await FeatureTourService.reset();
        _isLoading = false;
        notifyListeners();
        return true;
      } catch (e) {
        _error = 'Ошибка локального демо-входа: $e';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppConstants.refreshTokenKey);

      final response = await _apiService.login(email, password);
      
      if (response['access_token'] != null) {
        _token = response['access_token'] as String;
        _email = email.trim().toLowerCase() == 'admin'
            ? 'admin@carsoul.com'
            : email.trim().toLowerCase();
        _apiService.setToken(_token);
        final refresh = response['refresh_token'];
        if (refresh is String && refresh.isNotEmpty) {
          _apiService.setRefreshToken(refresh);
        } else {
          _apiService.setRefreshToken(null);
        }

        await prefs.setString(AppConstants.tokenKey, _token!);
        await prefs.setString(AppConstants.userEmailKey, email);
        if (refresh is String && refresh.isNotEmpty) {
          await prefs.setString(AppConstants.refreshTokenKey, refresh);
        } else {
          await prefs.remove(AppConstants.refreshTokenKey);
        }

        // До ответа /me: тестовые аккаунты сразу с полным UI.
        if (isDemoAccount || isTestAccount || isTest2Account) {
          await _setPreviewWhitelist(true, prefs: prefs);
        } else {
          await _setPreviewWhitelist(false, prefs: prefs);
          final profileOk = await refreshUserProfile();
          if (!profileOk) {
            _isLoading = false;
            notifyListeners();
            return false;
          }
        }

        unawaited(CarFcmService.registerWithBackend(_apiService));

        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        _error = 'Неверный email или пароль';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } catch (e) {
      // Показать текст от сервера (например «Пользователь деактивирован» или «Неверный email или пароль»)
      String msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      _error = msg;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<String?> sendRegisterCode(String email) async {
    try {
      await _apiService.requestRegisterCode(email);
      return null;
    } catch (e) {
      var msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      return msg;
    }
  }

  /// Регистрация нового пользователя (тариф Free на сервере).
  Future<bool> register({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String code,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final response = await _apiService.register(
        email: email,
        password: password,
        fullName: fullName,
        phone: phone,
        code: code,
      );
      if (response['access_token'] == null) {
        _error = 'Не удалось зарегистрироваться';
        _isLoading = false;
        notifyListeners();
        return false;
      }
      _token = response['access_token'] as String;
      _email = email.trim();
      _apiService.setToken(_token);
      final refresh = response['refresh_token'];
      if (refresh is String && refresh.isNotEmpty) {
        _apiService.setRefreshToken(refresh);
      } else {
        _apiService.setRefreshToken(null);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConstants.tokenKey, _token!);
      await prefs.setString(AppConstants.userEmailKey, _email!);
      if (refresh is String && refresh.isNotEmpty) {
        await prefs.setString(AppConstants.refreshTokenKey, refresh);
      } else {
        await prefs.remove(AppConstants.refreshTokenKey);
      }
      await _setPreviewWhitelist(false, prefs: prefs);
      final profileOk = await refreshUserProfile();
      if (!profileOk) {
        _isLoading = false;
        notifyListeners();
        return false;
      }
      unawaited(CarFcmService.registerWithBackend(_apiService));
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      String msg = e.toString();
      if (msg.startsWith('Exception: ')) msg = msg.substring(11);
      _error = msg;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Выход из системы
  Future<void> logout() async {
    _email = null;
    await _clearAuthOnly();
    final prefs = await SharedPreferences.getInstance();
    await ChatPersistenceService.clearAllChatHistories(prefs);
    // Сбрасываем выбор машины и кэш списка машин, чтобы при смене аккаунта
    // не показывались "чужие" автомобили.
    await prefs.remove(AppConstants.selectedCarIdKey);
    for (final k in prefs.getKeys()) {
      if (k.startsWith('cars_cache_json')) await prefs.remove(k);
    }

    notifyListeners();
  }
}
