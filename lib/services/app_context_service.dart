import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/car.dart';
import '../models/repair_entry.dart';
import '../models/expense_entry.dart';
import '../models/refuel_entry.dart';
import '../utils/constants.dart';
import 'car_living_context_service.dart';
import 'conversation_intelligence.dart';
import 'economy_mileage_cache.dart';
import 'service_interval_store.dart';
import 'service_wear_calculator.dart';
import 'virtual_odometer_service.dart';

/// Собирает контекст приложения (ремонты, расходы, заправки) для отправки в AI
class AppContextService {
  /// Загрузить полный контекст по автомобилю для чата с ассистентом
  static Future<Map<String, dynamic>> loadContext(Car car) async {
    final prefs = await SharedPreferences.getInstance();
    final carId = car.id;

    // Ремонты (История)
    final repairsKey = '${AppConstants.repairsPrefix}$carId';
    final repairsList = prefs.getStringList(repairsKey);
    final repairs = <Map<String, dynamic>>[];
    if (repairsList != null) {
      for (final s in repairsList) {
        try {
          final map = jsonDecode(s) as Map<String, dynamic>;
          repairs.add(map);
        } catch (_) {}
      }
    }

    // Расходы по категориям (Экономика)
    final expensesByCategory = <String, List<Map<String, dynamic>>>{};
    for (final categoryId in AppConstants.expenseCategoryIds) {
      final key = '${AppConstants.expensesPrefix}${carId}_$categoryId';
      final list = prefs.getStringList(key);
      final items = <Map<String, dynamic>>[];
      if (list != null) {
        for (final s in list) {
          try {
            final map = jsonDecode(s) as Map<String, dynamic>;
            items.add(map);
          } catch (_) {}
        }
      }
      expensesByCategory[categoryId] = items;
    }

    // Заправки (Топливо)
    final refuelsKey = '${AppConstants.refuelsPrefix}$carId';
    final refuelsList = prefs.getStringList(refuelsKey);
    final refuels = <Map<String, dynamic>>[];
    if (refuelsList != null) {
      for (final s in refuelsList) {
        try {
          final map = jsonDecode(s) as Map<String, dynamic>;
          refuels.add(map);
        } catch (_) {}
      }
    }

    // Состояние компонентов обслуживания (пробег при последней замене + интервал для расчёта «осталось до замены»)
    final mileageKey = 'car_${carId}_${AppConstants.componentMileageSuffix}';
    final mileageJson = prefs.getString(mileageKey);
    final lastMileageByComponent = mileageJson != null
        ? Map<String, dynamic>.from(jsonDecode(mileageJson) as Map)
        : <String, dynamic>{};

    final dateKey = 'car_${carId}_${AppConstants.componentDateSuffix}';
    final dateJson = prefs.getString(dateKey);
    final lastDateByComponent = dateJson != null
        ? Map<String, dynamic>.from(jsonDecode(dateJson) as Map)
        : <String, dynamic>{};

    final nameKey = 'car_${carId}_${AppConstants.componentNameSuffix}';
    final nameJson = prefs.getString(nameKey);
    final nameByComponent = nameJson != null
        ? Map<String, dynamic>.from(jsonDecode(nameJson) as Map)
        : <String, dynamic>{};

    final articleKey = 'car_${carId}_${AppConstants.componentArticleSuffix}';
    final articleJson = prefs.getString(articleKey);
    final articleByComponent = articleJson != null
        ? Map<String, dynamic>.from(jsonDecode(articleJson) as Map)
        : <String, dynamic>{};

    // Текущий пробег учитывает виртуальный одометр (base + GPS-дельта).
    final currentMileage = await VirtualOdometerService.getEffectiveMileage(
      carId: carId,
      fallbackBaseMileage: car.currentMileage,
    );
    final ownerName =
        (prefs.getString('car_${carId}_${AppConstants.ownerNameSuffix}') ?? '')
            .trim();
    final carGender = (prefs.getString('car_${carId}_car_gender') ?? '')
        .trim()
        .toLowerCase();
    final lastVoltageV = (prefs.getString('car_${carId}_last_voltage_v') ?? '')
        .trim();
    final movementStatus =
        (prefs.getString('car_${carId}_movement_status') ?? '').trim();
    final lastIgnitionOn = prefs.getBool('car_${carId}_last_ignition_on');
    final lastSpeedStr =
        (prefs.getString('car_${carId}_last_speed_kmh') ?? '').trim();
    final lastTelemetryTs =
        (prefs.getString('car_${carId}_last_telemetry_ts') ?? '').trim();
    final lastAddress = (prefs.getString('car_${carId}_last_address') ?? '')
        .trim();
    final intervalKmOverrides = ServiceIntervalStore.readIntervalKm(prefs, carId);
    final intervalDaysOverrides =
        ServiceIntervalStore.readIntervalDays(prefs, carId);
    // Погода в точке последнего GPS (кэш с бэкенда / карты / телеметрии).
    Map<String, dynamic>? weatherSnap;
    final wxRaw = prefs.getString('car_${carId}_weather_snapshot');
    if (wxRaw != null && wxRaw.isNotEmpty) {
      try {
        final m = Map<String, dynamic>.from(jsonDecode(wxRaw) as Map);
        final at = DateTime.tryParse(m['fetched_at']?.toString() ?? '');
        if (at != null &&
            DateTime.now().difference(at) <= const Duration(hours: 4)) {
          weatherSnap = m;
        }
      } catch (_) {}
    }

    final components = <Map<String, dynamic>>[];
    for (final id in AppConstants.serviceComponentIds) {
      final lastKm = lastMileageByComponent[id];
      final intervalKm = ServiceIntervalStore.resolveIntervalKm(
        car,
        id,
        intervalKmOverrides,
      );
      components.add({
        'id': id,
        'last_replaced_km': lastKm is int ? lastKm : null,
        'last_replaced_date': lastDateByComponent[id]?.toString(),
        'name': nameByComponent[id]?.toString(),
        'article': articleByComponent[id]?.toString(),
        'interval_km': intervalKm,
        'interval_days': ServiceIntervalStore.resolveIntervalDays(
          id,
          intervalDaysOverrides,
        ),
      });
    }

    final living = await CarLivingContextService.buildLivingContext(
      car: car,
      prefs: prefs,
    );

    return {
      'car': {
        'id': car.id,
        'display_name': car.getDisplayName(),
        'brand': car.brand,
        'model': car.model,
        'license_plate': car.licensePlate,
        'personality_name': car.personalityName,
        'personality_type': car.personalityType,
        if (ownerName.isNotEmpty) 'owner_name': ownerName,
        if (carGender.isNotEmpty && carGender != 'unknown') 'car_gender': carGender,
        'supply_voltage_v': car.supplyVoltageV,
        'current_mileage': currentMileage,
        'oil_change_interval': ServiceIntervalStore.resolveIntervalKm(
          car,
          'oil',
          intervalKmOverrides,
        ),
        'maintenance_interval': car.maintenanceInterval,
        if (lastVoltageV.isNotEmpty) 'last_voltage_v': lastVoltageV,
        if (movementStatus.isNotEmpty) 'movement_status': movementStatus,
        if (lastIgnitionOn != null) 'last_ignition_on': lastIgnitionOn,
        if (lastSpeedStr.isNotEmpty) 'last_speed_kmh': lastSpeedStr,
        if (lastTelemetryTs.isNotEmpty) 'last_telemetry_ts': lastTelemetryTs,
        if (lastAddress.isNotEmpty) 'last_address': lastAddress,
      },
      'repairs': repairs,
      'expenses_by_category': expensesByCategory,
      'refuels': refuels,
      'service_components': components,
      if (weatherSnap != null) 'weather': weatherSnap,
      if (living.isNotEmpty) 'living_context': living,
      'conversation': await ConversationIntelligence.contextMap(
        prefs: prefs,
        carId: carId,
        mileage: currentMileage,
        voltage: lastVoltageV,
        movement: movementStatus,
        hasTracker: (car.deviceId).trim().isNotEmpty,
        tariffName:
            (prefs.getString(AppConstants.subscriptionTariffNameKey) ?? '').trim(),
        weather: weatherSnap,
        refuels: refuels,
        oilMileageMissing: lastMileageByComponent['oil'] == null,
      ),
      'subscription': {
        'status': prefs.getString(AppConstants.subscriptionStatusKey) ?? '',
        'days_left': prefs.getInt(AppConstants.subscriptionDaysLeftKey),
        'is_active': prefs.getBool(AppConstants.subscriptionActiveKey) ?? true,
        'is_blocked': prefs.getBool(AppConstants.subscriptionBlockedKey) ?? false,
        'paid_until': prefs.getString(AppConstants.subscriptionPaidUntilKey) ?? '',
        'pay_url': prefs.getString(AppConstants.subscriptionPayUrlKey) ??
            AppConstants.subscriptionPayLandingUrl,
        'amount_rub': prefs.getDouble(AppConstants.subscriptionAmountKey),
      },
    };
  }

