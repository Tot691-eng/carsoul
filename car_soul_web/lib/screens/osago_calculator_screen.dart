import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/osago_driver_entry.dart';
import '../session.dart';
import '../services/osago_calculation_job_service.dart';
import '../services/osago_form_draft_store.dart';
import '../services/polis_online_service.dart';
import '../utils/polis_osago_form.dart';
import '../utils/polis_plate.dart';
import '../widgets/osago_address_suggest_field.dart';
import 'osago_offers_screen.dart';
import 'privacy_policy_screen.dart';
import '../ui/hub_theme.dart';

/// Форма расчёта ОСАГО.
class OsagoCalculatorScreen extends StatefulWidget {
  final Map<String, dynamic> car;

  const OsagoCalculatorScreen({super.key, required this.car});

  @override
  State<OsagoCalculatorScreen> createState() => _OsagoCalculatorScreenState();
}

class _OsagoCalculatorScreenState extends State<OsagoCalculatorScreen> {
  final _formKey = GlobalKey<FormState>();

  late Map<String, dynamic> _activeCar;
  List<Map<String, dynamic>> _userCars = [];
  bool _loadingCarsList = true;

  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _markName;
  late final TextEditingController _modelName;
  late final TextEditingController _vin;
  late final TextEditingController _carYear;
  late final TextEditingController _horsePower;
  late final TextEditingController _plate;
  late final TextEditingController _policyDate;
  String _markId = '';
  String _modelId = '';
  /// Госномер, к которому привязаны текущие markId/modelId.
  String _boundPlate = '';
  bool _suppressPlateSideEffects = false;
  String _policyDateWarning = '';
  late final TextEditingController _lastName;
  late final TextEditingController _firstName;
  late final TextEditingController _middleName;
  late final TextEditingController _birthday;
  late final TextEditingController _address;
  late final TextEditingController _passportSerial;
  late final TextEditingController _passportNumber;
  late final TextEditingController _passportDate;
  late final TextEditingController _stsSerial;
  late final TextEditingController _stsNumber;
  late final TextEditingController _licenseSerial;
  late final TextEditingController _licenseNumber;
  late final TextEditingController _experienceDate;
  late final TextEditingController _licenseDate;

  bool _loadingCar = true;
  bool _calculating = false;
  bool _draftRestored = false;
  bool _consentPersonalData = false;
  String? _carInfoLine;
  String? _progress;
  Map<String, dynamic>? _carInfo;
  Map<String, dynamic>? _prevPolicy;
  Map<String, dynamic>? _addressData;
  Timer? _draftSaveTimer;
  final List<TextEditingController> _draftControllers = [];
  final List<OsagoDriverEntry> _drivers = [];

  @override
  void initState() {
    super.initState();
    _activeCar = widget.car;
    final session = context.read<Session>();
    final meEmail = (session.me?['email'] ?? '').toString();
    _email = TextEditingController(text: meEmail);
    _phone = TextEditingController();
    _markName = TextEditingController(text: _carBrand(_activeCar));
    _modelName = TextEditingController(text: _carModel(_activeCar));
    _vin = TextEditingController();
    final initYear = _carYearValue(_activeCar);
    _carYear = TextEditingController(
      text: initYear != null && initYear > 0 ? '$initYear' : '',
    );
    _horsePower = TextEditingController();
    _plate = TextEditingController(
      text: PolisPlate.normalize(_carPlate(_activeCar)),
    );
    _boundPlate = PolisPlate.normalize(_plate.text);
    _policyDate = TextEditingController(
      text: PolisOsagoFormBuilder.formatDmy(PolisOsagoFormBuilder.defaultPolicyStart()),
    );
    _policyDate.addListener(_refreshPolicyDateWarning);
    _refreshPolicyDateWarning();
    _lastName = TextEditingController();
    _firstName = TextEditingController();
    _middleName = TextEditingController();
    _birthday = TextEditingController();
    _address = TextEditingController();
    _passportSerial = TextEditingController();
    _passportNumber = TextEditingController();
    _passportDate = TextEditingController();
    _stsSerial = TextEditingController();
    _stsNumber = TextEditingController();
    _licenseSerial = TextEditingController();
    _licenseNumber = TextEditingController();
    _experienceDate = TextEditingController();
    _licenseDate = TextEditingController();
    _draftControllers.addAll([
      _email,
      _phone,
      _markName,
      _modelName,
      _vin,
      _carYear,
      _horsePower,
      _plate,
      _policyDate,
      _lastName,
      _firstName,
      _middleName,
      _birthday,
      _address,
      _passportSerial,
      _passportNumber,
      _passportDate,
      _stsSerial,
      _stsNumber,
      _licenseSerial,
      _licenseNumber,
      _experienceDate,
      _licenseDate,
    ]);
    for (final c in _draftControllers) {
      c.addListener(_scheduleDraftSave);
    }
    _plate.addListener(_onPlateEdited);
    unawaited(_bootstrap());
  }


  int _carIdOf(Map<String, dynamic> car) {
    final id = car['id'];
    if (id is int) return id;
    return int.tryParse('$id') ?? 0;
  }

