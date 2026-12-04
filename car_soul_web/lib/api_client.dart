import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Клиент того же backend, что Android `ApiService` (`api.ewaz-m.ru/api/v1`).
class ApiClient {
  ApiClient({this.root = 'https://api.ewaz-m.ru'});

  final String root;
  String? accessToken;
  String? refreshToken;

  /// Вызывается после успешного refresh — Session сохраняет токены.
  Future<void> Function(String access, String? refresh)? onTokensUpdated;

  String get _api => '$root/api/v1';

  Map<String, String> _headers({bool auth = true}) {
    final h = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'X-Product': 'carsoul',
    };
    if (auth && accessToken != null && accessToken!.isNotEmpty) {
      h['Authorization'] = 'Bearer $accessToken';
    }
    return h;
  }

  bool _isAuthFailure(int status, String? detail) {
    if (status == 401) return true;
    if (status != 403) return false;
    final d = (detail ?? '').toLowerCase();
    return d.contains('not authenticated') ||
        d.contains('credentials') ||
        d.contains('токен') ||
        d.contains('unauthorized') ||
        d.contains('аутентификац') ||
        d.contains('авторизац') ||
        d.isEmpty;
  }

  Future<bool> refreshAccessToken() async {
    final rt = refreshToken;
    if (rt == null || rt.isEmpty) return false;

    // Как Android: сначала query, затем JSON body.
    var res = await http
        .post(
          Uri.parse('$_api/auth/refresh').replace(
            queryParameters: {'refresh_token': rt},
          ),
          headers: {'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      res = await http
          .post(
            Uri.parse('$_api/auth/refresh'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'refresh_token': rt}),
          )
          .timeout(const Duration(seconds: 20));
    }
    if (res.statusCode != 200) return false;
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map) return false;
      final access = body['access_token']?.toString();
      final newRefresh = body['refresh_token']?.toString();
      if (access == null || access.isEmpty) return false;
      accessToken = access;
      if (newRefresh != null && newRefresh.isNotEmpty) {
        refreshToken = newRefresh;
      }
      if (onTokensUpdated != null) {
        await onTokensUpdated!(access, refreshToken);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    bool auth = true,
    Duration timeout = const Duration(seconds: 45),
    int authAttempt = 0,
  }) async {
    final res = await http
        .post(
          Uri.parse('$_api$path'),
          headers: _headers(auth: auth),
          body: jsonEncode(body),
        )
        .timeout(timeout);
    return _decode(
      res,
      auth: auth,
      authAttempt: authAttempt,
      retry: () => post(
        path,
        body,
        auth: auth,
        timeout: timeout,
        authAttempt: authAttempt + 1,
      ),
    );
  }

  Future<Map<String, dynamic>> get(
    String path, {
    bool auth = true,
    Duration timeout = const Duration(seconds: 30),
    int authAttempt = 0,
  }) async {
    final res = await http
        .get(Uri.parse('$_api$path'), headers: _headers(auth: auth))
        .timeout(timeout);
    return _decode(
      res,
      auth: auth,
      authAttempt: authAttempt,
      retry: () => get(
        path,
        auth: auth,
        timeout: timeout,
        authAttempt: authAttempt + 1,
      ),
    );
  }

  Future<Map<String, dynamic>> patch(
    String path,
    Map<String, dynamic> body, {
    bool auth = true,
    Duration timeout = const Duration(seconds: 30),
    int authAttempt = 0,
  }) async {
    final res = await http
        .patch(
          Uri.parse('$_api$path'),
          headers: _headers(auth: auth),
          body: jsonEncode(body),
        )
        .timeout(timeout);
    return _decode(
      res,
      auth: auth,
      authAttempt: authAttempt,
      retry: () => patch(
        path,
        body,
        auth: auth,
        timeout: timeout,
        authAttempt: authAttempt + 1,
      ),
    );
  }

  /// HTTP PUT — как Android `http.put` для `/cars/{id}` и local-sync.
  Future<Map<String, dynamic>> put(
    String path,
    Map<String, dynamic> body, {
    bool auth = true,
    Duration timeout = const Duration(seconds: 30),
    int authAttempt = 0,
  }) async {
    final res = await http
        .put(
          Uri.parse('$_api$path'),
          headers: _headers(auth: auth),
          body: jsonEncode(body),
        )
        .timeout(timeout);
    return _decode(
      res,
      auth: auth,
      authAttempt: authAttempt,
      retry: () => put(
        path,
        body,
        auth: auth,
        timeout: timeout,
        authAttempt: authAttempt + 1,
      ),
    );
  }

  Future<Map<String, dynamic>> _decode(
    http.Response res, {
    required bool auth,
    required int authAttempt,
    required Future<Map<String, dynamic>> Function() retry,
  }) async {
    Map<String, dynamic> json = {};
    try {
      final raw = jsonDecode(utf8.decode(res.bodyBytes));
      if (raw is Map<String, dynamic>) json = raw;
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300) return json;

    final detail = json['detail']?.toString() ??
        json['message']?.toString() ??
        'Ошибка API ${res.statusCode}';

    if (auth &&
        authAttempt < 1 &&
        _isAuthFailure(res.statusCode, detail) &&
        await refreshAccessToken()) {
      return retry();
    }

    throw ApiException(detail, statusCode: res.statusCode);
  }

  Future<void> login(String email, String password) async {
    final data = await post(
      '/auth/login',
      {'email': email.trim(), 'password': password},
      auth: false,
    );
    accessToken = data['access_token']?.toString();
    refreshToken = data['refresh_token']?.toString();
    if (accessToken == null || accessToken!.isEmpty) {
      throw ApiException('Сервер не вернул токен');
    }
    if (onTokensUpdated != null) {
      await onTokensUpdated!(accessToken!, refreshToken);
    }
  }

  Future<void> requestRegisterCode(String email) async {
    await post(
      '/auth/register-code',
      {'email': email.trim()},
      auth: false,
    );
  }

  Future<void> register({
    required String email,
    required String password,
    required String code,
    String? name,
  }) async {
    final data = await post(
      '/auth/register',
      {
        'email': email.trim(),
        'password': password,
        'code': code.trim(),
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      },
      auth: false,
    );
    accessToken = data['access_token']?.toString() ?? accessToken;
    refreshToken = data['refresh_token']?.toString() ?? refreshToken;
    if (accessToken != null && onTokensUpdated != null) {
      await onTokensUpdated!(accessToken!, refreshToken);
    }
  }

  Future<void> forgotPassword(String email) async {
    await post(
      '/auth/forgot-password',
      {'email': email.trim()},
      auth: false,
    );
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await post(
      '/auth/reset-password',
      {
        'email': email.trim(),
        'code': code.trim(),
        'new_password': newPassword,
      },
      auth: false,
    );
  }

  Future<Map<String, dynamic>> me() async {
    return await get('/auth/me');
  }

  /// PATCH /auth/me — профиль (как Android updateAuthMe).
  Future<Map<String, dynamic>> updateMe(Map<String, dynamic> body) async {
    return await patch('/auth/me', body);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await post('/auth/change-password', {
      'current_password': currentPassword,
      'new_password': newPassword,
    });
  }

  Future<void> sendSupportMessage({
    required String kind,
    required String body,
    String? subject,
    String? appVersion,
  }) async {
    await post('/support/message', {
      'kind': kind,
      'body': body,
      if (subject != null && subject.isNotEmpty) 'subject': subject,
      if (appVersion != null && appVersion.isNotEmpty) 'app_version': appVersion,
    });
  }

  Future<Map<String, dynamic>> billingStatus() async {
    return await get('/billing/status');
  }

  Future<Map<String, dynamic>> billingTariffs() async {
    return await get('/billing/tariffs');
  }

  Future<Map<String, dynamic>> createBillingPayment({
    String? tariffKey,
  }) async {
    final body = <String, dynamic>{};
    if (tariffKey != null && tariffKey.trim().isNotEmpty) {
      body['tariff_key'] = tariffKey.trim();
    }
    return await post('/billing/create-payment', body);
  }

  Future<Map<String, dynamic>> syncBillingPayment({String? paymentId}) async {
    final body = <String, dynamic>{};
    if (paymentId != null && paymentId.trim().isNotEmpty) {
      body['payment_id'] = paymentId.trim();
    }
    return await post('/billing/sync-payment', body);
  }

  Future<List<Map<String, dynamic>>> cars() async {
    final data = await get('/cars/');
    final items = data['items'] as List<dynamic>? ?? const [];
    return items
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> createCar(Map<String, dynamic> body) async {
    return await post('/cars/', body);
  }

  /// Обновление авто: backend `PUT /cars/{id}` + `CarUpdate` (все поля optional).
  /// Передавать только изменённые ключи — как Android `updateCarProfile`.
  /// Не использовать PATCH: на `/cars/{id}` его нет.
  Future<Map<String, dynamic>> updateCar(
    int carId,
    Map<String, dynamic> body,
  ) async {
    return await put('/cars/$carId', body);
  }

  Future<Map<String, dynamic>> getCar(int carId) async {
    return await get('/cars/$carId');
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    bool auth = true,
    Duration timeout = const Duration(seconds: 30),
    int authAttempt = 0,
  }) async {
    final res = await http
        .delete(Uri.parse('$_api$path'), headers: _headers(auth: auth))
        .timeout(timeout);
    return _decode(
      res,
      auth: auth,
      authAttempt: authAttempt,
      retry: () => delete(
        path,
        auth: auth,
        timeout: timeout,
        authAttempt: authAttempt + 1,
      ),
    );
  }

  /// DELETE с JSON-телом (WebPush unsubscribe).
  Future<Map<String, dynamic>> deleteWithBody(
    String path,
    Map<String, dynamic> body, {
    bool auth = true,
    Duration timeout = const Duration(seconds: 30),
    int authAttempt = 0,
  }) async {
    final req = http.Request('DELETE', Uri.parse('$_api$path'))
      ..headers.addAll(_headers(auth: auth))
      ..body = jsonEncode(body);
    final streamed = await http.Client().send(req).timeout(timeout);
    final res = await http.Response.fromStream(streamed);
    return _decode(
      res,
      auth: auth,
      authAttempt: authAttempt,
      retry: () => deleteWithBody(
        path,
        body,
        auth: auth,
        timeout: timeout,
        authAttempt: authAttempt + 1,
      ),
    );
  }

  /// Семейный доступ (паритет Android ApiService share*).
  Future<Map<String, dynamic>> createCarShareInvite(int carId) async {
    return await post('/cars/$carId/share/invite', {});
  }

  Future<Map<String, dynamic>> redeemCarShare(String code) async {
    return await post('/cars/share/redeem', {'code': code.trim()});
  }

  Future<Map<String, dynamic>> getCarShareStatus(int carId) async {
    return await get('/cars/$carId/share');
  }

  Future<void> revokeCarShareMember(int carId, int memberUserId) async {
    await delete('/cars/$carId/share/members/$memberUserId');
  }

  Future<void> leaveCarShare(int carId) async {
    await post('/cars/$carId/share/leave', {});
  }

  /// Облачный снимок локальных данных машины (как Android `getCarLocalSync`).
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

  /// Распознать документ: multipart `file` + `doc_type` (+ optional `local_ocr`).
  Future<Map<String, dynamic>> recognizeDocumentFromPhoto({
    required List<int> bytes,
    required String filename,
    required String docType,
    String localOcr = '',
    String contentType = 'image/jpeg',
  }) async {
    Future<http.StreamedResponse> send() async {
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('$_api/ai/recognize-document'),
      );
      req.headers.addAll({
        'Accept': 'application/json',
        'X-Product': 'carsoul',
        if (accessToken != null && accessToken!.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      });
      req.fields['doc_type'] = docType;
      req.fields['local_ocr'] = localOcr;
      req.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename,
          contentType: MediaType.parse(contentType),
        ),
      );
      return req.send().timeout(const Duration(seconds: 90));
    }

    var streamed = await send();
    var res = await http.Response.fromStream(streamed);
    if (_isAuthFailure(res.statusCode, null) && await refreshAccessToken()) {
      streamed = await send();
      res = await http.Response.fromStream(streamed);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String detail = 'Ошибка распознавания ${res.statusCode}';
      try {
        final body = jsonDecode(utf8.decode(res.bodyBytes));
        if (body is Map && body['detail'] != null) {
          detail = body['detail'].toString();
        }
      } catch (_) {}
      throw ApiException(detail, statusCode: res.statusCode);
    }
    final raw = jsonDecode(utf8.decode(res.bodyBytes));
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    throw ApiException('Пустой ответ recognize-document');
  }

  /// Распознать VIN с фото (Android `POST /onboarding/recognize-vin`).
  Future<Map<String, dynamic>> recognizeVinFromBytes(
    List<int> bytes, {
    String filename = 'vin.jpg',
    String contentType = 'image/jpeg',
  }) async {
    Future<http.StreamedResponse> send() async {
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('$_api/onboarding/recognize-vin'),
      );
      req.headers.addAll({
        'Accept': 'application/json',
        'X-Product': 'carsoul',
        if (accessToken != null && accessToken!.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      });
      req.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename,
          contentType: MediaType.parse(contentType),
        ),
      );
      return req.send().timeout(const Duration(seconds: 60));
    }

    var streamed = await send();
    var res = await http.Response.fromStream(streamed);
    if (_isAuthFailure(res.statusCode, null) && await refreshAccessToken()) {
      streamed = await send();
      res = await http.Response.fromStream(streamed);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
        'Ошибка распознавания VIN ${res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    final raw = jsonDecode(utf8.decode(res.bodyBytes));
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {};
  }

  /// Справочник: марки / модели / поколения / годы (как Android ApiService).
  Future<List<String>> vehicleCatalogBrands({String? q}) async {
    final data = await get('/vehicle-catalog/brands');
    final items = data['items'] as List<dynamic>? ?? const [];
    var names = items
        .map((e) => (e is Map ? e['name'] : null)?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
    final needle = (q ?? '').trim().toLowerCase();
    if (needle.isNotEmpty) {
      names = names.where((b) => b.toLowerCase().contains(needle)).toList();
    }
    return names;
  }

  Future<List<String>> vehicleCatalogModels(String brand, {String? q}) async {
    final qs = 'brand=${Uri.encodeQueryComponent(brand.trim())}';
    final data = await get('/vehicle-catalog/models?$qs');
    final items = data['items'] as List<dynamic>? ?? const [];
    var names = items
        .map((e) => (e is Map ? e['name'] : null)?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
    final needle = (q ?? '').trim().toLowerCase();
    if (needle.isNotEmpty) {
      names = names.where((n) => n.toLowerCase().contains(needle)).toList();
    }
    return names;
  }

  /// name = код поколения, label = отображение с годами.
  Future<List<({String name, String label})>> vehicleCatalogGenerations(
    String brand,
    String model, {
    String? q,
  }) async {
    final params = <String, String>{
      'brand': brand.trim(),
      'model': model.trim(),
    };
    if (q != null && q.trim().isNotEmpty) params['q'] = q.trim();
    final qs = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final data = await get('/vehicle-catalog/generations?$qs');
    final items = data['items'] as List<dynamic>? ?? const [];
    final out = <({String name, String label})>[];
    for (final e in items) {
      if (e is! Map) continue;
      final name = (e['name']?.toString() ?? '').trim();
      if (name.isEmpty) continue;
      final yFrom = (e['year_from'] as num?)?.toInt();
      final yTo = (e['year_to'] as num?)?.toInt();
      var label = name;
      if (yFrom != null && yTo != null) {
        label = '$name · $yFrom–$yTo';
      } else if (yFrom != null) {
        label = '$name · с $yFrom';
      }
      out.add((name: name, label: label));
    }
    return out;
  }

  Future<List<String>> vehicleCatalogYears(
    String brand,
    String model, {
    String? generation,
  }) async {
    final params = <String, String>{
      'brand': brand.trim(),
      'model': model.trim(),
    };
    if (generation != null && generation.trim().isNotEmpty) {
      params['generation'] = generation.trim();
    }
    final qs = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final data = await get('/vehicle-catalog/years?$qs');
    final years = data['years'] as List<dynamic>? ?? const [];
    return years.map((e) => e.toString()).toList();
  }

  /// POST /media/upload?purpose=… — multipart field `file`.
  Future<String> uploadMediaBytes(
    List<int> bytes, {
    required String filename,
    String purpose = 'car_avatar',
    String contentType = 'image/jpeg',
  }) async {
    Future<http.StreamedResponse> send() async {
      final req = http.MultipartRequest(
        'POST',
        Uri.parse(
          '$_api/media/upload?purpose=${Uri.encodeQueryComponent(purpose)}',
        ),
      );
      req.headers.addAll({
        'Accept': 'application/json',
        'X-Product': 'carsoul',
        if (accessToken != null && accessToken!.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      });
      req.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename,
          contentType: MediaType.parse(contentType),
        ),
      );
      return req.send().timeout(const Duration(seconds: 60));
    }

    var streamed = await send();
    var res = await http.Response.fromStream(streamed);
    if (_isAuthFailure(res.statusCode, null) && await refreshAccessToken()) {
      streamed = await send();
      res = await http.Response.fromStream(streamed);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String detail = 'Ошибка загрузки ${res.statusCode}';
      try {
        final body = jsonDecode(utf8.decode(res.bodyBytes));
        if (body is Map && body['detail'] != null) {
          detail = body['detail'].toString();
        }
      } catch (_) {}
      throw ApiException(detail, statusCode: res.statusCode);
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map) throw ApiException('Пустой ответ media upload');
    final url = (body['url'] ?? body['public_url'] ?? body['path'])?.toString();
    if (url == null || url.isEmpty) {
      throw ApiException('Сервер не вернул URL файла');
    }
    return url;
  }

  /// GET /telemetry/{carId}/track?from=&to=&limit=
  /// Ответ: `{ car_id, items: [{ timestamp, latitude, longitude, ... }] }`.
  Future<Map<String, dynamic>> telemetryTrack(
    int carId, {
    String? fromIso,
    String? toIso,
    int limit = 2500,
  }) async {
    final q = <String, String>{'limit': '$limit'};
    if (fromIso != null && fromIso.isNotEmpty) q['from'] = fromIso;
    if (toIso != null && toIso.isNotEmpty) q['to'] = toIso;
    final qs = q.entries
        .map((e) => '${Uri.encodeQueryComponent(e.key)}='
            '${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    return await get(
      '/telemetry/$carId/track?$qs',
      timeout: const Duration(seconds: 45),
    );
  }

  /// Точки трека в порядке ответа API (без demo). Пустые/битые отбрасываются.
  static List<({double lat, double lon, DateTime? ts})> parseTrackItems(
    dynamic items,
  ) {
    if (items is! List) return const [];
    final out = <({double lat, double lon, DateTime? ts})>[];
    for (final raw in items) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final latRaw = m['latitude'] ?? m['lat'];
      final lonRaw = m['longitude'] ?? m['lon'] ?? m['lng'];
      final lat = latRaw is num
          ? latRaw.toDouble()
          : double.tryParse('$latRaw');
      final lon = lonRaw is num
          ? lonRaw.toDouble()
          : double.tryParse('$lonRaw');
      if (lat == null || lon == null) continue;
      if (lat.abs() > 90 || lon.abs() > 180) continue;
      out.add((
        lat: lat,
        lon: lon,
        ts: DateTime.tryParse('${m['timestamp'] ?? ''}'),
      ));
    }
    return out;
  }

  /// Публичный VAPID-ключ (можно без JWT).
  Future<Map<String, dynamic>> webPushVapidPublicKey() async {
    return await get('/push/webpush/vapid-public-key', auth: false);
  }

  Future<Map<String, dynamic>> registerWebPushSubscription({
    required String endpoint,
    required String p256dh,
    required String auth,
    String? userAgent,
  }) async {
    return await post('/push/webpush-subscription', {
      'endpoint': endpoint,
      'keys': {'p256dh': p256dh, 'auth': auth},
      if (userAgent != null && userAgent.isNotEmpty) 'user_agent': userAgent,
    });
  }

  Future<Map<String, dynamic>> unregisterWebPushSubscription({
    required String endpoint,
    required String p256dh,
    required String auth,
  }) async {
    return await deleteWithBody('/push/webpush-subscription', {
      'endpoint': endpoint,
      'keys': {'p256dh': p256dh, 'auth': auth},
    });
  }

  Future<Map<String, dynamic>> smsGatewayStatus() async {
    return await get('/sms/gateway-status', auth: false);
  }

  Future<Map<String, dynamic>> sendSmsCommand({
    required int carId,
    required String text,
    String? phone,
  }) async {
    return await post('/sms/command', {
      'car_id': carId,
      'text': text,
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
    });
  }

  Future<Map<String, dynamic>> sendSmsBlast({
    required String text,
    required List<String> phones,
  }) async {
    return await post('/sms/blast', {
      'text': text,
      'phones': phones,
    });
  }

  /// Каталог серверных голосов Silero (`GET /ai/voices`).
  Future<Map<String, dynamic>> listSpeechVoices() async {
    return await get('/ai/voices');
  }

  /// Синтез Silero → сырые байты WAV (`POST /ai/speech`).
  /// При 503 (TTS выключен на сервере) возвращает `null`, не бросает.
  Future<({List<int> bytes, String mime})?> synthesizeSpeech({
    required String text,
    bool female = true,
    String? voice,
    Duration timeout = const Duration(seconds: 25),
    int authAttempt = 0,
  }) async {
    final plain = text.trim();
    if (plain.isEmpty) return null;
    final body = <String, dynamic>{
      'text': plain.length > 4000 ? plain.substring(0, 4000) : plain,
      'female': female,
      if (voice != null && voice.trim().isNotEmpty) 'voice': voice.trim(),
    };
    final headers = _headers(auth: true);
    headers['Accept'] = 'audio/wav, audio/*, application/octet-stream, */*';
    final res = await http
        .post(
          Uri.parse('$_api/ai/speech'),
          headers: headers,
          body: jsonEncode(body),
        )
        .timeout(timeout);

    if (res.statusCode == 401 || res.statusCode == 403) {
      if (authAttempt == 0 && await refreshAccessToken()) {
        return synthesizeSpeech(
          text: text,
          female: female,
          voice: voice,
          timeout: timeout,
          authAttempt: 1,
        );
      }
      // Как Android: один анонимный retry, если SPEECH_ALLOW_ANONYMOUS.
      if (authAttempt < 2) {
        final anonHeaders = <String, String>{
          'Content-Type': 'application/json',
          'Accept': 'audio/wav, audio/*, application/octet-stream, */*',
          'X-Product': 'carsoul',
        };
        final anon = await http
            .post(
              Uri.parse('$_api/ai/speech'),
              headers: anonHeaders,
              body: jsonEncode(body),
            )
            .timeout(timeout);
        if (anon.statusCode >= 200 &&
            anon.statusCode < 300 &&
            anon.bodyBytes.isNotEmpty) {
          final mime = anon.headers['content-type'] ?? 'audio/wav';
          return (bytes: anon.bodyBytes, mime: mime);
        }
      }
      return null;
    }

    if (res.statusCode == 503) return null;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String detail = 'Ошибка озвучки (${res.statusCode})';
      try {
        final raw = jsonDecode(utf8.decode(res.bodyBytes));
        if (raw is Map && raw['detail'] != null) {
          detail = raw['detail'].toString();
        }
      } catch (_) {}
      throw ApiException(detail, statusCode: res.statusCode);
    }
    if (res.bodyBytes.isEmpty) return null;
    final mime = res.headers['content-type'] ?? 'audio/wav';
    return (bytes: res.bodyBytes, mime: mime);
  }

  Future<String> chat(
    String message, {
    List<Map<String, dynamic>>? history,
    Map<String, dynamic>? carInfo,
  }) async {
    final body = <String, dynamic>{'message': message};
    if (history != null && history.isNotEmpty) {
      body['conversation_history'] = history;
    }
    if (carInfo != null) {
      body['car_info'] = carInfo;
      final data =
          await post('/ai/command', body, timeout: const Duration(seconds: 90));
      return data['response']?.toString() ?? 'Пустой ответ';
    }
    final data =
        await post('/ai/chat', body, timeout: const Duration(seconds: 90));
    return data['response']?.toString() ?? 'Пустой ответ';
  }

  Future<Map<String, dynamic>?> carLocation(int carId) async {
    try {
      final data = await get('/telemetry/$carId/location');
      return data;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> carSensors(int carId) async {
    try {
      return await get('/telemetry/$carId/sensors');
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> sendTelemetryCommand(
    int carId,
    String command,
  ) async {
    return await post('/telemetry/$carId/command', {'command': command});
  }

  /// Статус очереди команды (Android `getTelemetryCommandStatus`).
  Future<Map<String, dynamic>> getTelemetryCommandStatus(
    int carId,
    int commandId,
  ) async {
    return await get('/telemetry/$carId/commands/$commandId');
  }

  Future<List<String>> driveMenuCommands(int carId) async {
    try {
      final res = await get('/telemetry/$carId/menu-commands');
      final raw = res['commands'];
      if (raw is! List) return const [];
      return raw.map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> telemetryTrips(
    int carId, {
    int days = 45,
  }) async {
    try {
      final res = await get('/telemetry/$carId/trips?days=$days');
      final items = res['items'];
      if (items is! List) return const [];
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// POST /routing/route — тело как Android RouteRequest.
  ///
  /// `profile`: `car` | `foot` (пеший). Если backend не поддерживает `foot`,
  /// ответ может быть 4xx — UI переключает обратно на `car` (LIMIT).
  Future<Map<String, dynamic>> route({
    required double fromLat,
    required double fromLon,
    required double toLat,
    required double toLon,
    String profile = 'car',
    bool alternatives = true,
  }) async {
    return await post('/routing/route', {
      'profile': profile,
      'waypoints': [
        {'lat': fromLat, 'lon': fromLon},
        {'lat': toLat, 'lon': toLon},
      ],
      'alternatives': alternatives,
      'language': 'ru-RU',
    });
  }

  /// POST /geocoding/search
  Future<List<Map<String, dynamic>>> geocodeSearch(
    String query, {
    double? lat,
    double? lon,
  }) async {
    final body = <String, dynamic>{
      'query': query.trim(),
      if (lat != null && lon != null)
        'location': {'lat': lat, 'lon': lon},
    };
    final data = await post('/geocoding/search', body);
    final items = data['items'] ?? data['results'] ?? data['places'];
    if (items is List) {
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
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

  Future<Map<String, dynamic>> cancelSos({int? sosId}) async {
    if (sosId != null && sosId > 0) {
      return await post('/sos/$sosId/cancel', {});
    }
    return await post('/sos/cancel', {});
  }

  Future<List<Map<String, dynamic>>> communityMapPoints({
    double? lat,
    double? lon,
    double radiusKm = 25,
  }) async {
    try {
      final params = <String, String>{
        'radius_km': '$radiusKm',
        if (lat != null) 'lat': '$lat',
        if (lon != null) 'lon': '$lon',
      };
      final uri = Uri.parse('$_api/community-map/points').replace(
        queryParameters: params,
      );
      final res = await http
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 30));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException(
          'community-map ${res.statusCode}',
          statusCode: res.statusCode,
        );
      }
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      if (decoded is Map) {
        final items = decoded['items'] ?? decoded['points'];
        if (items is List) {
          return items
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  /// Квота активных меток пользователя — Android `getCommunityMapQuota`.
  Future<Map<String, dynamic>> communityMapQuota() async {
    return await get('/community-map/quota');
  }

  /// Создать общую метку — Android `createCommunityMapPoint`.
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
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
    });
  }

  /// Голос за метку — Android `voteCommunityMapPoint` (`yes` / `no`).
  Future<Map<String, dynamic>> voteCommunityMapPoint({
    required int pointId,
    required bool exists,
  }) async {
    return await post('/community-map/points/$pointId/vote', {
      'vote': exists ? 'yes' : 'no',
    });
  }

  /// Разбор координат из ответа телеметрии (как CarTelemetryCache).
  static (double?, double?) parseLatLon(Map<String, dynamic>? raw) {
    if (raw == null) return (null, null);
    Map<String, dynamic> m = raw;
    final nested = raw['location'];
    if (nested is Map) {
      m = Map<String, dynamic>.from(nested);
      final coords = nested['coordinates'];
      if (coords is Map) {
        m = {...m, ...Map<String, dynamic>.from(coords)};
      }
    }
    final data = raw['data'];
    if (data is Map) {
      m = {...m, ...Map<String, dynamic>.from(data)};
    }
    double? asD(dynamic v) {
      if (v is num) return v.toDouble();
      return double.tryParse('$v'.trim().replaceAll(',', '.'));
    }

    final lat = asD(
      m['latitude'] ?? m['Latitude'] ?? m['lat'] ?? m['Lat'],
    );
    final lon = asD(
      m['longitude'] ?? m['Longitude'] ?? m['lon'] ?? m['lng'] ?? m['Lon'],
    );
    if (lat == null || lon == null) return (null, null);
    if (lat.abs() > 90 || lon.abs() > 180) return (null, null);
    return (lat, lon);
  }

  Future<List<Map<String, dynamic>>> socialPosts({
    int page = 0,
    int pageSize = 40,
  }) async {
    final uri = Uri.parse('$_api/social/posts').replace(
      queryParameters: {'page': '$page', 'page_size': '$pageSize'},
    );
    final res = await http
        .get(uri, headers: _headers())
        .timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      if (_isAuthFailure(res.statusCode, null) && await refreshAccessToken()) {
        return socialPosts(page: page, pageSize: pageSize);
      }
      throw ApiException('Лента: ${res.statusCode}', statusCode: res.statusCode);
    }
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is List) {
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (decoded is Map && decoded['items'] is List) {
      return (decoded['items'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<void> createSocialPost({
    required String content,
    List<String> photos = const [],
    int? carId,
    Map<String, dynamic>? location,
  }) async {
    await post('/social/posts', {
      'content': content,
      'photos': photos,
      if (carId != null) 'car_id': carId,
      if (location != null) 'location': location,
    });
  }

  /// Stage 3.71 — like / unlike (Android likeSocialPost).
  Future<Map<String, dynamic>> likeSocialPost(int postId) =>
      post('/social/posts/$postId/like', {});

  Future<Map<String, dynamic>> unlikeSocialPost(int postId) =>
      delete('/social/posts/$postId/like');

  /// Stage 3.72 — comments (Android getSocialComments / createSocialComment).
  Future<List<Map<String, dynamic>>> socialPostComments(int postId) async {
    try {
      final uri = Uri.parse('$_api/social/posts/$postId/comments');
      final res = await http
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 30));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is List) {
          return decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        if (decoded is Map) {
          final data = Map<String, dynamic>.from(decoded);
          for (final key in ['items', 'comments', 'results']) {
            final items = data[key];
            if (items is List) {
              return items
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
            }
          }
        }
      }
    } catch (_) {}
    return [];
  }

  Future<List<Map<String, dynamic>>> listSocialComments(int postId) =>
      socialPostComments(postId);

  Future<Map<String, dynamic>> addSocialPostComment(
    int postId,
    String content,
  ) =>
      post('/social/posts/$postId/comments', {'content': content});

  Future<Map<String, dynamic>> addSocialComment(int postId, String content) =>
      addSocialPostComment(postId, content);

  Future<Map<String, dynamic>> createMarketplaceListing({
    required String title,
    required String description,
    required String priceLabel,
    required String kind,
    String category = 'part',
    List<String> photos = const [],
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

  Future<List<Map<String, dynamic>>> listings() async {
    try {
      final data = await get('/listings?page=0&page_size=40');
      final items = data['items'] ?? data['results'] ?? data['listings'];
      if (items is List) {
        return items
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    try {
      final uri = Uri.parse('$_api/listings');
      final res = await http
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 30));
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  /// Garage DM — как Android ApiService social messages.
  Future<void> socialHeartbeat() async {
    try {
      await post('/social/presence/heartbeat', {});
    } catch (_) {}
  }

  Future<int> socialMessagesUnread() async {
    try {
      final data = await get('/social/messages/unread-count');
      final n = data['unread'];
      if (n is int) return n;
      return int.tryParse('$n') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<List<Map<String, dynamic>>> socialConversations() async {
    final data = await get('/social/messages/conversations');
    final items = data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> socialMessageThread(int peerId) async {
    final data = await get('/social/messages/with/$peerId');
    final items = data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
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

  // --- Social friends (Android ApiService parity) ---
  Future<List<Map<String, dynamic>>> getSocialFriends() async {
    final data = await get('/social/friends');
    final items = (data['items'] as List?) ?? const [];
    return [
      for (final e in items)
        if (e is Map) Map<String, dynamic>.from(e),
    ];
  }

  Future<Map<String, dynamic>> getSocialFriendRequests() async {
    return await get('/social/friends/requests');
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

  Future<Map<String, dynamic>> removeSocialFriend(int friendUserId) async {
    return await delete('/social/friends/$friendUserId');
  }

  Future<List<Map<String, dynamic>>> searchSocialUsers(String q) async {
    final data = await get('/social/users/search?q=${Uri.encodeQueryComponent(q)}');
    final items = (data['items'] as List?) ?? const [];
    return [
      for (final e in items)
        if (e is Map) Map<String, dynamic>.from(e),
    ];
  }

  Future<Map<String, dynamic>> getSocialUserProfile(int userId) async {
    return await get('/social/users/$userId');
  }

  Future<Map<String, dynamic>> blockSocialUser(int userId) async {
    return await post('/social/users/$userId/block', {});
  }

  Future<Map<String, dynamic>> unblockSocialUser(int userId) async {
    return await delete('/social/users/$userId/block');
  }

  /// ZZap parts — как Android ApiService.
  Future<Map<String, dynamic>> getPartsMeta() async {
    return await get('/parts/meta');
  }

  Future<Map<String, dynamic>> resolvePartsRegion({
    String? city,
    double? lat,
    double? lon,
  }) async {
    final params = <String, String>{};
    if (city != null && city.trim().isNotEmpty) {
      params['city'] = city.trim();
    }
    if (lat != null) params['lat'] = '$lat';
    if (lon != null) params['lon'] = '$lon';
    final qs = params.entries
        .map(
          (e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
        )
        .join('&');
    final path = qs.isEmpty ? '/parts/region/resolve' : '/parts/region/resolve?$qs';
    return await get(path);
  }

  Future<Map<String, dynamic>> suggestParts({
    required String searchText,
    int rowCount = 10,
  }) async {
    final qs =
        'search_text=${Uri.encodeQueryComponent(searchText)}&row_count=$rowCount';
    return await get('/parts/suggest?$qs');
  }

  Future<Map<String, dynamic>> searchParts({
    required String partnumber,
    required String classMan,
    int codeRegion = 1,
    int rowCount = 30,
  }) async {
    final qs =
        'partnumber=${Uri.encodeQueryComponent(partnumber)}'
        '&class_man=${Uri.encodeQueryComponent(classMan)}'
        '&code_region=$codeRegion'
        '&row_count=$rowCount';
    return await get('/parts/search?$qs');
  }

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

  /// Polis.online — как Android ApiService (Stage 3.5.1).
  Future<Map<String, dynamic>> getPolisOnlineConfig() async {
    try {
      return await get('/partners/polis-online');
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, dynamic>?> getPolisCarInfo(String plate) async {
    try {
      final q = Uri.encodeQueryComponent(plate.trim());
      return await get('/partners/polis-online/car-info?plate=$q');
    } catch (_) {
      return null;
    }
  }

  /// Есть в ApiService Android; UI previous-osago не используем в 3.5.1.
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

  Future<Map<String, dynamic>> getPolisKbm(String plate) async {
    final q = Uri.encodeQueryComponent(plate.trim());
    return await get('/partners/polis-online/kbm?plate=$q');
  }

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

  Future<Map<String, dynamic>> postPolisOsagoDraft(
    Map<String, dynamic> formData,
  ) async {
    return await post(
      '/partners/polis-online/osago/draft',
      {'form_data': formData},
      timeout: const Duration(seconds: 90),
    );
  }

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

  Future<Map<String, dynamic>> getPolisOsagoCalculationStatus(
    String draftHash,
  ) async {
    final q = Uri.encodeQueryComponent(draftHash);
    return await get(
      '/partners/polis-online/osago/calculation-status?draft_hash=$q',
      timeout: const Duration(seconds: 60),
    );
  }

  Future<Map<String, dynamic>> getPolisOsagoPaymentLink(
    String draftHash,
  ) async {
    final q = Uri.encodeQueryComponent(draftHash);
    return await get('/partners/polis-online/osago/payment-link?draft_hash=$q');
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

  /// Заявка КАСКО: данные клиента → backend → mid-office / carsoul@ → ответ клиенту.
  /// Тело зеркалит Android `ApiService.sendKaskoRequest`.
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
}
