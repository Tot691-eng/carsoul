import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/car.dart';
import '../services/api_service.dart';
import '../providers/auth_provider.dart';
import '../services/zzap_region_service.dart';
import '../utils/constants.dart';
import '../utils/parts_search_query.dart';
import '../utils/parts_lookup_utils.dart';
import '../widgets/vin_entry_sheet.dart';

/// Подбор запчастей через ZZap (данные с backend-прокси).
class PartsSearchScreen extends StatefulWidget {
  final Car? car;
  final String? initialQuery;

  const PartsSearchScreen({super.key, this.car, this.initialQuery});

  @override
  State<PartsSearchScreen> createState() => _PartsSearchScreenState();
}

class _PartsSearchScreenState extends State<PartsSearchScreen> {
  late ApiService _api;
  bool _apiReady = false;
  final _queryController = TextEditingController();
  bool _loading = false;
  bool _suggestLoading = false;
  String? _error;
  String? _vin;
  bool _vinBannerDismissed = false;
  String _attribution = 'Информация о запчастях предоставлена системой ZZap';
  String _zzapSiteUrl = 'https://www.zzap.ru/';
  List<Map<String, dynamic>> _suggestions = [];
  Map<String, dynamic>? _selected;
  List<Map<String, dynamic>> _offers = [];
  Map<String, dynamic>? _bestOffer;
  String? _orderUrl;
  Timer? _debounce;
  int _codeRegion = AppConstants.zzapDefaultCodeRegion;
  String _regionLabel = '';
  String? _regionCity;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Берём ApiService из AuthProvider — в нём есть токены, refresh и т.д.
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    _api = api;
    if (!_apiReady) {
      _apiReady = true;
      unawaited(_loadVin());
      unawaited(_loadMeta());
      unawaited(_loadRegion(thenLookup: widget.initialQuery?.trim()));
    }
  }

  Future<void> _loadVin() async {
    final car = widget.car;
    if (car == null) return;
    var vin = car.vin.trim();
    if (vin.length != 17) {
      final prefs = await SharedPreferences.getInstance();
      vin = (prefs.getString('car_${car.id}_vin') ?? '').trim();
    }
    if (mounted) setState(() => _vin = vin.length == 17 ? vin : null);
  }

  Future<void> _promptVin() async {
    final car = widget.car;
    if (car == null) return;
    final entered = await showVinEntrySheet(context, carId: car.id);
    if (entered != null && entered.length == 17 && mounted) {
      setState(() => _vin = entered);
    }
  }

  Future<void> _loadRegion({String? thenLookup, bool refresh = false}) async {
    try {
      final r = await ZzapRegionService.resolve(_api, forceRefresh: refresh);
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

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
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

  Future<void> _openZzapSite() async {
    final uri = Uri.tryParse(_zzapSiteUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openOrder() async {
    final url = _orderUrl;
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
    // Подсказки только после длинной паузы — меньше запросов к ZZap.
    _debounce = Timer(const Duration(milliseconds: 4000), () {
      unawaited(_loadSuggestions(value.trim()));
    });
  }

  String _searchQueryForApi(String userText) {
    final car = widget.car;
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
          ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _suggestions = list;
        _suggestLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _suggestLoading = false;
        _error = ApiService.userMessage(e);
      });
    }
  }

  Future<void> _runLookup() async {
    final q = _queryController.text.trim();
    if (q.length < 2) return;
    _debounce?.cancel();
    setState(() => _suggestions = []);
    setState(() {
      _loading = true;
      _error = null;
      _selected = null;
      _offers = [];
      _bestOffer = null;
      _orderUrl = null;
    });
    try {
      final car = widget.car;
      var vin = _vin;
      if ((vin == null || vin.length != 17) && car != null) {
        vin = await resolveVinForCar(
          car,
          (id) async =>
              (await SharedPreferences.getInstance()).getString('car_${id}_vin'),
        );
      }
      final partPhrase = car == null
          ? q
          : buildPartsSearchQuery(userText: q, car: car);
      final res = await _api.lookupParts(
        query: partPhrase,
        codeRegion: _codeRegion,
        carBrand: car?.brand,
        carModel: car?.model,
        carGeneration: car?.generation,
        carYear: car?.year,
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
        _error = ApiService.userMessage(e);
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
          ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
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
        _error = ApiService.userMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Подобрать запчасть'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: cs.primaryContainer.withValues(alpha: 0.35),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _attribution,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  TextButton(
                    onPressed: _openZzapSite,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Перейти на ZZap.ru'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (widget.car != null && (_vin == null || _vin!.isEmpty) && !_vinBannerDismissed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Material(
                color: cs.secondaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          'Для точного подбора укажите VIN ${widget.car!.brand} ${widget.car!.model}.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: _promptVin,
                        child: const Text('Ввести VIN'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _vinBannerDismissed = true),
                        tooltip: 'Скрыть',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (widget.car != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                'Поиск для: ${widget.car!.brand} ${widget.car!.model}'
                '${_vin != null ? ' · VIN …${_vin!.substring(_vin!.length - 4)}' : ''}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          if (_regionLabel.isNotEmpty || _regionCity != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _regionCity != null && _regionCity!.isNotEmpty
                          ? 'Регион поиска: $_regionCity'
                          : 'Регион: $_regionLabel',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton(
                    onPressed: _loading ? null : () => unawaited(_loadRegion(refresh: true)),
                    child: const Text('Обновить'),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryController,
                    decoration: InputDecoration(
                      labelText: 'Название или артикул',
                      hintText: widget.car != null
                          ? 'например: колодки тормозные передние'
                          : 'например: колодки тормозные',
                      helperText: widget.car != null
                          ? 'Марка и модель подставятся автоматически'
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                    textInputAction: TextInputAction.search,
                    onChanged: _onQueryChanged,
                    onSubmitted: (_) => unawaited(_runLookup()),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _loading ? null : () => unawaited(_runLookup()),
                  icon: const Icon(Icons.search),
                  tooltip: 'Найти лучшее предложение',
                ),
              ],
            ),
          ),
          if (_loading || _suggestLoading) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _error!,
                style: TextStyle(color: cs.error),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                if (_selected != null) ...[
                  _buildSelectedCard(context, onOpen: _orderUrl != null ? _openOrder : null),
                  if (_bestOffer != null) ...[
                    const SizedBox(height: 12),
                    _buildBestOfferCard(context, onOpen: _orderUrl != null ? _openOrder : null),
                  ],
                  if (_orderUrl != null && _orderUrl!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _openOrder,
                      icon: const Icon(Icons.shopping_cart_outlined),
                      label: const Text('Больше вариантов'),
                    ),
                  ],
                ],
                if (_suggestions.isNotEmpty && _selected == null) ...[
                  Text(
                    'Подсказки',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  ..._suggestions.map((s) => _SuggestionTile(
                        item: s,
                        onTap: () => unawaited(_selectSuggestion(s)),
                      )),
                ],
                if (_offers.length > 1) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Другие предложения (${_offers.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  ..._offers.take(8).map((o) => _OfferTile(offer: o, onTap: _orderUrl != null ? _openOrder : null)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedCard(BuildContext context, {VoidCallback? onOpen}) {
    final pn = _selected!['partnumber']?.toString() ?? '';
    final man = _selected!['class_man']?.toString() ?? '';
    final cat = _selected!['class_cat']?.toString() ?? '';
    return _TappableResultCard(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Артикул',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const Spacer(),
              if (onOpen != null)
                Icon(Icons.open_in_new, size: 18, color: Theme.of(context).colorScheme.primary),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$pn ($man)',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          if (cat.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(cat, style: Theme.of(context).textTheme.bodyMedium),
          ],
          const SizedBox(height: 8),
          Text(
            'Перед заказом перепроверьте артикул у менеджера магазина — '
            'каталоги иногда ошибаются.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          if (onOpen != null) ...[
            const SizedBox(height: 8),
            Text(
              'Нажмите, чтобы открыть на ZZap',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBestOfferCard(BuildContext context, {VoidCallback? onOpen}) {
    final b = _bestOffer!;
    final price = b['price_text']?.toString() ?? b['price_v2']?.toString() ?? '';
    final delivery = b['delivery_text']?.toString();
    final seller = b['seller']?.toString();
    return _TappableResultCard(
      onTap: onOpen,
      color: Theme.of(context).colorScheme.secondaryContainer.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Лучшее по цене и сроку',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const Spacer(),
              if (onOpen != null)
                Icon(Icons.open_in_new, size: 18, color: Theme.of(context).colorScheme.primary),
            ],
          ),
          if (price.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(price, style: Theme.of(context).textTheme.headlineSmall),
          ],
          if (delivery != null && delivery.isNotEmpty) Text('Доставка: $delivery'),
          if (seller != null && seller.isNotEmpty)
            Text('Продавец: $seller', style: Theme.of(context).textTheme.bodySmall),
          if (onOpen != null) ...[
            const SizedBox(height: 8),
            Text(
              'Нажмите — больше вариантов на ZZap',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TappableResultCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;

  const _TappableResultCard({
    required this.child,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: child,
        ),
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;

  const _SuggestionTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pn = item['partnumber']?.toString() ?? '';
    final man = item['class_man']?.toString() ?? '';
    final cat = item['class_cat']?.toString() ?? '';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$pn · $man', style: Theme.of(context).textTheme.titleSmall),
                    if (cat.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          cat,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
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
    );
  }
}

class _OfferTile extends StatelessWidget {
  final Map<String, dynamic> offer;
  final VoidCallback? onTap;

  const _OfferTile({required this.offer, this.onTap});

  @override
  Widget build(BuildContext context) {
    final price = offer['descr_price_v2']?.toString() ?? offer['price']?.toString() ?? '';
    final seller = offer['class_user']?.toString() ?? '';
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ListTile(
          dense: true,
          title: Text(price),
          subtitle: Text(seller, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: onTap != null ? const Icon(Icons.open_in_new, size: 18) : null,
        ),
      ),
    );
  }
}
