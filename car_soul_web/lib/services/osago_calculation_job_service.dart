import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';
import '../models/polis_osago_offer.dart';
import 'polis_online_service.dart';

enum OsagoJobPhase { idle, running, done, error }

/// Фоновый расчёт ОСАГО — паритет Android (prefs `osago_bg_job_v1`).
///
/// В браузере нет настоящего background worker: состояние пишется в prefs,
/// а после перезапуска вкладки [restore] либо продолжает poll по `draftHash`,
/// либо честно помечает прерывание, если hash ещё не успели сохранить.
class OsagoCalculationJobService extends ChangeNotifier {
  OsagoCalculationJobService._();
  static final OsagoCalculationJobService instance =
      OsagoCalculationJobService._();

  static const _prefsKey = 'osago_bg_job_v1';
  static const Duration offersTtl = Duration(hours: 2);

  OsagoJobPhase phase = OsagoJobPhase.idle;
  String progress = '';
  String? error;
  String? draftHash;
  List<PolisOsagoOffer> offers = const [];
  String? notice;
  int? carId;
  String? carLabel;
  DateTime? completedAt;
  Map<String, dynamic>? formData;

  /// Не запускать второй poll при повторном [restore] (login / F5).
  bool _pollInFlight = false;

  bool get isRunning => phase == OsagoJobPhase.running;

  bool get hasReusableOffers {
    if (phase != OsagoJobPhase.done) return false;
    final hash = (draftHash ?? '').trim();
    if (hash.length < 8) return false;
    if (offers.isEmpty) return false;
    final at = completedAt;
    if (at == null) return true;
    return DateTime.now().difference(at) <= offersTtl;
  }

  bool hasReusableOffersForCar(int id) =>
      hasReusableOffers && carId == id;

