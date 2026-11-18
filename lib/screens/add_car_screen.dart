import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/car.dart';
import '../providers/auth_provider.dart';
import '../services/virtual_odometer_service.dart';
import '../widgets/vehicle_catalog_picker.dart';

/// Добавление автомобиля пользователем (сохраняется в БД / админке).
class AddCarScreen extends StatefulWidget {
  const AddCarScreen({super.key});

  @override
  State<AddCarScreen> createState() => _AddCarScreenState();
}

class _AddCarScreenState extends State<AddCarScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nickname = TextEditingController();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _generation = TextEditingController();
  final _year = TextEditingController();
  final _plate = TextEditingController();
  final _mileage = TextEditingController(text: '0');
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _nickname.dispose();
    _brand.dispose();
    _model.dispose();
    _generation.dispose();
    _year.dispose();
    _plate.dispose();
    _mileage.dispose();
    super.dispose();
  }

  Future<void> _pickBrand() async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: 'Марка',
      current: _brand.text.trim(),
      searchHint: 'Начните вводить марку…',
      loadItems: (q) => api.getVehicleCatalogBrands(q: q.isEmpty ? null : q),
    );
    if (!mounted || picked == null || picked.isEmpty) return;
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала выберите марку')),
      );
      return;
    }
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: 'Модель · $brand',
      current: _model.text.trim(),
      searchHint: 'Начните вводить модель…',
      loadItems: (q) =>
          api.getVehicleCatalogModels(brand, q: q.isEmpty ? null : q),
    );
    if (!mounted || picked == null || picked.isEmpty) return;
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала выберите марку и модель')),
      );
      return;
    }
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final picked = await showVehicleCatalogPickerItems(
      context: context,
      title: 'Поколение · $brand $model',
      current: _generation.text.trim(),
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
      _generation.text = picked;
      _year.clear();
    });
  }

  Future<void> _pickYear() async {
    final brand = _brand.text.trim();
    final model = _model.text.trim();
    if (brand.isEmpty || model.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала выберите марку и модель')),
      );
      return;
    }
    final generation = _generation.text.trim();
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final picked = await showVehicleCatalogPicker(
      context: context,
      title: 'Год выпуска',
      current: _year.text.trim(),
      searchHint: 'Год…',
      loadItems: (q) => api.getVehicleCatalogYears(
        brand,
        model,
        generation: generation.isEmpty ? null : generation,
      ),
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    setState(() => _year.text = picked);
  }

  Widget _catalogField({
    required TextEditingController controller,
    required String label,
    required VoidCallback onPick,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      onTap: _loading ? null : onPick,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: 'Выбрать из справочника',
          onPressed: _loading ? null : onPick,
          icon: const Icon(Icons.arrow_drop_down),
        ),
      ),
      validator: (v) {
        if (label == 'Поколение (необязательно)') return null;
        return (v == null || v.trim().isEmpty) ? 'Укажите $label'.toLowerCase() : null;
      },
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final mileage = int.tryParse(_mileage.text.trim()) ?? 0;
      final data = await api.createCar(
        nickname: _nickname.text.trim(),
        brand: _brand.text.trim(),
        model: _model.text.trim(),
        licensePlate: _plate.text.trim().isEmpty ? null : _plate.text.trim(),
        currentMileage: mileage,
        initialOdometer: mileage,
        year: int.tryParse(_year.text.trim()),
      );
      final car = Car.fromJson(Map<String, dynamic>.from(data));
      await VirtualOdometerService.setManualBaseMileage(
        carId: car.id,
        baseMileage: car.currentMileage,
      );
      if (!mounted) return;
      Navigator.of(context).pop(car);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final pad = compact ? 14.0 : 20.0;
    return Scaffold(
      appBar: AppBar(title: const Text('Добавить автомобиль')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Укажите данные из справочника — как в настройках авто. '
                  'В тарифе Free доступен один автомобиль.',
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    height: 1.35,
                    fontSize: compact ? 13.5 : null,
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nickname,
                  decoration: const InputDecoration(
                    labelText: 'Кличка / название',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.directions_car_outlined),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Укажите название' : null,
                ),
                const SizedBox(height: 12),
                _catalogField(
                  controller: _brand,
                  label: 'Марка',
                  onPick: _pickBrand,
                ),
                const SizedBox(height: 12),
                _catalogField(
                  controller: _model,
                  label: 'Модель',
                  onPick: _pickModel,
                ),
                const SizedBox(height: 12),
                _catalogField(
                  controller: _generation,
                  label: 'Поколение (необязательно)',
                  onPick: _pickGeneration,
                ),
                const SizedBox(height: 12),
                _catalogField(
                  controller: _year,
                  label: 'Год выпуска',
                  onPick: _pickYear,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _plate,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Госномер (необязательно)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _mileage,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Текущий пробег, км',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: cs.error)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Сохранить'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
