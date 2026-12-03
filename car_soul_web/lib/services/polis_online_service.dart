import 'package:url_launcher/url_launcher.dart';

import '../api_client.dart';
import '../models/polis_kbm_result.dart';
import '../models/polis_online_config.dart';
import '../models/polis_osago_offer.dart';
import '../utils/polis_plate.dart';

String _userMessage(Object e, {bool brief = false}) {
  final s = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
  return brief && s.length > 180 ? '${s.substring(0, 177)}…' : s;
}

String _formatPolisGatewayError(String raw) {
  return raw.contains('502') || raw.toLowerCase().contains('gateway')
      ? 'Polis временно недоступен (шлюз). Подождите и повторите.'
      : raw;
}

/// Интеграция Polis.online через прокси Car Soul backend.
class PolisOnlineService {
  PolisOnlineService._();

  static PolisOnlineConfig _config = PolisOnlineConfig.fallback;
  static ApiClient? _api;

  static PolisOnlineConfig get config => _config;

  static void bindApi(ApiClient api) {
    _api = api;
  }

  static void applyRemoteConfig(Map<String, dynamic>? json) {
    _config = PolisOnlineConfig.fromJson(json);
  }

  static Future<void> refreshFromServer(ApiClient api) async {
    bindApi(api);
    final json = await api.getPolisOnlineConfig();
    applyRemoteConfig(json);
  }

  static Future<bool> openUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    if (!await canLaunchUrl(uri)) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<bool> openDocumentation() => openUrl(_config.documentationUrl);

  static Future<bool> openRegistration() => openUrl(_config.registrationUrl);

  /// Данные авто по госномеру (Polis GET /car/info через backend).
  static Future<Map<String, dynamic>?> fetchCarInfo(String plate) async {
    final api = _api;
    if (api == null) return null;
    return api.getPolisCarInfo(plate);
  }

  /// Прошлый полис ОСАГО по госномеру.
  static Future<List<dynamic>> fetchPreviousOsago(String plate) async {
    final api = _api;
    if (api == null) return const [];
    return api.getPolisPreviousOsago(plate);
  }

  /// КБМ по госномеру (Polis /policyInfo).
  static Future<PolisKbmResult> fetchKbm(String plate) async {
    final api = _api;
    if (api == null) {
      return const PolisKbmResult(
        plate: '',
        kbm: null,
        kbmClass: null,
        found: false,
        message: 'Нет подключения к серверу',
      );
    }
    try {
      final json = await api.getPolisKbm(plate);
      return PolisKbmResult.fromJson(json);
    } catch (e) {
      return PolisKbmResult(
        plate: PolisPlate.normalize(plate),
        kbm: null,
        kbmClass: null,
        found: false,
        message: _userMessage(e, brief: false),
      );
    }
  }

  static String plateForCar(Map<String, dynamic> car) {
    final plate = (car['license_plate'] ?? car['plate'] ?? '').toString().trim();
    return PolisPlate.normalize(plate);
  }

  static String calcStatusFrom(Map<String, dynamic> status) =>
      (status['calcStatus'] ?? status['calc_status'] ?? '').toString();

  static String resultStatusFrom(Map<String, dynamic> status) =>
      (status['resultStatus'] ?? status['result_status'] ?? '').toString();

  static String? statusErrorMessage(Map<String, dynamic>? status) {
    if (status == null) return null;
    for (final key in ['error', 'message', 'errorMessage']) {
      final v = (status[key] ?? '').toString().trim();
      if (v.isNotEmpty && v.toLowerCase() != 'null') return v;
    }
    return null;
  }

  static bool jobWasNotStarted(String? error) {
    return (error ?? '').toLowerCase().contains('не был запущен');
  }

  static String notStartedNotice(String draftHash) =>
      'Polis принял черновик, но очередь расчёта не стартовала. '
      'Нажмите «Запустить расчёт заново» — новый черновик создавать не нужно.\n'
      'Код расчёта: $draftHash';

  static dynamic _resultPayload(Map<String, dynamic> statusJson) {
    dynamic pick(Map raw) {
      for (final key in ['result', 'results', 'offers', 'calculations', 'companies']) {
        final v = raw[key];
        if (v != null) return v;
      }
      return null;
    }

    final direct = pick(statusJson);
    if (direct != null) return direct;
    final data = statusJson['data'];
    if (data is Map) return pick(Map<String, dynamic>.from(data));
    return null;
  }