  String _carNick(Map<String, dynamic> car) {
    final nick = (car['nickname'] ?? car['name'] ?? '').toString().trim();
    if (nick.isNotEmpty) return nick;
    final brand = (car['brand'] ?? '').toString().trim();
    final model = (car['model'] ?? '').toString().trim();
    return '$brand $model'.trim();
  }

  String _carBrand(Map<String, dynamic> car) =>
      (car['brand'] ?? '').toString();

  String _carModel(Map<String, dynamic> car) =>
      (car['model'] ?? '').toString();

  int? _carYearValue(Map<String, dynamic> car) {
    final y = car['year'];
    if (y is int) return y;
    return int.tryParse('$y');
  }

  String _carPlate(Map<String, dynamic> car) =>
      (car['license_plate'] ?? car['plate'] ?? '').toString();

  String _carVin(Map<String, dynamic> car) =>
      (car['vin'] ?? '').toString();

  String _carPhone(Map<String, dynamic> car) =>
      (car['phone'] ?? car['phone_number'] ?? '').toString();

  Future<void> _loadUserCars() async {
    try {
      final session = context.read<Session>();
      if (session.cars.isEmpty) {
        await session.refreshCars();
      }
      final cars = List<Map<String, dynamic>>.from(session.cars);
      if (cars.isEmpty) cars.add(_activeCar);
      // Держим текущую машину первой среди выбранных.
      final activeId = _carIdOf(_activeCar);
      cars.sort((a, b) {
        if (_carIdOf(a) == activeId) return -1;
        if (_carIdOf(b) == activeId) return 1;
        return _carNick(a).toLowerCase().compareTo(_carNick(b).toLowerCase());
      });
      if (!mounted) return;
      setState(() {
        _userCars = cars;
        _loadingCarsList = false;
        final match = cars.where((c) => _carIdOf(c) == activeId);
        if (match.isNotEmpty) _activeCar = match.first;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _userCars = [_activeCar];
        _loadingCarsList = false;
      });
    }
  }

  void _applyVehicleFieldsFromCar(Map<String, dynamic> car, {bool clearVehicleIds = true}) {
    _suppressPlateSideEffects = true;
    _markName.text = _carBrand(car);
    _modelName.text = _carModel(car);
    final y = _carYearValue(car);
    _carYear.text = y != null && y > 0 ? '$y' : '';
    _plate.text = PolisPlate.normalize(_carPlate(car));
    _boundPlate = PolisPlate.normalize(_plate.text);
    final vin = _carVin(car).trim().toUpperCase();
    _vin.text = vin.length == 17 ? vin : '';
    _horsePower.clear();
    _stsSerial.clear();
    _stsNumber.clear();
    if (clearVehicleIds) {
      _markId = '';
      _modelId = '';
    }
    _suppressPlateSideEffects = false;
  }

  Future<void> _selectOwnerCar(Map<String, dynamic> car) async {
    if (_carIdOf(car) == _carIdOf(_activeCar)) return;
    // Владелец/водители остаются как есть — меняем только данные авто.
    setState(() {
      _activeCar = car;
      _loadingCar = true;
      _carInfoLine = null;
      _carInfo = null;
      _prevPolicy = null;
    });
    _applyVehicleFieldsFromCar(car);
    await _prefillVinFromCarCard();
    await _bootstrapVehicleLookup();
  }

  Future<void> _bootstrap() async {
    final session = context.read<Session>();
    PolisOnlineService.bindApi(session.api);
    try {
      await session.refreshMe();
    } catch (_) {}
    await _loadUserCars();
    await _loadDraft();
    // Всегда предпочитаем телефон из профиля пользователя, не SIM трекера
    // и не устаревший номер из черновика ОСАГО.
    await _loadContactPhone(forceUserPhone: true);
    await _prefillVinFromCarCard();
    await _bootstrapVehicleLookup();
  }

