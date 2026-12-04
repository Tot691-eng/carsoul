import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../local_store.dart';
import '../services/repair_component_update_service.dart';
import '../services/service_due_notices.dart';
import '../services/service_wear_calculator.dart';
import '../services/virtual_odometer_service.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import 'nearest_inspection_stations_screen.dart';
import 'nearest_service_stations_screen.dart';
import 'parts_search_screen.dart';

class ServiceScreen extends StatefulWidget {
  const ServiceScreen({super.key, this.embedInParent = false});

  final bool embedInParent;

  @override
  State<ServiceScreen> createState() => _ServiceScreenState();
}

class _Comp {
  const _Comp(this.id, this.title, this.icon, this.interval, this.section);
  final String id;
  final String title;
  final IconData icon;
  final String interval;
  final String section;
}

class _ServiceScreenState extends State<ServiceScreen> {
  static const _comps = <_Comp>[
    _Comp('oil', 'Масло двигателя', Icons.oil_barrel, '10 000 км', 'Двигатель'),
    _Comp('water_pump', 'Помпа', Icons.water, '80–120 000 км', 'Двигатель'),
    _Comp('brakes_front', 'Колодки передние', Icons.stop_circle_outlined,
        '25–35 000 км', 'Тормоза'),
    _Comp('brakes_rear', 'Колодки задние', Icons.stop_circle_outlined,
        '35–50 000 км', 'Тормоза'),
    _Comp('brake_fluid', 'Тормозная жидкость', Icons.water_drop_outlined,
        'каждые 2 года', 'Тормоза'),
    _Comp('tires', 'Шины', Icons.circle_outlined, 'по износу', 'Шины'),
    _Comp('air_filter', 'Воздушный фильтр', Icons.air, '20–30 000 км',
        'Фильтры'),
    _Comp('cabin_filter', 'Салонный фильтр', Icons.filter_alt_outlined,
        '15 000 км / год', 'Фильтры'),
    _Comp('fuel_filter', 'Топливный фильтр', Icons.local_gas_station_outlined,
        '40–60 000 км', 'Фильтры'),
    _Comp('spark_plugs', 'Свечи', Icons.flash_on_outlined, '40–60 000 км',
        'Зажигание'),
    _Comp('atf', 'Масло КПП', Icons.settings_applications_outlined,
        '60–80 000 км', 'Трансмиссия'),
    _Comp('coolant', 'ОЖ', Icons.ac_unit_outlined, '3–5 лет', 'Жидкости'),
    _Comp('battery', 'АКБ', Icons.battery_full_outlined, '4–6 лет', 'Прочее'),
    _Comp('wipers', 'Щётки', Icons.waves_outlined, '6–12 мес', 'Прочее'),
  ];

