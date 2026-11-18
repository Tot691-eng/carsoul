import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/car.dart';
import '../providers/auth_provider.dart';
import '../services/virtual_odometer_service.dart';
import '../services/mileage_sync_service.dart';
import '../services/economy_mileage_cache.dart';
import '../utils/constants.dart';
import '../services/widget_data_service.dart';
import '../services/avatar_manager.dart';
import '../ui/avatar_setup_screen.dart';
import '../utils/distance_format.dart';
import '../providers/distance_unit_provider.dart';
import '../widgets/vehicle_catalog_picker.dart';
import '../services/chat_onboarding_service.dart';
import '../services/car_voice_choice.dart';

/// Экран с данными автомобиля (просмотр и редактирование)
class CarDetailsScreen extends StatefulWidget {
  final Car car;

  const CarDetailsScreen({super.key, required this.car});

  @override
  State<CarDetailsScreen> createState() => _CarDetailsScreenState();
}

class _CarDetailsScreenState extends State<CarDetailsScreen> {
  DistanceFormat get _df => DistanceFormat.of(context, listen: false);

  String _mileageFieldFromKm(int km) => _df.fromKmInt(km).toString();

  int? _mileageFieldToKm() {
    final v = int.tryParse(_mileageController.text.trim());
    if (v == null) return null;
    return _df.toKmInt(v);
  }

  late TextEditingController _nicknameController;
  late TextEditingController _brandController;
  late TextEditingController _modelController;
  late TextEditingController _generationController;
  late TextEditingController _yearController;
  late TextEditingController _mileageController;
  late TextEditingController _vinController;
  late TextEditingController _licensePlateController;

  bool _isSaving = false;
  String _selectedAvatar = AppConstants.avatarDefault;

  /// Локальный путь к фото для круглого аватара в чате
  String? _avatarPhotoPath;
  bool _hasCartoonAvatar = false;
  int _effectiveMileage = 0;
  String _selectedPersonalityType = '';
  String _selectedCarGender = 'unknown'; // unknown | male | female

  static const Map<String, String> _personalityTypeLabels = {
    'careful': 'Заботливый',
    'humor': 'Юмористический',
    'attentive': 'Внимательный',
    'energetic': 'Энергичный',
    'calm': 'Спокойный',
  };
  static const Map<String, String> _personalityTypeDescriptions = {
    'careful':
        'Как заботливый друг: поддержит, спросит как дела, напомнит мягко. Эмоции — тепло и участие.',
    'humor': 'Шутит уместно, подбадривает, общается легко — машина с характером и самоиронией.',
    'attentive':
        'Внимательный собеседник: помнит цифры, даты, детали — но говорит по-человечески, не сухо.',
    'energetic': 'Бодрый напарник: мотивирует, заряжает, общается с драйвом — хочется ответить.',
    'calm': 'Спокойный друг: ровный тон, без суеты — надёжное присутствие на связи.',
  };