  Future<void> _bootstrapVehicleLookup() async {
    // Берём номер из поля формы (черновик / ручной ввод), не только из профиля авто.
    var plate = PolisPlate.normalize(_plate.text);
    if (plate.isEmpty) {
      plate = PolisOnlineService.plateForCar(_activeCar);
      if (plate.isNotEmpty) _plate.text = plate;
    }
    _boundPlate = plate;
    if (plate.isEmpty) {
      if (!mounted) return;
      setState(() {
        _loadingCar = false;
        _carInfoLine = 'Укажите госномер в форме или в профиле автомобиля.';
      });
      return;
    }

    // Не дергаем /car/info и прошлый полис, если поля ТС уже заполнены —
    // оба метода быстрее всего сжигают суточный лимит Polis.
    // Но без markId/modelId всё равно нужно /car/info — иначе в Polis уйдёт
    // чужая/пустая связка и страховые отвечают отказом без цены.
    final hasCarFields = _vin.text.trim().length == 17 &&
        _carYear.text.trim().isNotEmpty &&
        _horsePower.text.trim().isNotEmpty &&
        _markName.text.trim().isNotEmpty &&
        _modelName.text.trim().isNotEmpty &&
        _markId.isNotEmpty &&
        _modelId.isNotEmpty;
    if (hasCarFields) {
      if (!mounted) return;
      setState(() {
        _carInfoLine =
            '${_markName.text} ${_modelName.text} · ${_carYear.text.trim()} г. · $plate';
        _loadingCar = false;
      });
      return;
    }

    try {
      final info = await PolisOnlineService.fetchCarInfo(plate);
      if (!mounted) return;
      final item = info?['result'] is List && (info!['result'] as List).isNotEmpty
          ? (info['result'] as List).first
          : null;
      String line = 'Госномер: $plate';
      if (item is Map) {
        final mark = item['car_mark']?.toString();
        final model = item['car_model']?.toString();
        final year = item['manufacturing_year'];
        final markId = '${item['car_mark_id'] ?? item['markId'] ?? ''}';
        final modelId = '${item['car_model_id'] ?? item['modelId'] ?? ''}';
        if (markId.isNotEmpty) _markId = markId;
        if (modelId.isNotEmpty) _modelId = modelId;
        if (mark != null && mark.isNotEmpty && _markName.text.trim().isEmpty) {
          _markName.text = mark[0].toUpperCase() + mark.substring(1);
        }
        if (model != null && model.isNotEmpty && _modelName.text.trim().isEmpty) {
          _modelName.text = model[0].toUpperCase() + model.substring(1);
        }
        if (year != null && _carYear.text.trim().isEmpty) {
          _carYear.text = '$year';
        }
        final power = item['engine_power'];
        if (power != null && _horsePower.text.trim().isEmpty) {
          _horsePower.text = '$power';
        }
        line = '${_markName.text} ${_modelName.text}${_carYear.text.trim().isNotEmpty ? ' · ${_carYear.text.trim()} г.' : (year != null ? ' · $year г.' : '')} · $plate';
      } else {
        line =
            'Госномер: $plate. Автозаполнение недоступно — заполните VIN, год, л.с. и марку вручную.';
      }
      setState(() {
        _carInfo = info;
        _carInfoLine = line;
        _loadingCar = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingCar = false;
        _carInfoLine =
            'Госномер: $plate. Не удалось подтянуть авто из Polis — заполните VIN, год, л.с. и марку вручную.';
      });
    }
  }

  void _scheduleDraftSave() {
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(const Duration(milliseconds: 450), _saveDraft);
  }

  void _onPlateEdited() {
    if (_suppressPlateSideEffects) return;
    final next = PolisPlate.normalize(_plate.text);
    if (next == _boundPlate) return;
    final hadIds = _markId.isNotEmpty || _modelId.isNotEmpty;
    _boundPlate = next;
    // Номер сменили — старые markId/modelId относятся к другой машине.
    if (hadIds) {
      _markId = '';
      _modelId = '';
      unawaited(_saveDraft());
    }
  }

