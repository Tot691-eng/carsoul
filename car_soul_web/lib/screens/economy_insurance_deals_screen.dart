import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/polis_kbm_result.dart';
import '../models/polis_osago_offer.dart';
import '../models/polis_online_config.dart';
import '../session.dart';
import '../services/osago_calculation_job_service.dart';
import '../services/polis_online_service.dart';
import '../ui/hub_theme.dart';
import '../utils/feature_flags.dart';
import '../widgets/insurance_prefs_section.dart';
import 'kasko_request_screen.dart';
import 'osago_calculator_screen.dart';
import 'osago_offers_screen.dart';

/// Страхование в Car Soul (расчёт и оформление полисов) — Stage 3.5.1.
class EconomyInsuranceDealsScreen extends StatefulWidget {
  final Map<String, dynamic> car;

  const EconomyInsuranceDealsScreen({super.key, required this.car});

  @override
  State<EconomyInsuranceDealsScreen> createState() =>
      _EconomyInsuranceDealsScreenState();
}

class _EconomyInsuranceDealsScreenState
    extends State<EconomyInsuranceDealsScreen> {
  bool _loading = true;
  PolisOnlineConfig _cfg = PolisOnlineConfig.fallback;
  PolisKbmResult? _kbmResult;
  bool _kbmLoading = false;

  int? get _carId {
    final id = widget.car['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  String get _licensePlate =>
      (widget.car['license_plate'] ?? widget.car['plate'] ?? '')
          .toString()
          .trim();

  @override
  void initState() {
    super.initState();
    OsagoCalculationJobService.instance.addListener(_onJob);
    _loadConfig();
  }

  @override
  void dispose() {
    OsagoCalculationJobService.instance.removeListener(_onJob);
    super.dispose();
  }

  void _onJob() {
    if (mounted) setState(() {});
  }

  Future<void> _loadConfig() async {
    final api = context.read<Session>().api;
    await PolisOnlineService.refreshFromServer(api);
    if (mounted) {
      setState(() {
        _cfg = PolisOnlineService.config;
        _loading = false;
      });
    }
  }

  String get _plateDisplay => PolisOnlineService.plateForCar(widget.car);

  Future<void> _fetchKbm() async {
    final plate = _plateDisplay;
    if (plate.isEmpty) {
      setState(
        () => _kbmResult = const PolisKbmResult(
          plate: '',
          kbm: null,
          kbmClass: null,
          found: false,
          message: 'Укажите госномер в профиле автомобиля.',
        ),
      );
      return;
    }
    setState(() => _kbmLoading = true);
    final result = await PolisOnlineService.fetchKbm(plate);
    if (!mounted) return;
    setState(() {
      _kbmLoading = false;
      _kbmResult = result;
    });
  }

  void _openSavedOffers() {
    final job = OsagoCalculationJobService.instance;
    final id = _carId;
    final hash = (job.draftHash ?? '').trim();
    if (id == null || !job.hasReusableOffersForCar(id) || hash.length < 8) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OsagoOffersScreen(
          car: widget.car,
          draftHash: hash,
          offers: List<PolisOsagoOffer>.from(job.offers),
          initialNotice: job.notice,
        ),
      ),
    );
  }

  void _openKaskoRequest() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => KaskoRequestScreen(car: widget.car),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brand = (widget.car['brand'] ?? '').toString().trim();
    final model = (widget.car['model'] ?? '').toString().trim();
    final nick = (widget.car['nickname'] ?? widget.car['name'] ?? '')
        .toString()
        .trim();
    final carTitle = nick.isNotEmpty
        ? nick
        : ('$brand $model'.trim().isEmpty ? '' : '$brand $model'.trim());
    final job = OsagoCalculationJobService.instance;
    final id = _carId;
    final hasSaved = id != null && job.hasReusableOffersForCar(id);
    final priced = job.offers.where((o) => o.isSelectable).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Выгодные страховки')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadConfig,
              child: ListView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Text(
                    carTitle.isEmpty
                        ? 'Страхование'
                        : 'Страхование · $carTitle',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ОСАГО можно оформить день в день, но страховые часто дают меньше '
                    'предложений. Надёжнее дата начала через 1–3 дня.',
                    style: TextStyle(
                      fontSize: 13,
                      color: HubTheme.mutedTextOf(context),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const InsurancePrefsSection(compact: true),
                  if (!_cfg.isActive) ...[
                    const SizedBox(height: 12),
                    _InactiveBanner(message: _cfg.message),
                  ],
                  if (job.isRunning && job.carId == id) ...[
                    const SizedBox(height: 16),
                    Material(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Идёт расчёт ОСАГО…',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSecondaryContainer,
                              ),
                            ),
                            if (job.progress.trim().isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                job.progress,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSecondaryContainer
                                      .withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            const LinearProgressIndicator(),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (job.phase == OsagoJobPhase.error &&
                      job.carId == id &&
                      (job.error ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Material(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          job.error!.trim(),
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: Colors.orange.shade900,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (hasSaved) ...[
                    const SizedBox(height: 16),
                    Material(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _openSavedOffers,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Icon(
                                Icons.receipt_long_outlined,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      priced > 0
                                          ? 'Есть готовый расчёт ОСАГО ($priced с ценой)'
                                          : 'Есть готовый расчёт ОСАГО',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimaryContainer,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${job.offersFreshnessLabel}. '
                                      'Нажмите, чтобы открыть список.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.35,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimaryContainer
                                            .withValues(alpha: 0.85),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'ОСАГО',
                    subtitle: _cfg.features.osago
                        ? (hasSaved
                            ? 'Новый расчёт или вернуться к сохранённому'
                            : 'Расчёт и оформление в приложении')
                        : 'Скоро будет доступно',
                    icon: Icons.shield_outlined,
                    enabled: _cfg.isActive,
                    onTap: () {
                      if (_licensePlate.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Укажите госномер в профиле автомобиля',
                            ),
                          ),
                        );
                        return;
                      }
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              OsagoCalculatorScreen(car: widget.car),
                        ),
                      );
                    },
                  ),
                  _SectionCard(
                    title: 'КАСКО',
                    subtitle: 'Заявка в приложении — расчёт придёт на email',
                    icon: Icons.security_outlined,
                    enabled: true,
                    onTap: _openKaskoRequest,
                  ),
                  if (FeatureFlags.showKbmCheck(context)) ...[
                    _SectionCard(
                      title: 'КБМ (бонус-малус)',
                      subtitle: _plateDisplay.isEmpty
                          ? 'Укажите госномер в профиле авто'
                          : _kbmResult?.found == true
                              ? _kbmResult!.displayLine
                              : 'Узнать коэффициент по $_plateDisplay',
                      icon: Icons.trending_down_outlined,
                      enabled: _cfg.isActive &&
                          _plateDisplay.isNotEmpty &&
                          !_kbmLoading,
                      onTap: _fetchKbm,
                    ),
                    if (_kbmLoading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: LinearProgressIndicator(),
                      ),
                    if (_kbmResult != null && !_kbmResult!.found) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _kbmResult!.message,
                          style: TextStyle(
                            color: HubTheme.mutedTextOf(context),
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                    if (_kbmResult?.found == true &&
                        _kbmResult!.policy != null) ...[
                      _KbmDetailsCard(result: _kbmResult!),
                    ],
                  ],
                  if (!_cfg.isActive) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Оформление полисов временно недоступно. '
                        'Мы подключаем сервис — попробуйте позже.',
                        style: TextStyle(fontSize: 13, height: 1.45),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _InactiveBanner extends StatelessWidget {
  final String message;

  const _InactiveBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Text(
        message.trim().isNotEmpty
            ? message
            : 'Сервис страхования скоро будет доступен',
        style: TextStyle(
          fontSize: 13,
          color: Colors.orange.shade900,
          height: 1.4,
        ),
      ),
    );
  }
}

class _KbmDetailsCard extends StatelessWidget {
  final PolisKbmResult result;

  const _KbmDetailsCard({required this.result});

  @override
  Widget build(BuildContext context) {
    final p = result.policy!;
    final company = (p['company'] ?? '').toString();
    final status = (p['status'] ?? '').toString();
    final endDate = (p['end_date'] ?? '').toString();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.displayLine,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
            if (company.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Страховая: $company',
                style: TextStyle(color: HubTheme.textOf(context)),
              ),
            ],
            if (status.isNotEmpty)
              Text(
                'Статус полиса: $status',
                style: TextStyle(color: HubTheme.textOf(context)),
              ),
            if (endDate.isNotEmpty)
              Text(
                'Действует до: $endDate',
                style: TextStyle(color: HubTheme.textOf(context)),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.55,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 32,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: HubTheme.mutedTextOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (enabled) const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
