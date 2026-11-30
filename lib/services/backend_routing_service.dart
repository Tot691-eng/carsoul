import 'dart:async';

import 'api_service.dart';
import '../navigation/route_plan.dart';

/// Ошибка построения маршрута для UI (без traceback).
class RoutingException implements Exception {
  const RoutingException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Клиент Backend `POST /api/v1/routing/*` поверх существующего [ApiService].
/// JWT и X-Product уже в ApiService — здесь не дублируются.
class BackendRoutingService {
  BackendRoutingService(this._api);

  final ApiService _api;

  int _generation = 0;
  Future<RoutePlansResponse>? _inFlight;
  String? _inFlightKey;

  /// Отменяет ожидание результата предыдущих запросов (ответ игнорируется).
  void cancelPending() {
    _generation++;
    _inFlight = null;
    _inFlightKey = null;
  }

  Future<RoutePlansResponse> fetchRoute({
    required RouteLatLon origin,
    required RouteLatLon destination,
    List<RouteLatLon> via = const [],
    bool alternatives = true,
    String profile = 'car',
  }) async {
    if (!origin.isValid) {
      throw const RoutingException(
        'Нет актуальной позиции авто или телефона',
        code: 'NO_ORIGIN',
      );
    }
    if (!destination.isValid) {
      throw const RoutingException(
        'Некорректная точка назначения',
        code: 'BAD_DESTINATION',
      );
    }

    final waypoints = <RouteLatLon>[origin, ...via, destination];
    final key = _requestKey(waypoints, alternatives: alternatives, profile: profile);

    if (_inFlight != null && _inFlightKey == key) {
      return _inFlight!;
    }

    final gen = ++_generation;
    final future = _doPost(
      RouteRequest(
        waypoints: waypoints,
        alternatives: alternatives,
        profile: profile,
      ),
    );
    _inFlight = future;
    _inFlightKey = key;

    try {
      final result = await future;
      if (gen != _generation) {
        throw const RoutingException(
          'Запрос маршрута отменён',
          code: 'CANCELLED',
        );
      }
      return result;
    } finally {
      if (_inFlightKey == key) {
        _inFlight = null;
        _inFlightKey = null;
      }
    }
  }

  Future<RoutePlansResponse> _doPost(RouteRequest request) async {
    try {
      final json = await _api.post(
        '/routing/route',
        request.toJson(),
        timeout: const Duration(seconds: 45),
      );
      final parsed = RoutePlansResponse.fromJson(json);
      if (parsed.routes.isEmpty) {
        throw RoutingException(
          parsed.failure == null
              ? 'Маршрут недоступен'
              : 'Маршрут недоступен (${parsed.failure})',
          code: parsed.failure ?? 'NO_ROUTE',
        );
      }
      return parsed;
    } on RoutingException {
      rethrow;
    } on OfflineSessionException {
      throw const RoutingException(
        'Офлайн-сессия: войдите, чтобы построить маршрут',
        code: 'OFFLINE_SESSION',
      );
    } on ApiUnauthorizedException catch (e) {
      throw RoutingException(
        e.message.isEmpty ? 'Сессия истекла. Войдите снова.' : e.message,
        code: 'UNAUTHORIZED',
      );
    } on TimeoutException {
      throw const RoutingException(
        'Сервер долго не отвечает. Попробуйте ещё раз.',
        code: 'TIMEOUT',
      );
    } catch (e) {
      throw RoutingException(_friendly(e), code: _guessCode(e));
    }
  }

  static String _requestKey(
    List<RouteLatLon> waypoints, {
    required bool alternatives,
    required String profile,
  }) {
    final buf = StringBuffer('$profile|$alternatives');
    for (final w in waypoints) {
      buf.write('|${w.lat.toStringAsFixed(5)},${w.lon.toStringAsFixed(5)}');
    }
    return buf.toString();
  }

  static String _friendly(Object e) {
    final s = e.toString();
    final lower = s.toLowerCase();
    if (lower.contains('socket') ||
        lower.contains('подключен') ||
        lower.contains('network') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection')) {
      return 'Нет связи с сервером. Маршрут не построен.';
    }
    if (lower.contains('timeout') || lower.contains('ожидания')) {
      return 'Сервер долго не отвечает. Попробуйте ещё раз.';
    }
    if (lower.contains('429') ||
        lower.contains('rate') ||
        lower.contains('rpm') ||
        lower.contains('лимит') ||
        lower.contains('local_rpm')) {
      return 'Слишком много запросов маршрута. Подождите около минуты.';
    }
    if (lower.contains('503') || lower.contains('not_configured') ||
        lower.contains('disabled')) {
      return 'Маршрутизация временно недоступна.';
    }
    if (lower.contains('502') || lower.contains('504')) {
      return 'Сервис маршрутов временно недоступен.';
    }
    if (lower.contains('404') || lower.contains('no_route')) {
      return 'Маршрут между точками не найден.';
    }
    if (lower.contains('400')) {
      return 'Некорректный запрос маршрута.';
    }
    // Убираем префиксы Exception:
    final cleaned = s.replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
    if (cleaned.isEmpty) return 'Не удалось построить маршрут.';
    if (cleaned.length > 180) return '${cleaned.substring(0, 177)}…';
    return cleaned;
  }

  static String? _guessCode(Object e) {
    final s = e.toString().toLowerCase();
    if (s.contains('429')) return 'RATE_LIMIT';
    if (s.contains('503')) return 'UNAVAILABLE';
    if (s.contains('502') || s.contains('504')) return 'UPSTREAM';
    if (s.contains('404')) return 'NO_ROUTE';
    if (s.contains('400')) return 'BAD_REQUEST';
    if (s.contains('socket') || s.contains('network')) return 'NETWORK';
    return null;
  }
}