  Set<String> _hidden = {};
  Map<String, String> _dates = {};
  Map<String, int> _compMileages = {};
  Map<String, double?> _wear = {};
  int? _mileageKm;
  String? _dueBanner;
  bool _loading = true;
  bool _recsOpen = false;
  bool _compsOpen = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    final id = session.selectedCar?['id'];
    final carId = session.selectedCarId;
    final hidden = await LocalStore.loadHiddenRecs(id);
    final dates = await LocalStore.loadComponentDates(id);
    final compMileages = await LocalStore.loadComponentMileages(id);
    int? km;
    String? dueBanner;
    final wear = <String, double?>{};
    if (carId != null) {
      final mileageRaw =
          session.selectedCar?['mileage'] ?? session.selectedCar?['odometer_km'] ?? 0;
      final fallback = mileageRaw is num
          ? mileageRaw.round()
          : int.tryParse('$mileageRaw') ?? 0;
      km = await VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: fallback,
      );
      final oilRaw = session.selectedCar?['oil_change_interval'];
      final oilInterval = oilRaw is num ? oilRaw.round() : int.tryParse('$oilRaw');
      for (final c in _comps) {
        wear[c.id] = ServiceWearCalculator.wearProgress(
          componentId: c.id,
          currentMileage: km,
          lastDates: dates,
          lastMileageAtReplace: compMileages[c.id],
          baselineInstallKm: fallback > 0 ? fallback : null,
          oilIntervalKm: oilInterval,
        );
      }
      final notices = ServiceDueNotices.collect(
        carId: carId,
        mileage: km,
        lastDates: dates,
        lastMileageById: compMileages,
        baselineInstallKm: fallback > 0 ? fallback : null,
        oilIntervalKm: oilInterval,
      );
      dueBanner = ServiceDueNotices.stripLine(notices);
      await ServiceDueNotices.saveLine(carId, dueBanner);
    }
    if (!mounted) return;
    setState(() {
      _hidden = hidden;
      _dates = dates;
      _compMileages = compMileages;
      _wear = wear;
      _mileageKm = km;
      _dueBanner = dueBanner;
      _loading = false;
    });
  }

  String _wearLine(String id, {required String fallback}) {
    final w = _wear[id];
    if (w == null) return 'Нет базы замены · $fallback';
    final pct = (w * 100).round();
    return 'Износ ~$pct% · $fallback';
  }

  Future<void> _markDone(String id) async {
    final carId = context.read<Session>().selectedCar?['id'];
    setState(() => _hidden.add(id));
    await LocalStore.saveHiddenRecs(carId, _hidden);
  }

  Future<void> _setReplaced(_Comp c) async {
    final carId = context.read<Session>().selectedCar?['id'];
    final mileageCtrl = TextEditingController(
      text: _mileageKm == null ? '' : '${_mileageKm!}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Замена: ${c.title}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Пробег на момент замены (км):'),
            const SizedBox(height: 8),
            TextField(
              controller: mileageCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Текущий пробег',
              ),
            ),
          ],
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
    final parsedKm = int.tryParse(mileageCtrl.text.trim());
    mileageCtrl.dispose();
    if (ok != true || !mounted) return;
    final now = DateTime.now();
    final label =
        '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
    final km = parsedKm ?? _mileageKm;
    setState(() {
      _dates[c.id] = label;
      if (km != null && km >= 0) _compMileages[c.id] = km;
    });
    await LocalStore.saveComponentDates(carId, _dates);
    if (km != null && km >= 0) {
      await LocalStore.saveComponentMileages(carId, _compMileages);
    }
    await RepairComponentUpdateService.applyRepairToComponents(
      carId: carId,
      repairDate: now,
      componentIds: [c.id],
      repairMileage: km,
    );
    await _load();
  }

  void _openPartsForComponent(_Comp c) {
    final car = context.read<Session>().selectedCar;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PartsSearchScreen(
          car: car == null ? null : Map<String, dynamic>.from(car),
          initialQuery: c.title,
        ),
      ),
    );
  }

  Future<void> _openServiceMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: HubTheme.pageOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        Widget row(IconData icon, String label, VoidCallback onTap) {
          return ListTile(
            leading: Icon(icon, color: HubTheme.primary),
            title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.pop(ctx);
              onTap();
            },
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Сервис',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      color: HubTheme.primary,
                    ),
                  ),
                ),
              ),
              row(Icons.calendar_today, 'Записаться на СТО', () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const NearestServiceStationsScreen(),
                  ),
                );
              }),
              row(Icons.build_circle_outlined, 'Подобрать запчасть', () {
                final car = context.read<Session>().selectedCar;
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PartsSearchScreen(
                      car: car == null
                          ? null
                          : Map<String, dynamic>.from(car),
                    ),
                  ),
                );
              }),
              row(Icons.fact_check_outlined, 'Пройти техосмотр', () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const NearestInspectionStationsScreen(),
                  ),
                );
              }),
              row(Icons.local_shipping_outlined, 'Вызвать эвакуатор', () {
                launchUrl(Uri.parse('tel:112'));
              }),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final car = session.selectedCar;
    final nick = session.carTitle;
    final brand = (car?['brand'] ?? '').toString();
    final model = (car?['model'] ?? '').toString();
    final vin = (car?['vin'] ?? '').toString();
    final plate = (car?['license_plate'] ?? '').toString();
    final visibleRecs = _comps
        .where((e) => !_hidden.contains(e.id))
        .where((e) => ServiceWearCalculator.shouldRecommend(_wear[e.id]))
        .toList()
      ..sort((a, b) {
        final wa = _wear[a.id] ?? 0;
        final wb = _wear[b.id] ?? 0;
        return wb.compareTo(wa);
      });

    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                children: [
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nick,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if ('$brand $model'.trim().isNotEmpty)
                              '$brand $model'.trim(),
                            if (plate.isNotEmpty) plate,
                            if (vin.isNotEmpty) 'VIN $vin',
                          ].join(' · '),
                          style: TextStyle(
                            color: HubTheme.mutedTextOf(context),
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _mileageKm == null
                              ? 'Пробег: — км'
                              : 'Пробег: $_mileageKm км',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: HubTheme.textOf(context),
                          ),
                        ),
                        if (_dueBanner != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _dueBanner!,
                            style: const TextStyle(
                              color: HubTheme.primary,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _card(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.lightbulb_outline,
                            color: HubTheme.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Внеси даты последних замен — рекомендации станут точнее. '
                            'Данные от СТО подтянутся автоматически.',
                            style: TextStyle(
                              height: 1.35,
                              color: HubTheme.textOf(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _card(
                    child: Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        initiallyExpanded: _recsOpen,
                        onExpansionChanged: (v) =>
                            setState(() => _recsOpen = v),
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: EdgeInsets.zero,
                        title: Row(
                          children: [
                            const Text(
                              'Рекомендации',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (visibleRecs.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: HubTheme.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${visibleRecs.length}',
                                  style: const TextStyle(
                                    color: HubTheme.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        children: visibleRecs.isEmpty
                            ? [
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'Нет активных рекомендаций.',
                                    style: TextStyle(
                                      color: HubTheme.mutedTextOf(context),
                                    ),
                                  ),
                                ),
                              ]
                            : [
                                for (final c in visibleRecs.take(8))
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading:
                                        Icon(c.icon, color: HubTheme.primary),
                                    title: Text(
                                      c.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Text(
                                      _wearLine(c.id, fallback: c.interval),
                                    ),
                                    trailing: TextButton(
                                      onPressed: () => _markDone(c.id),
                                      child: const Text('Сделано'),
                                    ),
                                  ),
                              ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _card(
                    child: Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        initiallyExpanded: _compsOpen,
                        onExpansionChanged: (v) =>
                            setState(() => _compsOpen = v),
                        tilePadding: EdgeInsets.zero,
                        title: const Text(
                          'Состояние компонентов',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        children: [
                          for (var i = 0; i < _comps.length; i++) ...[
                            if (i == 0 ||
                                _comps[i].section != _comps[i - 1].section)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 8,
                                  bottom: 4,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _comps[i].section,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: HubTheme.mutedTextOf(context),
                                    ),
                                  ),
                                ),
                              ),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading:
                                  Icon(_comps[i].icon, color: HubTheme.primary),
                              title: Text(
                                _comps[i].title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _dates[_comps[i].id] == null
                                        ? _comps[i].interval
                                        : [
                                            'Последняя замена: ${_dates[_comps[i].id]}',
                                            if (_compMileages[_comps[i].id] !=
                                                null)
                                              'на ${_compMileages[_comps[i].id]} км',
                                          ].join(' · '),
                                  ),
                                  const SizedBox(height: 4),
                                  LinearProgressIndicator(
                                    value: (_wear[_comps[i].id] ?? 0).clamp(0.0, 1.0),
                                    backgroundColor: HubTheme.hairlineOf(context),
                                    color: (_wear[_comps[i].id] ?? 0) >= 0.85
                                        ? Colors.redAccent
                                        : HubTheme.primary,
                                    minHeight: 4,
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Подобрать запчасть',
                                    onPressed: () =>
                                        _openPartsForComponent(_comps[i]),
                                    icon: Icon(
                                      Icons.search,
                                      color: HubTheme.mutedTextOf(context),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _setReplaced(_comps[i]),
                                    child: const Text('Замена'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 16,
                child: Center(
                  child: Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    elevation: 3,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _openServiceMenu,
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: HubTheme.primary, width: 2),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.vpn_key_outlined,
                                color: HubTheme.primary),
                            Text(
                              'Сервис',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: HubTheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );

    if (widget.embedInParent) return body;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Сервис'),
      ),
      body: body,
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HubTheme.panelOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: HubTheme.hairlineOf(context)),
        boxShadow: HubTheme.softShadow,
      ),
      child: child,
    );
  }
}
