import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/osago_driver_entry.dart';

/// Локальный черновик формы расчёта ОСАГО (по автомобилю).
class OsagoFormDraft {
  final String email;
  final String phone;
  final String plate;
  final String markName;
  final String modelName;
  final String vin;
  final String carYear;
  final String horsePower;
  final String markId;
  final String modelId;
  final String policyDate;
  final String lastName;
  final String firstName;
  final String middleName;
  final String birthday;
  final String address;
  final Map<String, dynamic>? addressData;
  final String passportSerial;
  final String passportNumber;
  final String passportDate;
  final String stsSerial;
  final String stsNumber;
  final String licenseSerial;
  final String licenseNumber;
  final String experienceDate;
  final String licenseDate;
  final List<OsagoDriverEntry> drivers;
  final DateTime savedAt;

  const OsagoFormDraft({
    required this.email,
    required this.phone,
    this.plate = '',
    required this.markName,
    required this.modelName,
    required this.vin,
    required this.carYear,
    required this.horsePower,
    this.markId = '',
    this.modelId = '',
    required this.policyDate,
    required this.lastName,
    required this.firstName,
    required this.middleName,
    required this.birthday,
    required this.address,
    this.addressData,
    required this.passportSerial,
    required this.passportNumber,
    required this.passportDate,
    this.stsSerial = '',
    this.stsNumber = '',
    required this.licenseSerial,
    required this.licenseNumber,
    required this.experienceDate,
    required this.licenseDate,
    this.drivers = const [],
    required this.savedAt,
  });

  bool get hasPersonalData =>
      lastName.isNotEmpty ||
      firstName.isNotEmpty ||
      passportSerial.isNotEmpty ||
      licenseSerial.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'email': email,
        'phone': phone,
        'plate': plate,
        'markName': markName,
        'modelName': modelName,
        'vin': vin,
        'carYear': carYear,
        'horsePower': horsePower,
        'markId': markId,
        'modelId': modelId,
        'policyDate': policyDate,
        'lastName': lastName,
        'firstName': firstName,
        'middleName': middleName,
        'birthday': birthday,
        'address': address,
        if (addressData != null && addressData!.isNotEmpty) 'addressData': addressData,
        'passportSerial': passportSerial,
        'passportNumber': passportNumber,
        'passportDate': passportDate,
        'stsSerial': stsSerial,
        'stsNumber': stsNumber,
        'licenseSerial': licenseSerial,
        'licenseNumber': licenseNumber,
        'experienceDate': experienceDate,
        'licenseDate': licenseDate,
        'drivers': drivers.map((d) => d.toJson()).toList(),
        'savedAt': savedAt.toIso8601String(),
      };

  factory OsagoFormDraft.fromJson(Map<String, dynamic> json) {
    final savedRaw = (json['savedAt'] ?? '').toString();
    final savedAt = DateTime.tryParse(savedRaw) ?? DateTime.now();
    String s(String key) => (json[key] ?? '').toString();
    final driversRaw = json['drivers'];
    final drivers = <OsagoDriverEntry>[];
    if (driversRaw is List) {
      for (final item in driversRaw) {
        if (item is Map) {
          drivers.add(OsagoDriverEntry.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return OsagoFormDraft(
      email: s('email'),
      phone: s('phone'),
      plate: s('plate'),
      markName: s('markName'),
      modelName: s('modelName'),
      vin: s('vin'),
      carYear: s('carYear'),
      horsePower: s('horsePower'),
      markId: s('markId'),
      modelId: s('modelId'),
      policyDate: s('policyDate'),
      lastName: s('lastName'),
      firstName: s('firstName'),
      middleName: s('middleName'),
      birthday: s('birthday'),
      address: s('address'),
      addressData: () {
        final raw = json['addressData'];
        if (raw is Map) return Map<String, dynamic>.from(raw);
        return null;
      }(),
      passportSerial: s('passportSerial'),
      passportNumber: s('passportNumber'),
      passportDate: s('passportDate'),
      stsSerial: s('stsSerial'),
      stsNumber: s('stsNumber'),
      licenseSerial: s('licenseSerial'),
      licenseNumber: s('licenseNumber'),
      experienceDate: s('experienceDate'),
      licenseDate: s('licenseDate'),
      drivers: drivers,
      savedAt: savedAt,
    );
  }
}

class OsagoFormDraftStore {
  OsagoFormDraftStore._();

  static const _version = 1;

  static String _key(int carId) => 'osago_form_draft_v${_version}_$carId';

  static Future<OsagoFormDraft?> load(int carId) async {
    if (carId <= 0) return null;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(carId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      return OsagoFormDraft.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(int carId, OsagoFormDraft draft) async {
    if (carId <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(carId), jsonEncode(draft.toJson()));
  }

  static Future<void> clear(int carId) async {
    if (carId <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(carId));
  }
}