  Future<void> _saveDraft() async {
    await OsagoFormDraftStore.save(
      _carIdOf(_activeCar),
      OsagoFormDraft(
        email: _email.text.trim(),
        phone: _phone.text.trim(),
        plate: PolisPlate.normalize(_plate.text),
        markName: _markName.text.trim(),
        modelName: _modelName.text.trim(),
        vin: _vin.text.trim().toUpperCase(),
        carYear: _carYear.text.trim(),
        horsePower: _horsePower.text.trim(),
        markId: _markId,
        modelId: _modelId,
        policyDate: _policyDate.text.trim(),
        lastName: _lastName.text.trim(),
        firstName: _firstName.text.trim(),
        middleName: _middleName.text.trim(),
        birthday: _birthday.text.trim(),
        address: _address.text.trim(),
        addressData: _addressData,
        passportSerial: _passportSerial.text.trim(),
        passportNumber: _passportNumber.text.trim(),
        passportDate: _passportDate.text.trim(),
        stsSerial: _stsSerial.text.trim(),
        stsNumber: _stsNumber.text.trim(),
        licenseSerial: _licenseSerial.text.trim(),
        licenseNumber: _licenseNumber.text.trim(),
        experienceDate: _experienceDate.text.trim(),
        licenseDate: _licenseDate.text.trim(),
        drivers: List.from(_drivers),
        savedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _loadDraft() async {
    final draft = await OsagoFormDraftStore.load(_carIdOf(_activeCar));
    if (!mounted || draft == null) return;

    void apply(TextEditingController c, String value) {
      if (value.isNotEmpty) c.text = value;
    }

    _suppressPlateSideEffects = true;
    apply(_email, draft.email);
    apply(_phone, draft.phone);
    if (draft.plate.trim().isNotEmpty) {
      apply(_plate, PolisPlate.normalize(draft.plate));
    }
    apply(_markName, draft.markName);
    apply(_modelName, draft.modelName);
    apply(_vin, draft.vin);
    apply(_carYear, draft.carYear);
    apply(_horsePower, draft.horsePower);
    apply(_policyDate, draft.policyDate);
    // Старые черновики без plate: markId/modelId нельзя доверять номеру из профиля.
    final legacyWithoutPlate = draft.plate.trim().isEmpty;
    if (!legacyWithoutPlate) {
      if (draft.markId.isNotEmpty) _markId = draft.markId;
      if (draft.modelId.isNotEmpty) _modelId = draft.modelId;
    } else {
      _markId = '';
      _modelId = '';
    }
    _boundPlate = PolisPlate.normalize(_plate.text);
    _suppressPlateSideEffects = false;
    apply(_lastName, draft.lastName);
    apply(_firstName, draft.firstName);
    apply(_middleName, draft.middleName);
    apply(_birthday, draft.birthday);
    apply(_address, draft.address);
    if (draft.addressData != null && draft.addressData!.isNotEmpty) {
      _addressData = Map<String, dynamic>.from(draft.addressData!);
    }
    apply(_passportSerial, draft.passportSerial);
    apply(_passportNumber, draft.passportNumber);
    apply(_passportDate, draft.passportDate);
    apply(_stsSerial, draft.stsSerial);
    apply(_stsNumber, draft.stsNumber);
    apply(_licenseSerial, draft.licenseSerial);
    apply(_licenseNumber, draft.licenseNumber);
    apply(_experienceDate, draft.experienceDate);
    apply(_licenseDate, draft.licenseDate);
    if (draft.drivers.isNotEmpty) {
      _drivers
        ..clear()
        ..addAll(draft.drivers);
    } else if (draft.licenseSerial.isNotEmpty || draft.licenseNumber.isNotEmpty) {
      _drivers.add(
        OsagoDriverEntry(
          lastName: draft.lastName,
          firstName: draft.firstName,
          middleName: draft.middleName,
          birthday: draft.birthday,
          licenseSerial: draft.licenseSerial,
          licenseNumber: draft.licenseNumber,
          experienceDate: draft.experienceDate,
          licenseDate: draft.licenseDate,
        ),
      );
    }
    _refreshPolicyDateWarning();

    if (_addressData == null && _address.text.trim().length >= 8) {
      unawaited(_resolveAddressFromDraft(_address.text.trim()));
    }

    if (draft.hasPersonalData && mounted) {
      setState(() => _draftRestored = true);
    }
  }

  Future<void> _resolveAddressFromDraft(String query) async {
    try {
      final api = context.read<Session>().api;
      final items = await api.suggestPolisAddress(query);
      if (!mounted || items.isEmpty) return;
      Map<String, dynamic>? best;
      for (final item in items) {
        if (item['has_house'] == true) {
          final data = item['data'];
          if (data is Map) {
            best = Map<String, dynamic>.from(data);
            final value = '${item['value'] ?? ''}'.trim();
            if (value.isNotEmpty) _address.text = value;
            break;
          }
        }
      }
      best ??= () {
        final data = items.first['data'];
        return data is Map ? Map<String, dynamic>.from(data) : null;
      }();
      if (best == null) return;
      setState(() => _addressData = best);
      unawaited(_saveDraft());
    } catch (_) {}
  }

  Future<void> _loadContactPhone({bool forceUserPhone = false}) async {
    final session = context.read<Session>();
    try {
      await session.refreshMe();
    } catch (_) {}

    final trackerPhone = _normalizePhoneDigits(_carPhone(_activeCar));
    final me = session.me;
    final profilePhone =
        (me?['phone'] ?? me?['phone_number'] ?? '').toString().trim();
    final prefs = await SharedPreferences.getInstance();
    final saved = (prefs.getString('user_contact_phone') ?? '').trim();

    String? pick;
    if (profilePhone.isNotEmpty && !_samePhone(profilePhone, trackerPhone)) {
      pick = profilePhone;
    } else if (saved.isNotEmpty && !_samePhone(saved, trackerPhone)) {
      pick = saved;
    } else if (profilePhone.isNotEmpty) {
      pick = profilePhone;
    }

    final current = _phone.text.trim();
    final currentIsTracker =
        current.isNotEmpty && _samePhone(current, trackerPhone);

    if (pick == null || pick.isEmpty) {
      // Не оставляем в форме номер SIM трекера, если телефона пользователя нет.
      if (forceUserPhone && currentIsTracker) {
        _phone.clear();
      }
      return;
    }

    if (forceUserPhone || current.isEmpty || currentIsTracker) {
      _phone.text = pick;
    }
  }

  static String _normalizePhoneDigits(String? raw) {
    final d = (raw ?? '').replaceAll(RegExp(r'\D'), '');
    if (d.length == 11 && (d.startsWith('7') || d.startsWith('8'))) {
      return '7${d.substring(1)}';
    }
    return d;
  }

  static bool _samePhone(String a, String b) {
    final na = _normalizePhoneDigits(a);
    final nb = _normalizePhoneDigits(b);
    if (na.isEmpty || nb.isEmpty) return false;
    return na == nb;
  }

  Future<void> _persistContactPhone() async {
    final phone = _phone.text.trim();
    if (phone.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_contact_phone', phone);
  }

  Future<void> _prefillVinFromCarCard() async {
    if (_vin.text.trim().length == 17) return;
    var vin = _carVin(_activeCar).trim().toUpperCase();
    if (vin.length != 17) {
      final prefs = await SharedPreferences.getInstance();
      vin = (prefs.getString('car_${_carIdOf(_activeCar)}_vin') ?? '')
          .trim()
          .toUpperCase();
    }
    if (vin.length == 17 && mounted && _vin.text.trim().isEmpty) {
      _vin.text = vin;
    }
  }

  Future<void> _syncVinYearToCarProfile() async {
    final vin = _vin.text.trim().toUpperCase();
    final year = int.tryParse(_carYear.text.trim());
    final plate = PolisPlate.normalize(_plate.text);
    final api = context.read<Session>().api;
    try {
      final body = <String, dynamic>{};
      if (vin.length == 17) body['vin'] = vin;
      if (year != null && year >= 1950 && year <= DateTime.now().year + 1) {
        body['year'] = year;
      }
      if (plate.isNotEmpty) body['license_plate'] = plate;
      if (body.isNotEmpty) {
        await api.updateCar(_carIdOf(_activeCar), body);
      }
      if (vin.length == 17) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('car_${_carIdOf(_activeCar)}_vin', vin);
      }
    } catch (_) {
      // Локальный черновик и расчёт не блокируем из‑за сети.
    }
  }

  Future<void> _scanVin() async {
    final ctrl = TextEditingController(text: _vin.text);
    final vin = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('VIN'),
        content: TextField(
          controller: ctrl,
          maxLength: 17,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: '17 символов',
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, ctrl.text.trim().toUpperCase()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (!mounted || vin == null || vin.length != 17) return;
    setState(() => _vin.text = vin);
  }

  void _refreshPolicyDateWarning() {
    final d = PolisOsagoFormBuilder.parseDmy(_policyDate.text);
    final next = d == null ? '' : PolisOsagoFormBuilder.policyStartWarningFor(d);
    if (next == _policyDateWarning) return;
    if (mounted) {
      setState(() => _policyDateWarning = next);
    } else {
      _policyDateWarning = next;
    }
  }

  Future<void> _clearDraft() async {
    await OsagoFormDraftStore.clear(_carIdOf(_activeCar));
    if (!mounted) return;
    setState(() => _draftRestored = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Черновик формы очищен')),
    );
  }

  @override
  void dispose() {
    _draftSaveTimer?.cancel();
    unawaited(_saveDraft());
    for (final c in _draftControllers) {
      c.removeListener(_scheduleDraftSave);
    }
    _plate.removeListener(_onPlateEdited);
    _email.dispose();
    _phone.dispose();
    _markName.dispose();
    _modelName.dispose();
    _vin.dispose();
    _carYear.dispose();
    _horsePower.dispose();
    _plate.dispose();
    _policyDate.removeListener(_refreshPolicyDateWarning);
    _policyDate.dispose();
    _lastName.dispose();
    _firstName.dispose();
    _middleName.dispose();
    _birthday.dispose();
    _address.dispose();
    _passportSerial.dispose();
    _passportNumber.dispose();
    _passportDate.dispose();
    _stsSerial.dispose();
    _stsNumber.dispose();
    _licenseSerial.dispose();
    _licenseNumber.dispose();
    _experienceDate.dispose();
    _licenseDate.dispose();
    super.dispose();
  }

  void _addDriverFromOwner() {
    final entry = OsagoDriverEntry(
      lastName: _lastName.text.trim(),
      firstName: _firstName.text.trim(),
      middleName: _middleName.text.trim(),
      birthday: _birthday.text.trim(),
    );
    if (!entry.hasIdentity) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала заполните данные владельца')),
      );
      return;
    }
    final duplicate = _drivers.any(
      (d) =>
          d.lastName.trim().toLowerCase() == entry.lastName.trim().toLowerCase() &&
          d.firstName.trim().toLowerCase() == entry.firstName.trim().toLowerCase() &&
          d.birthday.trim() == entry.birthday.trim(),
    );
    if (duplicate) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Этот водитель уже добавлен')),
      );
      return;
    }
    setState(() => _drivers.add(entry));
    _scheduleDraftSave();
    unawaited(_editDriverDialog(_drivers.length - 1));
  }