  static List<PolisOsagoOffer> parseOffers(Map<String, dynamic>? statusJson) {
    if (statusJson == null) return const [];
    final raw = _resultPayload(statusJson);
    final offers = <PolisOsagoOffer>[];

    void addFromMap(Map<String, dynamic> json, {String? fallbackCode}) {
      var offer = PolisOsagoOffer.fromJson(json, fallbackCode: fallbackCode);
      var code = offer.insuranceCode.trim();
      if (code.isEmpty) {
        code = (fallbackCode ?? '').trim();
      }
      if (!PolisOsagoOffer.isValidInsuranceCode(code)) return;

      final mapped = PolisOsagoOffer.displayNameForCode(code);
      final apiName = offer.name.trim();
      final useApiName = apiName.isNotEmpty &&
          apiName.toLowerCase() != code.toLowerCase() &&
          !PolisOsagoOffer.metaKeys.contains(apiName.toLowerCase()) &&
          !RegExp(r'^[a-z][a-z0-9_-]+$').hasMatch(apiName);
      offer = PolisOsagoOffer(
        insuranceCode: code,
        name: useApiName ? apiName : mapped,
        price: offer.price,
        isSuccess: offer.isSuccess,
        errorMessage: offer.errorMessage,
        raw: offer.raw,
      );

      final idx = offers.indexWhere((o) => o.insuranceCode == offer.insuranceCode);
      if (idx < 0) {
        offers.add(offer);
        return;
      }
      final prev = offers[idx];
      final prevPrice = prev.price ?? double.infinity;
      final nextPrice = offer.price ?? double.infinity;
      if (offer.isSuccess && (!prev.isSuccess || nextPrice < prevPrice)) {
        offers[idx] = offer;
      } else if (!prev.isSuccess && (offer.errorMessage?.isNotEmpty ?? false)) {
        offers[idx] = offer;
      }
    }

    bool looksLikeOfferMap(Map<String, dynamic> m) {
      for (final key in [
        'polis_online_code',
        'polisOnlineCode',
        'insurance',
        'insuranceCode',
        'companyCode',
      ]) {
        final v = (m[key] ?? '').toString().trim();
        if (PolisOsagoOffer.isValidInsuranceCode(v)) return true;
      }
      final price = m['price'] ?? m['premium'] ?? m['totalPrice'];
      if (price is num && price > 0) {
        final codeHint = (m['code'] ?? '').toString().trim();
        if (PolisOsagoOffer.isValidInsuranceCode(codeHint)) return true;
      }
      return false;
    }

    const skipNestedKeys = {
      'coefficients',
      'crossProductBlock',
      'crossproductblock',
      'commission',
      'upSale',
      'upSales',
      'upsale',
      'upsales',
      'option',
      'options',
      'form_data',
      'formData',
      'ownerAddressData',
      'insuredAddressData',
    };

    void walk(dynamic node, {String? fallbackCode}) {
      if (node is List) {
        for (final item in node) {
          walk(item, fallbackCode: fallbackCode);
        }
        return;
      }
      if (node is! Map) return;
      final map = Map<String, dynamic>.from(node);
      if (looksLikeOfferMap(map)) {
        addFromMap(map, fallbackCode: fallbackCode);
        // Не спускаемся во вложенности уже распознанного оффера —
        // иначе `coefficients` / `crossProductBlock` становятся «страховыми».
        return;
      }
      for (final entry in map.entries) {
        final key = entry.key.toString();
        if (skipNestedKeys.contains(key)) continue;
        final value = entry.value;
        if (value is! Map && value is! List) continue;
        final keyIsContainer = key == 'result' ||
            key == 'data' ||
            key == 'offers' ||
            key == 'results' ||
            key == 'companies';
        final nextFallback = fallbackCode ??
            (keyIsContainer
                ? null
                : (PolisOsagoOffer.isValidInsuranceCode(key) ? key : null));
        walk(value, fallbackCode: nextFallback);
      }
    }

    walk(raw);

    offers.removeWhere(
      (o) =>
          !PolisOsagoOffer.isValidInsuranceCode(o.insuranceCode) ||
          PolisOsagoOffer.metaKeys.contains(o.insuranceCode.toLowerCase()) ||
          (o.price != null &&
              o.price! > 0 &&
              o.price! < PolisOsagoOffer.minOsagoPremiumRub &&
              o.isSuccess),
    );

    offers.sort((a, b) {
      final ap = a.price ?? double.infinity;
      final bp = b.price ?? double.infinity;
      return ap.compareTo(bp);
    });
    return offers;
  }