  @override
  void initState() {
    super.initState();

    _nicknameController = TextEditingController(text: widget.car.nickname);
    _brandController = TextEditingController(text: widget.car.brand);
    _modelController = TextEditingController(text: widget.car.model);
    _generationController = TextEditingController(text: widget.car.generation);
    _yearController = TextEditingController();
    _mileageController = TextEditingController(
      text: widget.car.currentMileage.toString(),
    );
    _vinController = TextEditingController(text: widget.car.vin);
    _licensePlateController = TextEditingController(
      text: widget.car.licensePlate,
    );
    _selectedPersonalityType = widget.car.personalityType.isNotEmpty
        ? widget.car.personalityType
        : 'careful';

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadOverrides();
      if (!mounted) return;
      await _syncServerBaseMileage();
    });
  }

  Future<void> _syncServerBaseMileage() async {
    if (await VirtualOdometerService.isManualMileageLocked(widget.car.id)) {
      final local = await VirtualOdometerService.getManualBaseMileage(
        carId: widget.car.id,
        fallbackBaseMileage: widget.car.currentMileage,
      );
      if (!mounted) return;
      final currentKm = _mileageFieldToKm();
      if (currentKm == null || currentKm != local) {
        setState(() {
          _mileageController.text = _mileageFieldFromKm(local);
        });
      }
      return;
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final serverMileage = await MileageSyncService.syncBaseMileageFromServer(
      auth: auth,
      carId: widget.car.id,
      fallbackBaseMileage: widget.car.currentMileage,
    );
    if (!mounted || serverMileage == null) return;
    final currentKm = _mileageFieldToKm();
    if (currentKm == null || currentKm != serverMileage) {
      setState(() {
        _mileageController.text = _mileageFieldFromKm(serverMileage);
      });
    }
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _generationController.dispose();
    _yearController.dispose();
    _mileageController.dispose();
    _vinController.dispose();
    _licensePlateController.dispose();
    super.dispose();
  }

  Future<void> _loadOverrides() async {
    final prefs = await SharedPreferences.getInstance();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final keyPrefix = 'car_${widget.car.id}_';

    // Демо: карточка «Ласточка» по умолчанию, но пол/характер — из prefs (для теста голосов).
    if (auth.isDemoAccount && widget.car.isTestCar) {
      final savedGender = (prefs.getString('${keyPrefix}car_gender') ?? '')
          .trim()
          .toLowerCase();
      final savedPersonality =
          (prefs.getString('${keyPrefix}personality_type') ?? '').trim();
      final rawPhoto = prefs.getString(
        '${keyPrefix}${AppConstants.avatarPhotoPathSuffix}',
      );
      String? photoPath;
      if (rawPhoto != null &&
          rawPhoto.isNotEmpty &&
          await File(rawPhoto).exists()) {
        photoPath = rawPhoto;
      }
      final hasCartoon = await AvatarManager.hasCartoonAvatar(widget.car.id);
      setState(() {
        _nicknameController.text = 'Ласточка';
        _brandController.text = 'Toyota';
        _modelController.text = 'Camry';
        _generationController.text = 'XV70';
        _yearController.text =
            widget.car.year != null && widget.car.year! > 0
                ? '${widget.car.year}'
                : '';
        _mileageController.text = _mileageFieldFromKm(widget.car.currentMileage);
        _vinController.text = 'XTKAMRYDEMO00001';
        _licensePlateController.text = 'А777ЛА777';
        if (savedPersonality.isNotEmpty &&
            _personalityTypeLabels.containsKey(savedPersonality)) {
          _selectedPersonalityType = savedPersonality;
        } else {
          _selectedPersonalityType = 'care';
        }
        if (savedGender == 'male' ||
            savedGender == 'female' ||
            savedGender == 'unknown') {
          _selectedCarGender = savedGender;
        } else {
          _selectedCarGender = 'female';
        }
        _selectedAvatar = AppConstants.avatarSwallow;
        _effectiveMileage = widget.car.currentMileage;
        _avatarPhotoPath = photoPath;
        _hasCartoonAvatar = hasCartoon;
      });
      return;
    }

    final manualBaseMileage = await VirtualOdometerService.getManualBaseMileage(
      carId: widget.car.id,
      fallbackBaseMileage: widget.car.currentMileage,
    );
    final effectiveMileage = await VirtualOdometerService.getEffectiveMileage(
      carId: widget.car.id,
      fallbackBaseMileage: widget.car.currentMileage,
    );

    final rawPhoto = prefs.getString(
      '${keyPrefix}${AppConstants.avatarPhotoPathSuffix}',
    );
    String? photoPath;
    if (rawPhoto != null &&
        rawPhoto.isNotEmpty &&
        await File(rawPhoto).exists()) {
      photoPath = rawPhoto;
    }

    final hasCartoon = await AvatarManager.hasCartoonAvatar(widget.car.id);

    setState(() {
      _brandController.text =
          prefs.getString('${keyPrefix}brand') ?? _brandController.text;
      _modelController.text =
          prefs.getString('${keyPrefix}model') ?? _modelController.text;
      _generationController.text =
          prefs.getString('${keyPrefix}generation') ??
          _generationController.text;
      _yearController.text =
          prefs.getString('${keyPrefix}year') ??
          (widget.car.year != null && widget.car.year! > 0
              ? '${widget.car.year}'
              : '');
      _mileageController.text = _mileageFieldFromKm(manualBaseMileage);
      _vinController.text =
          prefs.getString('${keyPrefix}vin') ?? _vinController.text;
      _licensePlateController.text =
          prefs.getString('${keyPrefix}license_plate') ??
          _licensePlateController.text;
      _nicknameController.text =
          prefs.getString('${keyPrefix}nickname') ?? _nicknameController.text;
      final pType = prefs.getString('${keyPrefix}personality_type');
      if (pType != null &&
          pType.isNotEmpty &&
          _personalityTypeLabels.containsKey(pType)) {
        _selectedPersonalityType = pType;
      }
      final g = (prefs.getString('${keyPrefix}car_gender') ?? '')
          .trim()
          .toLowerCase();
      if (g == 'male' || g == 'female' || g == 'unknown') {
        _selectedCarGender = g.isEmpty ? _selectedCarGender : g;
      }
      _selectedAvatar =
          prefs.getString('${keyPrefix}${AppConstants.avatarSuffix}') ??
          AppConstants.avatarDefault;
      _effectiveMileage = effectiveMileage;
      _avatarPhotoPath = photoPath;
      _hasCartoonAvatar = hasCartoon;
    });
  }

  Future<bool> _ensureCameraPermission() async {
    final r = await Permission.camera.request();
    return r.isGranted;
  }

  Future<bool> _ensureGalleryPermission() async {
    final st = await Permission.photos.status;
    if (st.isGranted) return true;
    final r = await Permission.photos.request();
    if (r.isGranted) return true;
    final legacy = await Permission.storage.request();
    return legacy.isGranted;
  }

  Future<void> _pickAvatarPhoto(ImageSource source) async {
    if (_isSaving) return;
    if (source == ImageSource.camera) {
      if (!await _ensureCameraPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Нужен доступ к камере (разрешите в настройках).'),
            ),
          );
        }
        return;
      }
    } else {
      if (!await _ensureGalleryPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Нужен доступ к фото (разрешите в настройках).'),
            ),
          );
        }
        return;
      }
    }

    final picker = ImagePicker();
    final xfile = await picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 88,
    );
    if (xfile == null || !mounted) return;

    try {
      final dir = await getApplicationDocumentsDirectory();
      // Важно: не перезаписываем один и тот же путь.
      // FileImage/Image.file кэшируют картинку, из-за чего новый аватар может появляться
      // только после перезапуска приложения.
      final dest = File(
        '${dir.path}/car_${widget.car.id}_avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await dest.writeAsBytes(await xfile.readAsBytes(), flush: true);
      final prefs = await SharedPreferences.getInstance();
      // Удалим старое фото (если было), чтобы не копить файлы.
      final prevPath = prefs.getString(
        'car_${widget.car.id}_${AppConstants.avatarPhotoPathSuffix}',
      );
      if (prevPath != null && prevPath.isNotEmpty && prevPath != dest.path) {
        try {
          final prev = File(prevPath);
          if (await prev.exists()) await prev.delete();
        } catch (_) {}
      }
      await prefs.setString(
        'car_${widget.car.id}_${AppConstants.avatarPhotoPathSuffix}',
        dest.path,
      );
      // Дополнительно: сбросить кэш изображений для этого файла (на всякий случай).
      try {
        await FileImage(dest).evict();
      } catch (_) {}
      setState(() => _avatarPhotoPath = dest.path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Фото сохранено — оно показывается в чате над сообщениями.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось сохранить фото: $e')),
        );
      }
    }
  }

  Future<void> _openCartoonAvatarSetup() async {
    // Мультяшный аватар отключён — локальные фильтры не дают стиль mood-арта.
    return;
  }

  Future<void> _showAvatarPickerSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Выбрать из галереи'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAvatarPhoto(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Сфотографировать'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAvatarPhoto(ImageSource.camera);
              },
            ),
            if (_avatarPhotoPath != null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Убрать фото'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.remove(
                    'car_${widget.car.id}_${AppConstants.avatarPhotoPathSuffix}',
                  );
                  try {
                    final f = File(_avatarPhotoPath!);
                    if (await f.exists()) await f.delete();
                  } catch (_) {}
                  if (mounted) setState(() => _avatarPhotoPath = null);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
    });

    final prefs = await SharedPreferences.getInstance();
    final keyPrefix = 'car_${widget.car.id}_';

    await prefs.setString('${keyPrefix}brand', _brandController.text.trim());
    await prefs.setString('${keyPrefix}model', _modelController.text.trim());
    await prefs.setString(
      '${keyPrefix}generation',
      _generationController.text.trim(),
    );
    await prefs.setString('${keyPrefix}year', _yearController.text.trim());
    await prefs.setString('${keyPrefix}vin', _vinController.text.trim());
    await prefs.setString(
      '${keyPrefix}license_plate',
      _licensePlateController.text.trim(),
    );
    await prefs.setString(
      '${keyPrefix}nickname',
      _nicknameController.text.trim(),
    );
    await prefs.setString(
      '${keyPrefix}personality_name',
      _nicknameController.text.trim(),
    );
    await prefs.setString(
      '${keyPrefix}personality_type',
      _selectedPersonalityType,
    );
    await prefs.setString('${keyPrefix}car_gender', _selectedCarGender);
    await prefs.setString(
      '${keyPrefix}${AppConstants.avatarSuffix}',
      _selectedAvatar,
    );

    final mileage = _mileageFieldToKm();
    if (mileage != null) {
      await VirtualOdometerService.setManualBaseMileage(
        carId: widget.car.id,
        baseMileage: mileage,
        lockAgainstUpwardSync: true,
        fromUserSave: true,
      );
      _effectiveMileage = mileage;
      // График в Экономике иначе до 6ч показывает старый одометр из кэша.
      await EconomyMileageCache.clear(widget.car.id);
    }

    // Создаём обновлённый объект автомобиля (Car у нас неизменяемый)
    // Важно: в API уходит значение из поля, а не устаревший _effectiveMileage.
    final savedMileage = mileage ??
        (_effectiveMileage > 0 ? _effectiveMileage : widget.car.currentMileage);
    final updatedCar = Car(
      id: widget.car.id,
      nickname: _nicknameController.text.trim(),
      brand: _brandController.text.trim(),
      model: _modelController.text.trim(),
      licensePlate: _licensePlateController.text.trim(),
      vin: _vinController.text.trim(),
      color: widget.car.color,
      generation: _generationController.text.trim(),
      currentMileage: savedMileage,
      initialOdometer: widget.car.initialOdometer,
      oilChangeInterval: widget.car.oilChangeInterval,
      maintenanceInterval: widget.car.maintenanceInterval,
      deviceId: widget.car.deviceId,
      phoneNumber: widget.car.phoneNumber,
      isTestCar: widget.car.isTestCar,
      cargonomicaId: widget.car.cargonomicaId,
      personalityName: _nicknameController.text.trim(),
      personalityType: _selectedPersonalityType,
      useMiles: context.read<DistanceUnitProvider>().useMilesFor(widget.car.id),
      createdAt: widget.car.createdAt,
      year: int.tryParse(_yearController.text.trim()) ?? widget.car.year,
      supplyVoltageV: widget.car.supplyVoltageV,
    );

    // Синхронизация с бэкендом (для реальных аккаунтов, не demo/test2)
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final token = auth.apiService.token;
      if (token != null && token != 'demo_token' && token != 'test2_token') {
        await auth.apiService.updateCarProfile(
          widget.car.id,
          nickname: updatedCar.nickname,
          brand: updatedCar.brand,
          model: updatedCar.model,
          year: updatedCar.year,
          currentMileage: updatedCar.currentMileage,
          vin: updatedCar.vin.isEmpty ? null : updatedCar.vin,
          licensePlate: updatedCar.licensePlate.isEmpty
              ? null
              : updatedCar.licensePlate,
          personalityName: updatedCar.nickname,
          personalityType: updatedCar.personalityType,
          useMiles: updatedCar.useMiles,
        );
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        MileageSyncService.serverMileageCacheKey(widget.car.id),
        updatedCar.currentMileage,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Изменения сохранены на этом устройстве, но не удалось отправить на сервер: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
        // Обновляем данные виджета домашнего экрана под новым профилем машины
        await WidgetDataService.updateWidgetData(updatedCar);
        // Возвращаем обновлённый объект автомобиля наверх
        Navigator.of(context).pop(updatedCar);
      }
    }
  }

  Future<void> _openInitialDataOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await ChatOnboardingService.restartForCar(prefs, widget.car.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Продолжим знакомство в чате: машина задаст вопросы по данным.',
        ),
        duration: Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Данные автомобиля'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTextField('Кличка', _nicknameController),
            _buildCatalogField(
              label: 'Марка',
              controller: _brandController,
              onPick: _pickBrand,
            ),
            _buildCatalogField(
              label: 'Модель',
              controller: _modelController,
              onPick: _pickModel,
            ),
            _buildCatalogField(
              label: 'Поколение',
              controller: _generationController,
              onPick: _pickGeneration,
            ),
            _buildCatalogField(
              label: 'Год выпуска',
              controller: _yearController,
              onPick: _pickYear,
              keyboardType: TextInputType.number,
            ),
            _buildTextField('Гос номер', _licensePlateController),
            // Единое поле пробега (как в "Сервис"). Effective считается VirtualOdometerService,
            // но редактирует пользователь базовый пробег.
            _buildTextField(
              'Текущий пробег, ${DistanceFormat(useMiles: context.watch<DistanceUnitProvider>().useMilesFor(widget.car.id)).unit}',
              _mileageController,
              keyboardType: TextInputType.number,
            ),
            Consumer<DistanceUnitProvider>(
              builder: (context, units, _) {
                final useMiles = units.useMilesFor(widget.car.id);
                return SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.straighten),
                  title: const Text('Пробег в милях'),
                  subtitle: Text(
                    useMiles
                        ? 'Одометр этой машины — в милях (мили США)'
                        : 'Сейчас километры. Включите для американских машин',
                  ),
                  value: useMiles,
                  onChanged: _isSaving
                      ? null
                      : (v) async {
                          final km = _mileageFieldToKm();
                          await units.setUseMilesFor(widget.car.id, v);
                          if (!mounted) return;
                          if (km != null) {
                            setState(() {
                              _mileageController.text =
                                  DistanceFormat(useMiles: v)
                                      .fromKmInt(km)
                                      .toString();
                            });
                          } else {
                            setState(() {});
                          }
                        },
                );
              },
            ),
            const SizedBox(height: 8),
            _buildTextField('VIN', _vinController),
            _buildCarGenderDropdown(),
            _buildPersonalityTypeDropdown(),
            _buildPersonalityHintCard(),
            const SizedBox(height: 20),
            const Text(
              'Аватар в чате',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 16,
                ),
                child: Row(
                  children: [
                    Material(
                      color: Colors.black12,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _isSaving ? null : _showAvatarPickerSheet,
                        child: SizedBox(
                          width: 72,
                          height: 72,
                          child: _avatarPhotoPath != null
                              ? Image.file(
                                  File(_avatarPhotoPath!),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Icon(
                                    Icons.directions_car,
                                    size: 36,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                )
                              : Icon(
                                  Icons.directions_car,
                                  size: 36,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Круглое фото в шапке чата. Нажмите на круг или кнопку ниже — как в мессенджерах: галерея или камера.',
                            style: TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _isSaving
                                ? null
                                : _showAvatarPickerSheet,
                            icon: const Icon(
                              Icons.add_a_photo_outlined,
                              size: 20,
                            ),
                            label: const Text('Сменить фото'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isSaving ? null : _openInitialDataOnboarding,
                icon: const Icon(Icons.restart_alt),
                label: const Text('Вернуться к вводу первоначальных данных'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Сохранить'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarOption(String value, String label, IconData icon) {
    final selected = _selectedAvatar == value;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 8.0),
        child: Material(
          color: selected
              ? Theme.of(context).colorScheme.primary.withOpacity(0.2)
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => setState(() => _selectedAvatar = value),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  Icon(
                    icon,
                    size: 28,
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: selected
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller, {
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _buildCatalogField({
    required String label,
    required TextEditingController controller,
    required VoidCallback onPick,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        readOnly: true,
        onTap: _isSaving ? null : onPick,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: 'Выбрать из справочника',
            onPressed: _isSaving ? null : onPick,
            icon: const Icon(Icons.arrow_drop_down),
          ),
        ),
      ),
    );
  }

  Future<void> _pickBrand() async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: 'Марка',
      current: _brandController.text.trim(),
      searchHint: 'Начните вводить марку…',
      loadItems: (q) => api.getVehicleCatalogBrands(q: q.isEmpty ? null : q),
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    setState(() {
      _brandController.text = picked;
      _modelController.clear();
      _generationController.clear();
      _yearController.clear();
    });
  }

  Future<void> _pickModel() async {
    final brand = _brandController.text.trim();
    if (brand.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала выберите марку')),
      );
      return;
    }
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: 'Модель · $brand',
      current: _modelController.text.trim(),
      searchHint: 'Начните вводить модель…',
      loadItems: (q) =>
          api.getVehicleCatalogModels(brand, q: q.isEmpty ? null : q),
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    setState(() {
      _modelController.text = picked;
      _generationController.clear();
      _yearController.clear();
    });
  }

  Future<void> _pickGeneration() async {
    final brand = _brandController.text.trim();
    final model = _modelController.text.trim();
    if (brand.isEmpty || model.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала выберите марку и модель')),
      );
      return;
    }
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final picked = await showVehicleCatalogPickerItems(
      context: context,
      title: 'Поколение · $brand $model',
      current: _generationController.text.trim(),
      searchHint: 'Поколение или своё значение…',
      loadItems: (q) async {
        final items = await api.getVehicleCatalogGenerationItems(brand, model);
        return items
            .map((e) => VehicleCatalogPickItem(value: e.name, label: e.label))
            .toList();
      },
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    setState(() {
      _generationController.text = picked;
      _yearController.clear();
    });
  }

  Future<void> _pickYear() async {
    final brand = _brandController.text.trim();
    final model = _modelController.text.trim();
    if (brand.isEmpty || model.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала выберите марку и модель')),
      );
      return;
    }
    final generation = _generationController.text.trim();
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: generation.isEmpty
          ? 'Год · $brand $model'
          : 'Год · $brand $model $generation',
      current: _yearController.text.trim(),
      searchHint: 'Год или своё значение…',
      allowCustom: true,
      loadItems: (q) async {
        final years = await api.getVehicleCatalogYears(
          brand,
          model,
          generation: generation.isEmpty ? null : generation,
        );
        if (q.isEmpty) return years;
        return years.where((y) => y.contains(q)).toList();
      },
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    setState(() => _yearController.text = picked);
  }

  Widget _buildReadonlyField(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          filled: true,
        ),
        child: Text(value),
      ),
    );
  }

  Widget _buildPersonalityTypeDropdown() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: DropdownButtonFormField<String>(
        value: _selectedPersonalityType,
        decoration: const InputDecoration(
          labelText: 'Характер автомобиля',
          border: OutlineInputBorder(),
        ),
        items: _personalityTypeLabels.entries
            .map(
              (e) =>
                  DropdownMenuItem<String>(value: e.key, child: Text(e.value)),
            )
            .toList(),
        onChanged: (v) {
          if (v == null) return;
          setState(() => _selectedPersonalityType = v);
        },
      ),
    );
  }

  Future<void> _persistCarGenderOnly(String gender) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('car_${widget.car.id}_car_gender', gender);
  }

  Widget _buildCarGenderDropdown() {
    final cs = Theme.of(context).colorScheme;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final demoGenderLiveSave =
        auth.isDemoAccount && widget.car.isTestCar;
    const label = 'Пол автомобиля';
    final hint = demoGenderLiveSave
        ? 'Сохраняется сразу — можно сразу проверить голос в чате'
        : 'Как говорить о себе (мальчик/девочка)';
    final items = const <(String, String)>[
      ('unknown', 'Не задан'),
      ('male', 'Мужской'),
      ('female', 'Женский'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        value: _selectedCarGender,
        items: items
            .map(
              (e) => DropdownMenuItem<String>(value: e.$1, child: Text(e.$2)),
            )
            .toList(),
        onChanged: _isSaving
            ? null
            : (v) {
                if (v == null) return;
                setState(() => _selectedCarGender = v);
                unawaited(() async {
                  await _persistCarGenderOnly(v);
                  await CarVoiceChoice.alignStoredVoice(
                    carId: widget.car.id,
                    genderRaw: v,
                  );
                  if (!mounted || !demoGenderLiveSave) return;
                  final label = v == 'male'
                      ? 'Мужской род'
                      : v == 'female'
                          ? 'Женский род'
                          : 'Пол не задан, речь в женском роде';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Демо: $label'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }());
              },
        decoration: InputDecoration(
          labelText: label,
          helperText: hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          prefixIcon: Icon(Icons.wc_rounded, color: cs.primary),
        ),
      ),
    );
  }

  Widget _buildPersonalityHintCard() {
    final text =
        _personalityTypeDescriptions[_selectedPersonalityType] ??
        'Стиль не выбран.';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Card(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.psychology_alt_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, style: const TextStyle(fontSize: 13.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
