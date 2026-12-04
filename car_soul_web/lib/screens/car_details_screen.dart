import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../services/virtual_odometer_service.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../widgets/vin_entry_sheet.dart';
import '../widgets/vehicle_catalog_picker.dart';
import 'family_access_screen.dart';

/// Карточка автомобиля — паритет Android `CarDetailsScreen` (данные + аватар).
class CarDetailsScreen extends StatefulWidget {
  const CarDetailsScreen({super.key, required this.car});

  final Map<String, dynamic> car;

  @override
  State<CarDetailsScreen> createState() => _CarDetailsScreenState();
}

class _CarDetailsScreenState extends State<CarDetailsScreen> {
  late final TextEditingController _nickname;
  late final TextEditingController _brand;
  late final TextEditingController _model;
  late final TextEditingController _generation;
  late final TextEditingController _year;
  late final TextEditingController _mileage;
  late final TextEditingController _vin;
  late final TextEditingController _plate;

  bool _saving = false;
  bool _uploadingPhoto = false;
  bool _manualMileageLocked = false;
  String _personality = 'careful';
  String _gender = 'unknown';
  String? _avatarUrl;
  String? _error;

  static const _personalityLabels = <String, String>{
    'careful': 'Заботливый',
    'humor': 'Юмористический',
    'attentive': 'Внимательный',
    'energetic': 'Энергичный',
    'calm': 'Спокойный',
  };

  int get _carId {
    final id = widget.car['id'];
    if (id is int) return id;
    return int.tryParse('$id') ?? 0;
  }

