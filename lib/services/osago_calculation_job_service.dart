import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/polis_osago_offer.dart';
import 'api_service.dart';
import 'car_push_notification_service.dart';
import 'polis_online_service.dart';

enum OsagoJobPhase { idle, running, done, error }

/// Фоновый расчёт ОСАГО: переживает уход с экрана калькулятора.
class OsagoCalculationJobService extends ChangeNotifier {
  OsagoCalculationJobService._();
  static final OsagoCalculationJobService instance = OsagoCalculationJobService._();

  static const _prefsKey = 'osago_bg_job_v1';

  /// Предложения ОСАГО обычно «живут» ограниченное время на стороне СК.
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

  Duration? get offersAge {
    final at = completedAt;
    if (at == null) return null;
    return DateTime.now().difference(at);
  }

  String get offersFreshnessLabel {
    final age = offersAge;
    if (age == null) return 'Есть сохранённый расчёт';
    final left = offersTtl - age;
    if (left.isNegative) return 'Расчёт устарел';
    final mins = left.inMinutes;
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m == 0 ? 'Актуален ещё ~$h ч' : 'Актуален ещё ~$h ч $m мин';
    }
    return 'Актуален ещё ~$mins мин';
  }

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      draftHash = (m['draftHash'] ?? '').toString();
      carId = int.tryParse('${m['carId'] ?? ''}');
      carLabel = (m['carLabel'] ?? '').toString();
      notice = (m['notice'] ?? '').toString();
      final completedRaw = (m['completedAt'] ?? '').toString();
      completedAt = DateTime.tryParse(completedRaw);
      final fd = m['formData'];
      if (fd is Map) {
        formData = Map<String, dynamic>.from(fd);
      }
      final phaseName = (m['phase'] ?? '').toString();
      if (phaseName == 'running' && (draftHash ?? '').length >= 8) {
        phase = OsagoJobPhase.running;
        progress = 'Продолжаем расчёт в фоне…';
        notifyListeners();
        unawaited(_resumePoll());
      } else if (phaseName == 'done') {
        phase = OsagoJobPhase.done;
        final list = m['offers'];
        if (list is List) {
          offers = list
              .whereType<Map>()
              .map((e) => PolisOsagoOffer.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
        if (!hasReusableOffers) {
          await clear();
          return;
        }
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> start({
    required Car car,
    required Map<String, dynamic> formData,
    required ApiService api,
  }) async {
    if (isRunning) {
      throw Exception('Расчёт ОСАГО уже идёт в фоне');
    }
    PolisOnlineService.bindApi(api);
    phase = OsagoJobPhase.running;
    progress = 'Запускаем расчёт…';
    error = null;
    offers = const [];
    notice = null;
    draftHash = null;
    completedAt = null;
    this.formData = Map<String, dynamic>.from(formData);
    carId = car.id;
    carLabel = car.getDisplayName();
    notifyListeners();
    await _persist();

    unawaited(
      CarPushNotificationService.showAlert(
        title: car.getDisplayName(),
        summary: 'Считаем ОСАГО',
        body:
            'Идёт расчёт предложений страховых для ${car.getDisplayName()}. Можно пользоваться приложением.',
        carId: car.id,
        topic: 'osago',
        critical: false,
      ),
    );

    try {
      final result = await PolisOnlineService.runOsagoPrecalculation(
        this.formData!,
        onProgress: (m) {
          progress = m;
          notifyListeners();
          unawaited(_persist());
        },
      );
      draftHash = result.draftHash;
      offers = result.offers;
      notice = result.notice;
      phase = OsagoJobPhase.done;
      completedAt = DateTime.now();
      progress = offers.isEmpty ? 'Готово, но цен пока нет' : 'Готово: ${offers.length} ответов';
      notifyListeners();
      await _persist();
      final priced = offers.where((o) => o.isSelectable).length;
      await CarPushNotificationService.showAlert(
        title: carLabel ?? 'ОСАГО',
        summary: priced > 0
            ? 'ОСАГО: $priced предложений с ценой'
            : 'ОСАГО: расчёт завершён',
        body: priced > 0
            ? 'Готово ${offers.length} ответов, с ценой — $priced. Нажми, чтобы открыть список.'
            : (notice ?? 'Расчёт завершён. Нажми, чтобы открыть экран предложений.'),
        carId: car.id,
        topic: 'osago',
        critical: false,
        chatBody:
            'Расчёт ОСАГО завершён${carLabel != null ? ' для $carLabel' : ''}. '
            'Откройте раздел страхования, чтобы посмотреть предложения.',
      );
    } catch (e) {
      phase = OsagoJobPhase.error;
      error = e.toString();
      progress = 'Ошибка расчёта';
      notifyListeners();
      await _persist();
      await CarPushNotificationService.showAlert(
        title: carLabel ?? 'ОСАГО',
        summary: 'ОСАГО: расчёт не завершился',
        body: 'Не удалось получить предложения. Нажми — откроется расчёт, там будет причина.',
        carId: car.id,
        topic: 'osago',
        critical: false,
        chatBody: 'Расчёт ОСАГО не завершился: ${e.toString().replaceAll('Exception: ', '')}',
      );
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
        },
      );
      if (polled.offers.isNotEmpty) {
        offers = polled.offers;
      }
      notice = polled.notice;
      phase = OsagoJobPhase.done;
      completedAt ??= DateTime.now();
      progress = 'Готово';
      notifyListeners();
      await _persist();
    } catch (e) {
      phase = OsagoJobPhase.error;
      error = e.toString();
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