  static List<PolisOsagoOffer> selectableOffers(List<PolisOsagoOffer> offers) =>
      offers.where((o) => o.isSelectable).toList(growable: false);

  static bool _betterOffers(List<PolisOsagoOffer> a, List<PolisOsagoOffer> b) {
    final ap = selectableOffers(a);
    final bp = selectableOffers(b);
    if (ap.length != bp.length) return ap.length > bp.length;
    if (ap.isEmpty) return a.length > b.length;
    final aMin = ap.first.price ?? double.infinity;
    final bMin = bp.first.price ?? double.infinity;
    return aMin < bMin;
  }

  static bool _isRateLimitError(Object error) {
    final s = error.toString().toLowerCase();
    return s.contains('too many requests') ||
        s.contains('лимит api') ||
        s.contains('ограничил частоту') ||
        s.contains('ограничил запросы') ||
        s.contains('http 429') ||
        RegExp(r'\b429\b').hasMatch(s);
  }

  static bool _statusLooksRateLimited(Map<String, dynamic> status) {
    for (final key in ['error', 'message', 'errorMessage', 'polis_error']) {
      final v = (status[key] ?? '').toString().toLowerCase();
      if (v.contains('too many requests')) return true;
      if (v.contains('лимит') &&
          (v.contains('запрос') || v.contains('api') || v.contains('частот'))) {
        return true;
      }
    }
    return false;
  }

  static const String rateLimitNotice =
      'Polis ограничил частоту запросов (лимит API). '
      'Подождите 30–60 минут. Не запускайте КБМ и расчёт ОСАГО подряд — '
      'каждый запрос расходует лимит.';

  static bool _isTransientPolisError(Object error) {
    if (_isRateLimitError(error)) return false;
    final s = error.toString().toLowerCase();
    return s.contains('502') ||
        s.contains('503') ||
        s.contains('504') ||
        s.contains('bad gateway') ||
        s.contains('gateway timeout');
  }

  static Future<void> restartOsagoPrecalculation(String draftHash) async {
    final api = _api;
    if (api == null) throw Exception('Нет подключения к серверу');
    await api.postPolisOsagoCalculation(draftHash: draftHash);
  }

