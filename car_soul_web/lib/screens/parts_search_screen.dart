import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api_client.dart';
import '../local_store.dart';
import '../services/zzap_region_service.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../utils/parts_lookup_utils.dart';
import '../utils/parts_search_query.dart';

/// Подбор запчастей через ZZap — паритет Android PartsSearchScreen.
class PartsSearchScreen extends StatefulWidget {
  const PartsSearchScreen({
    super.key,
    this.car,
    this.initialQuery,
  });

  final Map<String, dynamic>? car;
  final String? initialQuery;

  @override
  State<PartsSearchScreen> createState() => _PartsSearchScreenState();
}

class _PartsSearchScreenState extends State<PartsSearchScreen> {
  final _queryController = TextEditingController();
  bool _loading = false;
  bool _suggestLoading = false;
  bool _ready = false;
  String? _error;
  String? _vin;
  bool _vinBannerDismissed = false;
  String _attribution =
      'Информация о запчастях предоставлена системой ZZap';
  String _zzapSiteUrl = 'https://www.zzap.ru/';
  List<Map<String, dynamic>> _suggestions = [];
  Map<String, dynamic>? _selected;
  List<Map<String, dynamic>> _offers = [];
  Map<String, dynamic>? _bestOffer;
  String? _orderUrl;
  Timer? _debounce;
  int _codeRegion = ZzapRegionService.defaultCodeRegion;
  String _regionLabel = '';
  String? _regionCity;
  Map<String, dynamic>? _car;
  Object? _boundCarId;

