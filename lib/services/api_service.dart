import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';
import 'vehicle_catalog_cache.dart';

/// Элемент справочника поколений (value → в поле, label → в списке).
class VehicleCatalogGenerationItem {
  final String name;
  final String label;
  final int? yearFrom;
  final int? yearTo;

  const VehicleCatalogGenerationItem({
    required this.name,
    required this.label,
    this.yearFrom,
    this.yearTo,
  });
}

class ApiUnauthorizedException implements Exception {
  final String message;
  const ApiUnauthorizedException([this.message = 'Сессия истекла. Войдите снова.']);

  @override
  String toString() => message;
}

/// Локальные demo/test2 — без JWT; не путать с «сессия истекла».
class OfflineSessionException implements Exception {
  const OfflineSessionException();
}

/// Токены без реального JWT (демо, test2, старые тестовые).
bool isOfflineSessionToken(String? token) {
  if (token == null || token.isEmpty) return false;
  return token == 'demo_token' ||
      token == 'test2_token' ||
      token == 'test_access_token' ||
      token == 'admin_access_token';
}

/// Ответ /ai/diagnostic: отличить «сервер недоступен» от «пустой ответ».
class DiagnosticApiResult {
  final String? text;
  final bool reachedServer;

  const DiagnosticApiResult({
    this.text,
    required this.reachedServer,
  });
}

/// Сервис для работы с Backend API
class ApiService {
  String _serverRoot = AppConstants.serverRootCandidates.first;
  bool _serverRootReady = false;
  DateTime? _serverRootPingedAt;
  static const Duration _serverRootFresh = Duration(seconds: 45);

  String get serverRoot => _serverRoot;
  String get baseUrl => AppConstants.normalizeApiBaseUrl(_serverRoot);

  static const Duration _defaultTimeout = Duration(seconds: 25);
  /// ZZap: suggest + до 2× search.light с паузами 3–6 с на backend — обычно 15–45 с.
  static const Duration _partsTimeout = Duration(seconds: 55);
  static const Duration _telemetryCommandTimeout = Duration(seconds: 12);
  /// Короче nginx proxy_read_timeout (60 с): не ждём HTML 504 и не повторяем запись.
  static const Duration _aiTimeout = Duration(seconds: 28);

  /// Повтор шлюза для диалога создал бы вторую запись. Для остальных путей повтор остаётся.
  static bool retriesGateway(String endpoint) => !endpoint.startsWith('/ai/');
  static const Duration _chatTimeout = Duration(seconds: 28);
  static const Duration _diagnosticTimeout = Duration(seconds: 18);
  static const Duration _pingTimeout = Duration(seconds: 6);
  /// Polis: enrich + черновик + расчёт могут занимать до минуты.
  static const Duration _polisTimeout = Duration(seconds: 90);

  Duration _timeoutFor(String endpoint, {bool isPost = false, Duration? override}) {
    if (override != null) return override;
    if (endpoint.startsWith('/parts')) {
      return _partsTimeout;
    }
    if (endpoint.contains('/telemetry/') && endpoint.endsWith('/command')) {
      return _telemetryCommandTimeout;
    }
    if (endpoint == '/ai/diagnostic') {
      return _diagnosticTimeout;
    }
    if (endpoint == '/ai/chat') {
      return _chatTimeout;
    }
    if (endpoint.startsWith('/ai/')) {
      return _aiTimeout;
    }
    if (endpoint.startsWith('/partners/polis-online/')) {
      return _polisTimeout;
    }
    return _defaultTimeout;
  }

  /// Полное сообщение (один раз при старте).
  String serverUnreachableMessage() =>
      'Сервер Car Soul не отвечает ($_serverRoot). '
      'Проверьте в браузере телефона: $_serverRoot/ping — должен быть JSON. '
      'На VPS: sudo bash scripts/setup_nginx_api_proxy.sh и recover_backend.sh.';

  /// Короткое — для вкладок, чтобы не дублировать простыню на каждой.
  static String serverUnreachableShort() =>
      'Сервер Car Soul временно недоступен';

