import 'polis_dadata.dart';
import 'polis_plate.dart';
import '../models/osago_driver_entry.dart';

/// Сборка formData ОСАГО для Polis.online.
class PolisOsagoFormBuilder {
  static Map<String, dynamic>? _carItem(Map<String, dynamic>? carInfo) {
    if (carInfo == null) return null;
    final items = carInfo['result'];
    if (items is! List || items.isEmpty) return null;
    final first = items.first;
    return first is Map ? Map<String, dynamic>.from(first) : null;
  }

  static DateTime? parseDmy(String raw) {
    final m = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$').firstMatch(raw.trim());
    if (m == null) return null;
    final day = int.tryParse(m.group(1)!);
    final month = int.tryParse(m.group(2)!);
    final year = int.tryParse(m.group(3)!);
    if (day == null || month == null || year == null) return null;
    return DateTime(year, month, day);
  }

  static String _fmtDmy(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  static String formatDmy(DateTime d) => _fmtDmy(d);

  /// Дата начала полиса по умолчанию — сегодня + 3 дня.
  /// Polis/СК почти не считают день в день; +3 даёт больше предложений.
  static DateTime defaultPolicyStart() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return today.add(const Duration(days: 3));
  }

  /// Сколько полных суток до даты начала (0 = сегодня).
  static int daysUntilPolicyStart(DateTime start) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(start.year, start.month, start.day);
    return day.difference(today).inDays;
  }

  static String policyStartWarningFor(DateTime start) {
    final days = daysUntilPolicyStart(start);
    if (days <= 0) {
      return 'Оформление день в день: многие страховые не считают такой полис. '
          'Предложений может быть мало или не будет вовсе. '
          'Надёжнее выбрать дату через 1–3 дня.';
    }
    if (days < 3) {
      return 'До начала полиса меньше 3 дней: часть страховых может не дать цену. '
          'Если предложений мало — сдвиньте дату на +3 дня и пересчитайте.';
    }
    return '';
  }

  static String _capitalize(String s) {
    final t = s.trim();
    if (t.isEmpty) return t;
    return t[0].toUpperCase() + t.substring(1);
  }

  static String _digitsOnly(String s) => s.replaceAll(RegExp(r'\D'), '');

  /// Полный Dadata-адрес Polis (все обязательные ключи).
  static Map<String, dynamic> spbBogatyrskyAddressData() =>
      PolisDadata.bogatyrskySpb(flat: '144');

  static const testAddressLine = PolisDadata.addressLine;

  static Map<String, dynamic> withFlat(
    Map<String, dynamic> data,
    String flatRaw,
  ) {
    final flat = flatRaw.trim();
    if (flat.isEmpty) return Map<String, dynamic>.from(data);
    final out = Map<String, dynamic>.from(data);
    out['flat'] = flat;
    out['flat_type'] = out['flat_type'] ?? 'кв';
    out['flat_type_full'] = out['flat_type_full'] ?? 'квартира';
    return out;
  }

  static String addressLineWithFlat(String line, String flatRaw) {
    final flat = flatRaw.trim();
    if (flat.isEmpty) return line.trim();
    if (line.toLowerCase().contains('кв')) return line.trim();
    return '${line.trim()}, кв $flat';
  }

  static const _testVin = 'AAAAA123123123AAA';

  static String formatPolisPhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 11 && (digits.startsWith('7') || digits.startsWith('8'))) {
      digits = '7${digits.substring(1)}';
    } else if (digits.length == 10) {
      digits = '7$digits';
    }
    if (digits.length == 11 && digits.startsWith('7')) {
      return '+7 (${digits.substring(1, 4)}) ${digits.substring(4, 7)}-'
          '${digits.substring(7, 9)}-${digits.substring(9, 11)}';
    }
    return raw.trim();
  }

  static Map<String, dynamic> _osagoConsentFlags() => {
        'personalDataFlag': true,
        'privacyPolicyFlag': true,
        'contractInfoFlag': true,
        'insuranceRulesFlag': true,
        'insuranceQuestionsFlag': true,
        'insuranceDeclarationFlag': true,
        'advertisingPurposes': false,
        'advertisingInformation': false,
      };

  static const _polisTestVehicles = <String, Map<String, String>>{
    'С111СС111': {
      'markId': '59',
      'modelId': '972',
      'markName': 'Honda',
      'modelName': 'STREAM',
      'carYear': '2003',
      'horsePower': '154.00',
      'kwPower': '154.00',
      'category': 'B',
    },
  };

  static void _applyTestVehicleDefaults(Map<String, dynamic> form, String plate) {
    final test = _polisTestVehicles[plate];
    if (test == null) return;
    form.addAll(test);
    form['vehicleIdentificationNumberVin'] = _testVin;
    form['vehicleIdentificationType'] = 'vin';
  }

  static Map<String, dynamic> buildOfficialPolisTestOsagoForm({
    String email = '44444444@mail.ru',
    String phone = '+7 (911) 111-11-11',
  }) {
    final start = defaultPolicyStart();
    final policyDate =
        '${start.day.toString().padLeft(2, '0')}.${start.month.toString().padLeft(2, '0')}.${start.year}';
    final addr = spbBogatyrskyAddressData();
    return {
      'email': email.trim(),
      'phone': phone.trim(),
      'markId': '59',
      'carYear': '2003',
      'modelId': '972',
      'category': 'B',
      'markName': 'Honda',
      'carNumber': 'С111СС111',
      'modelName': 'STREAM',
      'horsePower': '154.00',
      'kwPower': '154.00',
      'policyDate': policyDate,
      'useTrailer': false,
      'dateDocument': '11.10.2022',
      'policyPeriod': '12',
      'checkboxOwner': true,
      'lastNameOwner': 'Тестов',
      'ownerBirthday': '01.04.1993',
      'targetOfUsing': 'personal',
      'driverBirthday': ['01.04.1993'],
      'firstNameOwner': 'Тест',
      'lastNameDriver': ['Тестов'],
      'numberDocument': '666666',
      'prevPolicyDate': '30.04.2024',
      'serialDocument': '6666',
      'firstNameDriver': ['Тест'],
      'insuredBirthday': '01.04.1993',
      'lastNameInsured': 'Тестов',
      'middleNameOwner': 'Тестович',
      'numberEDocument': '',
      'prevPolicyCheck': true,
      'allowedMaxWeight': '',
      'firstNameInsured': 'Тест',
      'middleNameDriver': ['Тестович'],
      'ownerAddress': testAddressLine,
      'insuredAddress': testAddressLine,
      'ownerAddressData': Map<String, dynamic>.from(addr),
      'prevPolicyNumber': '444444444444',
      'prevPolicySerial': 'ХХХ',
      'unlimitedDrivers': false,
      'driverPrevLicence': [false],
      'middleNameInsured': 'Тестович',
      'ownerPassportDate': '01.02.2014',
      'insuredAddressData': Map<String, dynamic>.from(addr),
      'prevLastNameDriver': [''],
      'driverLicenceNumber': ['333333'],
      'driverLicenceSerial': ['2222'],
      'insuredPassportDate': '01.02.2014',
      'prevPolicyInsurance': '7468',
      'vehicleTypeDocument': 'sertificate',
      'driverExperienceDate': ['01.05.2011'],
      'driverForeignLicence': [false],
      'driverPrevLicenceNumber': [''],
      'driverPrevLicenceSerial': [''],
      'registrationNumberBlank': false,
      'driverCurrentLicenceDate': ['01.02.2023'],
      'driverPrevForeignLicence': [false],
      'ownerPassportNumberSerial': '6666666666',
      'vehicleIdentificationType': 'vin',
      'vehiclePassengersCapacity': '',
      'driverForeignLicenceCountry': [''],
      'insuredPassportNumberSerial': '6666666666',
      'vehicleIdentificationNumberVin': _testVin,
      'driverPrevForeignLicenceCountry': [''],
      'vehicleIdentificationNumberBody': '',
      'vehicleIdentificationNumberChassis': '',
      ..._osagoConsentFlags(),
    };
  }

  static Map<String, dynamic> _enrichForm(Map<String, dynamic> form) {
    final plate = PolisPlate.normalize('${form['carNumber'] ?? ''}');
    if (plate.isNotEmpty) form['carNumber'] = plate;

    if (plate == 'С111СС111') {
      return buildOfficialPolisTestOsagoForm(
        email: '${form['email'] ?? '44444444@mail.ru'}',
        phone: '${form['phone'] ?? '+7 (911) 111-11-11'}',
      );
    }

    _applyTestVehicleDefaults(form, plate);

    var addressLine = '${form['ownerAddress'] ?? ''}'.trim();
    if (addressLine.isEmpty) addressLine = testAddressLine;
    form['ownerAddress'] = addressLine;
    form['insuredAddress'] = addressLine;
    final isTestAddress =
        addressLine == testAddressLine || addressLine.contains('Богатырский');
    if (isTestAddress) {
      final addressData = spbBogatyrskyAddressData();
      form['ownerAddressData'] = Map<String, dynamic>.from(addressData);
      form['insuredAddressData'] = Map<String, dynamic>.from(addressData);
    } else {
      final existing = form['ownerAddressData'];
      if (existing is Map &&
          '${existing['street'] ?? ''}${existing['house'] ?? ''}${existing['city'] ?? ''}'
              .trim()
              .isNotEmpty) {
        form['insuredAddressData'] = Map<String, dynamic>.from(existing);
      } else {
        form.remove('ownerAddressData');
        form.remove('insuredAddressData');
      }
    }

    form['phone'] = formatPolisPhone('${form['phone'] ?? ''}');
    form['insurerType'] = form['insurerType'] ?? 'person';
    form['ownerType'] = form['ownerType'] ?? 'person';
    form['useTrailer'] = form['useTrailer'] == true;

    // serialDocument / numberDocument в Polis — это СТС (vehicle certificate),
    // а не паспорт. Паспортные поля ownerPassportNumberSerial /
    // insuredPassportNumberSerial должны приходить из build(), и мы их здесь
    // НЕ перезаписываем, чтобы не перепутать документы.
    final stsSerial = _digitsOnly('${form['serialDocument'] ?? ''}');
    final stsNumber = _digitsOnly('${form['numberDocument'] ?? ''}');
    if (stsSerial.isNotEmpty) form['serialDocument'] = stsSerial;
    if (stsNumber.isNotEmpty) form['numberDocument'] = stsNumber;

    for (final key in ['driverLicenceSerial', 'driverLicenceNumber']) {
      final raw = form[key];
      if (raw is List) {
        form[key] = raw.map((e) => _digitsOnly('$e')).toList();
      }
    }

    final horse = '${form['horsePower'] ?? ''}'.trim();
    if (horse.isNotEmpty && !horse.contains('.')) {
      final n = double.tryParse(horse);
      if (n != null) {
        form['horsePower'] = n.toStringAsFixed(2);
      }
    }
    final horseFinal = '${form['horsePower'] ?? ''}'.trim();
    if (horseFinal.isNotEmpty && '${form['kwPower'] ?? ''}'.trim().isEmpty) {
      form['kwPower'] = horseFinal;
    } else if (horseFinal.isNotEmpty) {
      form['kwPower'] = horseFinal;
    }

    if (form['prevPolicyCheck'] == true) {
      final serial = '${form['prevPolicySerial'] ?? ''}'.trim();
      final number = '${form['prevPolicyNumber'] ?? ''}'.trim();
      if (serial.isEmpty || number.isEmpty) form['prevPolicyCheck'] = false;
    }

    form.addAll(_osagoConsentFlags());
    return form;
  }

  static void applyTestDefaultsToControllers({
    required void Function(String) setEmail,
    required void Function(String) setPhone,
    required void Function(String) setLastName,
    required void Function(String) setFirstName,
    required void Function(String) setMiddleName,
    required void Function(String) setBirthday,
    required void Function(String) setAddress,
    required void Function(String) setPassportSerial,
    required void Function(String) setPassportNumber,
    required void Function(String) setPassportDate,
    required void Function(String) setStsSerial,
    required void Function(String) setStsNumber,
    required void Function(String) setLicenseSerial,
    required void Function(String) setLicenseNumber,
    required void Function(String) setExperienceDate,
    required void Function(String) setLicenseDate,
    required void Function(String) setMarkName,
    required void Function(String) setModelName,
  }) {
    setEmail('44444444@mail.ru');
    setPhone('+7 (911) 111-11-11');
    setLastName('Тестов');
    setFirstName('Тест');
    setMiddleName('Тестович');
    setBirthday('01.04.1993');
    setAddress(testAddressLine);
    setPassportSerial('6666');
    setPassportNumber('666666');
    setPassportDate('01.02.2014');
    setStsSerial('9944');
    setStsNumber('790887');
    setLicenseSerial('2222');
    setLicenseNumber('333333');
    setExperienceDate('01.05.2011');
    setLicenseDate('01.02.2023');
    setMarkName('Honda');
    setModelName('STREAM');
  }

  static Map<String, dynamic> build({
    required Map<String, dynamic> car,
    required String email,
    required String phone,
    required String ownerLastName,
    required String ownerFirstName,
    required String ownerMiddleName,
    required String ownerBirthday,
    required String ownerAddress,
    required String ownerPassportSerial,
    required String ownerPassportNumber,
    required String ownerPassportDate,
    required String stsSerial,
    required String stsNumber,
    required String driverLicenseSerial,
    required String driverLicenseNumber,
    required String driverExperienceDate,
    required String driverLicenseDate,
    String markNameOverride = '',
    String modelNameOverride = '',
    String vinOverride = '',
    String carYearOverride = '',
    String horsePowerOverride = '',
    String policyDateOverride = '',
    String plateOverride = '',
    String markIdOverride = '',
    String modelIdOverride = '',
    Map<String, dynamic>? carInfo,
    DateTime? policyDate,
    String policyPeriodMonths = '12',
    bool unlimitedDrivers = false,
    bool useTrailer = false,
    Map<String, dynamic>? prevPolicy,
    Map<String, dynamic>? addressDataOverride,
    List<OsagoDriverEntry> drivers = const [],
  }) {
    final item = _carItem(carInfo);
    var markId = markIdOverride.trim().isNotEmpty
        ? markIdOverride.trim()
        : '${item?['car_mark_id'] ?? item?['markId'] ?? ''}';
    var modelId = modelIdOverride.trim().isNotEmpty
        ? modelIdOverride.trim()
        : '${item?['car_model_id'] ?? item?['modelId'] ?? ''}';
    final carBrand = (car['brand'] ?? '').toString();
    final carModel = (car['model'] ?? '').toString();
    final carYearRaw = car['year'];
    final carVin = (car['vin'] ?? '').toString();
    final carPlate = (car['license_plate'] ?? car['plate'] ?? '').toString();

    var markName = markNameOverride.trim().isNotEmpty
        ? markNameOverride.trim()
        : _capitalize((item?['car_mark'] ?? carBrand).toString());
    var modelName = modelNameOverride.trim().isNotEmpty
        ? modelNameOverride.trim()
        : _capitalize((item?['car_model'] ?? carModel).toString());

    var year = item?['manufacturing_year'];
    var carYear = carYearOverride.trim().isNotEmpty
        ? carYearOverride.trim()
        : (year != null
            ? '$year'
            : (carYearRaw != null && '$carYearRaw'.isNotEmpty
                ? '$carYearRaw'
                : ''));
    var power = item?['engine_power'];
    var horse = horsePowerOverride.trim().isNotEmpty
        ? horsePowerOverride.trim()
        : (power != null ? '$power' : '');

    final vinValue = vinOverride.trim().isNotEmpty
        ? vinOverride.trim()
        : (item?['vin_number'] ?? carVin).toString().trim();

    final fromCarInfo = '${item?['number_plate'] ?? ''}'.trim();
    final fromCar = carPlate;
    final plate = PolisPlate.normalize(
      plateOverride.trim().isNotEmpty
          ? plateOverride
          : (PolisPlate.isOsagoPassengerPlate(fromCarInfo)
              ? fromCarInfo
              : fromCar),
    );

    final start = parseDmy(policyDateOverride) ??
        policyDate ??
        defaultPolicyStart();
    final docDate = start.subtract(const Duration(days: 30));

    final form = <String, dynamic>{
      'email': email.trim(),
      'phone': formatPolisPhone(phone),
      'markId': markId,
      'modelId': modelId,
      'category': (item?['car_category'] ?? 'B').toString().isEmpty
          ? 'B'
          : (item?['car_category'] ?? 'B').toString(),
      'markName': markName,
      'carNumber': plate,
      'modelName': modelName,
      'carYear': carYear,
      'horsePower': horse,
      'kwPower': horse,
      'policyDate': _fmtDmy(start),
      'policyPeriod': policyPeriodMonths,
      'useTrailer': useTrailer,
      'dateDocument': _fmtDmy(docDate),
      'checkboxOwner': true,
      'lastNameOwner': ownerLastName.trim(),
      'firstNameOwner': ownerFirstName.trim(),
      'middleNameOwner': ownerMiddleName.trim(),
      'ownerBirthday': ownerBirthday.trim(),
      'lastNameInsured': ownerLastName.trim(),
      'firstNameInsured': ownerFirstName.trim(),
      'middleNameInsured': ownerMiddleName.trim(),
      'insuredBirthday': ownerBirthday.trim(),
      'ownerAddress': ownerAddress.trim().isEmpty ? testAddressLine : ownerAddress.trim(),
      'insuredAddress': ownerAddress.trim().isEmpty ? testAddressLine : ownerAddress.trim(),
      if (addressDataOverride != null && addressDataOverride.isNotEmpty) ...{
        'ownerAddressData': Map<String, dynamic>.from(addressDataOverride),
        'insuredAddressData': Map<String, dynamic>.from(addressDataOverride),
      },
      'ownerPassportDate': ownerPassportDate.trim(),
      'insuredPassportDate': ownerPassportDate.trim(),
      'ownerPassportNumberSerial': '${_digitsOnly(ownerPassportSerial)}${_digitsOnly(ownerPassportNumber)}',
      'insuredPassportNumberSerial': '${_digitsOnly(ownerPassportSerial)}${_digitsOnly(ownerPassportNumber)}',
      'targetOfUsing': 'personal',
      'insurerType': 'person',
      'ownerType': 'person',
      'unlimitedDrivers': unlimitedDrivers,
      'vehicleIdentificationType': 'vin',
      'vehicleIdentificationNumberVin': vinValue,
      'vehicleIdentificationNumberBody': '',
      'vehicleIdentificationNumberChassis': '',
      'vehicleTypeDocument': 'sertificate',
      'serialDocument': _digitsOnly(stsSerial),
      'numberDocument': _digitsOnly(stsNumber),
      'numberEDocument': '',
      'allowedMaxWeight': '',
      'vehiclePassengersCapacity': '',
      'registrationNumberBlank': false,
      ..._osagoConsentFlags(),
      'prevPolicyCheck': false,
    };

    if (!unlimitedDrivers) {
      final resolvedDrivers = drivers.where((d) => d.hasIdentity).toList();
      if (resolvedDrivers.isEmpty &&
          ownerLastName.trim().isNotEmpty &&
          ownerFirstName.trim().isNotEmpty &&
          driverLicenseSerial.trim().isNotEmpty) {
        resolvedDrivers.add(
          OsagoDriverEntry(
            lastName: ownerLastName.trim(),
            firstName: ownerFirstName.trim(),
            middleName: ownerMiddleName.trim(),
            birthday: ownerBirthday.trim(),
            licenseSerial: driverLicenseSerial,
            licenseNumber: driverLicenseNumber,
            experienceDate: driverExperienceDate.trim(),
            licenseDate: driverLicenseDate.trim(),
          ),
        );
      }
      if (resolvedDrivers.isEmpty) {
        throw ArgumentError('Добавьте хотя бы одного водителя с данными ВУ');
      }
      form.addAll({
        'driverBirthday': resolvedDrivers.map((d) => d.birthday.trim()).toList(),
        'lastNameDriver': resolvedDrivers.map((d) => d.lastName.trim()).toList(),
        'firstNameDriver': resolvedDrivers.map((d) => d.firstName.trim()).toList(),
        'middleNameDriver':
            resolvedDrivers.map((d) => d.middleName.trim()).toList(),
        'driverLicenceSerial':
            resolvedDrivers.map((d) => _digitsOnly(d.licenseSerial)).toList(),
        'driverLicenceNumber':
            resolvedDrivers.map((d) => _digitsOnly(d.licenseNumber)).toList(),
        'driverExperienceDate':
            resolvedDrivers.map((d) => d.experienceDate.trim()).toList(),
        'driverCurrentLicenceDate':
            resolvedDrivers.map((d) => d.licenseDate.trim()).toList(),
        'driverPrevLicence': List<bool>.filled(resolvedDrivers.length, false),
        'driverForeignLicence': List<bool>.filled(resolvedDrivers.length, false),
        'driverPrevForeignLicence':
            List<bool>.filled(resolvedDrivers.length, false),
        'driverPrevLicenceNumber':
            List<String>.filled(resolvedDrivers.length, ''),
        'driverPrevLicenceSerial':
            List<String>.filled(resolvedDrivers.length, ''),
        'prevLastNameDriver': List<String>.filled(resolvedDrivers.length, ''),
        'driverForeignLicenceCountry':
            List<String>.filled(resolvedDrivers.length, ''),
        'driverPrevForeignLicenceCountry':
            List<String>.filled(resolvedDrivers.length, ''),
      });
    }

    if (prevPolicy != null) {
      final serial = (prevPolicy['series'] ?? prevPolicy['serial'] ?? '').toString().trim();
      final number = (prevPolicy['number'] ?? '').toString().trim();
      if (serial.isNotEmpty && number.isNotEmpty) {
        form['prevPolicyCheck'] = true;
        form['prevPolicySerial'] = serial;
        form['prevPolicyNumber'] = number;
        final end = (prevPolicy['end_date'] ?? prevPolicy['endDate'] ?? '').toString();
        if (end.isNotEmpty) form['prevPolicyDate'] = end;
        final company = (prevPolicy['company'] ?? prevPolicy['insurance'] ?? '').toString();
        if (company.isNotEmpty) form['prevPolicyInsurance'] = company;
      }
    }

    return _enrichForm(form);
  }
}