  @override
  void initState() {
    super.initState();
    _car = widget.car == null
        ? null
        : Map<String, dynamic>.from(widget.car!);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_ready) {
      _ready = true;
      final sessionCar = context.read<Session>().selectedCar;
      if (_car == null && sessionCar != null) {
        _car = Map<String, dynamic>.from(sessionCar);
        _boundCarId = sessionCar['id'];
      } else if (_car != null) {
        _boundCarId = _car!['id'];
      }
      unawaited(_bootstrap());
    }
  }

  void _syncCarFromSession(Map<String, dynamic>? sessionCar) {
    final sid = sessionCar?['id'];
    if (sessionCar == null || sid == null || sid == _boundCarId) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || sid == _boundCarId) return;
      setState(() {
        _boundCarId = sid;
        _car = Map<String, dynamic>.from(sessionCar);
        _vinBannerDismissed = false;
      });
      unawaited(_loadVin());
    });
  }

  Future<void> _bootstrap() async {
    await Future.wait([
      _loadVin(),
      _loadMeta(),
      _loadRegion(thenLookup: widget.initialQuery?.trim()),
    ]);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  ApiClient get _api => context.read<Session>().api;

  Future<void> _loadVin() async {
    final car = _car;
    if (car == null) return;
    var vin = (car['vin'] ?? '').toString().trim();
    if (vin.length != 17) {
      vin = (await LocalStore.loadCarField(car['id'], 'vin') ?? '').trim();
    }
    final gen = (await LocalStore.loadCarField(car['id'], 'generation') ?? '')
        .trim();
    if (gen.isNotEmpty &&
        (car['generation'] == null ||
            car['generation'].toString().trim().isEmpty)) {
      car['generation'] = gen;
    }
    if (!mounted) return;
    setState(() => _vin = vin.length == 17 ? vin.toUpperCase() : null);
  }

  Future<void> _promptVin() async {
    final car = _car;
    if (car == null) return;
    final ctrl = TextEditingController(text: _vin ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('VIN автомобиля'),
        content: TextField(
          controller: ctrl,
          maxLength: 17,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            hintText: '17 символов',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    final entered = ctrl.text.trim().toUpperCase();
    ctrl.dispose();
    if (ok != true || entered.length != 17 || !mounted) return;
    await LocalStore.saveCarField(car['id'], 'vin', entered);
    setState(() {
      _vin = entered;
      _car = {...car, 'vin': entered};
    });
  }

  Future<void> _loadRegion({String? thenLookup, bool refresh = false}) async {
    try {
      final r = await ZzapRegionService.resolve(
        _api,
        forceRefresh: refresh,
      );
      if (!mounted) return;
      setState(() {
        _codeRegion = r.codeRegion;
        _regionLabel = r.label;
        _regionCity = r.city;
      });
      if (thenLookup != null && thenLookup.isNotEmpty) {
        _queryController.text = thenLookup;
        await _runLookup();
      }
    } catch (_) {
      if (thenLookup != null && thenLookup.isNotEmpty && mounted) {
        _queryController.text = thenLookup;
        await _runLookup();
      }
    }
  }

  Future<void> _loadMeta() async {
    try {
      final meta = await _api.getPartsMeta();
      if (!mounted) return;
      setState(() {
        _attribution = meta['attribution']?.toString() ?? _attribution;
        _zzapSiteUrl = meta['zzap_site_url']?.toString() ?? _zzapSiteUrl;
      });
    } catch (_) {}
  }

  Future<void> _openUrl(String? url) async {
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 4) {
      setState(() {
        _suggestions = [];
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 4000), () {
      unawaited(_loadSuggestions(value.trim()));
    });
  }

  String _searchQueryForApi(String userText) {
    final car = _car;
    if (car == null) return userText.trim();
    return buildPartsSearchQuery(userText: userText, car: car);
  }

  Future<void> _loadSuggestions(String text) async {
    setState(() {
      _suggestLoading = true;
      _error = null;
    });
    try {
      final q = _searchQueryForApi(text);
      final res = await _api.suggestParts(searchText: q, rowCount: 5);
      if (!mounted) return;
      final raw = res['items'];
      final list = raw is List
          ? raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _suggestions = list;
        _suggestLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _suggestLoading = false;
        _error = '$e';
      });
    }
  }

  int? _carYear(Map<String, dynamic>? car) {
    if (car == null) return null;
    final y = car['year'];
    if (y is int) return y;
    return int.tryParse('$y');
  }

  Future<void> _runLookup() async {
    final q = _queryController.text.trim();
    if (q.length < 2) return;
    _debounce?.cancel();
    setState(() {
      _suggestions = [];
      _loading = true;
      _error = null;
      _selected = null;
      _offers = [];
      _bestOffer = null;
      _orderUrl = null;
    });
    try {
      final car = _car;
      var vin = _vin;
      if ((vin == null || vin.length != 17) && car != null) {
        vin = await resolveVinForCarMap(
          car,
          (id) => LocalStore.loadCarField(id, 'vin'),
        );
        if (vin.isEmpty) vin = null;
      }
      final partPhrase = car == null
          ? q
          : buildPartsSearchQuery(userText: q, car: car);
      final res = await _api.lookupParts(
        query: partPhrase,
        codeRegion: _codeRegion,
        carBrand: car?['brand']?.toString(),
        carModel: car?['model']?.toString(),
        carGeneration: car?['generation']?.toString(),
        carYear: _carYear(car),
        vin: vin != null && vin.length == 17 ? vin : null,
      );
      if (!mounted) return;
      if (!isPartsLookupFound(res)) {
        setState(() {
          _loading = false;
          _error = res['message']?.toString() ?? 'Ничего не найдено';
        });
        return;
      }
      setState(() {
        _loading = false;
        _selected = {
          'partnumber': res['partnumber'],
          'class_man': res['class_man'],
          'class_cat': res['class_cat'],
        };
        _bestOffer = res['best_offer'] is Map
            ? Map<String, dynamic>.from(res['best_offer'] as Map)
            : null;
        _orderUrl = res['order_url']?.toString();
        if (res['attribution'] != null) {
          _attribution = res['attribution'].toString();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _selectSuggestion(Map<String, dynamic> item) async {
    final pn = item['partnumber']?.toString() ?? '';
    final man = item['class_man']?.toString() ?? '';
    if (pn.isEmpty || man.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _selected = item;
      _offers = [];
      _bestOffer = null;
      _orderUrl = null;
    });
    try {
      final res = await _api.searchParts(
        partnumber: pn,
        classMan: man,
        codeRegion: _codeRegion,
      );
      if (!mounted) return;
      final raw = res['offers'];
      final list = raw is List
          ? raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _loading = false;
        _offers = list;
        _bestOffer = res['best_offer'] is Map
            ? Map<String, dynamic>.from(res['best_offer'] as Map)
            : null;
        _orderUrl = res['order_url']?.toString();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncCarFromSession(context.watch<Session>().selectedCar);
    final car = _car;
    final brand = (car?['brand'] ?? '').toString();
    final model = (car?['model'] ?? '').toString();

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Подобрать запчасть',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: HubTheme.primary.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _attribution,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _openUrl(_zzapSiteUrl),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: HubTheme.primary,
                    ),
                    child: const Text('Перейти на ZZap.ru'),
                  ),
                ],
              ),
            ),
          ),
          if (car != null &&
              (_vin == null || _vin!.isEmpty) &&
              !_vinBannerDismissed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Material(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          'Для точного подбора укажите VIN $brand $model.',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      TextButton(
                        onPressed: _promptVin,
                        child: const Text('Ввести VIN'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () =>
                            setState(() => _vinBannerDismissed = true),
                        tooltip: 'Скрыть',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (car != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                'Поиск для: $brand $model'
                '${_vin != null ? ' · VIN …${_vin!.substring(_vin!.length - 4)}' : ''}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: HubTheme.textOf(context),
                ),
              ),
            ),
          if (_regionLabel.isNotEmpty || _regionCity != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _regionCity != null && _regionCity!.isNotEmpty
                          ? 'Регион поиска: $_regionCity'
                          : 'Регион: $_regionLabel',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: HubTheme.mutedTextOf(context),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => unawaited(_loadRegion(refresh: true)),
                    child: const Text('Обновить'),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryController,
                    decoration: InputDecoration(
                      labelText: 'Название или артикул',
                      hintText: car != null
                          ? 'например: колодки тормозные передние'
                          : 'например: колодки тормозные',
                      helperText: car != null
                          ? 'Марка и модель подставятся автоматически'
                          : null,
                      filled: true,
                      fillColor: HubTheme.panelOf(context),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    textInputAction: TextInputAction.search,
                    onChanged: _onQueryChanged,
                    onSubmitted: (_) => unawaited(_runLookup()),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: HubTheme.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _loading ? null : () => unawaited(_runLookup()),
                  icon: const Icon(Icons.search),
                  tooltip: 'Найти лучшее предложение',
                ),
              ],
            ),
          ),
          if (_loading || _suggestLoading)
            const LinearProgressIndicator(
              minHeight: 2,
              color: HubTheme.primary,
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                if (_selected != null) ...[
                  _ResultCard(
                    onTap: _orderUrl != null ? () => _openUrl(_orderUrl) : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Артикул',
                              style: TextStyle(
                                color: HubTheme.mutedTextOf(context),
                              ),
                            ),
                            const Spacer(),
                            if (_orderUrl != null)
                              const Icon(
                                Icons.open_in_new,
                                size: 18,
                                color: HubTheme.primary,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_selected!['partnumber']} (${_selected!['class_man']})',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if ((_selected!['class_cat'] ?? '')
                            .toString()
                            .isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(_selected!['class_cat'].toString()),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          'Перед заказом перепроверьте артикул у менеджера магазина — '
                          'каталоги иногда ошибаются.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: HubTheme.mutedTextOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_bestOffer != null) ...[
                    const SizedBox(height: 12),
                    _ResultCard(
                      color: HubTheme.primary.withValues(alpha: 0.06),
                      onTap:
                          _orderUrl != null ? () => _openUrl(_orderUrl) : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Лучшее по цене и сроку',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Builder(
                            builder: (_) {
                              final b = _bestOffer!;
                              final price = b['price_text']?.toString() ??
                                  b['price_v2']?.toString() ??
                                  '';
                              final delivery = b['delivery_text']?.toString();
                              final seller = b['seller']?.toString();
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (price.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      price,
                                      style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                  if (delivery != null && delivery.isNotEmpty)
                                    Text('Доставка: $delivery'),
                                  if (seller != null && seller.isNotEmpty)
                                    Text(
                                      'Продавец: $seller',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: HubTheme.mutedTextOf(context),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_orderUrl != null && _orderUrl!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: HubTheme.primary,
                      ),
                      onPressed: () => _openUrl(_orderUrl),
                      icon: const Icon(Icons.shopping_cart_outlined),
                      label: const Text('Больше вариантов'),
                    ),
                  ],
                ],
                if (_suggestions.isNotEmpty && _selected == null) ...[
                  const Text(
                    'Подсказки',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  ..._suggestions.map(
                    (s) => _SuggestionTile(
                      item: s,
                      onTap: () => unawaited(_selectSuggestion(s)),
                    ),
                  ),
                ],
                if (_offers.length > 1) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Другие предложения (${_offers.length})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  ..._offers.take(8).map(
                        (o) => _OfferTile(
                          offer: o,
                          onTap: _orderUrl != null
                              ? () => _openUrl(_orderUrl)
                              : null,
                        ),
                      ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.child, this.onTap, this.color});

  final Widget child;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: HubTheme.hairlineOf(context)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.item, required this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pn = item['partnumber']?.toString() ?? '';
    final man = item['class_man']?.toString() ?? '';
    final cat = item['class_cat']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: HubTheme.panelOf(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: HubTheme.hairlineOf(context)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$pn · $man',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (cat.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            cat,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: HubTheme.mutedTextOf(context),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfferTile extends StatelessWidget {
  const _OfferTile({required this.offer, this.onTap});

  final Map<String, dynamic> offer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final price = offer['descr_price_v2']?.toString() ??
        offer['price']?.toString() ??
        '';
    final seller = offer['class_user']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: HubTheme.panelOf(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ListTile(
            dense: true,
            title: Text(price),
            subtitle: Text(
              seller,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing:
                onTap != null ? const Icon(Icons.open_in_new, size: 18) : null,
          ),
        ),
      ),
    );
  }
}