  static Future<void> setComponentMeta(
    int carId,
    String componentId, {
    String? name,
    String? article,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (name != null) {
      final key = 'car_${carId}_${AppConstants.componentNameSuffix}';
      final json = prefs.getString(key);
      final map = json != null
          ? Map<String, dynamic>.from(jsonDecode(json) as Map)
          : <String, dynamic>{};
      final v = name.trim();
      if (v.isEmpty) {
        map.remove(componentId);
      } else {
        map[componentId] = v;
      }
      await prefs.setString(key, jsonEncode(map));
    }
    if (article != null) {
      final key = 'car_${carId}_${AppConstants.componentArticleSuffix}';
      final json = prefs.getString(key);
      final map = json != null
          ? Map<String, dynamic>.from(jsonDecode(json) as Map)
          : <String, dynamic>{};
      final v = article.trim();
      if (v.isEmpty) {
        map.remove(componentId);
      } else {
        map[componentId] = v;
      }
      await prefs.setString(key, jsonEncode(map));
    }
  }

  static Future<void> setComponentReplacementDateDdMmYyyy(
    int carId,
    String componentId,
    String dateDdMmYyyy,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${carId}_${AppConstants.componentDateSuffix}';
    final json = prefs.getString(key);
    final map = json != null
        ? Map<String, dynamic>.from(jsonDecode(json) as Map)
        : <String, dynamic>{};
    final v = dateDdMmYyyy.trim();
    if (v.isEmpty) {
      map.remove(componentId);
    } else {
      map[componentId] = v;
    }
    await prefs.setString(key, jsonEncode(map));
    if (v.isNotEmpty) {
      await setComponentEstimated(carId, componentId, estimated: false);
    }
  }

  static Map<String, bool> readComponentEstimatedMap(
    SharedPreferences prefs,
    int carId,
  ) {
    final raw =
        prefs.getString('car_${carId}_${AppConstants.componentEstimatedSuffix}');
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      return map.map((k, v) => MapEntry(k, v == true || v == 'true' || v == 1));
    } catch (_) {
      return {};
    }
  }