  Future<void> _loadCachedServerRoot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(AppConstants.prefsServerRootKey)?.trim();
      if (cached != null &&
          cached.isNotEmpty &&
          AppConstants.serverRootCandidates.contains(cached)) {
        _serverRoot = cached;
      } else if (cached != null &&
          cached.isNotEmpty &&
          cached.contains(':8000')) {
        // Прямой :8000 с телефона часто недоступен — сбрасываем.
        await prefs.remove(AppConstants.prefsServerRootKey);
      }
    } catch (_) {}
  }

  Future<void> _saveServerRoot(String root) async {
    if (!AppConstants.serverRootCandidates.contains(root)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConstants.prefsServerRootKey, root);
    } catch (_) {}
  }

  void _invalidateServerRoot() {
    _serverRootReady = false;
    _serverRootPingedAt = null;
  }

  List<String> _orderedServerRootCandidates() {
    final ordered = <String>[];
    if (AppConstants.serverRootCandidates.contains(_serverRoot)) {
      ordered.add(_serverRoot);
    }
    for (final c in AppConstants.serverRootCandidates) {
      if (!ordered.contains(c)) ordered.add(c);
    }
    return ordered;
  }

  Future<bool> _pingRoot(String root) async {
    final url = '${root.replaceAll(RegExp(r'/+$'), '')}/ping';
    try {
      final response = await http.get(Uri.parse(url)).timeout(_pingTimeout);
      return response.statusCode == 200 &&
          response.body.contains('"ok"');
    } catch (_) {
      return false;
    }
  }

  /// Выбирает рабочий адрес. HTTPS всегда первым — мобильные сети блокируют http://IP.
  Future<bool> resolveServerRoot({bool force = false}) async {
    if (_serverRootReady && !force) {
      final pingedAt = _serverRootPingedAt;
      if (pingedAt != null &&
          DateTime.now().difference(pingedAt) < _serverRootFresh) {
        return true;
      }
      if (await _pingRoot(_serverRoot)) {
        _serverRootPingedAt = DateTime.now();
        return true;
      }
      _invalidateServerRoot();
    }
    await _loadCachedServerRoot();
    for (final root in _orderedServerRootCandidates()) {
      if (await _pingRoot(root)) {
        _serverRoot = root;
        _serverRootReady = true;
        _serverRootPingedAt = DateTime.now();
        await _saveServerRoot(root);
        return true;
      }
    }
    _serverRootReady = false;
    return false;
  }

  /// Быстрая проверка: порт открыт, но API завис — отличить от «нет Wi‑Fi».
  Future<bool> checkServerReachable({int attempts = 2}) async {
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (await resolveServerRoot(force: attempt > 0)) return true;
      if (attempt + 1 < attempts) {
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      }
    }
    return false;
  }

  /// Страница nginx, traceback и сырой 504. Такое нельзя показывать и озвучивать.
  static bool looksLikeUpstreamTimeout(String s) {
    final low = s.toLowerCase();
    return low.contains('gateway time') ||
        low.contains('nginx/') ||
        low.contains('<html') ||
        low.contains('traceback') ||
        low.contains('bad gateway') ||
        (low.contains('504') &&
            (low.contains('time') ||
                low.contains('gateway') ||
                low.contains('nginx')));
  }

  /// Короткое сообщение для SnackBar (без технического url=…).
  static String userMessage(Object error, {bool brief = true}) {
    if (error is OfflineSessionException) {
      return brief
          ? 'В демо этот запрос недоступен — для голоса и чата оставайтесь в demo/demo.'
          : 'Локальный демо-вход не отправляет JWT на сервер. Голос, локальный чат и настройки пола работают без повторного входа.';
    }
    final s = error.toString();
    if (s.contains('Пользователь не найден') ||
        s.contains('Ошибка API 404') && s.contains('/auth/me')) {
      return 'Аккаунта на новом сервере нет. Зарегистрируйтесь заново или войдите demo/demo для проверки.';
    }
    if (s.contains('ApiUnauthorizedException') ||
        s.contains('Сессия истекла') ||
        s.contains('Неверный или просроченный токен') ||
        s.contains('Неверный токен') ||
        s.contains('401')) {
      return 'Сессия устарела после переноса. Войдите снова (или demo/demo для демо).';
    }
    if (looksLikeUpstreamTimeout(s)) {
      return 'Сервер сейчас отвечает медленнее обычного. Повтори через несколько секунд.';
    }
    if (s.contains('429') ||
        s.contains('Слишком частые запросы к каталогу ZZap')) {
      return 'Каталог ZZap временно ограничил частоту запросов. '
          'Подождите 10–15 секунд и попробуйте снова.';
    }
    if (s.contains('Сервер долго отвечает на запрос к Polis')) {
      return s;
    }
    if (s.contains('SocketException') ||
        s.contains('Failed host lookup') ||
        s.contains('Connection refused') ||
        s.contains('Network is unreachable') ||
        s.contains('Connection timed out') ||
        s.contains('Превышено время ожидания')) {
      if (s.contains('/parts')) {
        return 'Подбор запчастей занял слишком много времени. '
            'Подождите 15 секунд и повторите запрос.';
      }
      return brief
          ? serverUnreachableShort()
          : 'Сервер Car Soul не отвечает. Откройте в браузере телефона '
              '${AppConstants.serverRootCandidates.first}/ping — должен быть JSON {"ok":true}.';
    }
    if (s.contains('422') ||
        s.contains('Polis.online HTTP 422') ||
        s.contains('Ошибка API 422')) {
      return formatPolisApiError(s);
    }
    // 502/503 от /ai/* — это не Polis (раньше любой 502 показывали как страховку).
    if (_isAiGatewayError(s)) {
      return 'Ассистент сейчас не ответил (сервис AI временно недоступен). '
          'Попробуй ещё раз через минуту — вопрос не про страховку.';
    }
    if (_isPolisGatewayError(s)) {
      return formatPolisGatewayError(s);
    }
    if (s.contains('Проверьте данные формы')) {
      return s;
    }
    if (s.contains('404') || s.contains('Not Found')) {
      if (s.contains('community-map')) {
        return 'На сервере нет API общих меток. Обновите backend (community-map) и перезапустите carsoul-backend.';
      }
      if (s.contains('/weather')) {
        return 'На сервере нет API погоды. Обновите backend (telemetry/weather).';
      }
      return 'Запрос не найден на сервере (404). Нужно обновить backend.';
    }
    if (s.contains('Сервис погоды') ||
        (s.contains('/weather') && s.contains('502'))) {
      return 'Сервис погоды на сервере временно недоступен. Нажмите «Обновить» на карте.';
    }
    if (s.contains('Ошибка API')) {
      final idx = s.indexOf(': ');
      if (idx > 0 && idx < s.length - 2) {
        final tail = s.substring(idx + 2).replaceAll(RegExp(r'\s*\(url=.*\)$'), '');
        if (_isPolisGatewayError(tail)) return formatPolisGatewayError(tail);
        return tail.replaceAll(RegExp(r'<[^>]+>'), '').trim();
      }
    }
    return s.replaceAll(RegExp(r'\s*\(url=.*\)$'), '').replaceAll(RegExp(r'<[^>]+>'), '').trim();
  }

  /// Ошибка шлюза именно у AI (не путать с Polis).
  static bool _isAiGatewayError(String s) {
    final low = s.toLowerCase();
    final isGateway = low.contains('502') ||
        low.contains('503') ||
        low.contains('504') ||
        low.contains('bad gateway') ||
        low.contains('gateway time');
    if (!isGateway) return false;
    return low.contains('/ai/') ||
        low.contains('ai/command') ||
        low.contains('ai/chat') ||
        low.contains('yandex') ||
        low.contains('llm.api.cloud') ||
        // Типичный nginx 502 без тела, но без слова polis.
        (!low.contains('polis') &&
            (low.contains('ошибка api 502') ||
                low.contains('ошибка api 503') ||
                low.contains('ошибка api 504') ||
                RegExp(r'\bhttp\s*502\b').hasMatch(low) ||
                RegExp(r'\bapi\s*502\b').hasMatch(low)));
  }

  static bool _isPolisGatewayError(String s) {
    final low = s.toLowerCase();
    // Только если явно про Polis — иначе 502 от AI/nginx путали со страховкой.
    final mentionsPolis = low.contains('polis.online') ||
        low.contains('polis ') ||
        low.contains('/partners/polis');
    if (!mentionsPolis) return false;
    return low.contains('502') ||
        low.contains('503') ||
        low.contains('504') ||
        low.contains('bad gateway') ||
        low.contains('<html');
  }

  static String formatPolisGatewayError(String raw) {
    final low = raw.toLowerCase();
    if (low.contains('too many requests') ||
        low.contains('лимит api') ||
        low.contains('ограничил частоту') ||
        low.contains('ограничил запросы') ||
        low.contains('http 429') ||
        RegExp(r'\b429\b').hasMatch(low)) {
      return 'Polis ограничил частоту запросов (лимит API). '
          'Подождите 30–60 минут. Не жмите КБМ и «Рассчитать» подряд.';
    }
    if (low.contains('сервис polis.online временно недоступен')) {
      return raw.replaceAll(RegExp(r'<[^>]+>'), '').trim();
    }
    return 'Сервис Polis.online временно недоступен (ошибка шлюза 502). '
        'Подождите 20–30 минут и повторите один раз. '
        'Частые повторы усугубляют блокировку. При необходимости: api@polis.online.';
  }

  static Never _raiseHttpError({
    required int statusCode,
    required String endpoint,
    String? detail,
    String body = '',
  }) {
    final raw = (detail ?? body).trim();
    if (endpoint.startsWith('/partners/polis-online/') && statusCode >= 500) {
      throw Exception(formatPolisGatewayError(raw.isNotEmpty ? raw : 'HTTP $statusCode'));
    }
    if (raw.contains('Сервис Polis.online') || raw.contains('Polis.online')) {
      throw Exception(raw.replaceAll(RegExp(r'<[^>]+>'), '').trim());
    }
    throw Exception(
      raw.isNotEmpty ? raw : 'Ошибка API $statusCode',
    );
  }
  /// Человекочитаемые ошибки валидации Polis (HTTP 422).
  static String formatPolisApiError(String raw) {
    final decoded = _tryDecodeUnicodeEscapes(raw);
    final lines = <String>[];
    final fieldRu = <String, String>{
      'driverLicenceNumber': 'Номер ВУ',
      'driverLicenceSerial': 'Серия ВУ',
      'insuredAddress': 'Адрес страхователя',
      'ownerAddress': 'Адрес владельца',
      'markName': 'Марка авто',
      'modelName': 'Модель авто',
      'carNumber': 'Госномер',
      'horsePower': 'Мощность двигателя',
      'carYear': 'Год выпуска',
      'vehicleIdentificationNumberVin': 'VIN',
      'markId': 'ID марки',
      'modelId': 'ID модели',
      'insuranceRulesFlag': 'Согласие с правилами страхования',
      'insuranceQuestionsFlag': 'Согласие с анкетой',
      'insuranceDeclarationFlag': 'Согласие с декларацией',
    };

    try {
      final jsonStart = decoded.indexOf('{');
      if (jsonStart >= 0) {
        final slice = decoded.substring(jsonStart);
        final parsed = json.decode(slice);
        if (parsed is Map && parsed['errors'] is Map) {
          for (final entry in (parsed['errors'] as Map).entries) {
            final msgs = entry.value;
            if (msgs is List && msgs.isNotEmpty) {
              final label = fieldRu['${entry.key}'] ?? '${entry.key}';
              lines.add('• $label: ${msgs.first}');
            }
          }
        }
      }
    } catch (_) {}

    if (lines.isEmpty) {
      final re = RegExp(r'"([^"]+)":\s*\["([^"]*)"');
      for (final m in re.allMatches(decoded)) {
        final key = m.group(1) ?? '';
        final msg = m.group(2) ?? '';
        if (msg.isEmpty) continue;
        final label = fieldRu[key] ?? key;
        lines.add('• $label: $msg');
      }
    }
    if (lines.isNotEmpty) {
      return 'Проверьте данные формы:\n${lines.join('\n')}';
    }
    if (decoded.contains('422')) {
      return 'Данные формы не приняты страховым сервисом. Проверьте все поля.';
    }
    return decoded;
  }

  static String? _extractErrorDetail(dynamic detail) {
    if (detail == null) return null;
    if (detail is Map) {
      final errors = detail['errors'];
      if (errors is Map && errors.isNotEmpty) {
        return formatPolisApiError(json.encode({'errors': errors}));
      }
      final message = detail['message'];
      if (message != null) return message.toString();
    }
    if (detail is String) return detail;
    return detail.toString();
  }

  static String _tryDecodeUnicodeEscapes(String s) {
    try {
      return s.replaceAllMapped(RegExp(r'\\u([0-9a-fA-F]{4})'), (m) {
        final code = int.parse(m.group(1)!, radix: 16);
        return String.fromCharCode(code);
      });
    } catch (_) {
      return s;
    }
  }
  String? _token;
  String? _refreshToken;
  Future<void> Function(String accessToken, String? refreshToken)? onSessionTokensUpdated;
  Future<bool>? _inFlightRefresh;

  /// Установить токен авторизации
  void setToken(String? token) {
    _token = token;
  }

  void setRefreshToken(String? token) {
    _refreshToken = token;
  }

  /// Текущий токен авторизации (для проверки demo/test2 и т.д.)
  String? get token => _token;

  bool _shouldTryRefreshForEndpoint(String endpoint) {
    if (endpoint == '/auth/login' ||
        endpoint == '/auth/register' ||
        endpoint == '/auth/register-code' ||
        endpoint == '/auth/forgot-password' ||
        endpoint == '/auth/reset-password') return false;
    return true;
  }

  Future<bool> _tryRefreshToken() async {
    if (isOfflineSessionToken(_token)) return false;
    if (_refreshToken == null || _refreshToken!.isEmpty) return false;
    if (_inFlightRefresh != null) return await _inFlightRefresh!;
    _inFlightRefresh = _performTokenRefresh();
    try {
      return await _inFlightRefresh!;
    } finally {
      _inFlightRefresh = null;
    }
  }

  /// Backend: POST /api/v1/auth/refresh — refresh_token в query (FastAPI) или в JSON-теле.
  Future<bool> _performTokenRefresh() async {
    final rt = _refreshToken;
    if (rt == null || rt.isEmpty) return false;
    final uri = Uri.parse('$baseUrl/auth/refresh').replace(
      queryParameters: {'refresh_token': rt},
    );
    late http.Response response;
    try {
      response = await http.post(
        uri,
        headers: {'Accept': 'application/json'},
      );
    } on SocketException {
      return false;
    }
    if (response.statusCode != 200) {
      try {
        response = await http.post(
          Uri.parse('$baseUrl/auth/refresh'),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: json.encode({'refresh_token': rt}),
        );
      } on SocketException {
        return false;
      }
    }
    if (response.statusCode != 200) {
      return false;
    }
    try {
      final body = json.decode(response.body) as Map<String, dynamic>;
      final access = body['access_token'] as String?;
      final newRefresh = body['refresh_token'] as String?;
      if (access == null || access.isEmpty) return false;
      _token = access;
      if (newRefresh != null && newRefresh.isNotEmpty) {
        _refreshToken = newRefresh;
      }
      if (onSessionTokensUpdated != null) {
        await onSessionTokensUpdated!(access, newRefresh);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Получить заголовки для запросов
  Map<String, String> _getHeaders({bool includeAuth = true}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      // Фильтр машин по car.apps (Car Soul / Motorheart / ГдеМоя).
      'X-Product': AppConstants.productCode,
    };

    if (includeAuth &&
        _token != null &&
        !isOfflineSessionToken(_token)) {
      headers['Authorization'] = 'Bearer $_token';
    }

    return headers;
  }

  static const Set<String> _offlineAllowedEndpoints = {
    '/ai/speech',
  };

  void _throwIfOfflineAuthRequired(String endpoint, bool auth) {
    if (!auth || !isOfflineSessionToken(_token)) return;
    if (_offlineAllowedEndpoints.contains(endpoint)) return;
    throw const OfflineSessionException();
  }

  static bool _isPublicEndpoint(String endpoint) =>
      endpoint == '/ai/diagnostic' ||
      endpoint == '/maintenance/failures/search' ||
      endpoint == '/maintenance/failures/coverage' ||
      endpoint == '/auth/login' ||
      endpoint == '/auth/register' ||
      endpoint == '/auth/forgot-password' ||
      endpoint == '/auth/reset-password' ||
      endpoint.startsWith('/auth/refresh');

  bool _isAuthFailureStatus(int statusCode, String? detail) {
    if (statusCode == 401) return true;
    if (statusCode != 403) return false;
    final d = (detail ?? '').toLowerCase();
    return d.contains('not authenticated') ||
        d.contains('credentials') ||
        d.contains('токен') ||
        d.contains('unauthorized') ||
        d.contains('аутентификац') ||
        d.contains('авторизац') ||
        d.isEmpty;
  }

  Future<bool> _retryAfterNetworkFailure() async {
    _invalidateServerRoot();
    return resolveServerRoot(force: true);
  }

  /// Выполнить GET запрос
  Future<Map<String, dynamic>> get(
    String endpoint, {
    int authAttempt = 0,
    int networkAttempt = 0,
  }) async {
    await resolveServerRoot(force: networkAttempt > 0);
  final needsAuth = !_isPublicEndpoint(endpoint);
    _throwIfOfflineAuthRequired(endpoint, needsAuth);
    final uri = Uri.parse('$baseUrl$endpoint');
    late final http.Response response;
    try {
      response = await http
          .get(uri, headers: _getHeaders(includeAuth: needsAuth))
          .timeout(_timeoutFor(endpoint));
    } on TimeoutException {
      if (endpoint == '/ai/diagnostic') {
        throw Exception('Превышено время ожидания ответа сервера');
      }
      if (endpoint.startsWith('/parts')) {
        throw Exception(
          'Подбор запчастей занял слишком много времени ($endpoint). '
          'Подождите 15 секунд и повторите запрос.',
        );
      }
      if (endpoint.startsWith('/partners/polis-online/')) {
        throw Exception(
          'Сервер долго отвечает на запрос к Polis (ОСАГО). '
          'Подождите 30 секунд и повторите расчёт.',
        );
      }
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return get(endpoint, authAttempt: authAttempt, networkAttempt: 1);
      }
      throw Exception('Превышено время ожидания ответа сервера');
    } on SocketException catch (e) {
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return get(endpoint, authAttempt: authAttempt, networkAttempt: 1);
      }
      throw Exception('Ошибка подключения: $e (url=$baseUrl$endpoint)');
    } on HttpException catch (e) {
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return get(endpoint, authAttempt: authAttempt, networkAttempt: 1);
      }
      throw Exception('Ошибка сети: $e (url=$baseUrl$endpoint)');
    }

    if (response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      if (endpoint.startsWith('/partners/polis-online/') && networkAttempt < 2) {
        await Future<void>.delayed(Duration(seconds: 10 * (networkAttempt + 1)));
        return get(
          endpoint,
          authAttempt: authAttempt,
          networkAttempt: networkAttempt + 1,
        );
      }
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return get(endpoint, authAttempt: authAttempt, networkAttempt: 1);
      }
    }

    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }

    String? detail;
    try {
      final body = json.decode(response.body) as Map<String, dynamic>?;
      if (body != null && body['detail'] != null) {
        detail = _extractErrorDetail(body['detail']);
      }
    } catch (_) {}
    if (_isAuthFailureStatus(response.statusCode, detail)) {
      if (endpoint == '/auth/login' ||
          endpoint == '/auth/register' ||
        endpoint == '/auth/register-code' ||
          endpoint == '/auth/forgot-password' ||
          endpoint == '/auth/reset-password') {
        throw Exception(detail ?? 'Неверный email или пароль');
      }
      if (authAttempt == 0 &&
          _shouldTryRefreshForEndpoint(endpoint) &&
          await _tryRefreshToken()) {
        return get(endpoint, authAttempt: 1);
      }
      throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
    }
    if (response.statusCode == 404) {
      throw Exception(
        'Ошибка API 404${detail != null ? ': $detail' : ''} (endpoint=$endpoint)',
      );
    }
    _raiseHttpError(
      statusCode: response.statusCode,
      endpoint: endpoint,
      detail: detail,
      body: response.body,
    );
  }

  /// Выполнить POST запрос
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> data, {
    int authAttempt = 0,
    Duration? timeout,
    int networkAttempt = 0,
  }) async {
    await resolveServerRoot(force: networkAttempt > 0);
    final uri = Uri.parse('$baseUrl$endpoint');
    final auth = !_isPublicEndpoint(endpoint);
    _throwIfOfflineAuthRequired(endpoint, auth);
    late final http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: _getHeaders(includeAuth: auth),
            body: json.encode(data),
          )
          .timeout(_timeoutFor(endpoint, isPost: true, override: timeout));
    } on TimeoutException {
      if (endpoint == '/ai/diagnostic') {
        throw Exception('Превышено время ожидания ответа сервера');
      }
      if (endpoint.startsWith('/parts')) {
        throw Exception(
          'Подбор запчастей занял слишком много времени ($endpoint). '
          'Подождите 15 секунд и повторите запрос.',
        );
      }
      if (endpoint.startsWith('/partners/polis-online/')) {
        throw Exception(
          'Сервер долго отвечает на запрос к Polis (ОСАГО). '
          'Подождите 30 секунд и повторите расчёт.',
        );
      }
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return post(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: 1,
        );
      }
      throw Exception('Превышено время ожидания ответа сервера');
    } on SocketException catch (e) {
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return post(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: 1,
        );
      }
      throw Exception('Ошибка подключения: $e (url=$baseUrl$endpoint)');
    } on HttpException catch (e) {
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return post(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: 1,
        );
      }
      throw Exception('Ошибка сети: $e (url=$baseUrl$endpoint)');
    }

    if (response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      // /ai/* не повторяем: первый запрос мог уже записать расход после таймаута nginx.
      final retryAi = retriesGateway(endpoint);
      if (retryAi &&
          endpoint.startsWith('/partners/polis-online/') &&
          networkAttempt < 2) {
        await Future<void>.delayed(Duration(seconds: 10 * (networkAttempt + 1)));
        return post(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: networkAttempt + 1,
        );
      }
      if (retryAi && networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return post(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: 1,
        );
      }
    }

    if (response.statusCode == 200 || response.statusCode == 201) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    String? detail;
    try {
      final body = json.decode(response.body) as Map<String, dynamic>?;
      if (body != null && body['detail'] != null) {
        detail = _extractErrorDetail(body['detail']);
      }
    } catch (_) {}
    if (_isAuthFailureStatus(response.statusCode, detail)) {
      if (endpoint == '/auth/login' ||
          endpoint == '/auth/register' ||
        endpoint == '/auth/register-code' ||
          endpoint == '/auth/forgot-password' ||
          endpoint == '/auth/reset-password') {
        throw Exception(detail ?? 'Неверный email или пароль');
      }
      if (authAttempt == 0 &&
          _shouldTryRefreshForEndpoint(endpoint) &&
          await _tryRefreshToken()) {
        return post(endpoint, data, authAttempt: 1, timeout: timeout);
      }
      throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
    }
    if (response.statusCode == 404) {
      throw Exception(
        detail ?? 'Ошибка API 404 (endpoint=$endpoint)',
      );
    }
    _raiseHttpError(
      statusCode: response.statusCode,
      endpoint: endpoint,
      detail: detail,
      body: response.body,
    );
  }

  /// POST с телом JSON → бинарный ответ (нейро-озвучка /ai/speech).
  Future<List<int>?> postBinary(
    String endpoint,
    Map<String, dynamic> data, {
    int authAttempt = 0,
    Duration? timeout,
    int networkAttempt = 0,
    bool includeAuth = true,
  }) async {
    await resolveServerRoot(force: networkAttempt > 0);
    final uri = Uri.parse('$baseUrl$endpoint');
    final auth = includeAuth && !_isPublicEndpoint(endpoint);
    late final http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: _getHeaders(includeAuth: auth),
            body: json.encode(data),
          )
          .timeout(_timeoutFor(endpoint, isPost: true, override: timeout));
    } on TimeoutException {
      return null;
    } on SocketException {
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return postBinary(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: 1,
          includeAuth: includeAuth,
        );
      }
      return null;
    } on HttpException {
      return null;
    }

    if (response.statusCode == 200) {
      return response.bodyBytes;
    }

    String? detail;
    try {
      final body = json.decode(response.body) as Map<String, dynamic>?;
      if (body != null && body['detail'] != null) {
        detail = _extractErrorDetail(body['detail']);
      }
    } catch (_) {}

    if (_isAuthFailureStatus(response.statusCode, detail)) {
      if (authAttempt == 0 &&
          _shouldTryRefreshForEndpoint(endpoint) &&
          await _tryRefreshToken()) {
        return postBinary(
          endpoint,
          data,
          authAttempt: 1,
          timeout: timeout,
          includeAuth: includeAuth,
        );
      }
      if (authAttempt == 0 &&
          endpoint == '/ai/speech' &&
          includeAuth) {
        return postBinary(
          endpoint,
          data,
          authAttempt: 2,
          timeout: timeout,
          includeAuth: false,
        );
      }
      throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
    }

    return null;
  }

  /// Вызвать PUT запрос
  Future<Map<String, dynamic>> put(
    String endpoint,
    Map<String, dynamic> data, {
    int authAttempt = 0,
    Duration? timeout,
    int networkAttempt = 0,
  }) async {
    await resolveServerRoot(force: networkAttempt > 0);
    final uri = Uri.parse('$baseUrl$endpoint');
    late final http.Response response;
    try {
      response = await http
          .put(
            uri,
            headers: _getHeaders(),
            body: json.encode(data),
          )
          .timeout(timeout ?? _timeoutFor(endpoint));
    } on TimeoutException {
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return put(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: 1,
        );
      }
      throw Exception('Превышено время ожидания ответа сервера');
    } on SocketException catch (e) {
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return put(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: 1,
        );
      }
      throw Exception('Ошибка подключения: $e (url=$baseUrl$endpoint)');
    } on HttpException catch (e) {
      if (networkAttempt == 0 && await _retryAfterNetworkFailure()) {
        return put(
          endpoint,
          data,
          authAttempt: authAttempt,
          timeout: timeout,
          networkAttempt: 1,
        );
      }
      throw Exception('Ошибка сети: $e (url=$baseUrl$endpoint)');
    }

    if (response.statusCode == 200 || response.statusCode == 201) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    String? detail;
    try {
      final body = json.decode(response.body) as Map<String, dynamic>?;
      if (body != null && body['detail'] != null) {
        detail = _extractErrorDetail(body['detail']);
      }
    } catch (_) {}
    if (_isAuthFailureStatus(response.statusCode, detail)) {
      if (authAttempt == 0 &&
          _shouldTryRefreshForEndpoint(endpoint) &&
          await _tryRefreshToken()) {
        return put(endpoint, data, authAttempt: 1, timeout: timeout);
      }
      throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
    }
    if (response.statusCode == 404) {
      throw Exception(detail ?? 'Ошибка API 404 (endpoint=$endpoint)');
    }
    _raiseHttpError(
      statusCode: response.statusCode,
      endpoint: endpoint,
      detail: detail,
      body: response.body,
    );
  }

  /// POST, ответ — JSON-массив (например /maintenance/failures/search).
  Future<List<Map<String, dynamic>>> postList(
    String endpoint,
    Map<String, dynamic> data, {
    int authAttempt = 0,
    Duration? timeout,
  }) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl$endpoint');
    final auth = !_isPublicEndpoint(endpoint);
    late final http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: _getHeaders(includeAuth: auth),
            body: json.encode(data),
          )
          .timeout(_timeoutFor(endpoint, isPost: true, override: timeout));
    } on TimeoutException {
      throw Exception('Превышено время ожидания ответа сервера');
    } on SocketException catch (e) {
      throw Exception('Ошибка подключения: $e (url=$baseUrl$endpoint)');
    } on HttpException catch (e) {
      throw Exception('Ошибка сети: $e (url=$baseUrl$endpoint)');
    }

    if (response.statusCode == 200 || response.statusCode == 201) {
      final decoded = json.decode(response.body);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    String? detail;
    try {
      final body = json.decode(response.body) as Map<String, dynamic>?;
      if (body != null && body['detail'] != null) {
        detail = _extractErrorDetail(body['detail']);
      }
    } catch (_) {}
    if (response.statusCode == 401) {
      if (authAttempt == 0 &&
          _shouldTryRefreshForEndpoint(endpoint) &&
          await _tryRefreshToken()) {
        return postList(endpoint, data, authAttempt: 1, timeout: timeout);
      }
      throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
    }
    if (response.statusCode == 404) {
      throw Exception(
        detail ?? 'Ошибка API 404 (endpoint=$endpoint)',
      );
    }
    throw Exception(detail ?? 'Ошибка API ${response.statusCode}');
  }

  /// Результат вызова /ai/diagnostic.
  static DiagnosticApiResult diagnosticUnreachable() =>
      const DiagnosticApiResult(reachedServer: false);

  static bool _isRetryableNetworkError(Object error) {
    final s = error.toString().toLowerCase();
    return s.contains('504') ||
        s.contains('превышено время') ||
        s.contains('timed out') ||
        s.contains('connection refused') ||
        s.contains('connection reset') ||
        s.contains('failed host lookup') ||
        s.contains('socketexception');
  }

  /// Быстрая диагностика по базе неисправностей (без полного GPT-контекста).
  Future<DiagnosticApiResult> sendCarDiagnostic(
    String message,
    Map<String, dynamic> carInfo, {
    List<Map<String, dynamic>>? conversationHistory,
    Duration? timeout,
  }) async {
    final body = <String, dynamic>{
      'message': message,
      'car_info': carInfo,
    };
    if (conversationHistory != null && conversationHistory.isNotEmpty) {
      body['conversation_history'] = conversationHistory;
    }
    final effectiveTimeout = timeout ?? _diagnosticTimeout;
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await post(
          '/ai/diagnostic',
          body,
          timeout: effectiveTimeout,
        );
        final text = (response['response'] as String? ?? '').trim();
        return DiagnosticApiResult(
          text: text.isEmpty ? null : text,
          reachedServer: true,
        );
      } on ApiUnauthorizedException catch (e) {
        return DiagnosticApiResult(
          text: e.message,
          reachedServer: false,
        );
      } catch (e) {
        lastError = e;
        final retryable = _isRetryableNetworkError(e);
        // При таймауте диагностики не делаем вторую долгую попытку — иначе «печатает» висит минуту+.
        if (attempt == 0 &&
            retryable &&
            !e.toString().toLowerCase().contains('превышено время') &&
            !e.toString().toLowerCase().contains('timed out')) {
          await Future<void>.delayed(const Duration(seconds: 1));
          continue;
        }
        break;
      }
    }
    if (lastError is ApiUnauthorizedException) {
      return DiagnosticApiResult(
        text: lastError.message,
        reachedServer: false,
      );
    }
    return ApiService.diagnosticUnreachable();
  }

  /// Поиск поломок (fallback, если /ai/diagnostic ещё не на сервере).
  Future<List<Map<String, dynamic>>> searchFailureCases({
    required String brand,
    required String model,
    int? mileage,
    required List<String> symptoms,
    Duration? timeout,
  }) async {
    final payload = {
      'brand': brand,
      'model': model,
      if (mileage != null) 'mileage': mileage,
      'symptoms': symptoms,
    };
    final effectiveTimeout = timeout ?? _diagnosticTimeout;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await postList(
          '/maintenance/failures/search',
          payload,
          timeout: effectiveTimeout,
        );
      } on TimeoutException {
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }
      } on SocketException {
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }
      } catch (e) {
        if (attempt == 0 && _isRetryableNetworkError(e)) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }
      }
    }
    return const [];
  }

  /// Покрытие базы неисправностей (марки/модели для режима 🔧).
  Future<Map<String, dynamic>> getFailureDiagnosticCoverage() async {
    return await get('/maintenance/failures/coverage');
  }

  /// Вход в систему
  Future<Map<String, dynamic>> login(String email, String password) async {
    // Не тащим старый Bearer на /auth/login — иначе возможны 403 от middleware.
    setToken(null);
    setRefreshToken(null);
    return await post(
      '/auth/login',
      {
        'email': email,
        'password': password,
      },
    );
  }

  Future<void> requestRegisterCode(String email) async {
    setToken(null);
    await post('/auth/register-code', {'email': email.trim()});
  }

  /// Регистрация (тариф Free на сервере). Код приходит на почту.
  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String code,
  }) async {
    setToken(null);
    setRefreshToken(null);
    return await post(
      '/auth/register',
      {
        'email': email.trim(),
        'password': password,
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'code': code.trim(),
      },
    );
  }

  /// Создать автомобиль текущего пользователя.
  Future<Map<String, dynamic>> createCar({
    required String nickname,
    required String brand,
    required String model,
    String? licensePlate,
    int? currentMileage,
    int? initialOdometer,
    int? year,
    String? vin,
    String? color,
  }) async {
    return await post('/cars/', {
      'nickname': nickname,
      'brand': brand,
      'model': model,
      if (licensePlate != null && licensePlate.isNotEmpty)
        'license_plate': licensePlate,
      if (currentMileage != null) 'current_mileage': currentMileage,
      if (initialOdometer != null) 'initial_odometer': initialOdometer,
      if (year != null) 'year': year,
      if (vin != null && vin.isNotEmpty) 'vin': vin,
      if (color != null && color.isNotEmpty) 'color': color,
    });
  }

  /// Код, чтобы второй телефон открыл эту же машину.
  Future<Map<String, dynamic>> createCarShareInvite(int carId) async {
    return await post('/cars/$carId/share/invite', {});
  }

  /// Ввести семейный код и получить машину в свой гараж.
  Future<Map<String, dynamic>> redeemCarShare(String code) async {
    return await post('/cars/share/redeem', {'code': code.trim()});
  }

  /// Статус семейного доступа (код для владельца + участники).
  Future<Map<String, dynamic>> getCarShareStatus(int carId) async {
    return await get('/cars/$carId/share');
  }

  /// Владелец отзывает доступ у участника.
  Future<void> revokeCarShareMember(int carId, int memberUserId) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/cars/$carId/share/members/$memberUserId');
    Future<http.Response> send() =>
        http.delete(uri, headers: _getHeaders()).timeout(_defaultTimeout);
    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 204 || response.statusCode == 200) return;
    final detail = _detailFromBody(response.body);
    throw Exception(detail ?? 'Не удалось отозвать доступ');
  }

  /// Участник убирает машину из своего гаража.
  Future<void> leaveCarShare(int carId) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/cars/$carId/share/leave');
    Future<http.Response> send() => http
        .post(uri, headers: _getHeaders(), body: json.encode({}))
        .timeout(_defaultTimeout);
    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 204 || response.statusCode == 200) return;
    final detail = _detailFromBody(response.body);
    throw Exception(detail ?? 'Не удалось выйти из семейного доступа');
  }

  /// Профиль текущего пользователя (телефон, имя).
  Future<Map<String, dynamic>> getAuthMe() async {
    return await get('/auth/me');
  }

  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    return await post('/auth/change-password', {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
  }

  Future<Map<String, dynamic>> forgotPassword(String email) async {
    return await post('/auth/forgot-password', {'email': email.trim()});
  }

  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    return await post('/auth/reset-password', {
      'email': email.trim(),
      'code': code.trim(),
      'new_password': newPassword,
    });
  }

  Future<Map<String, dynamic>> saveUserConsent({
    required String consentType,
    String policyVersion = '1.0',
    bool granted = true,
    String? metaJson,
  }) async {
    return await post('/auth/consents', {
      'consent_type': consentType,
      'policy_version': policyVersion,
      'granted': granted,
      if (metaJson != null) 'meta_json': metaJson,
    });
  }

  /// Отзыв / проблема / поддержка через SMTP на сервере.
  Future<Map<String, dynamic>> sendSupportMessage({
    required String kind,
    required String body,
    String? subject,
    String? appVersion,
  }) async {
    return await post('/support/message', {
      'kind': kind,
      'body': body,
      if (subject != null && subject.isNotEmpty) 'subject': subject,
      if (appVersion != null && appVersion.isNotEmpty) 'app_version': appVersion,
    });
  }

  /// Заявка КАСКО: данные клиента → backend → mid-office / carsoul@ → ответ клиенту.
  Future<Map<String, dynamic>> sendKaskoRequest({
    String fullName = '',
    String phone = '',
    String email = '',
    String city = '',
    String ownerRegion = '',
    String plate = '',
    String brand = '',
    String model = '',
    int? year,
    String vin = '',
    int? mileageKm,
    int? horsepower,
    int? vehicleValueRub,
    String clientType = 'fl',
    String orgInn = '',
    String policyholderName = '',
    String driversInfo = '',
    String previousKaskoInsurer = '',
    String creditInfo = '',
    String purpose = '',
    String coverage = '',
    String franchise = '',
    String comment = '',
    int? carId,
    String? appVersion,
  }) async {
    return await post('/support/kasko-request', {
      'full_name': fullName,
      'phone': phone,
      'email': email,
      'city': city,
      'owner_region': ownerRegion.isNotEmpty ? ownerRegion : city,
      'plate': plate,
      'brand': brand,
      'model': model,
      if (year != null) 'year': year,
      'vin': vin,
      if (mileageKm != null) 'mileage_km': mileageKm,
      if (horsepower != null) 'horsepower': horsepower,
      if (vehicleValueRub != null) 'vehicle_value_rub': vehicleValueRub,
      'client_type': clientType,
      'org_inn': orgInn,
      'policyholder_name': policyholderName,
      'drivers_info': driversInfo,
      'previous_kasko_insurer': previousKaskoInsurer,
      'credit_info': creditInfo,
      'purpose': purpose,
      'coverage': coverage,
      'franchise': franchise,
      'comment': comment,
      if (carId != null) 'car_id': carId,
      if (appVersion != null && appVersion.isNotEmpty) 'app_version': appVersion,
    });
  }

  Future<Map<String, dynamic>> getSupportEmailStatus() async {
    return await get('/support/email-status');
  }

  /// Регистрация FCM-токена для мгновенных алертов.
  Future<Map<String, dynamic>> registerFcmToken({
    required String token,
    String platform = 'android',
    String? appVersion,
  }) async {
    return await post('/push/fcm-token', {
      'token': token,
      'platform': platform,
      if (appVersion != null && appVersion.isNotEmpty) 'app_version': appVersion,
    });
  }

  /// Получить список автомобилей
  Future<List<dynamic>> getCars() async {
    final response = await get('/cars/');
    return response['items'] as List<dynamic>? ?? [];
  }

  /// Справочник авто: марки
  Future<List<String>> getVehicleCatalogBrands({String? q}) async {
    final needle = (q ?? '').trim().toLowerCase();
    var brands = VehicleCatalogCache.brands();
    if (brands == null) {
      final data = await get('/vehicle-catalog/brands');
      final items = data['items'] as List<dynamic>? ?? const [];
      brands = items
          .map((e) => (e as Map)['name']?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
      VehicleCatalogCache.setBrands(brands);
    }
    if (needle.isEmpty) return List<String>.from(brands);
    return brands.where((b) => b.toLowerCase().contains(needle)).toList();
  }

  /// Справочник авто: модели марки
  Future<List<String>> getVehicleCatalogModels(
    String brand, {
    String? q,
  }) async {
    final brandClean = brand.trim();
    final needle = (q ?? '').trim().toLowerCase();
    var names = VehicleCatalogCache.models(brandClean);
    if (names == null) {
      final qs = 'brand=${Uri.encodeQueryComponent(brandClean)}';
      final data = await get('/vehicle-catalog/models?$qs');
      final items = data['items'] as List<dynamic>? ?? const [];
      names = items
          .map((e) => (e as Map)['name']?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
      VehicleCatalogCache.setModels(brandClean, names);
    }
    if (needle.isEmpty) return List<String>.from(names);
    return names.where((n) => n.toLowerCase().contains(needle)).toList();
  }

  /// Справочник авто: поколения модели (name = код, label с годами).
  Future<List<VehicleCatalogGenerationItem>> getVehicleCatalogGenerationItems(
    String brand,
    String model, {
    String? q,
  }) async {
    final params = <String, String>{'brand': brand, 'model': model};
    if (q != null && q.isNotEmpty) params['q'] = q;
    final qs = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final data = await get('/vehicle-catalog/generations?$qs');
    final items = data['items'] as List<dynamic>? ?? const [];
    final out = <VehicleCatalogGenerationItem>[];
    for (final e in items) {
      if (e is! Map) continue;
      final name = (e['name']?.toString() ?? '').trim();
      if (name.isEmpty) continue;
      final yFrom = (e['year_from'] as num?)?.toInt();
      final yTo = (e['year_to'] as num?)?.toInt();
      String label = name;
      if (yFrom != null && yTo != null) {
        label = '$name · $yFrom–$yTo';
      } else if (yFrom != null) {
        label = '$name · с $yFrom';
      }
      out.add(VehicleCatalogGenerationItem(
        name: name,
        label: label,
        yearFrom: yFrom,
        yearTo: yTo,
      ));
    }
    return out;
  }

  /// Справочник авто: поколения модели
  Future<List<String>> getVehicleCatalogGenerations(
    String brand,
    String model, {
    String? q,
  }) async {
    final items = await getVehicleCatalogGenerationItems(brand, model, q: q);
    return items.map((e) => e.name).toList();
  }

  /// Справочник авто: годы выпуска модели/поколения
  Future<List<String>> getVehicleCatalogYears(
    String brand,
    String model, {
    String? generation,
  }) async {
    final params = <String, String>{'brand': brand, 'model': model};
    if (generation != null && generation.isNotEmpty) {
      params['generation'] = generation;
    }
    final qs = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final data = await get('/vehicle-catalog/years?$qs');
    final years = data['years'] as List<dynamic>? ?? const [];
    return years.map((e) => e.toString()).toList();
  }

  /// Получить автомобиль по id (только свой).
  Future<Map<String, dynamic>> getCarById(int carId) async {
    return await get('/cars/$carId');
  }

  /// Облачный снимок локальных данных машины (ремонты, экономика, документы…).
  Future<Map<String, dynamic>> getCarLocalSync(int carId) async {
    return await get('/cars/$carId/local-sync');
  }

  Future<Map<String, dynamic>> putCarLocalSync(
    int carId, {
    required int updatedAtMs,
    required Map<String, dynamic> payload,
  }) async {
    return await put('/cars/$carId/local-sync', {
      'updated_at_ms': updatedAtMs,
      'payload': payload,
    });
  }

  /// Обновить данные автомобиля на сервере (синхронизация с админкой).
  /// Для demo/test2 не вызывается. При ошибке сети данные остаются сохранёнными локально.
  Future<void> updateCarProfile(int carId, {
    String? nickname,
    String? brand,
    String? model,
    int? year,
    int? currentMileage,
    String? vin,
    String? licensePlate,
    String? engineCode,
    String? personalityName,
    String? personalityType,
    bool? useMiles,
  }) async {
    final body = <String, dynamic>{};
    if (nickname != null) body['nickname'] = nickname;
    if (brand != null) body['brand'] = brand;
    if (model != null) body['model'] = model;
    if (year != null) body['year'] = year;
    if (currentMileage != null) body['current_mileage'] = currentMileage;
    if (vin != null) body['vin'] = vin;
    if (licensePlate != null) body['license_plate'] = licensePlate;
    if (engineCode != null) body['engine_code'] = engineCode;
    if (personalityName != null) body['personality_name'] = personalityName;
    if (personalityType != null) body['personality_type'] = personalityType;
    if (useMiles != null) body['use_miles'] = useMiles;
    if (body.isEmpty) return;
    final uri = Uri.parse('$baseUrl/cars/$carId');
    final encoded = json.encode(body);
    var response = await http.put(
      uri,
      headers: _getHeaders(),
      body: encoded,
    );
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await http.put(
        uri,
        headers: _getHeaders(),
        body: encoded,
      );
    }
    if (response.statusCode != 200 && response.statusCode != 204) {
      String msg = 'Ошибка: ${response.statusCode}';
      try {
        final decoded = json.decode(response.body) as Map<String, dynamic>?;
        if (decoded != null && decoded['detail'] != null) msg = decoded['detail'].toString();
      } catch (_) {}
      throw Exception(msg);
    }
  }

  /// Отправить сообщение в AI чат
  Future<String> sendChatMessage(
    String message, {
    String? systemPrompt,
    List<Map<String, dynamic>>? conversationHistory,
    double? temperature,
    int? maxTokens,
    Duration? timeout,
  }) async {
    final body = <String, dynamic>{
      'message': message,
    };
    if (systemPrompt != null && systemPrompt.trim().isNotEmpty) {
      body['system_prompt'] = systemPrompt;
    }
    if (conversationHistory != null && conversationHistory.isNotEmpty) {
      body['conversation_history'] = conversationHistory;
    }
    if (temperature != null) body['temperature'] = temperature;
    if (maxTokens != null) body['max_tokens'] = maxTokens;
    final response = await post(
      '/ai/chat',
      body,
      timeout: timeout ?? _chatTimeout,
    );
    return response['response'] as String? ?? 'Ошибка получения ответа';
  }

  /// Отправить команду для автомобиля (с контекстом и данными из всех вкладок)
  Future<String> sendCarCommand(
    String message,
    Map<String, dynamic> carInfo, {
    Map<String, dynamic>? appContext,
    List<Map<String, dynamic>>? conversationHistory,
  }) async {
    final body = <String, dynamic>{
      'message': message,
      'car_info': carInfo,
    };
    if (appContext != null) {
      body['app_context'] = appContext;
    }
    if (conversationHistory != null && conversationHistory.isNotEmpty) {
      body['conversation_history'] = conversationHistory;
    }
    final response = await post('/ai/command', body);
    return response['response'] as String? ?? 'Ошибка получения ответа';
  }

  /// Начать onboarding
  Future<Map<String, dynamic>> startOnboarding({
    int? carId,
    int? cargonomicaId,
  }) async {
    return await post(
      '/onboarding/start',
      {
        'car_id': carId,
        'cargonomica_id': cargonomicaId,
      },
    );
  }

  /// Ответить на вопрос onboarding
  Future<Map<String, dynamic>> answerOnboardingQuestion({
    int? carId,
    required int questionId,
    required String answer,
  }) async {
    return await post(
      '/onboarding/answer',
      {
        'car_id': carId,
        'question_id': questionId,
        'answer': answer,
      },
    );
  }

  /// Получить состояние onboarding
  Future<Map<String, dynamic>> getOnboardingState() async {
    return await get('/onboarding/state');
  }

  /// Получить первоначальные данные ТС (от установщика через админку)
  Future<Map<String, dynamic>> getVehicleInitialData() async {
    return await get('/vehicle_initial_data/');
  }

  /// Получить координаты авто с трекера по ID транспорта Cargonomica.
  /// Возвращает { "location": { "coordinates": { "Latitude": 55.75, "Longitude": 37.62 } } } или аналогично.
  Future<Map<String, dynamic>> getCarLocationById(int cargonomicaId) async {
    return await get('/cargonomica/vehicle/$cargonomicaId/location');
  }

  /// Получить координаты авто с трекера по госномеру.
  /// Госномер нормализуется (убираем пробелы) и кодируется для URL (кириллица и т.п.).
  Future<Map<String, dynamic>> getCarLocationByPlate(String plate) async {
    final normalized = plate.replaceAll(RegExp(r'\s+'), '');
    final encoded = Uri.encodeComponent(normalized);
    return await get('/cargonomica/vehicle/by-plate/$encoded/location');
  }

  /// Получить обобщённый статус авто по госномеру (через Cargonomica).
  Future<Map<String, dynamic>> getCarStatusByPlate(String plate) async {
    final normalized = plate.replaceAll(RegExp(r'\s+'), '');
    final encoded = Uri.encodeComponent(normalized);
    return await get('/cargonomica/vehicle/by-plate/$encoded/status');
  }

  /// Получить обобщённый статус авто по ID транспорта Cargonomica.
  Future<Map<String, dynamic>> getCarStatusById(int cargonomicaId) async {
    return await get('/cargonomica/vehicle/$cargonomicaId/status');
  }

  /// Получить координаты авто с трекера по IMEI устройства.
  /// Возвращает тот же формат, что и getCarLocationById.
  Future<Map<String, dynamic>> getCarLocationByImei(String deviceImei) async {
    final imei = deviceImei.trim();
    return await get('/cargonomica/vehicle/by-imei/$imei/location');
  }

  /// Текущее местоположение автомобиля по внутренней телематике (Galileosky/DTM).
  /// Backend: GET /api/v1/telemetry/{car_id}/location
  Future<Map<String, dynamic>> getTelemetryLocation(int carId) async {
    return await get('/telemetry/$carId/location');
  }

  /// Погода в точке последнего GPS (бэкенд → Open-Meteo).
  /// Backend: GET /api/v1/telemetry/{car_id}/weather
  Future<Map<String, dynamic>> getTelemetryWeather(int carId) async {
    return await get('/telemetry/$carId/weather');
  }

  Future<Map<String, dynamic>> getTelemetryWeatherForecast(
    int carId, {
    int days = 7,
  }) async {
    return await get('/telemetry/$carId/weather/forecast?days=$days');
  }

  Future<List<Map<String, dynamic>>> getCommunityMapPoints({
    required double lat,
    required double lon,
    double radiusKm = 40,
  }) async {
    final data = await get(
      '/community-map/points?lat=$lat&lon=$lon&radius_km=$radiusKm',
    );
    final items = data['items'];
    if (items is List) {
      return items
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> getCommunityMapQuota() async {
    return await get('/community-map/quota');
  }

  Future<Map<String, dynamic>> createCommunityMapPoint({
    required String category,
    required double latitude,
    required double longitude,
    String? title,
  }) async {
    return await post('/community-map/points', {
      'category': category,
      'latitude': latitude,
      'longitude': longitude,
      if (title != null && title.isNotEmpty) 'title': title,
    });
  }

  Future<Map<String, dynamic>> voteCommunityMapPoint({
    required int pointId,
    required bool exists,
  }) async {
    return await post('/community-map/points/$pointId/vote', {
      'vote': exists ? 'yes' : 'no',
    });
  }

  /// Трек автомобиля за период (или последние N точек, если период не задан).
  /// from/to — ISO8601 в UTC (например, DateTime.now().toUtc().toIso8601String()).
  /// Backend: GET /api/v1/telemetry/{car_id}/track?from=&to=&limit=
  Future<Map<String, dynamic>> getTelemetryTrack(
    int carId, {
    String? fromIso,
    String? toIso,
    int limit = 1000,
  }) async {
    final params = <String, String>{'limit': limit.toString()};
    if (fromIso != null) params['from'] = fromIso;
    if (toIso != null) params['to'] = toIso;
    final uri = Uri.parse('$baseUrl/telemetry/$carId/track').replace(queryParameters: params);
    const endpoint = '/telemetry/track';
    late http.Response response;
    try {
      response = await http
          .get(uri, headers: _getHeaders())
          .timeout(_timeoutFor(endpoint));
    } on TimeoutException {
      throw Exception('Превышено время ожидания ответа сервера');
    } on SocketException catch (e) {
      throw Exception('Ошибка подключения: $e');
    }

    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await http
          .get(uri, headers: _getHeaders())
          .timeout(_timeoutFor(endpoint));
    }

    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }

    final status = response.statusCode;
    String? detail;
    try {
      final body = json.decode(response.body);
      if (body is Map && body['detail'] != null) {
        detail = body['detail'].toString();
      }
    } catch (_) {}

    if (status == 401) {
      throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
    }
    throw Exception('Ошибка API ${response.statusCode}: ${uri.path}${detail != null ? ' ($detail)' : ''}');
  }

  /// Текущее состояние датчиков и входов по внутренней телематике.
  /// Backend: GET /api/v1/telemetry/{car_id}/sensors
  Future<Map<String, dynamic>> getTelemetrySensors(int carId) async {
    return await get('/telemetry/$carId/sensors');
  }

  /// История напряжения АКБ / бортсети.
  /// Backend: GET /api/v1/telemetry/{car_id}/voltage-history?hours=&limit=
  Future<Map<String, dynamic>> getTelemetryVoltageHistory(
    int carId, {
    int hours = 168,
    int limit = 360,
  }) async {
    final uri = Uri.parse('$baseUrl/telemetry/$carId/voltage-history').replace(
      queryParameters: {
        'hours': hours.toString(),
        'limit': limit.toString(),
      },
    );
    const endpoint = '/telemetry/voltage-history';
    late http.Response response;
    try {
      response = await http
          .get(uri, headers: _getHeaders())
          .timeout(_timeoutFor(endpoint));
    } on TimeoutException {
      throw Exception('Превышено время ожидания ответа сервера');
    } on SocketException catch (e) {
      throw Exception('Ошибка подключения: $e');
    }
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await http
          .get(uri, headers: _getHeaders())
          .timeout(_timeoutFor(endpoint));
    }
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    final status = response.statusCode;
    String? detail;
    try {
      final body = json.decode(response.body);
      if (body is Map && body['detail'] != null) {
        detail = body['detail'].toString();
      }
    } catch (_) {}
    if (status == 401) {
      throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
    }
    throw Exception(
      'Ошибка API ${response.statusCode}: ${uri.path}${detail != null ? ' ($detail)' : ''}',
    );
  }

  /// Отправить удалённую команду на автомобиль по TCP через внутреннюю телематику.
  /// Backend: POST /api/v1/telemetry/{car_id}/command
  Future<Map<String, dynamic>> sendTelemetryCommand(int carId, String command) async {
    return await post(
      '/telemetry/$carId/command',
      {
        'command': command,
      },
    );
  }

  /// Команды меню «Управление», отмеченные в админке на приборах машины.
  Future<List<String>> getDriveMenuCommands(int carId) async {
    final res = await get('/telemetry/$carId/menu-commands');
    final raw = res['commands'];
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).toList();
  }

  /// Статус команды из очереди: queued, sent, responded, failed.
  /// Поездки трекера за последние дни: начало, конец, расстояние.
  Future<Map<String, dynamic>> getTelemetryTrips(
    int carId, {
    int days = 45,
  }) async {
    return await get('/telemetry/$carId/trips?days=$days');
  }

  Future<Map<String, dynamic>> getTelemetryCommandStatus(
    int carId,
    int commandId,
  ) async {
    return await get('/telemetry/$carId/commands/$commandId');
  }

  /// ZZap: метаданные (атрибуция, ссылка на сайт).
  Future<Map<String, dynamic>> getPartsMeta() async {
    return await get('/parts/meta');
  }

  /// ZZap: code_region по координатам или городу.
  Future<Map<String, dynamic>> resolvePartsRegion({
    String? city,
    double? lat,
    double? lon,
  }) async {
    final params = <String, String>{};
    if (city != null && city.trim().isNotEmpty) params['city'] = city.trim();
    if (lat != null) params['lat'] = lat.toString();
    if (lon != null) params['lon'] = lon.toString();
    final uri = Uri.parse('$baseUrl/parts/region/resolve').replace(
      queryParameters: params.isEmpty ? null : params,
    );
    return await _getJsonMap(uri);
  }

  /// ZZap: подсказки по строке поиска.
  Future<Map<String, dynamic>> suggestParts({
    required String searchText,
    int rowCount = 10,
  }) async {
    final uri = Uri.parse('$baseUrl/parts/suggest').replace(
      queryParameters: {
        'search_text': searchText,
        'row_count': rowCount.toString(),
      },
    );
    return await _getJsonMap(uri);
  }

  /// ZZap: предложения по артикулу и бренду.
  Future<Map<String, dynamic>> searchParts({
    required String partnumber,
    required String classMan,
    int codeRegion = 1,
    int rowCount = 30,
  }) async {
    final uri = Uri.parse('$baseUrl/parts/search').replace(
      queryParameters: {
        'partnumber': partnumber,
        'class_man': classMan,
        'code_region': codeRegion.toString(),
        'row_count': rowCount.toString(),
      },
    );
    return await _getJsonMap(uri);
  }

  /// ZZap: подбор по тексту пользователя → артикул + лучшее предложение.
  Future<Map<String, dynamic>> lookupParts({
    required String query,
    int codeRegion = 1,
    String? carBrand,
    String? carModel,
    String? carGeneration,
    int? carYear,
    String? vin,
  }) async {
    final body = <String, dynamic>{
      'query': query,
      'code_region': codeRegion,
    };
    if (carBrand != null && carBrand.trim().isNotEmpty) {
      body['car_brand'] = carBrand.trim();
    }
    if (carModel != null && carModel.trim().isNotEmpty) {
      body['car_model'] = carModel.trim();
    }
    if (carGeneration != null && carGeneration.trim().isNotEmpty) {
      body['car_generation'] = carGeneration.trim();
    }
    if (carYear != null && carYear > 0) {
      body['car_year'] = carYear;
    }
    final vinClean = (vin ?? '').trim().toUpperCase();
    if (vinClean.length == 17) {
      body['vin'] = vinClean;
    }
    return await post('/parts/lookup', body);
  }

  Future<Map<String, dynamic>> _getJsonMap(Uri uri) async {
    final path = uri.path.contains('/api/v1')
        ? uri.path.substring(uri.path.indexOf('/api/v1') + 7)
        : uri.path;
    late http.Response response;
    try {
      response = await http
          .get(uri, headers: _getHeaders())
          .timeout(_timeoutFor(path));
    } on TimeoutException {
      throw Exception('Превышено время ожидания ответа сервера');
    } on SocketException catch (e) {
      throw Exception('Ошибка подключения: $e');
    }
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await http
          .get(uri, headers: _getHeaders())
          .timeout(_timeoutFor(path));
    }
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      if (body is Map<String, dynamic>) return body;
      if (body is Map) return Map<String, dynamic>.from(body);
      throw Exception('Некорректный ответ сервера');
    }
    String? detail;
    try {
      final body = json.decode(response.body);
      if (body is Map && body['detail'] != null) {
        detail = body['detail'].toString();
      }
    } catch (_) {}
    if (response.statusCode == 401) {
      throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
    }
    throw Exception('Ошибка API ${response.statusCode}: ${uri.path}${detail != null ? ' ($detail)' : ''}');
  }

  /// Статус интеграции Polis.online (без секретов).
  Future<Map<String, dynamic>> getPolisOnlineConfig() async {
    try {
      return await get('/partners/polis-online');
    } catch (_) {
      return {};
    }
  }

  /// Polis.online: данные авто по госномеру (через backend).
  Future<Map<String, dynamic>?> getPolisCarInfo(String plate) async {
    try {
      final q = Uri.encodeQueryComponent(plate.trim());
      return await get('/partners/polis-online/car-info?plate=$q');
    } catch (_) {
      return null;
    }
  }

  /// Polis.online: прошлый полис ОСАГО по госномеру.
  Future<List<dynamic>> getPolisPreviousOsago(String plate) async {
    try {
      final body = await post('/partners/polis-online/previous-osago', {
        'plate': plate.trim(),
      });
      final items = body['items'];
      if (items is List) return items;
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Polis.online: КБМ по госномеру.
  Future<Map<String, dynamic>> getPolisKbm(String plate) async {
    final q = Uri.encodeQueryComponent(plate.trim());
    return await get('/partners/polis-online/kbm?plate=$q');
  }

  /// Подсказки адреса для формы ОСАГО.
  Future<List<Map<String, dynamic>>> suggestPolisAddress(String query) async {
    final q = Uri.encodeQueryComponent(query.trim());
    final res = await get('/partners/polis-online/address-suggest?q=$q');
    final raw = res['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// Polis.online: черновик ОСАГО.
  Future<Map<String, dynamic>> postPolisOsagoDraft(Map<String, dynamic> formData) async {
    return await post('/partners/polis-online/osago/draft', {'form_data': formData});
  }

  /// Polis.online: предрасчёт или финальный расчёт ОСАГО.
  Future<Map<String, dynamic>> postPolisOsagoCalculation({
    required String draftHash,
    String? insurance,
    Map<String, dynamic>? option,
  }) async {
    final body = <String, dynamic>{'draft_hash': draftHash};
    if (insurance != null && insurance.isNotEmpty) {
      body['insurance'] = insurance;
    }
    if (option != null) body['option'] = option;
    return await post(
      '/partners/polis-online/osago/calculation',
      body,
      timeout: const Duration(seconds: 90),
    );
  }

  /// Polis.online: статус предрасчёта.
  Future<Map<String, dynamic>> getPolisOsagoCalculationStatus(String draftHash) async {
    final q = Uri.encodeQueryComponent(draftHash);
    return await get('/partners/polis-online/osago/calculation-status?draft_hash=$q');
  }

  /// Polis.online: ссылка на оплату.
  Future<Map<String, dynamic>> getPolisOsagoPaymentLink(String draftHash) async {
    final q = Uri.encodeQueryComponent(draftHash);
    return await get('/partners/polis-online/osago/payment-link?draft_hash=$q');
  }

  /// Распознать VIN из фото
  Future<Map<String, dynamic>> recognizeVinFromPhoto(String imagePath) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/onboarding/recognize-vin'),
      );

      request.headers['Accept'] = 'application/json';
      request.headers['X-Product'] = AppConstants.productCode;
      if (_token != null) {
        request.headers['Authorization'] = 'Bearer $_token';
      }

      request.files.add(
        await http.MultipartFile.fromPath('file', imagePath),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      } else {
        final errorBody = json.decode(response.body);
        throw Exception('Ошибка: ${errorBody['detail'] ?? response.statusCode}');
      }
    } catch (e) {
      throw Exception('Ошибка загрузки фото: $e');
    }
  }

  /// Распознать документ/чек: Yandex Vision + GPT (сервер).
  Future<Map<String, dynamic>> recognizeDocumentFromPhoto({
    required String imagePath,
    required String docType,
    String localOcr = '',
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/ai/recognize-document'),
      );
      request.headers['Accept'] = 'application/json';
      request.headers['X-Product'] = AppConstants.productCode;
      if (_token != null) {
        request.headers['Authorization'] = 'Bearer $_token';
      }
      request.fields['doc_type'] = docType;
      request.fields['local_ocr'] = localOcr;
      request.files.add(
        await http.MultipartFile.fromPath('file', imagePath),
      );
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 90),
      );
      final response = await http.Response.fromStream(streamedResponse);
      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      final errorBody = json.decode(response.body);
      throw Exception('Ошибка: ${errorBody['detail'] ?? response.statusCode}');
    } catch (e) {
      throw Exception('Ошибка распознавания документа: $e');
    }
  }

  // ─── Мой гараж: media + social ───────────────────────────────────────────

  String _detailFromBody(String body) {
    try {
      final decoded = json.decode(body);
      if (decoded is Map && decoded['detail'] != null) {
        return _extractErrorDetail(decoded['detail']) ?? body;
      }
    } catch (_) {}
    return body;
  }

  /// Загрузить файл в Object Storage (фото, GPX). Возвращает публичный URL.
  Future<String> uploadGarageMedia(String imagePath, {String purpose = 'posts'}) async {
    await resolveServerRoot();
    Future<http.Response> send() async {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/media/upload?purpose=${Uri.encodeQueryComponent(purpose)}'),
      );
      if (_token != null) {
        request.headers['Authorization'] = 'Bearer $_token';
      }
      final purposeNorm = purpose.trim().toLowerCase();
      final lower = imagePath.toLowerCase();
      final isGpx = purposeNorm == 'routes' || lower.endsWith('.gpx');
      if (isGpx) {
        final bytes = await File(imagePath).readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            bytes,
            filename: lower.endsWith('.gpx') ? 'route.gpx' : 'route.gpx',
            contentType: http.MediaType('application', 'gpx+xml'),
          ),
        );
      } else {
        request.files.add(await http.MultipartFile.fromPath('file', imagePath));
      }
      final streamed = await request.send().timeout(const Duration(seconds: 60));
      return http.Response.fromStream(streamed);
    }

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = json.decode(response.body) as Map<String, dynamic>;
      final url = (data['url'] ?? '').toString();
      if (url.isEmpty) throw Exception('Сервер не вернул URL фото');
      return url;
    }
    final detail = _detailFromBody(response.body);
    throw Exception('Ошибка загрузки фото: $detail');
  }

  Future<List<Map<String, dynamic>>> getSocialPosts({
    int page = 0,
    int pageSize = 50,
  }) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/social/posts').replace(queryParameters: {
      'page': '$page',
      'page_size': '$pageSize',
    });
    Future<http.Response> send() =>
        http.get(uri, headers: _getHeaders()).timeout(_defaultTimeout);

    var response = await send();
    if ((response.statusCode == 401 || response.statusCode == 403) &&
        await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode != 200) {
      final detail = _detailFromBody(response.body);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw ApiUnauthorizedException(detail ?? 'Сессия истекла. Войдите снова.');
      }
      throw Exception('Не удалось загрузить ленту: $detail');
    }
    final decoded = json.decode(response.body);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> createSocialPost({
    required String content,
    List<String> photos = const [],
    int? carId,
    Map<String, dynamic>? location,
  }) async {
    return await post('/social/posts', {
      'content': content,
      'photos': photos,
      if (carId != null) 'car_id': carId,
      if (location != null) 'location': location,
    });
  }

  Future<List<Map<String, dynamic>>> getSocialComments(int postId) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/social/posts/$postId/comments');
    Future<http.Response> send() =>
        http.get(uri, headers: _getHeaders()).timeout(_defaultTimeout);

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode != 200) {
      final detail = _detailFromBody(response.body);
      throw Exception('Не удалось загрузить комментарии: $detail');
    }
    final decoded = json.decode(response.body);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> createSocialComment(int postId, String content) async {
    return await post('/social/posts/$postId/comments', {'content': content});
  }

  Future<Map<String, dynamic>> likeSocialPost(int postId) async {
    return await post('/social/posts/$postId/like', {});
  }

  Future<Map<String, dynamic>> unlikeSocialPost(int postId) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/social/posts/$postId/like');
    Future<http.Response> send() =>
        http.delete(uri, headers: _getHeaders()).timeout(_defaultTimeout);

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 200 || response.statusCode == 201) {
      final decoded = json.decode(response.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {'success': true, 'liked': false};
    }
    final detail = _detailFromBody(response.body);
    throw Exception('Не удалось убрать лайк: $detail');
  }

  Future<Map<String, dynamic>> updateSocialPost(
    int postId, {
    String? content,
    List<String>? photos,
    int? carId,
  }) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/social/posts/$postId');
    final body = <String, dynamic>{};
    if (content != null) body['content'] = content;
    if (photos != null) body['photos'] = photos;
    if (carId != null) body['car_id'] = carId;

    Future<http.Response> send() => http
        .patch(uri, headers: _getHeaders(), body: json.encode(body))
        .timeout(_defaultTimeout);

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(json.decode(response.body) as Map);
    }
    final detail = _detailFromBody(response.body);
    throw Exception('Не удалось обновить пост: $detail');
  }

  Future<void> deleteSocialPost(int postId) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/social/posts/$postId');
    Future<http.Response> send() =>
        http.delete(uri, headers: _getHeaders()).timeout(_defaultTimeout);

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 204 || response.statusCode == 200) return;
    final detail = _detailFromBody(response.body);
    throw Exception('Не удалось удалить пост: $detail');
  }

  Future<void> deleteGarageMedia(String url) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/media/upload');
    Future<http.Response> send() => http
        .delete(uri, headers: _getHeaders(), body: json.encode({'url': url}))
        .timeout(_defaultTimeout);

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    // best-effort
  }

  Future<Map<String, dynamic>> matchSocialContacts(List<String> phones) async {
    return await post('/social/contacts/match', {'phones': phones});
  }

  Future<List<Map<String, dynamic>>> getSocialFriends() async {
    final data = await get('/social/friends');
    final items = data['items'];
    if (items is List) {
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> postSos({
    required double latitude,
    required double longitude,
    String? message,
    int? carId,
  }) async {
    return await post('/sos', {
      'latitude': latitude,
      'longitude': longitude,
      if (message != null && message.trim().isNotEmpty) 'message': message.trim(),
      if (carId != null && carId > 0) 'car_id': carId,
    });
  }

  Future<Map<String, dynamic>> getActiveSos() async {
    return await get('/sos/active');
  }

  Future<Map<String, dynamic>> getSosById(int sosId) async {
    return await get('/sos/$sosId');
  }

  Future<Map<String, dynamic>> cancelSos({int? sosId}) async {
    if (sosId != null && sosId > 0) {
      return await post('/sos/$sosId/cancel', {});
    }
    return await post('/sos/cancel', {});
  }

  Future<Map<String, dynamic>> addSocialFriend(int friendUserId) async {
    return await post('/social/friends/$friendUserId', {});
  }

  Future<Map<String, dynamic>> acceptSocialFriend(int fromUserId) async {
    return await post('/social/friends/$fromUserId/accept', {});
  }

  Future<Map<String, dynamic>> rejectSocialFriend(int fromUserId) async {
    return await post('/social/friends/$fromUserId/reject', {});
  }

  Future<Map<String, dynamic>> getSocialFriendRequests() async {
    return await get('/social/friends/requests');
  }

  Future<List<Map<String, dynamic>>> searchSocialUsers(String query) async {
    final q = Uri.encodeQueryComponent(query.trim());
    final data = await get('/social/users/search?q=$q');
    final items = data['items'];
    if (items is List) {
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> getSocialUserProfile(int userId) async {
    return await get('/social/users/$userId');
  }

  Future<Map<String, dynamic>> shareSocialPostToFriends(
    int postId,
    List<int> friendIds,
  ) async {
    return await post('/social/posts/$postId/share', {
      'friend_ids': friendIds,
    });
  }

  Future<List<Map<String, dynamic>>> getSocialInboxShares() async {
    final data = await get('/social/inbox/shares');
    final items = data['items'];
    if (items is List) {
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> updateAuthMe(Map<String, dynamic> body) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/auth/me');
    Future<http.Response> send() => http
        .patch(uri, headers: _getHeaders(), body: json.encode(body))
        .timeout(_defaultTimeout);

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(json.decode(response.body) as Map);
    }
    final detail = _detailFromBody(response.body);
    throw Exception(detail);
  }

  Future<void> socialHeartbeat() async {
    try {
      await post('/social/presence/heartbeat', {});
    } catch (_) {}
  }

  Future<int> getSocialMessagesUnread() async {
    final data = await get('/social/messages/unread-count');
    final n = data['unread'];
    if (n is int) return n;
    return int.tryParse('$n') ?? 0;
  }

  Future<List<Map<String, dynamic>>> getSocialConversations() async {
    final data = await get('/social/messages/conversations');
    final items = data['items'];
    if (items is List) {
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getSocialMessageThread(int peerId) async {
    final data = await get('/social/messages/with/$peerId');
    final items = data['items'];
    if (items is List) {
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>> sendSocialMessage(
    int peerId,
    String text, {
    int? replyToId,
  }) async {
    final body = <String, dynamic>{'text': text};
    if (replyToId != null) body['reply_to_id'] = replyToId;
    return await post('/social/messages/with/$peerId', body);
  }

  Future<void> removeSocialFriend(int friendUserId) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/social/friends/$friendUserId');
    Future<http.Response> send() =>
        http.delete(uri, headers: _getHeaders()).timeout(_defaultTimeout);

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 200 || response.statusCode == 204) return;
    final detail = _detailFromBody(response.body);
    throw Exception('Не удалось удалить друга: $detail');
  }

  Future<void> blockSocialUser(int userId) async {
    await post('/social/users/$userId/block', {});
  }

  Future<void> unblockSocialUser(int userId) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/social/users/$userId/block');
    Future<http.Response> send() =>
        http.delete(uri, headers: _getHeaders()).timeout(_defaultTimeout);

    var response = await send();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 200 || response.statusCode == 204) return;
    final detail = _detailFromBody(response.body);
    throw Exception('Не удалось разблокировать: $detail');
  }

  Future<List<Map<String, dynamic>>> getMarketplaceListings({
    int page = 0,
    int pageSize = 50,
    int? userId,
  }) async {
    await resolveServerRoot();
    final query = <String, String>{
      'page': '$page',
      'page_size': '$pageSize',
      if (userId != null) 'user_id': '$userId',
    };
    final uri = Uri.parse('$baseUrl/listings').replace(queryParameters: query);
    Future<http.Response> send() =>
        http.get(uri, headers: _getHeaders()).timeout(_defaultTimeout);

    var response = await send();
    if ((response.statusCode == 401 || response.statusCode == 403) &&
        await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode != 200) {
      final detail = _detailFromBody(response.body);
      throw Exception('Не удалось загрузить объявления: $detail');
    }
    final decoded = json.decode(response.body);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> createMarketplaceListing({
    required String title,
    required String description,
    required String priceLabel,
    required String kind,
    String category = 'part',
    required List<String> photos,
  }) async {
    return await post('/listings', {
      'title': title,
      'description': description,
      'price_label': priceLabel,
      'kind': kind,
      'category': category,
      'photos': photos,
    });
  }

  Future<Map<String, dynamic>> updateMarketplaceListing(
    int listingId, {
    String? title,
    String? description,
    String? priceLabel,
    String? kind,
    String? category,
    List<String>? photos,
  }) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/listings/$listingId');
    final body = <String, dynamic>{};
    if (title != null) body['title'] = title;
    if (description != null) body['description'] = description;
    if (priceLabel != null) body['price_label'] = priceLabel;
    if (kind != null) body['kind'] = kind;
    if (category != null) body['category'] = category;
    if (photos != null) body['photos'] = photos;
    Future<http.Response> send() => http
        .patch(uri, headers: _getHeaders(), body: json.encode(body))
        .timeout(_defaultTimeout);

    var response = await send();
    if ((response.statusCode == 401 || response.statusCode == 403) &&
        await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(json.decode(response.body) as Map);
    }
    final detail = _detailFromBody(response.body);
    throw Exception('Не удалось обновить объявление: $detail');
  }

  Future<void> deleteMarketplaceListing(int listingId) async {
    await resolveServerRoot();
    final uri = Uri.parse('$baseUrl/listings/$listingId');
    Future<http.Response> send() =>
        http.delete(uri, headers: _getHeaders()).timeout(_defaultTimeout);

    var response = await send();
    if ((response.statusCode == 401 || response.statusCode == 403) &&
        await _tryRefreshToken()) {
      response = await send();
    }
    if (response.statusCode == 200 || response.statusCode == 204) return;
    final detail = _detailFromBody(response.body);
    throw Exception('Не удалось удалить объявление: $detail');
  }
}