  /// Опрос GET /calculation-status (можно вызывать с экрана предложений).
  ///
  /// Polis рекомендует опрос ~раз в 6 с в течение 60–90 с.
  /// Больше попыток почти не помогает, но быстро сжигает лимит API.
  static Future<
      ({
        List<PolisOsagoOffer> offers,
        String calcStatus,
        String? notice,
        bool stillPending,
      })> pollOsagoCalculationStatus(
    String draftHash, {
    int maxAttempts = 15,
    void Function(String message)? onProgress,
    bool allowJobRestart = true,
  }) async {
    final api = _api;
    if (api == null) {
      throw Exception('Нет подключения к серверу');
    }

    const pollInterval = Duration(seconds: 6);
    const staleSamePolls = 3;

    var sameResultPolls = 0;
    List<PolisOsagoOffer> lastOffers = const [];
    List<PolisOsagoOffer> bestOffers = const [];
    Map<String, dynamic>? lastStatus;

    var transientErrors = 0;
    var calcRestartTried = 0;

    for (var i = 0; i < maxAttempts; i++) {
      if (i > 0) await Future<void>.delayed(pollInterval);

      Map<String, dynamic> status;
      try {
        status = await api.getPolisOsagoCalculationStatus(draftHash);
      } catch (e) {
        if (_isRateLimitError(e)) {
          final show = selectableOffers(bestOffers);
          return (
            offers: show.isNotEmpty ? show : bestOffers,
            calcStatus: 'rate_limited',
            notice: rateLimitNotice,
            stillPending: false,
          );
        }
        if (_isTransientPolisError(e)) {
          transientErrors++;
          onProgress?.call(
            'Шаг ${i + 1} из $maxAttempts: Polis временно недоступен, ждём…',
          );
          if (i + 1 < maxAttempts) {
            await Future<void>.delayed(const Duration(seconds: 12));
            continue;
          }
        }
        if (selectableOffers(bestOffers).isNotEmpty) {
          return (
            offers: selectableOffers(bestOffers),
            calcStatus: 'complete',
            notice: 'Связь с сервером прервалась — показаны собранные предложения.',
            stillPending: false,
          );
        }
        if (bestOffers.isNotEmpty) {
          return (
            offers: bestOffers,
            calcStatus: calcStatusFrom(lastStatus ?? const {}),
            notice: 'Связь прервалась — показаны ответы страховых без цены.',
            stillPending: false,
          );
        }
        if (transientErrors > 0) {
          return (
            offers: const <PolisOsagoOffer>[],
            calcStatus: 'pending',
            notice: _formatPolisGatewayError(e.toString()),
            stillPending: true,
          );
        }
        rethrow;
      }

      lastStatus = status;
      final statusErr = statusErrorMessage(status);
      // Polis часто отвечает «job started», но GET status ещё «не был запущен».
      // Повторяем POST /calculation на 1, 2, 5, 8-й опросах (как в smoke).
      final shouldRestartJob = allowJobRestart &&
          jobWasNotStarted(statusErr) &&
          bestOffers.isEmpty &&
          lastOffers.isEmpty &&
          calcRestartTried < 4 &&
          (i == 0 || i == 1 || i == 4 || i == 7);
      if (shouldRestartJob) {
        calcRestartTried++;
        onProgress?.call(
          'Шаг ${i + 1} из $maxAttempts: очередь Polis пустая, запускаем расчёт ещё раз…',
        );
        try {
          await restartOsagoPrecalculation(draftHash);
        } catch (e) {
          onProgress?.call(
            'Шаг ${i + 1} из $maxAttempts: повторный запуск не принят (${_userMessage(e, brief: true)})',
          );
        }
        continue;
      }

      if (_statusLooksRateLimited(status)) {
        final show = selectableOffers(bestOffers);
        return (
          offers: show.isNotEmpty ? show : (bestOffers.isNotEmpty ? bestOffers : parseOffers(status)),
          calcStatus: 'rate_limited',
          notice: rateLimitNotice,
          stillPending: false,
        );
      }

      final calcStatus = calcStatusFrom(status);
      final resultStatus = resultStatusFrom(status);
      final offers = parseOffers(status);
      final priced = selectableOffers(offers);
      lastOffers = offers;
      if (_betterOffers(offers, bestOffers)) bestOffers = offers;

      if (resultStatus == 'same') {
        sameResultPolls++;
      } else {
        sameResultPolls = 0;
      }

      final bestPriced = selectableOffers(bestOffers);
      final step = i + 1;
      if (bestPriced.isNotEmpty) {
        onProgress?.call(
          'Шаг $step из $maxAttempts · с ценой: ${bestPriced.length}'
          '${offers.length > bestPriced.length ? ' (ответов СК: ${offers.length})' : ''}',
        );
      } else if (offers.isNotEmpty) {
        onProgress?.call(
          'Шаг $step из $maxAttempts · ответов СК: ${offers.length}, цен пока нет',
        );
      } else {
        onProgress?.call('Шаг $step из $maxAttempts · ждём ответы страховых…');
      }

      if (calcStatus == 'complete') {
        if (priced.isNotEmpty || bestPriced.isNotEmpty) {
          final show = priced.isNotEmpty ? priced : bestPriced;
          return (
            offers: show,
            calcStatus: calcStatus,
            notice: null,
            stillPending: false,
          );
        }
        // Polis иногда ставит complete после первого отказа (21vek),
        // остальные СК ещё могут доехать — не обрываем опрос без цен.
        if (i + 1 < maxAttempts) {
          continue;
        }
        return (
          offers: offers.isNotEmpty ? offers : bestOffers,
          calcStatus: calcStatus,
          notice: (offers.isNotEmpty || bestOffers.isNotEmpty)
              ? 'Страховые ответили без цены — нажмите на вариант, чтобы увидеть причину.'
              : null,
          stillPending: false,
        );
      }

      if (sameResultPolls >= staleSamePolls && bestPriced.isNotEmpty) {
        return (
          offers: bestPriced,
          calcStatus: calcStatus,
          notice: 'Не все страховые успели ответить — показаны доступные предложения.',
          stillPending: false,
        );
      }

      // Без цены не выходим по «same»: 21century часто отвечает первой отказом,
      // остальные СК доезжают позже. Ждём calcStatus=complete или лимит опросов.
    }

    final fallback = selectableOffers(bestOffers);
    if (fallback.isNotEmpty) {
      return (
        offers: fallback,
        calcStatus: calcStatusFrom(lastStatus ?? const {}),
        notice: 'Показаны предложения, которые успели прийти.',
        stillPending: false,
      );
    }

    if (lastOffers.isNotEmpty || bestOffers.isNotEmpty) {
      final show = lastOffers.isNotEmpty ? lastOffers : bestOffers;
      return (
        offers: show,
        calcStatus: calcStatusFrom(lastStatus ?? const {}),
        notice: 'Страховые ответили без цены — показан список ответов.',
        stillPending: false,
      );
    }

    final calcStatus = calcStatusFrom(lastStatus ?? const {});
    final err = statusErrorMessage(lastStatus);
    if (jobWasNotStarted(err)) {
      return (
        offers: const <PolisOsagoOffer>[],
        calcStatus: calcStatus.isEmpty ? 'pending' : calcStatus,
        notice: notStartedNotice(draftHash),
        stillPending: true,
      );
    }
    if (calcStatus == 'pending' || calcStatus.isEmpty) {
      return (
        offers: const <PolisOsagoOffer>[],
        calcStatus: calcStatus.isEmpty ? 'pending' : calcStatus,
        notice: err ??
            'Polis не вернул предложения за время опроса. '
                'Частая причина — лимит API: подождите 30–60 мин, '
                'затем один раз нажмите «Обновить». Не запускайте КБМ параллельно.',
        stillPending: true,
      );
    }

    return (
      offers: const <PolisOsagoOffer>[],
      calcStatus: calcStatus,
      notice: err ?? 'Страховые не вернули предложений. Проверьте VIN, год и мощность.',
      stillPending: false,
    );
  }