  static bool isComponentEstimated(
    SharedPreferences prefs,
    int carId,
    String componentId,
  ) {
    return readComponentEstimatedMap(prefs, carId)[componentId] == true;
  }

  static Future<void> setComponentEstimated(
    int carId,
    String componentId, {
    required bool estimated,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${carId}_${AppConstants.componentEstimatedSuffix}';
    final map = readComponentEstimatedMap(prefs, carId);
    if (estimated) {
      map[componentId] = true;
    } else {
      map.remove(componentId);
    }
    if (map.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, jsonEncode(map));
    }
  }

  static Map<String, bool> readComponentTrackingDisabledMap(
    SharedPreferences prefs,
    int carId,
  ) {
    final raw = prefs.getString(
      'car_${carId}_${AppConstants.componentTrackingDisabledSuffix}',
    );
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      return map.map((k, v) => MapEntry(k, v == true || v == 'true' || v == 1));
    } catch (_) {
      return {};
    }
  }

  static bool isComponentTrackingEnabled(
    SharedPreferences prefs,
    int carId,
    String componentId,
  ) {
    return readComponentTrackingDisabledMap(prefs, carId)[componentId] != true;
  }

  static Future<void> setComponentTrackingEnabled(
    int carId,
    String componentId, {
    required bool enabled,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${carId}_${AppConstants.componentTrackingDisabledSuffix}';
    final map = readComponentTrackingDisabledMap(prefs, carId);
    if (enabled) {
      map.remove(componentId);
    } else {
      map[componentId] = true;
    }
    if (map.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, jsonEncode(map));
    }
  }

  static String _fmtDdMmYyyy(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  /// «Не помню — начать сейчас»: база = текущий пробег / сегодня, флаг estimated.
  static Future<void> applyServiceBaselineNow({
    required int carId,
    required String componentId,
    required int currentMileage,
  }) async {
    await markComponentReplaced(carId, componentId, currentMileage);
    await setComponentEstimated(carId, componentId, estimated: true);
  }

  /// «Ориентир»: середина типичного интервала, без жёсткой просрочки.
  static Future<void> applyServiceBaselineMidCycle({
    required Car car,
    required String componentId,
    required int currentMileage,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final kmOverrides = ServiceIntervalStore.readIntervalKm(prefs, car.id);
    final daysOverrides = ServiceIntervalStore.readIntervalDays(prefs, car.id);
    final intervalKm = ServiceWearCalculator.effectiveIntervalKm(
      car,
      componentId,
      intervalKmOverrides: kmOverrides,
    );
    final halfKm = (intervalKm * 0.5).round().clamp(0, intervalKm);
    final baselineKm =
        (currentMileage - halfKm).clamp(0, currentMileage);

    final mileageKey = 'car_${car.id}_${AppConstants.componentMileageSuffix}';
    final dateKey = 'car_${car.id}_${AppConstants.componentDateSuffix}';
    final mileageJson = prefs.getString(mileageKey);
    final mileageMap = mileageJson != null
        ? Map<String, dynamic>.from(jsonDecode(mileageJson) as Map)
        : <String, dynamic>{};
    mileageMap[componentId] = baselineKm;
    await prefs.setString(mileageKey, jsonEncode(mileageMap));

    final halfDays =
        (ServiceWearCalculator.timeIntervalDays(
                  componentId,
                  intervalDaysOverrides: daysOverrides,
                ) *
                0.5)
            .round()
            .clamp(30, 365 * 4);
    final approxDate =
        DateTime.now().subtract(Duration(days: halfDays));
    final dateJson = prefs.getString(dateKey);
    final dateMap = dateJson != null
        ? Map<String, dynamic>.from(jsonDecode(dateJson) as Map)
        : <String, dynamic>{};
    dateMap[componentId] = _fmtDdMmYyyy(approxDate);
    await prefs.setString(dateKey, jsonEncode(dateMap));
    await setComponentEstimated(car.id, componentId, estimated: true);
  }

  /// Заполнить демо-данные для тестовой машины (если ещё не заполняли)
  static Future<void> ensureDemoData(Car car) async {
    if (!car.isTestCar) return;
    final prefs = await SharedPreferences.getInstance();
    // v6 — жёстко Toyota Camry «Ласточка» (без Jeep/Малыш из старых prefs / id=1).
    final demoFlagKey = 'demo_seeded_v6_car_${car.id}';
    final alreadySeeded = prefs.getBool(demoFlagKey) ?? false;
    if (alreadySeeded) return;

    await _clearLocalDemoSeedData(prefs, car.id);

    final today = DateTime.now();
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

    // Карточка авто — только вымышленные демо-поля, не из админки.
    await prefs.setString('car_${car.id}_nickname', 'Ласточка');
    await prefs.setString('car_${car.id}_brand', 'Toyota');
    await prefs.setString('car_${car.id}_model', 'Camry');
    await prefs.setString('car_${car.id}_generation', 'XV70');
    await prefs.setString('car_${car.id}_vin', 'XTKAMRYDEMO00001');
    await prefs.setString('car_${car.id}_license_plate', 'А777ЛА777');
    await prefs.setString('car_${car.id}_color', 'Чёрный металлик');
    await prefs.setString('car_${car.id}_personality_name', 'Ласточка');
    await prefs.setString('car_${car.id}_personality_type', 'care');
    final existingGender =
        (prefs.getString('car_${car.id}_car_gender') ?? '').trim();
    if (existingGender.isEmpty) {
      await prefs.setString('car_${car.id}_car_gender', 'female');
    }
    await prefs.setString(
      'car_${car.id}_${AppConstants.avatarSuffix}',
      AppConstants.avatarSwallow,
    );
    // Убираем фото Jeep/Малыша, если когда-то сохранилось в prefs.
    await prefs.remove('car_${car.id}_${AppConstants.avatarPhotoPathSuffix}');
    await prefs.setInt('car_${car.id}_year', car.year ?? 2019);
    await VirtualOdometerService.setManualBaseMileage(
      carId: car.id,
      baseMileage: car.currentMileage,
    );

    // Расходы «Ласточки»
    final demoExpenses = <ExpenseEntry>[
      ExpenseEntry(
        id: 'e1',
        categoryId: 'fuel',
        date: fmt(today.subtract(const Duration(days: 2))),
        amountRub: 4100,
        note: 'АИ-95 · 52 л · Яндекс Заправки',
      ),
      ExpenseEntry(
        id: 'e2',
        categoryId: 'fuel',
        date: fmt(today.subtract(const Duration(days: 9))),
        amountRub: 3850,
        note: 'АИ-95 · 48 л · Лукойл',
      ),
      ExpenseEntry(
        id: 'e3',
        categoryId: 'fuel',
        date: fmt(today.subtract(const Duration(days: 18))),
        amountRub: 3600,
        note: 'АИ-95 · 45 л · Shell',
      ),
      ExpenseEntry(
        id: 'e4',
        categoryId: 'insurance',
        date: fmt(today.subtract(const Duration(days: 40))),
        amountRub: 24500,
        note: 'КАСКО Toyota Camry · год',
      ),
      ExpenseEntry(
        id: 'e5',
        categoryId: 'insurance',
        date: fmt(today.subtract(const Duration(days: 55))),
        amountRub: 9800,
        note: 'ОСАГО',
      ),
      ExpenseEntry(
        id: 'e6',
        categoryId: 'parking',
        date: fmt(today.subtract(const Duration(days: 1))),
        amountRub: 350,
        note: 'Парковка ТЦ Авиапарк',
      ),
      ExpenseEntry(
        id: 'e7',
        categoryId: 'parking',
        date: fmt(today.subtract(const Duration(days: 6))),
        amountRub: 200,
        note: 'Городская парковка',
      ),
      ExpenseEntry(
        id: 'e8',
        categoryId: 'maintenance',
        date: fmt(today.subtract(const Duration(days: 35))),
        amountRub: 18900,
        note: 'ТО: масло 0W-20, фильтры, диагностика',
      ),
      ExpenseEntry(
        id: 'e9',
        categoryId: 'toll_roads',
        date: fmt(today.subtract(const Duration(days: 4))),
        amountRub: 1200,
        note: 'М-11 Москва — Тверь',
      ),
      ExpenseEntry(
        id: 'e10',
        categoryId: 'taxes',
        date: fmt(today.subtract(const Duration(days: 80))),
        amountRub: 7200,
        note: 'Транспортный налог',
      ),
      ExpenseEntry(
        id: 'e11',
        categoryId: 'fines',
        date: fmt(today.subtract(const Duration(days: 14))),
        amountRub: 500,
        note: 'Штраф · превышение 20–40 км/ч',
      ),
      ExpenseEntry(
        id: 'e12',
        categoryId: 'maintenance',
        date: fmt(today.subtract(const Duration(days: 3))),
        amountRub: 900,
        note: 'Комплексная мойка',
      ),
    ];

    for (final e in demoExpenses) {
      final key = '${AppConstants.expensesPrefix}${car.id}_${e.categoryId}';
      final list = prefs.getStringList(key) ?? [];
      list.add(jsonEncode(e.toJson()));
      await prefs.setStringList(key, list);
    }

    final demoRefuels = <RefuelEntry>[
      RefuelEntry(
        id: 'r1',
        date: fmt(today.subtract(const Duration(days: 2))),
        place: 'Яндекс Заправки',
        volumeLiters: 52,
        costRub: 4100,
        mileageKm: car.currentMileage - 280,
      ),
      RefuelEntry(
        id: 'r2',
        date: fmt(today.subtract(const Duration(days: 9))),
        place: 'Лукойл',
        volumeLiters: 48,
        costRub: 3850,
        mileageKm: car.currentMileage - 950,
      ),
      RefuelEntry(
        id: 'r3',
        date: fmt(today.subtract(const Duration(days: 18))),
        place: 'Shell',
        volumeLiters: 45,
        costRub: 3600,
        mileageKm: car.currentMileage - 1800,
      ),
    ];
    final refuelsKey = '${AppConstants.refuelsPrefix}${car.id}';
    final refuelsList = <String>[];
    for (final r in demoRefuels) {
      refuelsList.add(jsonEncode(r.toJson()));
    }
    await prefs.setStringList(refuelsKey, refuelsList);

    final repairsKey = '${AppConstants.repairsPrefix}${car.id}';
    final demoRepairs = <RepairEntry>[
      RepairEntry(
        id: 'srv1',
        date: fmt(today.subtract(const Duration(days: 35))),
        mileage: car.currentMileage - 2100,
        station: 'Тойота Центр Лосиный Остров',
        services: [
          RepairServiceItem(name: 'Плановое ТО', cost: 6500),
          RepairServiceItem(name: 'Замена масла двигателя', cost: 4200),
        ],
        parts: [
          RepairServiceItem(name: 'Масляный фильтр оригинал', cost: 1800),
          RepairServiceItem(name: 'Салонный фильтр', cost: 2400),
          RepairServiceItem(name: 'Воздушный фильтр', cost: 4000),
        ],
        cost: 18900,
        isManual: true,
      ),
      RepairEntry(
        id: 'srv2',
        date: fmt(today.subtract(const Duration(days: 120))),
        mileage: car.currentMileage - 8200,
        station: 'Bosch Service',
        services: [
          RepairServiceItem(name: 'Замена передних колодок', cost: 5500),
        ],
        parts: [
          RepairServiceItem(name: 'Колодки передние TRW', cost: 4800),
        ],
        cost: 10300,
        isManual: true,
      ),
      RepairEntry(
        id: 'srv3',
        date: fmt(today.subtract(const Duration(days: 200))),
        mileage: car.currentMileage - 15500,
        station: 'Шинный центр',
        services: [
          RepairServiceItem(name: 'Сезонная смена шин + балансировка', cost: 3500),
        ],
        cost: 3500,
        isManual: true,
      ),
      RepairEntry(
        id: 'srv4',
        date: fmt(today.subtract(const Duration(days: 280))),
        mileage: car.currentMileage - 22000,
        station: 'Детейлинг Studio',
        services: [
          RepairServiceItem(name: 'Полировка кузова', cost: 12000),
        ],
        cost: 12000,
        isManual: true,
      ),
    ];
    final repairsList = <String>[];
    for (final r in demoRepairs) {
      repairsList.add(jsonEncode(r.toJson()));
    }
    await prefs.setStringList(repairsKey, repairsList);

    // Сервис: замены и даты
    final m = car.currentMileage;
    final compMileageKey =
        'car_${car.id}_${AppConstants.componentMileageSuffix}';
    final compMap = <String, dynamic>{
      'oil': m - 2100,
      'oil_filter': m - 2100,
      'cabin_filter': m - 2100,
      'air_filter': m - 2100,
      'brakes_front': m - 8200,
      'brakes_rear': m - 14000,
      'brake_discs_front': m - 28000,
      'brake_discs_rear': m - 32000,
      'brake_fluid': m - 18000,
      'spark_plugs': m - 25000,
      'atf': m - 40000,
      'coolant': m - 35000,
      'wipers': m - 6000,
      'battery': m - 45000,
      'tires': m - 15500,
      'timing_belt': m - 60000,
      'accessory_belt': m - 30000,
    };
    await prefs.setString(compMileageKey, jsonEncode(compMap));

    final compDateKey = 'car_${car.id}_${AppConstants.componentDateSuffix}';
    final dateMap = <String, String>{
      'oil': fmt(today.subtract(const Duration(days: 35))),
      'cabin_filter': fmt(today.subtract(const Duration(days: 35))),
      'air_filter': fmt(today.subtract(const Duration(days: 35))),
      'brakes_front': fmt(today.subtract(const Duration(days: 120))),
      'wipers': fmt(today.subtract(const Duration(days: 90))),
      'battery': fmt(today.subtract(const Duration(days: 400))),
      'tires': fmt(today.subtract(const Duration(days: 200))),
    };
    await prefs.setString(compDateKey, jsonEncode(dateMap));

    // Чат: короткая история с Ласточкой
    try {
      final chatKey = '${AppConstants.chatHistoryPrefix}car_${car.id}';
      final chatMsgs = <Map<String, dynamic>>[
        {
          'id': 'demo_c1',
          't': 'Привет! Я Ласточка — твоя Toyota Camry. Могу напомнить про ТО, расходы и поездки.',
          'u': false,
          'ts': today.subtract(const Duration(days: 1, hours: 2)).toIso8601String(),
          'e': 'care',
        },
        {
          'id': 'demo_c2',
          't': 'Какой у нас пробег и когда меняли масло?',
          'u': true,
          'ts': today.subtract(const Duration(days: 1, hours: 1, minutes: 55)).toIso8601String(),
        },
        {
          'id': 'demo_c3',
          't':
              'Сейчас около ${car.currentMileage} км. Масло меняли ~35 дней назад на ТО — запас по интервалу ещё хороший.',
          'u': false,
          'ts': today.subtract(const Duration(days: 1, hours: 1, minutes: 54)).toIso8601String(),
          'e': 'joy',
        },
        {
          'id': 'demo_c4',
          't': 'Нам пора заглянуть в экономику: заправки и КАСКО уже в истории. Если что — спроси «сколько потратили на топливо».',
          'u': false,
          'ts': today.subtract(const Duration(hours: 5)).toIso8601String(),
          'e': 'care',
        },
      ];
      await prefs.setString(chatKey, jsonEncode(chatMsgs));
    } catch (_) {}

    // Гараж: пара локальных постов
    try {
      const postsKey = 'my_garage_posts_v1';
      final existing = prefs.getStringList(postsKey) ?? <String>[];
      final demoPosts = <String>[
        jsonEncode({
          'id': 'demo_post_lastochka_1',
          'createdAtIso': today.subtract(const Duration(days: 2)).toIso8601String(),
          'description':
              'Ласточка после ТО — масло свежее, салонный фильтр новый. Едет мягко 🖤',
          'imagePaths': <String>[],
          'likeCount': 3,
          'commentCount': 1,
          'isLiked': false,
          'isRemote': false,
          'isFavorite': false,
          'favoriteCount': 0,
        }),
        jsonEncode({
          'id': 'demo_post_lastochka_2',
          'createdAtIso': today.subtract(const Duration(days: 8)).toIso8601String(),
          'description':
              'Вечерний выезд по МКАД. Расход по бортовику ~8.2 л/100 — для Camry нормально.',
          'imagePaths': <String>[],
          'likeCount': 5,
          'commentCount': 0,
          'isLiked': true,
          'isRemote': false,
          'isFavorite': false,
          'favoriteCount': 1,
        }),
      ];
      // Не затираем пользовательские посты — добавляем демо в начало, если их ещё нет.
      final ids = existing.map((s) {
        try {
          return (jsonDecode(s) as Map)['id']?.toString();
        } catch (_) {
          return null;
        }
      }).toSet();
      final merged = <String>[
        for (final p in demoPosts)
          if (!ids.contains((jsonDecode(p) as Map)['id']?.toString())) p,
        ...existing,
      ];
      await prefs.setStringList(postsKey, merged);
    } catch (_) {}

    // Кеш «машина на карте» (центр Москвы)
    await prefs.setDouble('map_${car.id}_car_lat', 55.7558);
    await prefs.setDouble('map_${car.id}_car_lon', 37.6173);
    await prefs.setString(
      'car_${car.id}_movement_status',
      'Статус: Припаркован',
    );
    await prefs.setString('car_${car.id}_last_voltage_v', '12.45 V');
    await prefs.setBool('car_${car.id}_last_ignition_on', false);

    // Экономика: насыщенный демо-график пробега, чтобы блок был полезным сразу.
    final kmByDay = <DateTime, int>{};
    final odoEndByDay = <DateTime, int>{};
    final todayKey = DateTime(today.year, today.month, today.day);
    final dailyTemplate = <int>[
      0, 26, 44, 18, 57, 0, 63,
      71, 34, 0, 48, 52, 39, 88,
      24, 0, 61, 73, 47, 58, 0,
      92, 37, 41, 66, 28, 0, 54,
    ];
    var rollingOdo = car.currentMileage;
    for (var i = dailyTemplate.length - 1; i >= 0; i--) {
      final day = todayKey.subtract(Duration(days: i));
      final km = dailyTemplate[dailyTemplate.length - 1 - i];
      rollingOdo -= km;
    }
    for (var i = dailyTemplate.length - 1; i >= 0; i--) {
      final day = todayKey.subtract(Duration(days: i));
      final km = dailyTemplate[dailyTemplate.length - 1 - i];
      rollingOdo += km;
      kmByDay[day] = km;
      odoEndByDay[day] = rollingOdo;
    }
    final dailySeries = <(DateTime, int)>[
      for (final day in kmByDay.keys.toList()..sort((a, b) => a.compareTo(b)))
        (day, kmByDay[day] ?? 0),
    ];
    final odometerLine = <int?>[
      for (final item in dailySeries) odoEndByDay[item.$1],
    ];
    await EconomyMileageCache.save(
      carId: car.id,
      kmByDay: kmByDay,
      odoEndByDay: odoEndByDay,
      dailySeries: dailySeries,
      odometerLine: odometerLine,
    );

    await prefs.setBool(demoFlagKey, true);
    await prefs.remove('demo_seeded_car_${car.id}');
    await prefs.remove('demo_seeded_v2_car_${car.id}');
    await prefs.remove('demo_seeded_v3_car_${car.id}');
    await prefs.remove('demo_seeded_v4_car_${car.id}');
    await prefs.remove('demo_seeded_v5_car_${car.id}');
  }

  static Future<void> _clearLocalDemoSeedData(
    SharedPreferences prefs,
    int carId,
  ) async {
    await prefs.remove('${AppConstants.repairsPrefix}$carId');
    for (final categoryId in AppConstants.expenseCategoryIds) {
      await prefs.remove('${AppConstants.expensesPrefix}${carId}_$categoryId');
    }
    await prefs.remove('${AppConstants.refuelsPrefix}$carId');
    await prefs.remove('car_${carId}_${AppConstants.componentMileageSuffix}');
    await prefs.remove('car_${carId}_${AppConstants.componentDateSuffix}');
    await prefs.remove('car_${carId}_${AppConstants.componentIntervalKmSuffix}');
    await prefs.remove('car_${carId}_${AppConstants.componentIntervalDaysSuffix}');
    await prefs.remove('${AppConstants.chatHistoryPrefix}car_$carId');
    await prefs.remove('car_${carId}_${AppConstants.avatarPhotoPathSuffix}');
    await EconomyMileageCache.clear(carId);
  }

  /// Сброс локальных следов старого демо (когда demo использовал car id=1 = Малыш).
  static Future<void> clearLegacyDemoPollutionOnCarId1() async {
    final prefs = await SharedPreferences.getInstance();
    const flagKey = 'demo_legacy_id1_cleared_v3';
    if (prefs.getBool(flagKey) ?? false) return;
    await _purgeLocalOverridesForCar(prefs, 1, wipeIdentityOverrides: true);
    await prefs.setBool(flagKey, true);
  }

  static Future<void> _purgeLocalOverridesForCar(
    SharedPreferences prefs,
    int carId, {
    required bool wipeIdentityOverrides,
  }) async {
    await prefs.remove('${AppConstants.repairsPrefix}$carId');
    for (final categoryId in AppConstants.expenseCategoryIds) {
      await prefs.remove('${AppConstants.expensesPrefix}${carId}_$categoryId');
    }
    await prefs.remove('${AppConstants.refuelsPrefix}$carId');
    await prefs.remove('car_${carId}_${AppConstants.componentMileageSuffix}');
    await prefs.remove('car_${carId}_${AppConstants.componentDateSuffix}');
    await prefs.remove('car_${carId}_${AppConstants.componentIntervalKmSuffix}');
    await prefs.remove('car_${carId}_${AppConstants.componentIntervalDaysSuffix}');
    await prefs.remove('car_${carId}_${AppConstants.recommendationsDoneSuffix}');
    await prefs.remove('${AppConstants.chatHistoryPrefix}car_$carId');
    await prefs.remove('car_${carId}_mileage_base');
    await prefs.remove('car_${carId}_mileage');
    await prefs.remove('car_${carId}_satellite_km');
    await prefs.remove('car_${carId}_last_geo_lat');
    await prefs.remove('car_${carId}_last_geo_lon');
    await prefs.remove('car_${carId}_last_geo_ts');
    await prefs.remove('car_${carId}_last_track_ts_processed');
    await prefs.remove('car_${carId}_daily_km_ledger_v1');
    await EconomyMileageCache.clear(carId);

    if (wipeIdentityOverrides) {
      for (final suffix in [
        'nickname',
        'brand',
        'model',
        'generation',
        'vin',
        'license_plate',
        'color',
        'year',
        'personality_name',
        'personality_type',
        'car_gender',
        AppConstants.avatarSuffix,
        AppConstants.avatarPhotoPathSuffix,
      ]) {
        await prefs.remove('car_${carId}_$suffix');
      }
    }
  }

  /// Одноразовая очистка локальных демо-данных для «реальных» машин (например, «Малышка»),
  /// чтобы убрать следы старых тестовых записей из истории ремонтов/расходов.
  static Future<void> clearDemoDataIfNeededForRealCar(Car car) async {
    if (car.isTestCar) return;
    final prefs = await SharedPreferences.getInstance();
    // v3: полная зачистка перепробегов/компонентов после коллизии demo id=1.
    final flagKey = 'demo_cleared_v3_car_${car.id}';
    final alreadyCleared = prefs.getBool(flagKey) ?? false;
    if (alreadyCleared) return;

    // Свежая установка: локально пусто — не затираем облачный restore.
    if (await _isCarLocalDataEmpty(prefs, car.id)) {
      await prefs.setBool(flagKey, true);
      return;
    }

    await _purgeLocalOverridesForCar(
      prefs,
      car.id,
      wipeIdentityOverrides: true,
    );
    if (car.id != 1) {
      await clearLegacyDemoPollutionOnCarId1();
    }

    await prefs.setBool(flagKey, true);
    await prefs.remove('demo_cleared_car_${car.id}');
    await prefs.remove('demo_cleared_v2_car_${car.id}');
  }

  static Future<bool> _isCarLocalDataEmpty(
    SharedPreferences prefs,
    int carId,
  ) async {
    final repairs = prefs.getStringList('${AppConstants.repairsPrefix}$carId');
    if (repairs != null && repairs.isNotEmpty) return false;
    for (final categoryId in AppConstants.expenseCategoryIds) {
      final list =
          prefs.getStringList('${AppConstants.expensesPrefix}${carId}_$categoryId');
      if (list != null && list.isNotEmpty) return false;
    }
    final refuels = prefs.getStringList('${AppConstants.refuelsPrefix}$carId');
    if (refuels != null && refuels.isNotEmpty) return false;
    final chat = prefs.getString('${AppConstants.chatHistoryPrefix}car_$carId');
    if (chat != null && chat.trim().isNotEmpty && chat.trim() != '[]') {
      return false;
    }
    return true;
  }

  /// Добавить визит в сервис (то же хранилище, что и экран «История»)
  static bool _jsonListHasId(List<String> list, String id) {
    if (id.isEmpty) return false;
    for (final s in list) {
      try {
        final decoded = jsonDecode(s);
        if (decoded is Map && (decoded['id']?.toString() ?? '') == id) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  static Future<bool> hasRepairId(int carId, String id) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('${AppConstants.repairsPrefix}$carId') ?? [];
    return _jsonListHasId(list, id);
  }

  static Future<bool> hasExpenseId(
    int carId,
    String categoryId,
    String id,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final list =
        prefs.getStringList('${AppConstants.expensesPrefix}${carId}_$categoryId') ??
            [];
    return _jsonListHasId(list, id);
  }

  static Future<void> addRepair(int carId, RepairEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.repairsPrefix}$carId';
    final list = prefs.getStringList(key) ?? [];
    if (_jsonListHasId(list, entry.id)) return;
    list.insert(0, jsonEncode(entry.toJson()));
    await prefs.setStringList(key, list);
  }

  /// Добавить расход по категории (то же хранилище, что и экран «Экономика»)
  static Future<void> addExpense(
    int carId,
    String categoryId,
    ExpenseEntry entry,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.expensesPrefix}${carId}_$categoryId';
    final list = prefs.getStringList(key) ?? [];
    if (_jsonListHasId(list, entry.id)) return;
    list.insert(0, jsonEncode(entry.toJson()));
    await prefs.setStringList(key, list);
  }

  /// Удалить расход по id (для синхронизации истории ремонтов / заправок с экономикой).
  static Future<void> removeExpenseById(
    int carId,
    String categoryId,
    String expenseId,
  ) async {
    if (expenseId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.expensesPrefix}${carId}_$categoryId';
    final list = prefs.getStringList(key) ?? [];
    final next = <String>[];
    for (final s in list) {
      try {
        final m = jsonDecode(s) as Map<String, dynamic>;
        if ((m['id']?.toString() ?? '') == expenseId) continue;
        next.add(s);
      } catch (_) {
        next.add(s);
      }
    }
    await prefs.setStringList(key, next);
  }

  /// Заменить расход с тем же [ExpenseEntry.id] или добавить, если не найден.
  static Future<void> updateExpense(
    int carId,
    String categoryId,
    ExpenseEntry entry,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.expensesPrefix}${carId}_$categoryId';
    final list = prefs.getStringList(key) ?? [];
    final next = <String>[];
    var replaced = false;
    for (final s in list) {
      try {
        final m = jsonDecode(s) as Map<String, dynamic>;
        if ((m['id']?.toString() ?? '') == entry.id) {
          next.add(jsonEncode(entry.toJson()));
          replaced = true;
        } else {
          next.add(s);
        }
      } catch (_) {
        next.add(s);
      }
    }
    if (!replaced) {
      next.add(jsonEncode(entry.toJson()));
    }
    await prefs.setStringList(key, next);
  }

  /// Удаляет строку расхода «Обслуживание», связанную с записью ремонта:
  /// — `rep_<repairId>` для обычных записей;
  /// — для записей из экономики: repairId = `exp_<expenseId>` → удаляется расход с id = expenseId.
  static Future<void> removeMaintenanceExpenseForRepair(
    int carId,
    String repairId,
  ) async {
    await removeExpenseById(carId, 'maintenance', 'rep_$repairId');
    if (repairId.startsWith('exp_')) {
      final eid = repairId.substring(4);
      await removeExpenseById(carId, 'maintenance', eid);
    }
  }

  /// Восстановить расход maintenance после возврата ремонта из корзины.
  static Future<void> restoreMaintenanceExpenseForRepair(
    int carId,
    RepairEntry repair,
  ) async {
    if (repair.id.startsWith('exp_')) {
      final eid = repair.id.substring(4);
      await updateExpense(
        carId,
        'maintenance',
        ExpenseEntry(
          id: eid,
          categoryId: 'maintenance',
          date: repair.date,
          amountRub: repair.cost,
          note: 'Ремонт: ${repair.station}',
        ),
      );
    } else {
      await updateExpense(
        carId,
        'maintenance',
        ExpenseEntry(
          id: 'rep_${repair.id}',
          categoryId: 'maintenance',
          date: repair.date,
          amountRub: repair.cost,
          note: 'Ремонт: ${repair.station}',
        ),
      );
    }
  }

  static Future<void> removeRepairById(int carId, String repairId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.repairsPrefix}$carId';
    final list = prefs.getStringList(key) ?? [];
    final next = <String>[];
    for (final s in list) {
      try {
        final m = jsonDecode(s) as Map<String, dynamic>;
        if ((m['id']?.toString() ?? '') == repairId) continue;
        next.add(s);
      } catch (_) {
        next.add(s);
      }
    }
    await prefs.setStringList(key, next);
  }

  /// Обновить запись ремонта по id или добавить в начало, если не было.
  static Future<void> replaceRepair(int carId, RepairEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.repairsPrefix}$carId';
    final list = prefs.getStringList(key) ?? [];
    final next = <String>[];
    var replaced = false;
    for (final s in list) {
      try {
        final m = jsonDecode(s) as Map<String, dynamic>;
        if ((m['id']?.toString() ?? '') == entry.id) {
          next.add(jsonEncode(entry.toJson()));
          replaced = true;
        } else {
          next.add(s);
        }
      } catch (_) {
        next.add(s);
      }
    }
    if (!replaced) {
      next.insert(0, jsonEncode(entry.toJson()));
    }
    await prefs.setStringList(key, next);
  }

  /// Добавить заправку
  static Future<void> addRefuel(int carId, RefuelEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${AppConstants.refuelsPrefix}$carId';
    final list = prefs.getStringList(key) ?? [];
    if (_jsonListHasId(list, entry.id)) return;
    list.insert(0, jsonEncode(entry.toJson()));
    await prefs.setStringList(key, list);
  }

  /// Отметить компонент обслуживания как заменённый (убирает предупреждение и обновляет счётчик износа)
  static Future<void> markComponentReplaced(
    int carId,
    String componentId,
    int mileage,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final recKey = 'car_${carId}_${AppConstants.recommendationsDoneSuffix}';
    final mileageKey = 'car_${carId}_${AppConstants.componentMileageSuffix}';
    final dateKey = 'car_${carId}_${AppConstants.componentDateSuffix}';

    final recId = 'rec_$componentId';
    final list = prefs.getStringList(recKey) ?? [];
    if (!list.contains(recId)) {
      list.add(recId);
      await prefs.setStringList(recKey, list);
    }

    final mileageJson = prefs.getString(mileageKey);
    final mileageMap = mileageJson != null
        ? Map<String, dynamic>.from(jsonDecode(mileageJson) as Map)
        : <String, dynamic>{};
    mileageMap[componentId] = mileage;
    await prefs.setString(mileageKey, jsonEncode(mileageMap));

    // Обновляем дату замены для расчёта износа «по времени».
    final now = DateTime.now();
    final formattedDate =
        '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
    final dateJson = prefs.getString(dateKey);
    final dateMap = dateJson != null
        ? Map<String, dynamic>.from(jsonDecode(dateJson) as Map)
        : <String, dynamic>{};
    dateMap[componentId] = formattedDate;
    await prefs.setString(dateKey, jsonEncode(dateMap));
    // Реальная отметка снимает флаг «оценка».
    await setComponentEstimated(carId, componentId, estimated: false);
  }
}