  String get offersFreshnessLabel {
    final at = completedAt;
    if (at == null) return 'Есть сохранённый расчёт';
    final left = offersTtl - DateTime.now().difference(at);
    if (left.isNegative) return 'Расчёт устарел';
    final mins = left.inMinutes;
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m == 0 ? 'Актуален ещё ~$h ч' : 'Актуален ещё ~$h ч $m мин';
    }
    return 'Актуален ещё ~$mins мин';
  }

  /// Восстановление после перезапуска браузера / вкладки.
  ///
  /// [api] обязателен для продолжения poll (`running` + `draftHash`).
  Future<void> restore({ApiClient? api}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      draftHash = (m['draftHash'] ?? '').toString();
      carId = int.tryParse('${m['carId'] ?? ''}');
      carLabel = (m['carLabel'] ?? '').toString();
      notice = (m['notice'] ?? '').toString();
      error = (m['error'] ?? '').toString();
      if ((error ?? '').isEmpty) error = null;
      final completedRaw = (m['completedAt'] ?? '').toString();
      completedAt = DateTime.tryParse(completedRaw);
      final fd = m['formData'];
      if (fd is Map) {
        formData = Map<String, dynamic>.from(fd);
      }
      final phaseName = (m['phase'] ?? '').toString();
      final hash = (draftHash ?? '').trim();

      if (phaseName == 'running' && hash.length >= 8) {
        if (api != null) {
          PolisOnlineService.bindApi(api);
        }
        phase = OsagoJobPhase.running;
        progress = 'Продолжаем расчёт…';
        notifyListeners();
        // Не имитируем фон вкладки: только повторный poll Polis по hash.
        // Повторный restore после login не должен плодить параллельные poll.
        if (!_pollInFlight) {
          _pollInFlight = true;
          unawaited(
            _resumePoll().whenComplete(() {
              _pollInFlight = false;
            }),
          );
        }
      } else if (phaseName == 'running') {
        // Закрыли вкладку до появления draft_hash — poll невозможен.
        phase = OsagoJobPhase.error;
        error =
            'Расчёт прерван до получения кода Polis (вкладка была закрыта). '
            'Запустите расчёт ОСАГО снова — форма сохранена в черновике.';
        progress = 'Прервано';
        notifyListeners();
        await _persist();
      } else if (phaseName == 'done') {
        phase = OsagoJobPhase.done;
        progress = (m['progress'] ?? '').toString();
        final list = m['offers'];
        if (list is List) {
          offers = list
              .whereType<Map>()
              .map(
                (e) => PolisOsagoOffer.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList();
        }
        if (!hasReusableOffers) {
          await clear();
          return;
        }
        notifyListeners();
      } else if (phaseName == 'error') {
        phase = OsagoJobPhase.error;
        progress = (m['progress'] ?? 'Ошибка расчёта').toString();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> start({
    required Map<String, dynamic> car,
    required Map<String, dynamic> formData,
    required ApiClient api,
  }) async {
    if (isRunning) {
      throw Exception('Расчёт ОСАГО уже идёт');
    }
    PolisOnlineService.bindApi(api);
    final id = car['id'];
    final carIdInt = id is int ? id : int.tryParse('$id') ?? 0;
    final nick = (car['nickname'] ?? car['name'] ?? '').toString().trim();
    final brand = (car['brand'] ?? '').toString().trim();
    final model = (car['model'] ?? '').toString().trim();
    final label = nick.isNotEmpty
        ? nick
        : ('$brand $model'.trim().isEmpty ? 'Авто' : '$brand $model'.trim());

    phase = OsagoJobPhase.running;
    progress = 'Запускаем расчёт…';
    error = null;
    offers = const [];
    notice = null;
    draftHash = null;
    completedAt = null;
    this.formData = Map<String, dynamic>.from(formData);
    carId = carIdInt;
    carLabel = label;
    notifyListeners();
    await _persist();

    try {
      final result = await PolisOnlineService.runOsagoPrecalculation(
        this.formData!,
        onProgress: (m) {
          progress = m;
          notifyListeners();
          unawaited(_persist());
        },
        onDraftReady: (hash) {
          // Критично для restore после F5 / закрытия вкладки во время poll.
          draftHash = hash;
          progress = 'Черновик Polis готов, ждём страховые…';
          notifyListeners();
          unawaited(_persist());
        },
      );
      draftHash = result.draftHash;
      offers = result.offers;
      notice = result.notice;
      phase = OsagoJobPhase.done;
      completedAt = DateTime.now();
      progress = offers.isEmpty
          ? 'Готово, но цен пока нет'
          : 'Готово: ${offers.length} ответов';
      notifyListeners();
      await _persist();
    } catch (e) {
      phase = OsagoJobPhase.error;
      error = e.toString();
      progress = 'Ошибка расчёта';
      notifyListeners();
      await _persist();
      rethrow;
    }
  }

  Future<void> _resumePoll() async {
    final hash = draftHash;
    if (hash == null || hash.length < 8) return;
    try {
      final polled = await PolisOnlineService.pollOsagoCalculationStatus(
        hash,
        maxAttempts: 15,
        onProgress: (m) {
          progress = m;
          notifyListeners();
          unawaited(_persist());
        },
      );
      if (polled.offers.isNotEmpty) {
        offers = polled.offers;
      }
      notice = polled.notice;
      phase = OsagoJobPhase.done;
      completedAt ??= DateTime.now();
      progress = offers.isEmpty
          ? 'Готово, но цен пока нет'
          : 'Готово: ${offers.length} ответов';
      notifyListeners();
      await _persist();
    } catch (e) {
      phase = OsagoJobPhase.error;
      error = e.toString();
      progress = 'Ошибка расчёта';
      notifyListeners();
      await _persist();
    }
  }

  Future<void> clear() async {
    phase = OsagoJobPhase.idle;
    progress = '';
    error = null;
    draftHash = null;
    offers = const [];
    notice = null;
    carId = null;
    carLabel = null;
    completedAt = null;
    formData = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  Future<void> persistNow() => _persist();

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'phase': phase.name,
        'draftHash': draftHash,
        'carId': carId,
        'carLabel': carLabel,
        'notice': notice,
        'progress': progress,
        'error': error,
        'completedAt': completedAt?.toIso8601String(),
        if (formData != null) 'formData': formData,
        'offers': offers
            .map(
              (o) => <String, dynamic>{
                ...o.raw,
                'insuranceCode': o.insuranceCode,
                'polis_online_code': o.insuranceCode,
                'name': o.name,
                'price': o.price,
                'isSuccess': o.isSuccess,
                if (o.errorMessage != null) 'errorMessage': o.errorMessage,
              },
            )
            .toList(),
      }),
    );
  }
}
