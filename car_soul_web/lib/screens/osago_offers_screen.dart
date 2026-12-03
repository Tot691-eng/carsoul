import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/polis_osago_offer.dart';
import '../session.dart';
import '../services/osago_calculation_job_service.dart';
import '../services/polis_online_service.dart';
import '../ui/hub_theme.dart';

/// Список предложений ОСАГО и переход к оплате (Stage 3.5.2).
class OsagoOffersScreen extends StatefulWidget {
  final Map<String, dynamic> car;
  final String draftHash;
  final List<PolisOsagoOffer> offers;
  final String? initialNotice;

  const OsagoOffersScreen({
    super.key,
    required this.car,
    required this.draftHash,
    required this.offers,
    this.initialNotice,
  });

  static int? carIdOf(Map<String, dynamic> car) {
    final id = car['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  @override
  State<OsagoOffersScreen> createState() => _OsagoOffersScreenState();
}

class _OsagoOffersScreenState extends State<OsagoOffersScreen> {
  String? _busyCode;
  String? _finalPrice;
  String? _selectedInsurance;
  String? _selectedName;
  late String _draftHash;
  late List<PolisOsagoOffer> _offers;
  String? _bannerNotice;
  bool _refreshing = false;
  bool _autoRestartDone = false;
  String? _boundInsurance;
  String? _lastPaymentLink;
  bool _paymentOpened = false;
  /// Жёсткий guard против параллельных finalize/payment (двойной тап).
  bool _payInFlight = false;

  String _userMessage(Object e) =>
      e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');

  void _bindApi() {
    PolisOnlineService.bindApi(context.read<Session>().api);
  }

  @override
  void initState() {
    super.initState();
    _draftHash = widget.draftHash;
    _offers = List<PolisOsagoOffer>.from(widget.offers);
    _bannerNotice = widget.initialNotice;
    _hydrateFromJob();
    if (_offers.isEmpty &&
        PolisOnlineService.jobWasNotStarted(widget.initialNotice)) {
      _autoRestartDone = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _autoRestartDone) _restartCalculation();
      });
    }
  }

  /// После F5 / re-login: тот же draftHash + выбранная СК / ссылка, без нового расчёта.
  void _hydrateFromJob() {
    final job = OsagoCalculationJobService.instance;
    final carId = OsagoOffersScreen.carIdOf(widget.car);
    final jobHash = (job.draftHash ?? '').trim();
    if (carId == null || job.carId != carId) return;
    if (jobHash.length >= 8) {
      _draftHash = jobHash;
    }
    if ((job.selectedInsurance ?? '').trim().isEmpty) return;
    final code = job.selectedInsurance!.trim();
    final stillValid = _offers.any(
      (o) => o.insuranceCode == code && o.isSelectable,
    );
    if (!stillValid) return;
    _selectedInsurance = code;
    _selectedName = job.selectedName;
    _finalPrice = job.selectedPriceLabel;
    _boundInsurance = job.boundInsurance;
    _lastPaymentLink = job.lastPaymentLink;
    _paymentOpened = job.paymentOpened;
  }

  Future<void> _persistPaymentUi() async {
    await OsagoCalculationJobService.instance.savePaymentSession(
      selectedInsurance: _selectedInsurance,
      selectedName: _selectedName,
      selectedPriceLabel: _finalPrice,
      boundInsurance: _boundInsurance,
      lastPaymentLink: _lastPaymentLink,
      paymentOpened: _paymentOpened,
      draftHash: _draftHash,
    );
  }

  Future<void> _refreshOffers() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _bannerNotice = 'Обновляем предложения…';
    });

    try {
      _bindApi();
      final polled = await PolisOnlineService.pollOsagoCalculationStatus(
        _draftHash,
        maxAttempts: 15,
        allowJobRestart: false,
        onProgress: (m) {
          if (mounted) setState(() => _bannerNotice = m);
        },
      );
      if (!mounted) return;
      setState(() {
        if (polled.offers.isNotEmpty) {
          _offers = polled.offers;
        }
        _refreshing = false;
        _bannerNotice = polled.notice ??
            (polled.offers.isEmpty
                ? 'Новых ответов пока нет — расчёт ещё может идти. Подождите и обновите снова.'
                : _bannerNotice);
      });
    } catch (e) {
      if (!mounted) return;
      final msg = _userMessage(e);
      setState(() {
        _refreshing = false;
        _bannerNotice = msg;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 8)),
      );
    }
  }

  Future<void> _restartCalculation() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _bannerNotice = 'Перезапускаем расчёт на стороне Polis…';
    });
    try {
      _bindApi();
      await PolisOnlineService.restartOsagoPrecalculation(_draftHash);
      await Future<void>.delayed(const Duration(seconds: 8));
      if (!mounted) return;
      await _refreshOffers();
    } catch (e) {
      if (!mounted) return;
      final msg = _userMessage(e);
      setState(() {
        _refreshing = false;
        _bannerNotice = msg;
      });
    }
  }

  void _selectOffer(PolisOsagoOffer offer) {
    if (!offer.isSelectable) return;
    if (!PolisOsagoOffer.isValidInsuranceCode(offer.insuranceCode)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Некорректный код страховой в ответе Polis')),
      );
      return;
    }
    setState(() {
      _selectedInsurance = offer.insuranceCode;
      _selectedName = offer.displayTitle;
      _finalPrice = offer.displayPrice;
      _busyCode = null;
    });
    unawaited(_persistPaymentUi());
  }

  Future<String> _draftHashForPayment(String insurance) async {
    if (_boundInsurance != null &&
        _boundInsurance == insurance &&
        !_paymentOpened) {
      return _draftHash;
    }
    final needFresh = _paymentOpened ||
        (_boundInsurance != null && _boundInsurance != insurance);
    if (!needFresh) return _draftHash;

    final form = OsagoCalculationJobService.instance.formData;
    if (form == null || form.isEmpty) {
      throw Exception(
        'Чтобы сменить страховую после открытия оплаты, запустите расчёт ОСАГО заново.',
      );
    }
    final fresh = await PolisOnlineService.prepareDraftForPayment(form);
    _draftHash = fresh;
    final job = OsagoCalculationJobService.instance;
    job.draftHash = fresh;
    unawaited(job.persistNow());
    return fresh;
  }

  bool _isGatewayError(Object e) {
    final err = '${_userMessage(e)} $e'.toLowerCase();
    return err.contains('502') ||
        err.contains('503') ||
        err.contains('bad gateway') ||
        err.contains('временно недоступ') ||
        err.contains('gateway timeout') ||
        err.contains('504');
  }

  Future<void> _pay() async {
    if (_payInFlight || _busyCode == 'pay') return;
    final insurance = (_selectedInsurance ?? '').trim();
    if (!PolisOsagoOffer.isValidInsuranceCode(insurance)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала выберите страховую из списка')),
      );
      return;
    }
    final previousBound = _boundInsurance;
    final previousLink = _lastPaymentLink;
    final previousOpened = _paymentOpened;
    _payInFlight = true;
    setState(() => _busyCode = 'pay');
    try {
      _bindApi();
      // Возврат из вкладки оплаты / повторное нажатие: только openUrl, без finalize.
      if (_paymentOpened &&
          _boundInsurance == insurance &&
          (_lastPaymentLink ?? '').isNotEmpty) {
        final reused = _lastPaymentLink!;
        if (!mounted) return;
        setState(() => _busyCode = null);
        final ok = await PolisOnlineService.openUrl(reused);
        if (ok && mounted) {
          _paymentOpened = true;
          unawaited(_persistPaymentUi());
          _showExternalPaymentSnack();
        } else if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось открыть страницу оплаты')),
          );
        }
        return;
      }
      var hash = await _draftHashForPayment(insurance);
      await PolisOnlineService.waitUntilInsurerReady(
        draftHash: hash,
        insuranceCode: insurance,
      );
      Map<String, dynamic> res;
      try {
        res = await PolisOnlineService.finalizeOsagoOfferWithRetry(
          draftHash: hash,
          insuranceCode: insurance,
        );
      } catch (e) {
        if (!_isGatewayError(e)) rethrow;

        await Future<void>.delayed(const Duration(milliseconds: 2000));
        try {
          res = await PolisOnlineService.finalizeOsagoOfferWithRetry(
            draftHash: hash,
            insuranceCode: insurance,
          );
        } catch (e2) {
          final stillGateway = _isGatewayError(e2);
          final err2 = '${_userMessage(e2)} $e2'.toLowerCase();
          final form = OsagoCalculationJobService.instance.formData;
          final mustRecreate = previousOpened ||
              (previousBound != null && previousBound != insurance) ||
              err2.contains('draft') ||
              err2.contains('черновик');
          if (!stillGateway ||
              !mustRecreate ||
              form == null ||
              form.isEmpty) {
            rethrow;
          }
          hash = await PolisOnlineService.prepareDraftForPayment(form);
          _draftHash = hash;
          OsagoCalculationJobService.instance.draftHash = hash;
          unawaited(OsagoCalculationJobService.instance.persistNow());
          await PolisOnlineService.waitUntilInsurerReady(
            draftHash: hash,
            insuranceCode: insurance,
          );
          res = await PolisOnlineService.finalizeOsagoOfferWithRetry(
            draftHash: hash,
            insuranceCode: insurance,
          );
        }
      }
      final returnedCode = (res['polis_online_code'] ??
              res['insurance'] ??
              res['code'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (returnedCode.isNotEmpty &&
          returnedCode != insurance.toLowerCase() &&
          PolisOsagoOffer.isValidInsuranceCode(returnedCode)) {
        throw Exception(
          'Polis вернул другую страховую ($returnedCode) вместо $insurance. '
          'Попробуйте ещё раз или пересчитайте ОСАГО.',
        );
      }
      final price = res['price'];
      if (price is num && price > 0 && mounted) {
        setState(() => _finalPrice = '${price.round()} ₽');
      }

      await PolisOnlineService.waitAfterFinalize(
        draftHash: hash,
        insuranceCode: insurance,
      );
      var link = await PolisOnlineService.fetchPaymentLink(hash);
      if (link != null &&
          previousLink != null &&
          link == previousLink &&
          previousBound != null &&
          previousBound != insurance) {
        final form = OsagoCalculationJobService.instance.formData;
        if (form != null && form.isNotEmpty) {
          final fresh = await PolisOnlineService.prepareDraftForPayment(form);
          await PolisOnlineService.waitUntilInsurerReady(
            draftHash: fresh,
            insuranceCode: insurance,
          );
          await PolisOnlineService.finalizeOsagoOfferWithRetry(
            draftHash: fresh,
            insuranceCode: insurance,
          );
          await PolisOnlineService.waitAfterFinalize(
            draftHash: fresh,
            insuranceCode: insurance,
          );
          link = await PolisOnlineService.fetchPaymentLink(fresh);
          hash = fresh;
          _draftHash = fresh;
          OsagoCalculationJobService.instance.draftHash = fresh;
          unawaited(OsagoCalculationJobService.instance.persistNow());
        }
      }

      if (!mounted) return;
      if (link == null) {
        setState(() {
          _busyCode = null;
          _boundInsurance = previousBound;
          _lastPaymentLink = previousLink;
          _paymentOpened = previousOpened;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ссылка на оплату не получена')),
        );
        return;
      }
      setState(() {
        _busyCode = null;
        _boundInsurance = insurance;
        _lastPaymentLink = link;
        _paymentOpened = false;
      });
      // Ссылку сохраняем до openUrl: при F5 между finalize и open можно продолжить.
      await _persistPaymentUi();
      final ok = await PolisOnlineService.openUrl(link);
      if (ok) {
        _paymentOpened = true;
        await _persistPaymentUi();
        if (mounted) _showExternalPaymentSnack();
      }
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось открыть страницу оплаты')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyCode = null;
        _boundInsurance = previousBound;
        _lastPaymentLink = previousLink;
        _paymentOpened = previousOpened;
      });
      unawaited(_persistPaymentUi());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_userMessage(e))),
      );
    } finally {
      _payInFlight = false;
      if (mounted && _busyCode == 'pay') {
        setState(() => _busyCode = null);
      }
    }
  }

  void _showExternalPaymentSnack() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Оплата проходит на сайте страховой (внешняя страница). '
          'Полис не сохраняется в «Документы» автоматически.',
        ),
        duration: Duration(seconds: 10),
      ),
    );
  }

  String _noPriceHint(List<PolisOsagoOffer> failed) {
    final errors = failed
        .map((o) => (o.errorMessage ?? '').toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();
    if (errors.any((e) => e.contains('регион'))) {
      return 'Это отказ конкретной страховой по региону адреса. '
          'Нажмите обновление вверху и подождите остальные СК — они считают дольше. '
          'Если снова ответит только одна, в форме выберите адрес из списка '
          'точно как в паспорте (регион регистрации владельца).';
    }
    return 'Чтобы оформить полис, вернитесь назад и проверьте данные авто: '
        'VIN, год выпуска, мощность (л.с.).';
  }

  void _showFailedOffer(PolisOsagoOffer offer) {
    final err = offer.errorMessage?.trim();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(offer.displayTitle),
        content: SingleChildScrollView(
          child: Text(
            err != null && err.isNotEmpty
                ? err
                : 'Страховая не вернула цену. Проверьте VIN, год выпуска и мощность двигателя в форме расчёта.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final successOffers = _offers.where((o) => o.isSelectable).toList();
    final others = _offers.where((o) => !o.isSelectable).toList();
    final allEmpty = _offers.isEmpty;
    final scheme = Theme.of(context).colorScheme;
    final job = OsagoCalculationJobService.instance;
    final carId = OsagoOffersScreen.carIdOf(widget.car);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Предложения ОСАГО'),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: _refreshing ? null : _refreshOffers,
            icon: _refreshing
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (_bannerNotice != null && _bannerNotice!.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade100),
                    ),
                    child: Text(
                      _bannerNotice!,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.blue.shade900,
                        height: 1.35,
                      ),
                    ),
                  ),
                if (carId != null && job.hasReusableOffersForCar(carId))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      job.offersFreshnessLabel,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ),
                Text(
                  allEmpty
                      ? 'Ответов от страховых пока нет. Нажмите «Обновить» вверху — '
                          'расчёт может ещё идти на стороне Polis (до 5–10 минут).'
                      : successOffers.isEmpty
                          ? 'Страховые ответили, но цену рассчитать не удалось. '
                              'Нажмите на вариант ниже, чтобы увидеть причину.'
                          : 'Найдено ${successOffers.length} вариантов с ценой. '
                              'Выберите страховую — финальная стоимость и оплата '
                              'закреплены внизу экрана.',
                  style: TextStyle(color: HubTheme.textOf(context), height: 1.4),
                ),
                if (allEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _refreshing ? null : _refreshOffers,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Обновить предложения'),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _refreshing ? null : _restartCalculation,
                          child: const Text('Запустить расчёт заново'),
                        ),
                      ],
                    ),
                  ),
                if (successOffers.isEmpty && others.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Text(
                      _noPriceHint(others),
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.orange.shade900,
                        height: 1.35,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                ...successOffers.map(
                  (o) => _OfferTile(
                    offer: o,
                    busy: _busyCode == o.insuranceCode,
                    selected: _selectedInsurance == o.insuranceCode,
                    onTap: () => _selectOffer(o),
                  ),
                ),
                if (others.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Без расчёта (${others.length})',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                  ),
                  ...others.map(
                    (o) => _OfferTile(
                      offer: o,
                      busy: false,
                      selected: false,
                      onTap: () => _showFailedOffer(o),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_finalPrice != null)
            Material(
              elevation: 12,
              color: scheme.errorContainer,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _selectedName == null
                            ? 'Финальная стоимость'
                            : 'Финальная стоимость · $_selectedName',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _finalPrice!,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: scheme.onErrorContainer,
                            ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: _busyCode == 'pay' ? null : _pay,
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.error,
                          foregroundColor: scheme.onError,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: _busyCode == 'pay'
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Перейти к оплате'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OfferTile extends StatelessWidget {
  final PolisOsagoOffer offer;
  final bool busy;
  final bool selected;
  final VoidCallback? onTap;

  const _OfferTile({
    required this.offer,
    required this.busy,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: selected
            ? BorderSide(color: scheme.primary, width: 2)
            : BorderSide.none,
      ),
      child: ListTile(
        title: Text(
          offer.displayTitle,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          offer.isSelectable
              ? (offer.errorMessage?.trim().isNotEmpty == true
                  ? offer.errorMessage!
                  : 'Нажмите, чтобы выбрать')
              : (offer.errorMessage?.trim().isNotEmpty == true
                  ? 'Нажмите, чтобы увидеть причину'
                  : 'Цена не рассчитана'),
          style: TextStyle(color: Colors.grey.shade600),
        ),
        trailing: busy
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(
                offer.displayPrice,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: offer.isSuccess ? scheme.primary : Colors.grey,
                  fontSize: 16,
                ),
              ),
        onTap: onTap,
      ),
    );
  }
}