  Future<void> _showAddDriverDialog() async {
    final saved = await _driverEditorDialog(title: 'Новый водитель');
    if (saved == null || !mounted) return;
    setState(() => _drivers.add(saved));
    _scheduleDraftSave();
  }

  Future<void> _editDriverDialog(int index) async {
    if (index < 0 || index >= _drivers.length) return;
    final saved = await _driverEditorDialog(
      title: 'Водитель ${index + 1}',
      initial: _drivers[index],
    );
    if (saved == null || !mounted) return;
    setState(() => _drivers[index] = saved);
    _scheduleDraftSave();
  }

  Future<OsagoDriverEntry?> _driverEditorDialog({
    required String title,
    OsagoDriverEntry? initial,
  }) async {
    final lastName = TextEditingController(text: initial?.lastName ?? '');
    final firstName = TextEditingController(text: initial?.firstName ?? '');
    final middleName = TextEditingController(text: initial?.middleName ?? '');
    final birthday = TextEditingController(text: initial?.birthday ?? '');
    final licenseSerial = TextEditingController(text: initial?.licenseSerial ?? '');
    final licenseNumber = TextEditingController(text: initial?.licenseNumber ?? '');
    final experienceDate = TextEditingController(text: initial?.experienceDate ?? '');
    final licenseDate = TextEditingController(text: initial?.licenseDate ?? '');

    final result = await showDialog<OsagoDriverEntry>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: lastName, decoration: const InputDecoration(labelText: 'Фамилия')),
              TextField(controller: firstName, decoration: const InputDecoration(labelText: 'Имя')),
              TextField(controller: middleName, decoration: const InputDecoration(labelText: 'Отчество')),
              TextField(controller: birthday, decoration: const InputDecoration(labelText: 'Дата рождения', hintText: 'дд.мм.гггг')),
              const SizedBox(height: 8),
              TextField(controller: licenseSerial, decoration: const InputDecoration(labelText: 'Серия ВУ', hintText: '4 цифры')),
              TextField(controller: licenseNumber, decoration: const InputDecoration(labelText: 'Номер ВУ', hintText: '6 цифр')),
              TextField(controller: experienceDate, decoration: const InputDecoration(labelText: 'Дата начала стажа', hintText: 'дд.мм.гггг')),
              TextField(controller: licenseDate, decoration: const InputDecoration(labelText: 'Дата выдачи ВУ', hintText: 'дд.мм.гггг')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              final entry = OsagoDriverEntry(
                lastName: lastName.text.trim(),
                firstName: firstName.text.trim(),
                middleName: middleName.text.trim(),
                birthday: birthday.text.trim(),
                licenseSerial: licenseSerial.text.trim(),
                licenseNumber: licenseNumber.text.trim(),
                experienceDate: experienceDate.text.trim(),
                licenseDate: licenseDate.text.trim(),
              );
              if (!entry.hasIdentity || !entry.hasLicenseData) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Заполните ФИО, дату рождения и ВУ')),
                );
                return;
              }
              Navigator.pop(ctx, entry);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    lastName.dispose();
    firstName.dispose();
    middleName.dispose();
    birthday.dispose();
    licenseSerial.dispose();
    licenseNumber.dispose();
    experienceDate.dispose();
    licenseDate.dispose();
    return result;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_consentPersonalData) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Нужно согласие на обработку персональных данных'),
        ),
      );
      return;
    }
    final plateErr = PolisPlate.osagoError(_plate.text);
    if (plateErr.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(plateErr), duration: const Duration(seconds: 8)),
      );
      return;
    }
    if (_address.text.trim().length < 8 || _addressData == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Начните вводить адрес и выберите строку из списка. '
            'Так страховые принимают адрес без ошибки «Заполните поле».',
          ),
          duration: Duration(seconds: 8),
        ),
      );
      return;
    }
    if (_drivers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Добавьте хотя бы одного водителя')),
      );
      return;
    }
    for (var i = 0; i < _drivers.length; i++) {
      final d = _drivers[i];
      if (!d.hasIdentity || !d.hasLicenseData) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Заполните ФИО, дату рождения и данные ВУ для водителя ${i + 1}',
            ),
          ),
        );
        return;
      }
    }

    final api = context.read<Session>().api;

    await _syncVinYearToCarProfile();
    await _persistContactPhone();

    // Локально + на сервере (если авторизованы)
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'osago_personal_data_consent_at',
        DateTime.now().toIso8601String(),
      );
      await prefs.setString(
        'osago_personal_data_consent_policy',
        PrivacyPolicyScreen.policyVersion,
      );
      final token = api.accessToken;
      if (token != null &&
          token.isNotEmpty &&
          token != 'demo_token' &&
          token != 'test2_token') {
        await api.saveUserConsent(
          consentType: 'osago_personal_data',
          policyVersion: PrivacyPolicyScreen.policyVersion,
          granted: true,
        );
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _calculating = true;
      _progress = 'Подготовка…';
    });

    try {
      final policyDay = PolisOsagoFormBuilder.parseDmy(_policyDate.text);
      if (policyDay != null) {
        final warn = PolisOsagoFormBuilder.policyStartWarningFor(policyDay);
        if (warn.isNotEmpty && mounted) {
          setState(() => _progress = 'Учитываем дату начала… $warn');
        }
      }

      final addressData = _addressData;
      final addressLine = _address.text;

      final formData = PolisOsagoFormBuilder.build(
        car: _activeCar,
        email: _email.text,
        phone: _phone.text,
        ownerLastName: _lastName.text,
        ownerFirstName: _firstName.text,
        ownerMiddleName: _middleName.text,
        ownerBirthday: _birthday.text,
        ownerAddress: addressLine,
        ownerPassportSerial: _passportSerial.text,
        ownerPassportNumber: _passportNumber.text,
        ownerPassportDate: _passportDate.text,
        stsSerial: _stsSerial.text,
        stsNumber: _stsNumber.text,
        driverLicenseSerial: '',
        driverLicenseNumber: '',
        driverExperienceDate: '',
        driverLicenseDate: '',
        drivers: _drivers,
        markNameOverride: _markName.text,
        modelNameOverride: _modelName.text,
        vinOverride: _vin.text,
        carYearOverride: _carYear.text,
        horsePowerOverride: _horsePower.text,
        policyDateOverride: _policyDate.text,
        plateOverride: _plate.text,
        addressDataOverride: addressData,
        markIdOverride: _markId,
        modelIdOverride: _modelId,
        carInfo: _carInfo,
        prevPolicy: _prevPolicy,
      );

      await OsagoCalculationJobService.instance.start(
        car: _activeCar,
        formData: formData,
        api: api,
      );

      if (!mounted) return;
      setState(() => _calculating = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Расчёт ОСАГО идёт в фоне. Готовый список откроется из раздела страхования.',
          ),
          duration: Duration(seconds: 4),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _calculating = false);
      final msg = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Не удалось рассчитать'),
          content: SingleChildScrollView(child: Text(msg)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Расчёт ОСАГО'),
        actions: [
          if (_draftRestored)
            IconButton(
              tooltip: 'Очистить черновик',
              icon: const Icon(Icons.delete_outline),
              onPressed: _clearDraft,
            ),
        ],
      ),
      body: _loadingCar
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (!_loadingCarsList && _userCars.length > 1) ...[
                        Text(
                          'Автомобиль для расчёта',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: HubTheme.textOf(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final c in _userCars)
                              ChoiceChip(
                                label: Text(_carNick(c)),
                                selected: _carIdOf(c) == _carIdOf(_activeCar),
                                onSelected: (_) => unawaited(_selectOwnerCar(c)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (_carInfoLine != null) ...[
                        Text(_carInfoLine!, style: TextStyle(color: HubTheme.textOf(context))),
                        const SizedBox(height: 8),
                      ],
                      if (_draftRestored)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.blue.shade100),
                          ),
                          child: Text(
                            'Восстановлен сохранённый черновик — данные не пропадут при выходе в другое меню.',
                            style: TextStyle(fontSize: 13, color: Colors.blue.shade900, height: 1.35),
                          ),
                        ),
                      if (OsagoCalculationJobService.instance
                          .hasReusableOffersForCar(_carIdOf(_activeCar)))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final job = OsagoCalculationJobService.instance;
                              final hash = (job.draftHash ?? '').trim();
                              if (hash.length < 8) return;
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => OsagoOffersScreen(
                                    car: _activeCar,
                                    draftHash: hash,
                                    offers: List.from(job.offers),
                                    initialNotice: job.notice,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.receipt_long_outlined),
                            label: Text(
                              'Открыть готовый расчёт ОСАГО · '
                              '${OsagoCalculationJobService.instance.offersFreshnessLabel}',
                            ),
                          ),
                        ),
                      const _SectionTitle('Автомобиль'),
                      _field(
                        _plate,
                        'Госномер',
                        hint: 'А123АА777 — буквы только АВЕКМНОРСТУХ',
                        required: true,
                      ),
                      _field(_markName, 'Марка', required: true),
                      _field(_modelName, 'Модель', required: true),
                      _vinField(),
                      _field(
                        _carYear,
                        'Год выпуска',
                        hint: 'например, 2012',
                        digits: 4,
                        minNumeric: 1950,
                        maxNumeric: DateTime.now().year + 1,
                      ),
                      _field(
                        _horsePower,
                        'Мощность двигателя, л.с.',
                        hint: 'например, 120',
                        keyboard: const TextInputType.numberWithOptions(decimal: true),
                        horsePower: true,
                      ),
                      _field(
                        _policyDate,
                        'Дата начала полиса',
                        hint: 'дд.мм.гггг — можно сегодня',
                        policyDate: true,
                      ),
                      if (_policyDateWarning.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _policyDateWarning,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: Colors.orange.shade900,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      const _SectionTitle('Контакты'),
                      _field(_email, 'Email', keyboard: TextInputType.emailAddress),
                      _field(
                        _phone,
                        'Ваш телефон',
                        hint: '+7 (XXX) XXX-XX-XX, не SIM трекера',
                        keyboard: TextInputType.phone,
                      ),
                      const SizedBox(height: 12),
                      const _SectionTitle('Владелец'),
                      _field(_lastName, 'Фамилия'),
                      _field(_firstName, 'Имя'),
                      _field(_middleName, 'Отчество'),
                      _field(_birthday, 'Дата рождения', hint: 'дд.мм.гггг'),
                      OsagoAddressSuggestField(
                        controller: _address,
                        api: context.read<Session>().api,
                        selectedData: _addressData,
                        onSelected: (data) {
                          setState(() {
                            _addressData = data;
                          });
                        },
                      ),
                      _field(_passportSerial, 'Серия паспорта', hint: '4 цифры', digits: 4),
                      _field(_passportNumber, 'Номер паспорта', hint: '6 цифр', digits: 6),
                      _field(_passportDate, 'Дата выдачи паспорта', hint: 'дд.мм.гггг'),
                      const SizedBox(height: 12),
                      const _SectionTitle('Водители'),
                      Text(
                        'Владелец может не быть водителем. Добавьте всех, кто будет в полисе.',
                        style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context), height: 1.35),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _addDriverFromOwner,
                            icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                            label: const Text('Владелец — водитель'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _showAddDriverDialog,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Добавить водителя'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ..._drivers.asMap().entries.map((e) {
                        final i = e.key;
                        final d = e.value;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text(
                              '${d.lastName} ${d.firstName}'.trim().isEmpty
                                  ? 'Водитель ${i + 1}'
                                  : '${d.lastName} ${d.firstName}'.trim(),
                            ),
                            subtitle: Text(
                              [
                                if (d.birthday.isNotEmpty) 'рожд. ${d.birthday}',
                                if (d.licenseSerial.isNotEmpty)
                                  'ВУ ${d.licenseSerial} ${d.licenseNumber}',
                              ].join(' · '),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () {
                                setState(() => _drivers.removeAt(i));
                                _scheduleDraftSave();
                              },
                            ),
                            onTap: () => _editDriverDialog(i),
                          ),
                        );
                      }),
                      if (_drivers.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Добавьте хотя бы одного водителя.',
                            style: TextStyle(color: Colors.orange.shade800, fontSize: 13),
                          ),
                        ),
                      const SizedBox(height: 12),
                      const _SectionTitle('СТС (свидетельство о регистрации ТС)'),
                      _field(_stsSerial, 'Серия СТС', hint: '4 цифры', digits: 4),
                      _field(_stsNumber, 'Номер СТС', hint: '6 цифр', digits: 6),
                      const SizedBox(height: 80),
                    ],
                  ),
                ),
                if (_calculating)
                  ColoredBox(
                    color: Colors.black26,
                    child: Center(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 16),
                              Text(_progress ?? 'Расчёт…'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _consentPersonalData,
                    onChanged: _calculating
                        ? null
                        : (v) => setState(() => _consentPersonalData = v ?? false),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: _calculating
                          ? null
                          : () => setState(
                                () => _consentPersonalData = !_consentPersonalData,
                              ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              fontSize: 12,
                              color: HubTheme.textOf(context),
                              height: 1.35,
                            ),
                            children: [
                              const TextSpan(
                                text:
                                    'Соглашаюсь на обработку персональных данных для расчёта ОСАГО и передачу партнёру. ',
                              ),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: GestureDetector(
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const PrivacyPolicyScreen(),
                                      ),
                                    );
                                  },
                                  child: Text(
                                    'Политика конфиденциальности',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(context).colorScheme.primary,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _calculating ? null : _submit,
                child: const Text('Рассчитать ОСАГО'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _vinField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: _vin,
        textCapitalization: TextCapitalization.characters,
        maxLength: 17,
        decoration: InputDecoration(
          labelText: 'VIN',
          hintText: '17 символов из карточки авто',
          border: const OutlineInputBorder(),
          isDense: true,
          counterText: '',
          suffixIcon: IconButton(
            tooltip: 'Сканировать или ввести VIN',
            onPressed: _scanVin,
            icon: const Icon(Icons.qr_code_scanner_outlined),
          ),
        ),
        validator: (v) {
          final t = (v ?? '').trim().toUpperCase();
          if (t.isEmpty) return 'Укажите VIN автомобиля';
          if (t.length != 17) return 'VIN должен содержать 17 символов';
          return null;
        },
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    TextInputType? keyboard,
    int maxLines = 1,
    int? digits,
    int? minNumeric,
    int? maxNumeric,
    bool horsePower = false,
    bool policyDate = false,
    bool required = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: c,
        keyboardType: keyboard ?? (digits != null ? TextInputType.number : TextInputType.text),
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        validator: (v) {
          final t = (v ?? '').trim();
          if (required && t.isEmpty) return 'Заполните поле';
          if (digits != null) {
            final d = t.replaceAll(RegExp(r'\D'), '');
            if (d.length != digits) return 'Нужно $digits цифр';
            if (minNumeric != null || maxNumeric != null) {
              final n = int.tryParse(d);
              if (n == null) return 'Укажите корректный год';
              if (minNumeric != null && n < minNumeric) {
                return 'Год не раньше $minNumeric';
              }
              if (maxNumeric != null && n > maxNumeric) {
                return 'Год не позже $maxNumeric';
              }
            }
          }
          if (horsePower) {
            final n = double.tryParse(t.replaceAll(',', '.'));
            if (n == null || n < 20 || n > 2000) {
              return 'Укажите мощность от 20 до 2000 л.с.';
            }
          }
          if (policyDate) {
            final d = PolisOsagoFormBuilder.parseDmy(t);
            if (d == null) return 'Формат: дд.мм.гггг';
            final today = DateTime.now();
            final min = DateTime(today.year, today.month, today.day);
            final day = DateTime(d.year, d.month, d.day);
            if (day.isBefore(min)) {
              return 'Дата не может быть в прошлом';
            }
          }
          return null;
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}
