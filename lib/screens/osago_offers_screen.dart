import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/car.dart';
import '../models/polis_osago_offer.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/osago_calculation_job_service.dart';
import '../services/polis_online_service.dart';
import '../ui/hub_theme.dart';

/// Список предложений ОСАГО и переход к оплате.
class OsagoOffersScreen extends StatefulWidget {
  final Car car;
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
  /// После открытия оплаты черновик у Polis «привязан» к СК — для другой нужен новый.
  String? _boundInsurance;
  String? _lastPaymentLink;
  bool _paymentOpened = false;

  @override
  void initState() {
    super.initState();
    _draftHash = widget.draftHash;
    _offers = List<PolisOsagoOffer>.from(widget.offers);
    _bannerNotice = widget.initialNotice;
    if (_offers.isEmpty &&
        PolisOnlineService.jobWasNotStarted(widget.initialNotice)) {
      _autoRestartDone = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _autoRestartDone) _restartCalculation();
      });
    }
  }

  Future<void> _refreshOffers() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _bannerNotice = 'Обновляем предложения…';
    });

    try {
      PolisOnlineService.bindApi(
        Provider.of<AuthProvider>(context, listen: false).apiService,
      );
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
      final msg = ApiService.userMessage(e, brief: true);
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
      PolisOnlineService.bindApi(
        Provider.of<AuthProvider>(context, listen: false).apiService,
      );
      await PolisOnlineService.restartOsagoPrecalculation(_draftHash);
      await Future<void>.delayed(const Duration(seconds: 8));
      if (!mounted) return;
      await _refreshOffers();
    } catch (e) {
      if (!mounted) return;
      final msg = ApiService.userMessage(e, brief: true);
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
  }

  Future<String> _draftHashForPayment(String insurance) async {
    // Повторный запрос той же СК — не пересоздаём черновик (это и даёт 502).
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
    // Флаги смены СК сбрасываем только после успешной ссылки в _pay.
    _draftHash = fresh;
    final job = OsagoCalculationJobService.instance;
    job.draftHash = fresh;
    unawaited(job.persistNow());
    return fresh;
  }

  Future<void> _pay() async {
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
    setState(() => _busyCode = 'pay');
    try {
      PolisOnlineService.bindApi(
        Provider.of<AuthProvider>(context, listen: false).apiService,
      );
      // Повтор той же СК после уже открытой ссылки — не гоняем finalize заново.
      if (_paymentOpened &&
          _boundInsurance == insurance &&
          (_lastPaymentLink ?? '').isNotEmpty) {
        final reused = _lastPaymentLink!;
        if (!mounted) return;
        setState(() => _busyCode = null);
        final ok = await PolisOnlineService.openUrl(reused);
        if (!ok && mounted) {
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
        final err = '${ApiService.userMessage(e)} $e'.toLowerCase();
        final gateway = err.contains('502') ||
            err.contains('503') ||
            err.contains('bad gateway') ||
            err.contains('временно недоступ') ||
            err.contains('gateway timeout') ||
            err.contains('504');
        if (!gateway) rethrow;

        // 1) Быстрый повтор того же draft (без recreate — не тянем +5–7с).
        await Future<void>.delayed(const Duration(milliseconds: 2000));
        try {
          res = await PolisOnlineService.finalizeOsagoOfferWithRetry(
            draftHash: hash,
            insuranceCode: insurance,
          );
        } catch (e2) {
          final err2 = '${ApiService.userMessage(e2)} $e2'.toLowerCase();
          final stillGateway = err2.contains('502') ||
              err2.contains('503') ||
              err2.contains('bad gateway') ||
              err2.contains('временно недоступ') ||
              err2.contains('gateway timeout') ||
              err2.contains('504');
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
          // 2) Recreate только если draft уже «привязан»/битый после оплаты.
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
      final ok = await PolisOnlineService.openUrl(link);
      if (ok) {
        _paymentOpened = true;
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiService.userMessage(e, brief: false))),
      );
    }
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
                if (job.hasReusableOffersForCar(widget.car.id))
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