  /// Создать черновик ОСАГО → предрасчёт → дождаться предложений.
  ///
  /// [onDraftReady] — сразу после получения `draft_hash`, до долгого poll,
  /// чтобы Web мог сохранить `osago_bg_job_v1` и восстановить опрос после
  /// перезапуска вкладки (без имитации Service Worker).
  static Future<({String draftHash, List<PolisOsagoOffer> offers, String? notice})>
      runOsagoPrecalculation(
    Map<String, dynamic> formData, {
    void Function(String message)? onProgress,
    void Function(String draftHash)? onDraftReady,
  }) async {
    final api = _api;
    if (api == null) {
      throw Exception('Нет подключения к серверу');
    }

    onProgress?.call('Создаём черновик…');
    Map<String, dynamic> draftRes = {};
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        draftRes = await api.postPolisOsagoDraft(formData);
        break;
      } catch (e) {
        if (attempt >= 2 || !_isTransientPolisError(e)) rethrow;
        onProgress?.call('Polis недоступен, повтор ${attempt + 2}/3…');
        await Future<void>.delayed(Duration(seconds: 15 * (attempt + 1)));
      }
    }
    final draftHash = (draftRes['draft_hash'] ??
            draftRes['draft']?['hash'] ??
            draftRes['draft']?['draftHash'] ??
            '')
        .toString();
    if (draftHash.length < 8) {
      throw Exception('Не удалось начать расчёт. Попробуйте позже.');
    }
    onDraftReady?.call(draftHash);

    final resolved = draftRes['resolved'];
    if (resolved is Map) {
      final mark = '${resolved['markName'] ?? ''} ${resolved['modelName'] ?? ''}'.trim();
      final ids =
          'markId=${resolved['markId'] ?? '—'} modelId=${resolved['modelId'] ?? '—'}';
      onProgress?.call(
        mark.isNotEmpty
            ? 'Черновик: $mark · $ids'
            : 'Черновик создан · $ids',
      );
    } else {
      onProgress?.call('Запускаем расчёт по страховым…');
    }
    // Черновик должен успеть записаться в очереди Polis, иначе status = «не был запущен».
    await Future<void>.delayed(const Duration(seconds: 2));
    await api.postPolisOsagoCalculation(draftHash: draftHash);

    // Первая пауза — Polis рекомендует опрос раз в 6 с после старта job.
    await Future<void>.delayed(const Duration(seconds: 6));

    final polled = await pollOsagoCalculationStatus(
      draftHash,
      maxAttempts: 15,
      onProgress: onProgress,
    );

    if (polled.offers.isEmpty && polled.stillPending) {
      return (
        draftHash: draftHash,
        offers: polled.offers,
        notice: '${polled.notice ?? ''}\nКод расчёта: $draftHash'.trim(),
      );
    }

    if (polled.offers.isEmpty) {
      throw Exception(
        '${polled.notice ?? 'Страховые не вернули предложений. Проверьте данные формы.'}\n'
        'Код расчёта (для поддержки Polis): $draftHash',
      );
    }

    final nearDayNotice = polled.notice;
    return (
      draftHash: draftHash,
      offers: polled.offers,
      notice: nearDayNotice,
    );
  }

  static Future<Map<String, dynamic>> finalizeOsagoOffer({
    required String draftHash,
    required String insuranceCode,
  }) async {
    final api = _api;
    if (api == null) throw Exception('Нет подключения к серверу');
    return api.postPolisOsagoCalculation(
      draftHash: draftHash,
      insurance: insuranceCode,
    );
  }

  static bool _isGatewayError(Object e) {
    final s = '$e'.toLowerCase();
    return s.contains('502') ||
        s.contains('503') ||
        s.contains('504') ||
        s.contains('bad gateway') ||
        s.contains('gateway timeout') ||
        s.contains('временно недоступ');
  }

  static bool statusContainsInsurer(
    Map<String, dynamic> st,
    String insuranceCode,
  ) {
    final code = insuranceCode.trim().toLowerCase();
    if (code.isEmpty) return false;
    final result = st['result'];
    if (result is! List || result.isEmpty) return false;
    for (final row in result) {
      if (row is! Map) continue;
      final m = Map<String, dynamic>.from(row);
      final nested = m['result'] is Map
          ? Map<String, dynamic>.from(m['result'] as Map)
          : const <String, dynamic>{};
      final ins = (m['insurance'] ??
              m['polis_online_code'] ??
              m['code'] ??
              nested['insurance'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (ins == code) {
        final ok = m['isSuccess'] ?? nested['isSuccess'];
        final price = m['price'] ?? nested['price'] ?? m['premium'];
        if (ok == true || price != null) return true;
      }
    }
    return false;
  }

  /// Ждём, пока выбранная СК появится в calculation-status (до finalize — иначе 502).
  static Future<void> waitUntilInsurerReady({
    required String draftHash,
    required String insuranceCode,
    Duration timeout = const Duration(seconds: 50),
  }) async {
    final api = _api;
    if (api == null) return;
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      try {
        final st = await api.getPolisOsagoCalculationStatus(draftHash);
        if (statusContainsInsurer(st, insuranceCode)) return;
        final status = (st['calcStatus'] ??
                st['calc_status'] ??
                st['resultStatus'] ??
                st['result_status'] ??
                st['status'] ??
                '')
            .toString()
            .toLowerCase();
        if (status.contains('error') || status.contains('fail')) return;
      } catch (_) {}
    }
  }

  static Future<Map<String, dynamic>> finalizeOsagoOfferWithRetry({
    required String draftHash,
    required String insuranceCode,
  }) async {
    Object? last;
    for (var i = 0; i < 4; i++) {
      try {
        return await finalizeOsagoOffer(
          draftHash: draftHash,
          insuranceCode: insuranceCode,
        );
      } catch (e) {
        last = e;
        if (!_isGatewayError(e) || i >= 3) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 1600 * (i + 1)));
      }
    }
    throw last ?? Exception('Не удалось завершить расчёт ОСАГО');
  }

  /// Новый черновик из той же формы (нужен при смене СК после открытия оплаты).
  static Future<String> recreateOsagoDraft(Map<String, dynamic> formData) async {
    final api = _api;
    if (api == null) throw Exception('Нет подключения к серверу');
    final draftRes = await api.postPolisOsagoDraft(formData);
    final draftHash = (draftRes['draft_hash'] ??
            draftRes['hash'] ??
            draftRes['draft']?['draftHash'] ??
            draftRes['draft']?['hash'] ??
            '')
        .toString();
    if (draftHash.length < 8) {
      throw Exception('Не удалось создать новый черновик ОСАГО для оплаты');
    }
    return draftHash;
  }

  /// Create → короткий precalc с лёгким poll статуса (без фиксированных 5с).
  /// Нужен при смене СК после get-payment-link (draft уже «привязан»).
  static Future<String> prepareDraftForPayment(
    Map<String, dynamic> formData,
  ) async {
    final api = _api;
    if (api == null) throw Exception('Нет подключения к серверу');
    final draftHash = await recreateOsagoDraft(formData);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await api.postPolisOsagoCalculation(draftHash: draftHash);
    // Ждём готовность job — иначе повторный get-payment-link даёт 502.
    final deadline = DateTime.now().add(const Duration(seconds: 60));
    var ready = false;
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      try {
        final st = await api.getPolisOsagoCalculationStatus(draftHash);
        final status = (st['calcStatus'] ??
                st['calc_status'] ??
                st['resultStatus'] ??
                st['result_status'] ??
                st['status'] ??
                '')
            .toString()
            .toLowerCase();
        if (status.contains('complete') ||
            status.contains('done') ||
            status.contains('success') ||
            status.contains('finish')) {
          ready = true;
          break;
        }
        if (status.contains('error') || status.contains('fail')) {
          break;
        }
        final result = st['result'];
        if (result is List && result.isNotEmpty) {
          ready = true;
          break;
        }
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
    }
    if (!ready) {
      // Даём Polis ещё чуть времени перед finalize/payment-link.
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    return draftHash;
  }

  static Future<String?> fetchPaymentLink(String draftHash) async {
    final api = _api;
    if (api == null) return null;
    // После finalize Polis часто ещё не готов — 502 на get-payment-link.
    for (var attempt = 0; attempt < 5; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 1500 * attempt));
      }
      try {
        final res = await api.getPolisOsagoPaymentLink(draftHash);
        final link =
            (res['paymentLink'] ?? res['payment_link'] ?? '').toString();
        if (link.isNotEmpty) return link;
      } catch (e) {
        final s = e.toString().toLowerCase();
        final transient = s.contains('502') ||
            s.contains('503') ||
            s.contains('504') ||
            s.contains('bad gateway') ||
            s.contains('gateway timeout') ||
            s.contains('временно недоступ');
        if (!transient || attempt >= 4) rethrow;
      }
    }
    return null;
  }

  /// Ждём, пока финальный расчёт по выбранной СК готов (иначе payment-link → 502).
  static Future<void> waitAfterFinalize({
    required String draftHash,
    required String insuranceCode,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final api = _api;
    if (api == null) return;
    final code = insuranceCode.trim().toLowerCase();
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      try {
        final st = await api.getPolisOsagoCalculationStatus(draftHash);
        final status = (st['calcStatus'] ??
                st['calc_status'] ??
                st['resultStatus'] ??
                st['result_status'] ??
                st['status'] ??
                '')
            .toString()
            .toLowerCase();
        if (status.contains('error') || status.contains('fail')) return;
        final result = st['result'];
        if (result is List && result.isNotEmpty) {
          if (code.isEmpty) return;
          for (final row in result) {
            if (row is! Map) continue;
            final m = Map<String, dynamic>.from(row);
            final nested =
                m['result'] is Map ? Map<String, dynamic>.from(m['result'] as Map) : const <String, dynamic>{};
            final ins = (m['insurance'] ??
                    m['polis_online_code'] ??
                    m['code'] ??
                    nested['insurance'] ??
                    '')
                .toString()
                .trim()
                .toLowerCase();
            if (ins == code) {
              final ok = m['isSuccess'] ?? nested['isSuccess'];
              final price = m['price'] ?? nested['price'] ?? m['premium'];
              if (ok == true || price != null) return;
            }
          }
        }
        if (status.contains('complete') ||
            status.contains('done') ||
            status.contains('success') ||
            status.contains('finish')) {
          // complete без нужной СК — всё равно пробуем ссылку
          return;
        }
      } catch (_) {}
    }
  }
}

