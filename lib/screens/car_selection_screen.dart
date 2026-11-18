import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/car.dart';
import '../providers/auth_provider.dart';
import '../providers/distance_unit_provider.dart';
import '../services/api_service.dart';
import '../services/app_context_service.dart';
import '../services/virtual_odometer_service.dart';
import '../utils/cars_cache.dart';
import '../utils/constants.dart';
import '../utils/distance_format.dart';
import 'add_car_screen.dart';
import 'car_details_screen.dart';
import 'main_screen.dart';
import 'login_screen.dart';

/// Экран выбора автомобиля
class CarSelectionScreen extends StatefulWidget {
  const CarSelectionScreen({super.key});

  @override
  State<CarSelectionScreen> createState() => _CarSelectionScreenState();
}

class _CarSelectionScreenState extends State<CarSelectionScreen> {
  Car? _selectedCar;
  late List<Car> _cars;
  bool _loadingCars = false;
  final Map<int, String?> _avatarPhotoPaths = {};

  @override
  void initState() {
    super.initState();
    _cars = [];
    _loadCars();
  }

  /// Загрузить машины: из API для обычных пользователей, локальный список для demo/test/test2
  Future<void> _loadCars() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount ||
        auth.apiService.token == 'demo_token' ||
        auth.apiService.token == 'test2_token' ||
        auth.apiService.token == 'test_access_token' ||
        auth.apiService.token == 'admin_access_token') {
      setState(() {
        _cars = _buildInitialCars();
        _loadingCars = false;
      });
      _loadOverrides();
      return;
    }
    setState(() => _loadingCars = true);
    try {
      final items = await auth.apiService.getCars();
      final loadedCars =
          items.map((e) => Car.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      // Сервер (админка) — источник истины по пробегу.
      // Синхронизируем локальный override, чтобы изменения из админки доходили до пользователя.
      for (final c in loadedCars) {
        final locked =
            await VirtualOdometerService.isManualMileageLocked(c.id);
        if (locked) continue;
        await VirtualOdometerService.setManualBaseMileage(
          carId: c.id,
          baseMileage: c.currentMileage,
        );
      }
      await _saveCarsCache(loadedCars, auth);
      if (mounted) {
        setState(() {
          _cars = loadedCars;
          _loadingCars = false;
        });
        _loadOverrides();
      }
    } catch (e) {
      final cached = await _loadCarsCache(auth);
      if (mounted) {
        setState(() {
          _cars = cached;
          _loadingCars = false;
        });
        if (cached.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Не удалось загрузить машины: ${ApiService.userMessage(e, brief: false)}',
              ),
              duration: const Duration(seconds: 6),
            ),
          );
        }
      }
      if (cached.isNotEmpty) {
        _loadOverrides();
      }
    }
  }

  Future<void> _saveCarsCache(List<Car> cars, AuthProvider auth) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = cars.map((c) => c.toJson()).toList();
    await prefs.setString(
      carsCacheStorageKey(auth.email, auth.apiService.token),
      jsonEncode(raw),
    );
  }

  Future<List<Car>> _loadCarsCache(AuthProvider auth) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(
      carsCacheStorageKey(auth.email, auth.apiService.token),
    );
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => Car.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // Список машин только для локальных аккаунтов demo/test2 (без API)
  List<Car> _buildInitialCars() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    // Демо — только вымышленная Toyota Camry «Ласточка» (id=900001), без машин из админки.
    final demoCar = Car(
      id: 900001,
      nickname: 'Ласточка',
      brand: 'Toyota',
      model: 'Camry',
      generation: 'XV70',
      licensePlate: 'А777ЛА777',
      vin: 'XTKAMRYDEMO00001',
      color: 'Чёрный металлик',
      currentMileage: 87450,
      initialOdometer: 81200,
      oilChangeInterval: 10000,
      maintenanceInterval: 15000,
      deviceId: 'demo_device',
      phoneNumber: '+79001112233',
      isTestCar: true,
      year: 2019,
      personalityName: 'Ласточка',
      personalityType: 'care',
      supplyVoltageV: 12,
    );
    if (auth.isDemoAccount) {
      return [demoCar];
    }
    return [
      demoCar,
      // Реальный Jeep «Малышка» — без демо-данных, для подключения к телематике
      Car(
        id: 2,
        nickname: 'Малышка',
        brand: 'Jeep',
        model: 'Wrangler',
        licensePlate: 'А123БВ777',
        vin: 'TEST123456',
        color: 'Черный',
        currentMileage: 15000,
        oilChangeInterval: 10000,
        maintenanceInterval: 15000,
        deviceId: 'galileo_sky_7_0',
        phoneNumber: '+79001234567',
        isTestCar: false,
      ),
      // Дополнительная тестовая машина для аккаунта test2/test2
      Car(
        id: 3,
        nickname: 'Джиб',
        brand: 'Jeep',
        model: 'Compass',
        generation: '',
        licensePlate: 'TEST002',
        vin: 'TEST2VIN0000001',
        color: 'Серый',
        currentMileage: 32000,
        oilChangeInterval: 10000,
        maintenanceInterval: 15000,
        deviceId: 'demo_device_2',
        phoneNumber: '+79000000002',
        isTestCar: true,
      ),
    ];
  }

  /// Подтянуть сохранённые данные (кличка, пробег и т.п.) из SharedPreferences
  Future<void> _loadOverrides() async {
    final prefs = await SharedPreferences.getInstance();
    final avatarPaths = <int, String?>{};
    final auth = Provider.of<AuthProvider>(context, listen: false);

    setState(() {
      _cars = _cars.map((car) {
        final keyPrefix = 'car_${car.id}_';
        avatarPaths[car.id] = prefs.getString('${keyPrefix}${AppConstants.avatarPhotoPathSuffix}');
        if (auth.isDemoAccount && car.isTestCar) {
          return car;
        }
        final nickname = prefs.getString('${keyPrefix}nickname') ?? car.nickname;
        final brand = prefs.getString('${keyPrefix}brand') ?? car.brand;
        final model = prefs.getString('${keyPrefix}model') ?? car.model;
        final generation = prefs.getString('${keyPrefix}generation') ?? car.generation;
        final mileage = car.currentMileage;
        final vin = prefs.getString('${keyPrefix}vin') ?? car.vin;
        final personalityName =
            prefs.getString('${keyPrefix}personality_name') ?? car.personalityName;
        final personalityType =
            prefs.getString('${keyPrefix}personality_type') ?? car.personalityType;

        return Car(
          id: car.id,
          nickname: nickname,
          brand: brand,
          model: model,
          licensePlate: car.licensePlate,
          vin: vin,
          color: car.color,
          generation: generation,
          currentMileage: mileage,
          oilChangeInterval: car.oilChangeInterval,
          maintenanceInterval: car.maintenanceInterval,
          deviceId: car.deviceId,
          phoneNumber: car.phoneNumber,
          isTestCar: car.isTestCar,
          cargonomicaId: car.cargonomicaId,
          year: car.year,
          personalityName: personalityName,
          personalityType: personalityType,
          supplyVoltageV: car.supplyVoltageV,
          initialOdometer: car.initialOdometer,
        );
      }).toList();
      _avatarPhotoPaths
        ..clear()
        ..addAll(avatarPaths);
    });
  }

  Future<void> _openAddCar() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount) return;
    final created = await Navigator.of(context).push<Car>(
      MaterialPageRoute(builder: (_) => const AddCarScreen()),
    );
    if (created == null || !mounted) return;
    await _loadCars();
    if (!mounted) return;
    setState(() => _selectedCar = created);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.selectedCarIdKey, created.id);
    await context.read<DistanceUnitProvider>().bindCar(
          created.id,
          fromServer: created.useMiles,
        );
    await prefs.setBool('is_first_launch_${created.id}', true);
    if (!mounted) return;
    _openSelectedCar(created);
  }

  /// С главного экрана возвращаем выбранную машину в тот же экран.
  /// Новый MainScreen нужен только когда списка ещё нет в стеке.
  void _openSelectedCar(Car car) {
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop(car);
      return;
    }
    nav.pushReplacement(
      MaterialPageRoute(builder: (context) => MainScreen(car: car)),
    );
  }

  bool _canAddCar(AuthProvider auth, int visibleCount) {
    if (auth.isOfflineStyleAccount) return false;
    return true;
  }

  /// Стрелка назад возвращает на главный экран. Из аккаунта не выходит.
  Future<void> _returnToMain() async {
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final carId = prefs.getInt(AppConstants.selectedCarIdKey);
    Car? car;
    if (carId != null && carId > 0) {
      for (final item in _cars) {
        if (item.id == carId) {
          car = item;
          break;
        }
      }
    }
    if (!mounted || car == null) return;
    nav.pushReplacement(
      MaterialPageRoute(builder: (_) => MainScreen(car: car!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context, listen: true);
    // Для demo/test2 — фильтр по аккаунту; для остальных — все машины из API
    final visibleCars = _cars.where((car) {
      if (auth.isDemoAccount) return car.id == 900001;
      if (auth.isTestAccount) return car.id == 2;
      if (auth.isTest2Account) return car.id == 3;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'На главный экран',
          onPressed: () => unawaited(_returnToMain()),
        ),
        title: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Image.asset(
            'assets/logo_carsoul.png',
            height: 36,
            width: 36,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Text('Car Soul'),
          ),
        ),
        actions: [
          if (_canAddCar(auth, visibleCars.length))
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              tooltip: 'Добавить автомобиль',
              onPressed: _openAddCar,
            ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Выход',
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Выход'),
                  content: const Text('Выйти из аккаунта?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Отмена'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Выйти'),
                    ),
                  ],
                ),
              );
              if (confirmed != true || !context.mounted) return;
              await Provider.of<AuthProvider>(context, listen: false).logout();
              if (!context.mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const LoginScreen()),
                (route) => false,
              );
            },
          ),
        ],
      ),
      body: _loadingCars
          ? const Center(child: CircularProgressIndicator())
          : visibleCars.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.directions_car_outlined,
                          size: 56,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Пока нет автомобилей',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          auth.isFreeTier
                              ? 'Добавьте свой автомобиль — данные сохранятся в вашем профиле и будут доступны в админ-панели.'
                              : 'Добавьте автомобиль, чтобы начать работу с приложением.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (_canAddCar(auth, 0))
                          FilledButton.icon(
                            onPressed: _openAddCar,
                            icon: const Icon(Icons.add),
                            label: const Text('Добавить автомобиль'),
                          ),
                      ],
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Выберите автомобиль',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.builder(
                          padding: EdgeInsets.zero,
                          itemCount: visibleCars.length,
                          itemBuilder: (context, index) {
                            final car = visibleCars[index];
                            final isSelected = _selectedCar?.id == car.id;
                            final hasPhoto = _avatarPhotoPaths[car.id] != null &&
                                _avatarPhotoPaths[car.id]!.isNotEmpty;
                            final cs = Theme.of(context).colorScheme;
                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                leading: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: ClipOval(
                                        child: ColoredBox(
                                          color: hasPhoto
                                              ? Colors.transparent
                                              : cs.surfaceContainerHighest,
                                          child: hasPhoto
                                              ? Image.file(
                                                  File(_avatarPhotoPaths[car.id]!),
                                                  fit: BoxFit.cover,
                                                  width: 52,
                                                  height: 52,
                                                )
                                              : Icon(
                                                  Icons.directions_car_outlined,
                                                  color: cs.primary,
                                                  size: 28,
                                                ),
                                        ),
                                      ),
                                    ),
                                    if (isSelected)
                                      const Positioned(
                                        top: -2,
                                        right: -2,
                                        child: Icon(
                                          Icons.check_circle,
                                          color: Color(0xFF1F8A5B),
                                          size: 18,
                                        ),
                                      ),
                                  ],
                                ),
                                title: Text(
                                  car.getDisplayName(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 16.5,
                                  ),
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${car.brand} ${car.model}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        'Гос. номер: ${car.licensePlate}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        'Пробег: ${DistanceFormat(useMiles: context.watch<DistanceUnitProvider>().useMilesFor(car.id)).mileage(car.currentMileage)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                trailing: IconButton(
                                  tooltip: 'Данные автомобиля',
                                  onPressed: () async {
                                    final updated = await Navigator.of(context).push<Car>(
                                      MaterialPageRoute(
                                        builder: (context) => CarDetailsScreen(car: car),
                                      ),
                                    );
                                    if (updated != null && mounted) {
                                      await _loadOverrides();
                                      setState(() {});
                                    }
                                  },
                                  icon: Icon(
                                    Icons.tune_outlined,
                                    size: 21,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                onTap: () async {
                                  setState(() {
                                    _selectedCar = car;
                                  });

                                  // Для реальных машин (например, «Малышка») один раз очищаем старые демо-данные
                                  await AppContextService.clearDemoDataIfNeededForRealCar(car);

                                  // Проверить, нужен ли onboarding
                                  final prefs = await SharedPreferences.getInstance();
                                  await prefs.setInt(AppConstants.selectedCarIdKey, car.id);
                                  if (context.mounted) {
                                    await context.read<DistanceUnitProvider>().bindCar(
                                          car.id,
                                          fromServer: car.useMiles,
                                        );
                                  }
                                  final isFirstLaunch =
                                      prefs.getBool('is_first_launch_${car.id}') ?? true;

                                  // Для демо-машины один раз подготавливаем демонстрационные данные
                                  await AppContextService.ensureDemoData(car);

                                  // Знакомство — в чате на главном экране.
                                  if (isFirstLaunch) {
                                    await prefs.setBool(
                                      'is_first_launch_${car.id}',
                                      true,
                                    );
                                  }

                                  if (mounted) _openSelectedCar(car);
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
