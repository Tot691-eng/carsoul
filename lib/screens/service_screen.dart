import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/car.dart';
import '../providers/auth_provider.dart';
import '../services/virtual_odometer_service.dart';
import '../services/mileage_sync_service.dart';
import '../services/odometer_refresh_coordinator.dart';
import '../services/telemetry_poll_gate.dart';
import '../utils/constants.dart';
import '../utils/distance_format.dart';
import '../services/car_life_engagement_service.dart';
import '../services/app_context_service.dart';
import '../services/service_interval_store.dart';
import '../services/service_wear_calculator.dart';
import '../ui/hub_theme.dart';
import 'nearest_service_stations_screen.dart';
import 'nearest_inspection_stations_screen.dart';
import 'parts_search_screen.dart';
import '../widgets/service_actions_panel.dart';
import '../widgets/battery_voltage_chart.dart';
import '../services/battery_voltage_history.dart';
import '../utils/app_locale.dart';

/// Одна рекомендация: id для сохранения, заголовок, описание, компонент для связи с ремонтами
class _RecommendationItem {
  final String id;
  final String title;
  final String description;
  final String relatedComponent;

  _RecommendationItem({
    required this.id,
    required this.title,
    required this.description,
    required this.relatedComponent,
  });
}

/// Компонент для блока «Состояние компонентов»
class _ComponentDef {
  final String id;
  final String title;
  final IconData icon;
  final int defaultWear;
  final String interval;
  final String sectionTitle;

  _ComponentDef({
    required this.id,
    required this.title,
    required this.icon,
    required this.defaultWear,
    required this.interval,
    required this.sectionTitle,
  });
}

/// Результат диалога «последняя замена»: для компонентов по времени пробег не задаём.
class _ReplacementSaveResult {
  const _ReplacementSaveResult({
    required this.mileage,
    required this.replacementDate,
    required this.clearMileageForComponent,
  });

  final int? mileage;
  final DateTime replacementDate;
  final bool clearMileageForComponent;
}

/// Экран текущего состояния обслуживания
class ServiceScreen extends StatefulWidget {
  final Car car;
  /// Вызывается при нажатии «Показать на карте» в экране ближайших СТО — переключает на карту и запускает поиск СТО.
  final VoidCallback? onShowStoOnMap;

  const ServiceScreen({
    super.key,
    required this.car,
    this.onShowStoOnMap,
  });

  @override
  State<ServiceScreen> createState() => _ServiceScreenState();
}

class _ServiceScreenState extends State<ServiceScreen> {
  static const _keyRecommendationsDone = 'recommendations_done';

  bool _isLoading = false;
  late int _currentMileage;
  Timer? _mileageRefreshTimer;
  bool _isMileageRefreshing = false;
  bool _componentsExpanded = true;
  bool _recommendationsExpanded = false;
  Set<String> _hiddenRecommendationIds = {};
  Map<String, int> _componentLastMileage = {};
  Map<String, String> _componentLastDate = {};
  Map<String, bool> _componentEstimated = {};
  Map<String, bool> _componentTrackingDisabled = {};
  Map<String, String> _componentName = {};
  Map<String, String> _componentArticle = {};
  Map<String, int> _componentIntervalKm = {};
  Map<String, int> _componentIntervalDays = {};
  double _satelliteDeltaKm = 0;
  int _voltageHours = 168;
  bool _voltageLoading = false;
  String? _voltageError;
  List<VoltageSample> _voltageSamples = const [];

  DistanceFormat get _df => DistanceFormat.of(context);

  // defaultWear снижены (5–15%), чтобы не показывать лишние предупреждения до появления реальных данных замены
  static final List<_ComponentDef> _allComponents = [
    _ComponentDef(id: 'oil', title: 'Масло двигателя', icon: Icons.oil_barrel, defaultWear: 5, interval: 'Рекомендуемый интервал: 10 000 км', sectionTitle: 'Двигатель'),
    _ComponentDef(id: 'brakes_front', title: 'Колодки передние', icon: Icons.stop_circle_outlined, defaultWear: 5, interval: 'Ориентир: 25–35 000 км', sectionTitle: 'Тормоза'),
    _ComponentDef(id: 'brakes_rear', title: 'Колодки задние', icon: Icons.stop_circle_outlined, defaultWear: 5, interval: 'Ориентир: 35–50 000 км', sectionTitle: 'Тормоза'),
    _ComponentDef(id: 'brake_discs_front', title: 'Диски передние', icon: Icons.album_outlined, defaultWear: 5, interval: 'Ориентир: 50–70 000 км', sectionTitle: 'Тормоза'),
    _ComponentDef(id: 'brake_discs_rear', title: 'Диски/барабаны задние', icon: Icons.album_outlined, defaultWear: 5, interval: 'Ориентир: 70–100 000 км', sectionTitle: 'Тормоза'),
    _ComponentDef(id: 'brake_fluid', title: 'Тормозная жидкость', icon: Icons.water_drop_outlined, defaultWear: 10, interval: 'Каждые 2 года', sectionTitle: 'Тормоза'),
    _ComponentDef(id: 'tires', title: 'Шины', icon: Icons.circle_outlined, defaultWear: 5, interval: 'По износу протектора', sectionTitle: 'Шины'),
    _ComponentDef(id: 'air_filter', title: 'Воздушный фильтр', icon: Icons.air, defaultWear: 10, interval: '20 000–30 000 км', sectionTitle: 'Фильтры'),
    _ComponentDef(id: 'cabin_filter', title: 'Салонный фильтр', icon: Icons.filter_alt_outlined, defaultWear: 10, interval: '15 000 км или 1 раз в год', sectionTitle: 'Фильтры'),
    _ComponentDef(id: 'fuel_filter', title: 'Топливный фильтр', icon: Icons.local_gas_station_outlined, defaultWear: 5, interval: '40 000–60 000 км', sectionTitle: 'Фильтры'),
    _ComponentDef(id: 'spark_plugs', title: 'Свечи зажигания / накала', icon: Icons.flash_on_outlined, defaultWear: 5, interval: '40 000–60 000 км', sectionTitle: 'Зажигание'),
    _ComponentDef(id: 'atf', title: 'Масло коробки передач', icon: Icons.settings_applications_outlined, defaultWear: 5, interval: '60 000–80 000 км', sectionTitle: 'Трансмиссия'),
    _ComponentDef(id: 'timing_belt', title: 'Ремни/цепи и ролики', icon: Icons.settings_ethernet, defaultWear: 5, interval: '60 000–90 000 км', sectionTitle: 'Ремни'),
    _ComponentDef(id: 'accessory_belt', title: 'Ремень навесного оборудования', icon: Icons.settings, defaultWear: 5, interval: '60 000–90 000 км', sectionTitle: 'Ремни'),
    _ComponentDef(id: 'coolant', title: 'Охлаждающая жидкость', icon: Icons.ac_unit_outlined, defaultWear: 10, interval: '3–5 лет', sectionTitle: 'Жидкости'),
    _ComponentDef(id: 'power_steering', title: 'Жидкость ГУР', icon: Icons.directions_car_filled_outlined, defaultWear: 5, interval: '80 000–100 000 км', sectionTitle: 'Жидкости'),
    _ComponentDef(id: 'wipers', title: 'Щётки стеклоочистителей', icon: Icons.waves_outlined, defaultWear: 15, interval: '6–12 месяцев', sectionTitle: 'Прочее'),
    _ComponentDef(id: 'battery', title: 'Аккумулятор', icon: Icons.battery_full_outlined, defaultWear: 10, interval: '4–6 лет', sectionTitle: 'Прочее'),
    _ComponentDef(id: 'water_pump', title: 'Помпа (насос охлаждения)', icon: Icons.water, defaultWear: 5, interval: '80 000–120 000 км', sectionTitle: 'Двигатель'),
    _ComponentDef(id: 'alternator', title: 'Генератор', icon: Icons.electric_bolt_outlined, defaultWear: 5, interval: '120 000–150 000 км', sectionTitle: 'Электрика'),
    _ComponentDef(id: 'starter', title: 'Стартер', icon: Icons.power_settings_new, defaultWear: 5, interval: '150 000+ км', sectionTitle: 'Электрика'),
  ];