  @override
  void initState() {
    super.initState();
    final c = widget.car;
    _nickname = TextEditingController(
      text: '${c['nickname'] ?? c['name'] ?? ''}',
    );
    _brand = TextEditingController(text: '${c['brand'] ?? ''}');
    _model = TextEditingController(text: '${c['model'] ?? ''}');
    _generation = TextEditingController(text: '${c['generation'] ?? ''}');
    _year = TextEditingController(
      text: (c['year'] != null && '${c['year']}' != '0') ? '${c['year']}' : '',
    );
    _mileage = TextEditingController(
      text: '${c['current_mileage'] ?? c['mileage'] ?? 0}',
    );
    _vin = TextEditingController(text: '${c['vin'] ?? ''}');
    _plate = TextEditingController(
      text: '${c['license_plate'] ?? c['plate'] ?? ''}',
    );
    final p = '${c['personality_type'] ?? ''}'.trim();
    if (_personalityLabels.containsKey(p)) _personality = p;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadLocals());
  }

  Future<void> _loadLocals() async {
    final locals = await LocalStore.loadCarProfileLocals(_carId);
    final locked = await VirtualOdometerService.isManualMileageLocked(_carId);
    if (!mounted) return;
    setState(() {
      _manualMileageLocked = locked;
      if (locals['brand'] != null) _brand.text = locals['brand']!;
      if (locals['model'] != null) _model.text = locals['model']!;
      if (locals['generation'] != null) {
        _generation.text = locals['generation']!;
      }
      if (locals['year'] != null) _year.text = locals['year']!;
      if (locals['vin'] != null) _vin.text = locals['vin']!;
      if (locals['license_plate'] != null) {
        _plate.text = locals['license_plate']!;
      }
      if (locals['nickname'] != null) _nickname.text = locals['nickname']!;
      final pt = locals['personality_type'];
      if (pt != null && _personalityLabels.containsKey(pt)) {
        _personality = pt;
      }
      final g = locals['car_gender'];
      if (g == 'male' || g == 'female' || g == 'unknown') _gender = g!;
      _avatarUrl = locals['avatar_url'];
    });
  }

  @override
  void dispose() {
    _nickname.dispose();
    _brand.dispose();
    _model.dispose();
    _generation.dispose();
    _year.dispose();
    _mileage.dispose();
    _vin.dispose();
    _plate.dispose();
    super.dispose();
  }

  Future<void> _pickBrand() async {
    final api = context.read<Session>().api;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: 'Марка',
      current: _brand.text.trim(),
      loadItems: (q) => api.vehicleCatalogBrands(q: q.isEmpty ? null : q),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _brand.text = picked;
      _model.clear();
      _generation.clear();
      _year.clear();
    });
  }

  Future<void> _pickModel() async {
    final brand = _brand.text.trim();
    if (brand.isEmpty) {
      _toast('Сначала выберите марку');
      return;
    }
    final api = context.read<Session>().api;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: 'Модель · $brand',
      current: _model.text.trim(),
      loadItems: (q) =>
          api.vehicleCatalogModels(brand, q: q.isEmpty ? null : q),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _model.text = picked;
      _generation.clear();
      _year.clear();
    });
  }

  Future<void> _pickGeneration() async {
    final brand = _brand.text.trim();
    final model = _model.text.trim();
    if (brand.isEmpty || model.isEmpty) {
      _toast('Сначала выберите марку и модель');
      return;
    }
    final api = context.read<Session>().api;
    final picked = await showVehicleCatalogPickerItems(
      context: context,
      title: 'Поколение',
      current: _generation.text.trim(),
      loadItems: (_) async {
        final items = await api.vehicleCatalogGenerations(brand, model);
        return items
            .map((e) => VehicleCatalogPickItem(value: e.name, label: e.label))
            .toList();
      },
    );
    if (!mounted || picked == null) return;
    setState(() {
      _generation.text = picked;
      _year.clear();
    });
  }

  Future<void> _pickYear() async {
    final brand = _brand.text.trim();
    final model = _model.text.trim();
    if (brand.isEmpty || model.isEmpty) {
      _toast('Сначала выберите марку и модель');
      return;
    }
    final api = context.read<Session>().api;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: 'Год выпуска',
      current: _year.text.trim(),
      loadItems: (_) => api.vehicleCatalogYears(
        brand,
        model,
        generation: _generation.text.trim().isEmpty
            ? null
            : _generation.text.trim(),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => _year.text = picked);
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickPhoto() async {
    if (_saving || _uploadingPhoto || _carId <= 0) return;
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Выбрать из галереи'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Сфотографировать'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            if (_avatarUrl != null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Убрать фото'),
                onTap: () => Navigator.pop(ctx, null),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (source == null && _avatarUrl != null) {
      // «Убрать» — только локальный URL (серверного delete avatar car не в Android UI).
      await LocalStore.saveCarField(_carId, 'avatar_url', '');
      setState(() => _avatarUrl = null);
      return;
    }
    if (source == null) return;

    final xfile = await picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 88,
    );
    if (xfile == null || !mounted) return;

    final api = context.read<Session>().api;
    setState(() => _uploadingPhoto = true);
    try {
      final bytes = await xfile.readAsBytes();
      final name = xfile.name.isNotEmpty ? xfile.name : 'car_avatar.jpg';
      final mime = name.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';
      final url = await api.uploadMediaBytes(
            bytes,
            filename: name,
            purpose: 'car_avatar',
            contentType: mime,
          );
      await LocalStore.saveCarField(_carId, 'avatar_url', url);
      if (!mounted) return;
      setState(() => _avatarUrl = url);
      _toast('Фото загружено на сервер');
    } catch (e) {
      if (!mounted) return;
      _toast('Не удалось загрузить фото: $e');
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _carId <= 0) return;
    final nick = _nickname.text.trim();
    final brand = _brand.text.trim();
    final model = _model.text.trim();
    if (nick.isEmpty || brand.isEmpty || model.isEmpty) {
      setState(() => _error = 'Укажите кличку, марку и модель');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final session = context.read<Session>();
    final mileage = int.tryParse(_mileage.text.trim());
    final year = int.tryParse(_year.text.trim());
    final vin = _vin.text.trim();
    final plate = _plate.text.trim();
    final generation = _generation.text.trim();

    try {
      // Prefs как Android (generation не в PUT body).
      await LocalStore.saveCarProfileLocals(
        _carId,
        brand: brand,
        model: model,
        generation: generation,
        year: _year.text.trim(),
        vin: vin,
        licensePlate: plate,
        nickname: nick,
        personalityType: _personality,
        carGender: _gender,
        avatarUrl: _avatarUrl,
      );

      final updated = await session.api.updateCar(_carId, {
        'nickname': nick,
        'brand': brand,
        'model': model,
        if (year != null) 'year': year,
        if (mileage != null) 'current_mileage': mileage,
        if (vin.isNotEmpty) 'vin': vin,
        if (plate.isNotEmpty) 'license_plate': plate,
        'personality_name': nick,
        'personality_type': _personality,
      });

      if (mileage != null) {
        await VirtualOdometerService.setManualBaseMileage(
          carId: _carId,
          baseMileage: mileage,
          fromUserSave: true,
        );
        _manualMileageLocked =
            await VirtualOdometerService.isManualMileageLocked(_carId);
      }

      await session.upsertAndSelectCar(Map<String, dynamic>.from(updated));
      if (!mounted) return;
      _toast('Сохранено');
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('ApiException: ', '');
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _makePrimary() async {
    final session = context.read<Session>();
    await session.selectCar(Map<String, dynamic>.from(widget.car));
    if (!mounted) return;
    _toast('Автомобиль выбран как основной');
  }

  Widget _field(
    String label,
    TextEditingController c, {
    TextInputType? keyboardType,
    TextCapitalization caps = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        keyboardType: keyboardType,
        textCapitalization: caps,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _catalog(
    String label,
    TextEditingController c,
    VoidCallback onPick,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        readOnly: true,
        onTap: _saving ? null : onPick,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            onPressed: _saving ? null : onPick,
            icon: const Icon(Icons.arrow_drop_down),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _uploadingPhoto;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.primary,
        foregroundColor: Colors.white,
        title: const Text('Данные автомобиля'),
        actions: [
          TextButton(
            onPressed: busy ? null : _makePrimary,
            child: const Text(
              'Основной',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: HubTheme.hairlineOf(context)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Material(
                      color: HubTheme.primary.withValues(alpha: 0.1),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: busy ? null : _pickPhoto,
                        child: SizedBox(
                          width: 72,
                          height: 72,
                          child: _uploadingPhoto
                              ? const Center(
                                  child: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : (_avatarUrl != null && _avatarUrl!.isNotEmpty)
                                  ? Image.network(
                                      _avatarUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const Icon(
                                        Icons.directions_car,
                                        color: HubTheme.primary,
                                        size: 36,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.directions_car,
                                      color: HubTheme.primary,
                                      size: 36,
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
                            'Круглое фото в чате. Загрузка на сервер '
                            '(purpose=car_avatar), без имитации успеха.',
                            style: TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: busy ? null : _pickPhoto,
                            icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                            label: const Text('Сменить фото'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _field('Кличка', _nickname),
            _catalog('Марка', _brand, _pickBrand),
            _catalog('Модель', _model, _pickModel),
            _catalog('Поколение', _generation, _pickGeneration),
            _catalog('Год выпуска', _year, _pickYear),
            _field(
              'Гос номер',
              _plate,
              caps: TextCapitalization.characters,
            ),
            _field(
              'Текущий пробег, км',
              _mileage,
              keyboardType: TextInputType.number,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Icon(
                    _manualMileageLocked ? Icons.lock_outline : Icons.lock_open,
                    size: 20,
                    color: HubTheme.mutedTextOf(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _manualMileageLocked
                          ? 'Пробег зафиксирован вручную — трекер его не перезапишет.'
                          : 'Пробег можно синхронизировать с трекером после сохранения.',
                      style: TextStyle(
                        fontSize: 13,
                        color: HubTheme.mutedTextOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextFormField(
                controller: _vin,
                textCapitalization: TextCapitalization.characters,
                maxLength: 17,
                decoration: InputDecoration(
                  labelText: 'VIN',
                  counterText: '',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Ввести или распознать VIN',
                    icon: const Icon(Icons.qr_code_scanner_outlined),
                    onPressed: busy
                        ? null
                        : () async {
                            final vin = await showVinEntrySheet(
                              context,
                              carId: _carId,
                            );
                            if (vin != null && mounted) {
                              setState(() => _vin.text = vin);
                            }
                          },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.family_restroom_outlined,
                  color: HubTheme.primary),
              title: const Text(
                'Семья',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Код доступа для другого телефона'),
              trailing: const Icon(Icons.chevron_right),
              onTap: busy
                  ? null
                  : () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => FamilyAccessScreen(
                            carId: _carId,
                            carTitle: _nickname.text.trim().isEmpty
                                ? 'Авто'
                                : _nickname.text.trim(),
                          ),
                        ),
                      );
                    },
            ),
            const SizedBox(height: 4),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Пол голоса машины',
                border: OutlineInputBorder(),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _gender,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'unknown', child: Text('Не задан')),
                    DropdownMenuItem(value: 'female', child: Text('Женский')),
                    DropdownMenuItem(value: 'male', child: Text('Мужской')),
                  ],
                  onChanged: busy
                      ? null
                      : (v) {
                          if (v != null) setState(() => _gender = v);
                        },
                ),
              ),
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Характер',
                border: OutlineInputBorder(),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _personality,
                  isExpanded: true,
                  items: [
                    for (final e in _personalityLabels.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: busy
                      ? null
                      : (v) {
                          if (v != null) setState(() => _personality = v);
                        },
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: HubTheme.primary,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: busy ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Сохранить'),
            ),
            const SizedBox(height: 8),
            Text(
              'Поколение хранится локально (как Android prefs) и используется '
              'для каталога/запчастей; на сервер в PUT /cars не передаётся.',
              style: TextStyle(
                fontSize: 12,
                color: HubTheme.mutedTextOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