  List<_RecommendationItem> get _allRecommendations => _allComponents.map((c) {
    final intervalShort = c.interval.split('.').first;
    return _RecommendationItem(
      id: 'rec_${c.id}',
      title: c.title,
      description: 'Рекомендуется замена/проверка: ${DistanceFormat.of(context).rewriteKm(intervalShort)}.',
      relatedComponent: c.id,
    );
  }).toList();

  List<_RecommendationItem> get _visibleRecommendations =>
      _allRecommendations.where((r) => !_hiddenRecommendationIds.contains(r.id)).toList();

  @override
  void didUpdateWidget(ServiceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.car.id != widget.car.id) return;
    if (oldWidget.car.currentMileage != widget.car.currentMileage) {
      _loadOverrides();
    }
  }

  @override
  void initState() {
    super.initState();
    _currentMileage = widget.car.currentMileage;
    _loadOverrides();
    _loadHiddenRecommendations();
    _loadComponentMileage();
    _loadComponentDates();
    _loadComponentEstimated();
    _loadComponentMeta();
    _loadComponentIntervals();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startMileageAutoRefresh();
      _syncServerBaseMileage();
      unawaited(_loadVoltageHistory());
    });
  }

  Future<void> _loadVoltageHistory() async {
    if (!mounted) return;
    setState(() {
      _voltageLoading = true;
      _voltageError = null;
    });
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (auth.isOfflineStyleAccount || widget.car.id <= 0) {
        if (mounted) {
          setState(() {
            _voltageSamples = const [];
            _voltageLoading = false;
          });
        }
        return;
      }
      final raw = await auth.apiService.getTelemetryVoltageHistory(
        widget.car.id,
        hours: _voltageHours,
      );
      final items = raw['items'];
      final parsed = items is List
          ? BatteryVoltageHistory.parseItems(items)
          : const <VoltageSample>[];
      if (!mounted) return;
      setState(() {
        _voltageSamples = parsed;
        _voltageLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _voltageError = 'Не удалось загрузить график напряжения.';
        _voltageLoading = false;
      });
    }
  }

  Future<void> _syncServerBaseMileage() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount || widget.car.isTestCar) return;
    try {
      // Лёгкая сверка: только cars.current_mileage, без location/track.
      final serverMileage = await MileageSyncService.syncBaseMileageFromServer(
        auth: auth,
        carId: widget.car.id,
        fallbackBaseMileage: widget.car.currentMileage,
        includeTelemetryLocation: false,
      ).timeout(const Duration(seconds: 8), onTimeout: () => null);
      if (!mounted || serverMileage == null) return;
      if (serverMileage != _currentMileage) {
        setState(() => _currentMileage = serverMileage);
      }
    } catch (_) {}
  }

  Future<void> _loadHiddenRecommendations() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_$_keyRecommendationsDone';
    final list = prefs.getStringList(key);
    if (list != null && mounted) {
      setState(() => _hiddenRecommendationIds = list.toSet());
    }
  }

  Future<void> _loadComponentMileage() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_${AppConstants.componentMileageSuffix}';
    final json = prefs.getString(key);
    if (json != null && mounted) {
      try {
        final map = jsonDecode(json) as Map<String, dynamic>;
        final migrated = map.map(
          (k, v) => MapEntry(k, (v is int) ? v : int.tryParse(v?.toString() ?? '') ?? 0),
        );
        // Старые «колодки»/«диски» → передние, если новых записей ещё нет.
        if (migrated.containsKey('brakes') && !migrated.containsKey('brakes_front')) {
          migrated['brakes_front'] = migrated['brakes']!;
        }
        if (migrated.containsKey('brake_discs') &&
            !migrated.containsKey('brake_discs_front')) {
          migrated['brake_discs_front'] = migrated['brake_discs']!;
        }
        setState(() {
          _componentLastMileage = migrated;
        });
      } catch (_) {}
    }
  }

  Future<void> _loadComponentDates() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_${AppConstants.componentDateSuffix}';
    final json = prefs.getString(key);
    if (json != null && mounted) {
      try {
        final map = jsonDecode(json) as Map<String, dynamic>;
        setState(() {
          _componentLastDate =
              map.map((k, v) => MapEntry(k, (v ?? '').toString()));
        });
      } catch (_) {}
    }
  }

  Future<void> _loadComponentEstimated() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _componentEstimated = AppContextService.readComponentEstimatedMap(
        prefs,
        widget.car.id,
      );
      _componentTrackingDisabled =
          AppContextService.readComponentTrackingDisabledMap(
        prefs,
        widget.car.id,
      );
    });
  }

  Future<void> _toggleComponentTracking(_ComponentDef c) async {
    final disabled = _componentTrackingDisabled[c.id] == true;
    await AppContextService.setComponentTrackingEnabled(
      widget.car.id,
      c.id,
      enabled: disabled,
    );
    if (!mounted) return;
    setState(() {
      if (disabled) {
        _componentTrackingDisabled.remove(c.id);
      } else {
        _componentTrackingDisabled[c.id] = true;
      }
    });
  }

  Future<void> _loadComponentMeta() async {
    final prefs = await SharedPreferences.getInstance();
    final nameKey = 'car_${widget.car.id}_${AppConstants.componentNameSuffix}';
    final articleKey = 'car_${widget.car.id}_${AppConstants.componentArticleSuffix}';

    final nameJson = prefs.getString(nameKey);
    if (nameJson != null && mounted) {
      try {
        final map = jsonDecode(nameJson) as Map<String, dynamic>;
        setState(() {
          _componentName = map.map((k, v) => MapEntry(k, (v ?? '').toString()));
        });
      } catch (_) {}
    }

    final articleJson = prefs.getString(articleKey);
    if (articleJson != null && mounted) {
      try {
        final map = jsonDecode(articleJson) as Map<String, dynamic>;
        setState(() {
          _componentArticle = map.map((k, v) => MapEntry(k, (v ?? '').toString()));
        });
      } catch (_) {}
    }
  }

  Future<void> _loadComponentIntervals() async {
    final km = await ServiceIntervalStore.loadIntervalKm(widget.car.id);
    final days = await ServiceIntervalStore.loadIntervalDays(widget.car.id);
    if (!mounted) return;
    setState(() {
      _componentIntervalKm = km;
      _componentIntervalDays = days;
    });
  }

  Future<void> _saveComponentMileage(String componentId, int mileage) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_${AppConstants.componentMileageSuffix}';
    final json = prefs.getString(key);
    final map = json != null ? Map<String, dynamic>.from(jsonDecode(json) as Map) : <String, dynamic>{};
    map[componentId] = mileage;
    await prefs.setString(key, jsonEncode(map));
    if (mounted) {
      setState(() => _componentLastMileage[componentId] = mileage);
    }
  }

  /// Убрать сохранённый пробег замены (для компонентов, где учёт только по дате).
  Future<void> _clearComponentMileage(String componentId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_${AppConstants.componentMileageSuffix}';
    final json = prefs.getString(key);
    if (json == null) return;
    final map = Map<String, dynamic>.from(jsonDecode(json) as Map);
    if (!map.containsKey(componentId)) return;
    map.remove(componentId);
    await prefs.setString(key, jsonEncode(map));
    if (mounted) {
      setState(() => _componentLastMileage.remove(componentId));
    }
  }

  /// Дата из строки `дд.мм.гггг` (как в SharedPreferences).
  DateTime? _parseComponentDateString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parts = raw.split('.');
    if (parts.length != 3) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return null;
    return DateTime(y, m, d);
  }

  Future<void> _saveComponentDate(String componentId, DateTime date) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_${AppConstants.componentDateSuffix}';
    final json = prefs.getString(key);
    final map = json != null ? Map<String, dynamic>.from(jsonDecode(json) as Map) : <String, dynamic>{};
    final formatted = '${date.day.toString().padLeft(2, '0')}.'
        '${date.month.toString().padLeft(2, '0')}.'
        '${date.year.toString()}';
    map[componentId] = formatted;
    await prefs.setString(key, jsonEncode(map));
    if (mounted) {
      setState(() => _componentLastDate[componentId] = formatted);
    }
  }

  Future<void> _saveComponentName(String componentId, String name) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_${AppConstants.componentNameSuffix}';
    final json = prefs.getString(key);
    final map = json != null ? Map<String, dynamic>.from(jsonDecode(json) as Map) : <String, dynamic>{};
    final v = name.trim();
    if (v.isEmpty) {
      map.remove(componentId);
    } else {
      map[componentId] = v;
    }
    await prefs.setString(key, jsonEncode(map));
    if (mounted) {
      setState(() {
        if (v.isEmpty) {
          _componentName.remove(componentId);
        } else {
          _componentName[componentId] = v;
        }
      });
    }
  }

  Future<void> _saveComponentArticle(String componentId, String article) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_${AppConstants.componentArticleSuffix}';
    final json = prefs.getString(key);
    final map = json != null ? Map<String, dynamic>.from(jsonDecode(json) as Map) : <String, dynamic>{};
    final v = article.trim();
    if (v.isEmpty) {
      map.remove(componentId);
    } else {
      map[componentId] = v;
    }
    await prefs.setString(key, jsonEncode(map));
    if (mounted) {
      setState(() {
        if (v.isEmpty) {
          _componentArticle.remove(componentId);
        } else {
          _componentArticle[componentId] = v;
        }
      });
    }
  }

  Future<void> _showEditIntervalDialog(_ComponentDef c) async {
    final showKm = _usesKmInterval(c.id);
    final showDays = _usesDaysInterval(c.id);
    final defaultKm = ServiceIntervalStore.defaultIntervalKm(widget.car, c.id);
    final defaultDays = ServiceWearCalculator.timeIntervalDays(c.id);
    final df = DistanceFormat.of(context, listen: false);
    final kmController = TextEditingController(
      text: df.fromKmInt(_effectiveIntervalKm(c.id)).toString(),
    );
    // Для удобства редактируем месяцы (округляя дни).
    final monthsController = TextEditingController(
      text: ((_timeIntervalDays(c.id) / 30).round().clamp(1, 120)).toString(),
    );

    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Интервал: ${c.title}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'По умолчанию — средние значения. Задайте интервал под ваш двигатель и условия эксплуатации.',
                  style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context)),
                ),
                if (showKm) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: kmController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Интервал, ${df.unit}',
                      hintText: 'По умолчанию: ${df.fromKmInt(defaultKm)}',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                if (showDays) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: monthsController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Интервал, месяцев',
                      hintText:
                          'По умолчанию: ${(defaultDays / 30).round()}',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Сбросить'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      );

      if (saved == null || !mounted) return;

      if (saved == false) {
        if (showKm) {
          await ServiceIntervalStore.setIntervalKm(widget.car.id, c.id, null);
        }
        if (showDays) {
          await ServiceIntervalStore.setIntervalDays(widget.car.id, c.id, null);
        }
        await _loadComponentIntervals();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Интервал сброшен к среднему значению')),
          );
        }
        return;
      }

      if (showKm) {
        final entered = int.tryParse(kmController.text.trim().replaceAll(' ', ''));
        if (entered == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Укажите интервал от ${df.mileage(500)} до ${df.mileage(500000)}')),
          );
          return;
        }
        final km = df.toKmInt(entered);
        if (km < 500 || km > 500000) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Укажите интервал от ${df.mileage(500)} до ${df.mileage(500000)}')),
          );
          return;
        }
        // Сохраняем только если отличается от дефолта — иначе не засоряем prefs.
        await ServiceIntervalStore.setIntervalKm(
          widget.car.id,
          c.id,
          km == defaultKm ? null : km,
        );
      }
      if (showDays) {
        final months = int.tryParse(monthsController.text.trim());
        if (months == null || months < 1 || months > 120) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Укажите интервал от 1 до 120 месяцев')),
          );
          return;
        }
        final days = months * 30;
        final defaultMonths = (defaultDays / 30).round();
        await ServiceIntervalStore.setIntervalDays(
          widget.car.id,
          c.id,
          months == defaultMonths ? null : days,
        );
      }
      await _loadComponentIntervals();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Интервал сохранён')),
        );
      }
    } finally {
      kmController.dispose();
      monthsController.dispose();
    }
  }

  Future<void> _showSetLastReplacementDialog(_ComponentDef c) async {
    final timeOnly = _isTimeOnlyReplacementDialog(c.id);
    final df = DistanceFormat.of(context, listen: false);
    final mileageController = TextEditingController(
      text: df.fromKmInt(_componentLastMileage[c.id] ?? _currentMileage).toString(),
    );
    final nameController = TextEditingController(text: _componentName[c.id] ?? '');
    final articleController = TextEditingController(text: _componentArticle[c.id] ?? '');
    DateTime selectedDate = _parseComponentDateString(_componentLastDate[c.id]) ?? DateTime.now();

    try {
      final result = await showDialog<_ReplacementSaveResult>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (context, setStateDialog) {
            final dateLabel =
                '${selectedDate.day.toString().padLeft(2, '0')}.'
                '${selectedDate.month.toString().padLeft(2, '0')}.'
                '${selectedDate.year.toString()}';
            return AlertDialog(
              title: Text('Последняя замена: ${c.title}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (timeOnly)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Для этого компонента замена считается по времени, а не по пробегу. '
                          'Укажите дату последней замены.',
                          style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context)),
                        ),
                      ),
                    if (c.id == 'cabin_filter')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Учитываются и пробег (${df.mileage(15000)}), и срок (раз в год). '
                          'Укажите пробег при замене и при желании дату последней замены.',
                          style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context)),
                        ),
                      ),
                    if (!timeOnly) ...[
                      TextField(
                        controller: mileageController,
                        decoration: InputDecoration(
                          labelText: 'Пробег, ${df.unit}',
                          border: const OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Название (бренд/вязкость и т.п.)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: articleController,
                      decoration: const InputDecoration(
                        labelText: 'Артикул / номер детали',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showAppDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(now.year - 15),
                          lastDate: DateTime(now.year + 1),
                        );
                        if (picked != null) {
                          setStateDialog(() {
                            selectedDate = picked;
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text(
                        timeOnly
                            ? 'Дата замены: $dateLabel'
                            : (c.id == 'cabin_filter'
                                ? 'Дата замены (для учёта по году): $dateLabel'
                                : 'Дата замены (необязательно): $dateLabel'),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
                FilledButton(
                  onPressed: () {
                    if (timeOnly) {
                      Navigator.pop(
                        ctx,
                        _ReplacementSaveResult(
                          mileage: null,
                          replacementDate: selectedDate,
                          clearMileageForComponent: true,
                        ),
                      );
                      return;
                    }
                    final v = int.tryParse(mileageController.text.trim());
                    if (v == null || v < 0) return;
                    Navigator.pop(
                      ctx,
                      _ReplacementSaveResult(
                        mileage: df.toKmInt(v),
                        replacementDate: selectedDate,
                        clearMileageForComponent: false,
                      ),
                    );
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            );
          },
        ),
      );
      if (result != null) {
        if (result.clearMileageForComponent) {
          await _clearComponentMileage(c.id);
        } else if (result.mileage != null) {
          await _saveComponentMileage(c.id, result.mileage!);
        }
        await _saveComponentDate(c.id, result.replacementDate);
        await _saveComponentName(c.id, nameController.text);
        await _saveComponentArticle(c.id, articleController.text);
        final prefs = await SharedPreferences.getInstance();
        await AppContextService.setComponentEstimated(
          widget.car.id,
          c.id,
          estimated: false,
        );
        await CarLifeEngagementService.clearWearNotificationState(prefs, widget.car.id, c.id);
        await _loadComponentEstimated();
      }
    } finally {
      mileageController.dispose();
      nameController.dispose();
      articleController.dispose();
    }
  }

  Future<void> _markRecommendationDone(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${widget.car.id}_$_keyRecommendationsDone';
    _hiddenRecommendationIds.add(id);
    await prefs.setStringList(key, _hiddenRecommendationIds.toList());
    if (mounted) setState(() {});
  }

  Future<void> _hideRecommendation(String id) async {
    await _markRecommendationDone(id);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final bottomReserve = 74.0 + MediaQuery.paddingOf(context).bottom;

    return Stack(
      children: [
        Positioned.fill(
          child: RefreshIndicator(
            onRefresh: _refreshData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 16, 16, bottomReserve),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Карточка с полной информацией об автомобиле (имя, VIN, марка, модель, пробег)
                  _buildCarInfoCard(context),
                  const SizedBox(height: 16),

                  BatteryVoltageChartCard(
                    samples: _voltageSamples,
                    supplyVoltageV: widget.car.supplyVoltageV >= 24 ? 24 : 12,
                    hours: _voltageHours,
                    loading: _voltageLoading,
                    error: _voltageError,
                    onHoursChanged: (h) {
                      if (h == _voltageHours) return;
                      setState(() => _voltageHours = h);
                      unawaited(_loadVoltageHistory());
                    },
                  ),
                  const SizedBox(height: 16),

                  // Подсказка: внести данные о последних заменах или ждать от СТО
                  _buildHintCard(context),
                  const SizedBox(height: 16),

                  // 2. Рекомендации — между карточкой авто и состоянием компонентов; сворачиваемый блок
                  Card(
                    elevation: HubTheme.cardElevation,
                    color: HubTheme.panelOf(context),
                    child: ExpansionTile(
                      initiallyExpanded: _recommendationsExpanded,
                      onExpansionChanged: (v) => setState(() => _recommendationsExpanded = v),
                      title: Row(
                        children: [
                          const Text(
                            'Рекомендации',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          if (_visibleRecommendations.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${_visibleRecommendations.length}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      children: _visibleRecommendations.isEmpty
                          ? [
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text(
                                  'Нет активных рекомендаций. Когда по пробегу или состоянию компонентов потребуется обслуживание — рекомендации появятся здесь. Данные от партнёрских СТО будут автоматически учитываться.',
                                  style: TextStyle(fontSize: 13, color: Colors.grey),
                                ),
                              ),
                            ]
                          : _visibleRecommendations
                              .map((r) => _buildRecommendationTile(r))
                              .toList(),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. Состояние компонентов (сворачиваемый блок)
                  Card(
                    elevation: HubTheme.cardElevation,
                    color: HubTheme.panelOf(context),
                    child: ExpansionTile(
                      initiallyExpanded: _componentsExpanded,
                      onExpansionChanged: (v) => setState(() => _componentsExpanded = v),
                      title: const Text(
                        'Состояние компонентов',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      children: [
                        for (var i = 0; i < _allComponents.length; i++) ...[
                          if (i == 0 || _allComponents[i].sectionTitle != _allComponents[i - 1].sectionTitle)
                            _buildSectionTitle(_allComponents[i].sectionTitle),
                          _buildComponentCard(_allComponents[i]),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: ServiceActionsBar(
                onBookSto: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => NearestServiceStationsScreen(
                        onShowOnMap: widget.onShowStoOnMap,
                      ),
                    ),
                  );
                },
                onFindParts: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => PartsSearchScreen(car: widget.car),
                    ),
                  );
                },
                onTechInspection: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const NearestInspectionStationsScreen(),
                    ),
                  );
                },
                onEvacuator: () {
                  unawaited(showEvacuatorOptions(context));
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRecommendationTile(_RecommendationItem r) {
    final color = Theme.of(context).colorScheme.primary;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      elevation: HubTheme.cardElevation,
      color: HubTheme.panelOf(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lightbulb_outline, color: color, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    r.title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(r.description, style: TextStyle(fontSize: 13, color: HubTheme.textOf(context))),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Обслуживание выполнено?'),
                          content: Text(
                            'Вы были на сервисе и выполнили рекомендацию: «${r.title}»? Рекомендация будет скрыта, а при интеграции с партнёрским СТО состояние компонента обновится автоматически.',
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Нет')),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Да, выполнено')),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        await _markRecommendationDone(r.id);
                        // Обновляем пробег и дату замены, чтобы сразу пересчиталась шкала износа.
                        final compId = r.relatedComponent;
                        if (compId.isNotEmpty) {
                          await _saveComponentMileage(compId, _currentMileage);
                          await _saveComponentDate(compId, DateTime.now());
                          final prefs = await SharedPreferences.getInstance();
                          await AppContextService.setComponentEstimated(
                            widget.car.id,
                            compId,
                            estimated: false,
                          );
                          await CarLifeEngagementService.clearWearNotificationState(prefs, widget.car.id, compId);
                          await _loadComponentEstimated();
                        }
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_circle_outline, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Обслуживание выполнено',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: () => _hideRecommendation(r.id),
                  icon: const Icon(Icons.visibility_off_outlined, size: 18),
                  label: const Text('Скрыть'),
                  style: TextButton.styleFrom(
                    foregroundColor: color,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
          color: HubTheme.mutedTextOf(context),
        ),
      ),
    );
  }

  Widget _buildHintCard(BuildContext context) {
    return Card(
      elevation: 0,
      color: HubTheme.panelOf(context),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: HubTheme.subtleFillOf(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.info_outline, color: HubTheme.mutedTextOf(context), size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Внесите данные о последних заменах компонентов — тогда здесь появятся расчёты износа. Или дождитесь загрузки данных от партнёрских СТО.',
                    style: TextStyle(fontSize: 13.5, height: 1.35, color: HubTheme.textOf(context)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Интервалы по умолчанию — средние значения. При необходимости измените их кнопкой настройки у каждого компонента.',
                    style: TextStyle(fontSize: 12.5, height: 1.35, color: HubTheme.mutedTextOf(context)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _loadInitialDataFromInstaller() async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    try {
      final data = await api.getVehicleInitialData();
      final mileage = (data['current_mileage'] as num?)?.toInt() ?? 0;
      final comp = data['component_mileage'];
      final compMap = comp is Map
          ? Map<String, int>.fromEntries(
              (comp as Map).entries.map((e) => MapEntry(e.key.toString(), (e.value as num).toInt())))
          : <String, int>{};
      final prefs = await SharedPreferences.getInstance();
      final carId = widget.car.id;
      if (mileage > 0) {
        await VirtualOdometerService.setManualBaseMileage(
          carId: carId,
          baseMileage: mileage,
        );
      }
      if (compMap.isNotEmpty) {
        await prefs.setString(
          'car_${carId}_${AppConstants.componentMileageSuffix}',
          jsonEncode(compMap),
        );
      }
      if (mounted) {
        await _loadOverrides();
        await _loadComponentMileage();
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Данные от установщика загружены')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка: $e')),
        );
      }
    }
  }

  /// Замена только по времени: в диалоге нет поля пробега (дата + очистка сохранённого пробега).
  bool _isTimeOnlyReplacementDialog(String id) {
    return id == 'brake_fluid' ||
        id == 'coolant' ||
        id == 'wipers' ||
        id == 'battery';
  }

  /// Учёт износа по календарю (в т.ч. салонный фильтр — гибрид с пробегом).
  bool _isTimeScheduledComponent(String id) {
    return _isTimeOnlyReplacementDialog(id) || id == 'cabin_filter';
  }

  /// Примерный интервал в днях для «временных» компонентов.
  int _timeIntervalDays(String id) {
    return ServiceIntervalStore.resolveIntervalDays(id, _componentIntervalDays);
  }

  bool _usesKmInterval(String id) => !_isTimeOnlyReplacementDialog(id);

  bool _usesDaysInterval(String id) => _isTimeScheduledComponent(id);

  String _formatIntervalLabel(_ComponentDef c) {
    final customKm = _componentIntervalKm.containsKey(c.id);
    final customDays = _componentIntervalDays.containsKey(c.id);
    if (!customKm && !customDays) return _df.rewriteKm(c.interval);

    final parts = <String>[];
    if (_usesKmInterval(c.id)) {
      parts.add('Интервал: ${_df.mileage(_effectiveIntervalKm(c.id))}');
    }
    if (_usesDaysInterval(c.id)) {
      parts.add(_formatDaysHuman(_timeIntervalDays(c.id)));
    }
    return parts.isEmpty ? c.interval : parts.join(' · ');
  }

  String _formatDaysHuman(int days) {
    if (days >= 365 && days % 365 == 0) {
      final y = days ~/ 365;
      return 'Каждые $y ${_yearsWord(y)}';
    }
    if (days >= 30 && days % 30 == 0) {
      final m = days ~/ 30;
      return 'Каждые $m ${_monthsWord(m)}';
    }
    return 'Каждые $days дн.';
  }

  String _yearsWord(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'год';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'года';
    return 'лет';
  }

  String _monthsWord(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return 'месяц';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'месяца';
    return 'месяцев';
  }

  Widget _buildLoadFromInstallerButton(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _loadInitialDataFromInstaller,
      icon: const Icon(Icons.cloud_download_outlined, size: 20),
      label: const Text('Загрузить данные от установщика'),
      style: OutlinedButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  Widget _buildCarInfoCard(BuildContext context) {
    final c = widget.car;
    return Card(
      elevation: 0,
      color: HubTheme.panelOf(context),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: HubTheme.subtleFillOf(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.directions_car_outlined, color: HubTheme.textOf(context), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    c.getDisplayName(),
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _infoRow('Гос. номер', c.licensePlate.isNotEmpty ? c.licensePlate : '—'),
            _infoRow('VIN', c.vin.isNotEmpty ? c.vin : '—'),
            _infoRow('Марка', c.brand.isNotEmpty ? c.brand : '—'),
            _infoRow('Модель', c.model.isNotEmpty ? c.model : '—'),
            _buildMileageRow(context),
          ],
        ),
      ),
    );
  }

  Widget _buildMileageRow(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text('Текущий пробег', style: TextStyle(color: HubTheme.mutedTextOf(context), fontSize: 13.5)),
          ),
          Expanded(
            child: Text(
              _df.mileage(_currentMileage),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: HubTheme.textOf(context)),
            ),
          ),
          IconButton(
            tooltip: 'Обновить пробег сейчас',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: _isMileageRefreshing
                ? null
                : () => _refreshMileageFromServer(force: true),
            icon: _isMileageRefreshing
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: scheme.primary,
                    ),
                  )
                : Icon(Icons.refresh, size: 19, color: HubTheme.mutedTextOf(context)),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: TextStyle(color: HubTheme.mutedTextOf(context), fontSize: 13.5))),
          Expanded(child: Text(value, style: TextStyle(fontSize: 14, color: HubTheme.textOf(context)))),
        ],
      ),
    );
  }

  /// Интервал для расчёта: пользовательский → масло из авто → константа.
  int _effectiveIntervalKm(String componentId) {
    return ServiceIntervalStore.resolveIntervalKm(
      widget.car,
      componentId,
      _componentIntervalKm,
    );
  }

  Widget _buildComponentCard(_ComponentDef c) {
    final color = Theme.of(context).colorScheme.primary;
    final trackingDisabled = _componentTrackingDisabled[c.id] == true;
    final lastMileageRaw = _componentLastMileage[c.id];
    final lastDateStr = _componentLastDate[c.id];
    final hasDate = lastDateStr != null && lastDateStr.isNotEmpty;
    final timeOnly = _isTimeOnlyReplacementDialog(c.id);
    final timeScheduled = _isTimeScheduledComponent(c.id);
    final cabinHybrid = c.id == 'cabin_filter';
    final hasData = (cabinHybrid || timeOnly)
        ? (hasDate || lastMileageRaw != null)
        : (lastMileageRaw != null);
    // Без записи о замене — считаем износ от пробега при установке трекера.
    final installBase =
        widget.car.initialOdometer > 0 ? widget.car.initialOdometer : null;
    final lastMileage = lastMileageRaw ?? (hasData ? null : installBase);
    final kmAgo =
        (lastMileage != null) ? (_currentMileage - lastMileage) : null;
    final partName = _componentName[c.id];
    final partArticle = _componentArticle[c.id];

    // Расчёт износа: по пробегу (для всех компонентов) и по времени (для «временных» компонентов).
    final intervalKm = _effectiveIntervalKm(c.id);
    double wearKm = 0;
    if (intervalKm > 0 && lastMileage != null) {
      final kmSince = (_currentMileage - lastMileage).clamp(0, intervalKm * 2);
      wearKm = kmSince / intervalKm;
    }

    final lastDate = _parseComponentDateString(lastDateStr);
    double wearTime = 0;
    if (lastDate != null) {
      final days = DateTime.now().difference(lastDate).inDays;
      final intervalDays = _timeIntervalDays(c.id);
      if (intervalDays > 0 && days >= 0) {
        final d = days.clamp(0, intervalDays * 2);
        wearTime = d / intervalDays;
      }
    }

    double progress;
    if (trackingDisabled) {
      progress = 0;
    } else if (cabinHybrid) {
      if (wearKm > 0 && wearTime > 0) {
        progress = wearKm > wearTime ? wearKm : wearTime;
      } else if (wearKm > 0) {
        progress = wearKm;
      } else if (wearTime > 0) {
        progress = wearTime;
      } else {
        progress = 0;
      }
    } else if (timeScheduled && wearTime > 0) {
      progress = wearTime;
    } else if (wearKm > 0) {
      progress = wearKm;
    } else if (wearTime > 0) {
      progress = wearTime;
    } else {
      progress = 0;
    }
    final clampedProgress = progress.clamp(0.0, 1.0);
    final overdueKm = (intervalKm > 0 && kmAgo != null && kmAgo > intervalKm)
        ? (kmAgo - intervalKm)
        : 0;
    final estimatedFromInstall = !hasData && lastMileage != null;

    String subtitle;
    if (trackingDisabled) {
      subtitle = 'Слежение отключено — узел отсутствует или не обслуживается';
    } else if (hasData) {
      final parts = <String>[];
      if (cabinHybrid) {
        if (kmAgo != null && kmAgo >= 0) {
          parts.add('Заменено ${_df.mileage(kmAgo)} назад');
        } else if (lastMileage != null) {
          parts.add('Пробег при замене: ${_df.mileage(lastMileage)}');
        }
        if (hasDate) {
          parts.add('Дата: $lastDateStr');
        }
        if (intervalKm > 0 && kmAgo != null) {
          if (kmAgo > intervalKm) {
            parts.add('Перепробег ${_df.mileage(kmAgo - intervalKm)}');
          } else {
            final untilNext = math.max(0, intervalKm - kmAgo);
            parts.add('Следующая по пробегу через ${_df.mileage(untilNext)}');
          }
        }
        parts.add(_formatIntervalLabel(c));
      } else if (timeScheduled) {
        if (hasDate) {
          parts.add('Дата замены: $lastDateStr');
        }
        if (lastMileage != null && !hasDate) {
          if (kmAgo != null && kmAgo >= 0) {
            parts.add('Заменено ${_df.mileage(kmAgo)} назад');
          } else {
            parts.add('Пробег при замене: ${_df.mileage(lastMileage)}');
          }
        }
        parts.add(_formatIntervalLabel(c));
      } else {
        if (kmAgo != null && kmAgo >= 0) {
          parts.add('Заменено ${_df.mileage(kmAgo)} назад');
        } else if (lastMileage != null) {
          parts.add('Пробег при замене: ${_df.mileage(lastMileage)}');
        }
        if (hasDate) {
          parts.add('Дата: $lastDateStr');
        }
        if (intervalKm > 0 && kmAgo != null) {
          if (kmAgo > intervalKm) {
            parts.add('Перепробег ${_df.mileage(kmAgo - intervalKm)} (интервал ${_df.mileage(intervalKm)})');
          } else {
            final untilNext = math.max(0, intervalKm - kmAgo);
            parts.add('Следующая замена через ${_df.mileage(untilNext)} (интервал ${_df.mileage(intervalKm)})');
          }
        } else {
          parts.add(_formatIntervalLabel(c));
        }
      }
      subtitle = parts.join(' · ');
      if (_componentEstimated[c.id] == true) {
        subtitle =
            'Оценка (не помню дату) · $subtitle · уточните реальную замену';
      }
    } else if (estimatedFromInstall) {
      if (overdueKm > 0) {
        subtitle =
            'Оценка с установки трекера · перепробег ~${_df.mileage(overdueKm)} · укажите реальную замену';
      } else {
        final untilNext =
            intervalKm > 0 && kmAgo != null ? math.max(0, intervalKm - kmAgo) : null;
        subtitle = untilNext != null
            ? 'Оценка с установки трекера · ~${_df.mileage(untilNext)} до ориентира · укажите реальную замену'
            : 'Оценка с установки трекера · укажите дату/пробег замены';
      }
    } else {
      if (timeOnly) {
        subtitle = 'Данные не внесены. Нажмите, чтобы указать дату последней замены.';
      } else if (cabinHybrid) {
        subtitle =
            'Данные не внесены. Укажите пробег при последней замене и при желании дату (${_df.mileage(15000)} или раз в год).';
      } else {
        subtitle = 'Данные не внесены. Нажмите, чтобы указать пробег и дату последней замены.';
      }
    }
    final barColor = overdueKm > 0 || clampedProgress >= 0.92
        ? color
        : (clampedProgress >= 0.72 ? HubTheme.statusWarn : HubTheme.statusOk);
    final iconColor = trackingDisabled
        ? HubTheme.mutedTextOf(context).withValues(alpha: 0.45)
        : (overdueKm > 0 ? color : HubTheme.textOf(context));
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: trackingDisabled
            ? HubTheme.subtleFillOf(context).withValues(alpha: 0.5)
            : HubTheme.subtleFillOf(context).withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: overdueKm > 0
              ? color.withValues(alpha: 0.25)
              : HubTheme.hairlineOf(context),
        ),
      ),
      child: InkWell(
        onTap: trackingDisabled ? null : () => _showSetLastReplacementDialog(c),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: HubTheme.panelOf(context),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(c.icon, color: iconColor, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      c.title,
                      maxLines: 2,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                        color: trackingDisabled
                            ? HubTheme.mutedTextOf(context)
                            : HubTheme.textOf(context),
                      ),
                    ),
                  ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    icon: Icon(
                      trackingDisabled
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                      color: HubTheme.mutedTextOf(context),
                    ),
                    onPressed: () => _toggleComponentTracking(c),
                    tooltip: trackingDisabled
                        ? 'Включить слежение за износом'
                        : 'Отключить слежение (узла нет в авто)',
                  ),
                  if (!trackingDisabled && hasData)
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      icon: Icon(Icons.edit_outlined, size: 19, color: HubTheme.mutedTextOf(context)),
                      onPressed: () => _showSetLastReplacementDialog(c),
                      tooltip: 'Изменить данные о замене',
                    )
                  else if (!trackingDisabled)
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      icon: Icon(Icons.add_circle_outline, size: 19, color: HubTheme.mutedTextOf(context)),
                      onPressed: () => _showSetLastReplacementDialog(c),
                      tooltip: 'Указать замену',
                    ),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                    icon: Icon(
                      Icons.tune,
                      size: 19,
                      color: (_componentIntervalKm.containsKey(c.id) ||
                              _componentIntervalDays.containsKey(c.id))
                          ? color
                          : HubTheme.mutedTextOf(context),
                    ),
                    onPressed: () => _showEditIntervalDialog(c),
                    tooltip: 'Изменить интервал',
                  ),
                ],
              ),
              if (!trackingDisabled && (hasData || estimatedFromInstall)) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 5,
                    value: clampedProgress,
                    backgroundColor: HubTheme.panelOf(context),
                    valueColor: AlwaysStoppedAnimation<Color>(barColor),
                  ),
                ),
              ],
              if (!trackingDisabled && overdueKm > 0) ...[
                const SizedBox(height: 6),
                _OverdueKmStrip(overdueKm: overdueKm),
              ],
              if ((partName != null && partName.trim().isNotEmpty) ||
                  (partArticle != null && partArticle.trim().isNotEmpty)) ...[
                const SizedBox(height: 8),
                if (partName != null && partName.trim().isNotEmpty)
                  Text(
                    'Название: $partName',
                    style: TextStyle(fontSize: 12, color: HubTheme.textOf(context), height: 1.35),
                  ),
                if (partArticle != null && partArticle.trim().isNotEmpty)
                  Text(
                    'Артикул: $partArticle',
                    style: TextStyle(fontSize: 12, color: HubTheme.textOf(context), height: 1.35),
                  ),
              ],
              const SizedBox(height: 6),
              ...subtitle
                  .split(' · ')
                  .where((s) => s.trim().isNotEmpty)
                  .map(
                    (line) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        line.trim(),
                        style: TextStyle(
                          fontSize: 12,
                          color: HubTheme.mutedTextOf(context),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refreshData() async {
    setState(() => _isLoading = true);
    await _loadOverrides();
    await _loadHiddenRecommendations();
    await _loadComponentMileage();
    await _loadComponentDates();
    await _loadComponentEstimated();
    await _loadComponentMeta();
    await _loadComponentIntervals();
    await _loadVoltageHistory();
    await Future.delayed(const Duration(milliseconds: 500));
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _loadOverrides() async {
    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: widget.car.id,
      fallbackBaseMileage: widget.car.currentMileage,
    );
    final satelliteKm = await VirtualOdometerService.getSatelliteDeltaKm(widget.car.id);
    if (mounted) {
      setState(() {
        _currentMileage = effective;
        _satelliteDeltaKm = satelliteKm;
      });
    }
  }

  void _startMileageAutoRefresh() {
    _mileageRefreshTimer?.cancel();
    _mileageRefreshTimer = Timer.periodic(
      OdometerRefreshCoordinator.uiTickInterval,
      (_) async {
        if (!TelemetryPollGate.appInForeground) return;
        await _refreshMileageFromServer();
      },
    );
  }

  Future<void> _refreshMileageFromServer({bool force = false}) async {
    if (!mounted || widget.car.id <= 0) return;
    if (_isMileageRefreshing) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount || widget.car.isTestCar) {
      // Локальный пересчёт без сети — экран «Сервис» не должен зависать у тестеров.
      final effective = await VirtualOdometerService.getEffectiveMileage(
        carId: widget.car.id,
        fallbackBaseMileage: widget.car.currentMileage,
      );
      final satelliteKm =
          await VirtualOdometerService.getSatelliteDeltaKm(widget.car.id);
      if (!mounted) return;
      setState(() {
        _currentMileage = effective;
        _satelliteDeltaKm = satelliteKm;
      });
      return;
    }
    setState(() => _isMileageRefreshing = true);
    final before = _currentMileage;
    try {
      final effective = await OdometerRefreshCoordinator.syncWithServerIfDue(
        auth: auth,
        carId: widget.car.id,
        fallbackMileage: widget.car.currentMileage,
        force: force,
        // Вкладка «Сервис» не должна тянуть /track — это зависание на слабой сети.
        allowTrackCatchup: false,
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () => null,
      );
      final satelliteKm =
          await VirtualOdometerService.getSatelliteDeltaKm(widget.car.id);
      if (mounted && effective != null) {
        setState(() {
          _currentMileage = effective;
          _satelliteDeltaKm = satelliteKm;
        });
        if (force && mounted && effective != before) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Пробег обновлён: ${_df.mileage(effective)}'),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (_) {
      if (force && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось обновить пробег. Повторите позже.'),
            duration: Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isMileageRefreshing = false);
    }
  }

  @override
  void dispose() {
    _mileageRefreshTimer?.cancel();
    super.dispose();
  }
}

/// Полоска перепробега: тёмно-серая, «перепробег» слева, «! N км» справа.
class _OverdueKmStrip extends StatelessWidget {
  const _OverdueKmStrip({required this.overdueKm});

  final int overdueKm;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          const Text(
            'перепробег',
            style: TextStyle(
              color: Color(0xFFE8E8E8),
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              height: 1.0,
            ),
          ),
          const Spacer(),
          Text(
            '!  ${DistanceFormat.of(context).mileage(overdueKm)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}
