import '../utils/prefs_parsing.dart';

/// Модель автомобиля
class Car {
  final int id;
  final String nickname;
  final String brand;
  final String model;
  final String licensePlate;
  final String vin;
  final String color;

  /// Поколение модели (например, «IV», «E90»)
  final String generation;
  final int currentMileage;

  /// Пробег при установке трекера (baseline для износа без дат замены).
  final int initialOdometer;
  final int oilChangeInterval;
  final int maintenanceInterval;
  final String deviceId;
  final String phoneNumber;
  final bool isTestCar;
  final int? cargonomicaId;
  final String personalityName;
  final String personalityType;

  /// Год выпуска (из карточки авто / API).
  final int? year;

  /// Тип бортсети: 12В (легковые) или 24В (грузовые). По умолчанию 12.
  final int supplyVoltageV;

  /// Отображать пробег этой машины в милях (хранение всегда в км).
  final bool useMiles;

  /// Когда машина появилась в аккаунте (для «дней вместе»).
  final DateTime? createdAt;

  Car({
    required this.id,
    required this.nickname,
    required this.brand,
    required this.model,
    required this.licensePlate,
    required this.vin,
    required this.color,
    this.generation = '',
    required this.currentMileage,
    this.initialOdometer = 0,
    required this.oilChangeInterval,
    required this.maintenanceInterval,
    required this.deviceId,
    required this.phoneNumber,
    this.isTestCar = false,
    this.cargonomicaId,
    this.personalityName = '',
    this.personalityType = '',
    this.year,
    this.supplyVoltageV = 12,
    this.useMiles = false,
    this.createdAt,
  });

  /// Получить отображаемое имя
  String getDisplayName() {
    return nickname.isNotEmpty ? nickname : '$brand $model';
  }

  /// Проверить, является ли автомобиль из Cargonomica
  bool isFromCargonomica() {
    return effectiveCargonomicaId != null;
  }

  /// ID транспорта в Cargonomica: явный cargonomica_id или число из device_id.
  /// IMEI трекера (14–17 цифр) не считаем ID Cargonomica — иначе запросы уходят на неверный эндпоинт.
  int? get effectiveCargonomicaId {
    if (cargonomicaId != null) return cargonomicaId;
    final d = deviceId.trim();
    if (d.isEmpty) return null;
    if (RegExp(r'^\d{14,17}$').hasMatch(d)) return null;
    final id = int.tryParse(d);
    return id != null && id > 0 ? id : null;
  }

  /// Из JSON API (snake_case) или локального (camelCase)
  factory Car.fromJson(Map<String, dynamic> json) {
    return Car(
      id: (json['id'] as num).toInt(),
      nickname: (json['nickname'] ?? '') as String,
      brand: (json['brand'] ?? '') as String,
      model: (json['model'] ?? '') as String,
      licensePlate:
          (json['license_plate'] ?? json['licensePlate'] ?? '') as String,
      vin: (json['vin'] ?? '') as String,
      color: (json['color'] ?? '') as String,
      currentMileage:
          ((json['current_mileage'] ?? json['currentMileage'] ?? 0) as num).toInt(),
      initialOdometer:
          ((json['initial_odometer'] ?? json['initialOdometer'] ?? 0) as num)
              .toInt(),
      oilChangeInterval:
          ((json['oil_change_interval'] ?? json['oilChangeInterval'] ?? 10000) as num)
              .toInt(),
      maintenanceInterval:
          ((json['maintenance_interval'] ?? json['maintenanceInterval'] ?? 15000) as num)
              .toInt(),
      deviceId: (json['device_id'] ?? json['deviceId'] ?? '') as String,
      phoneNumber:
          (json['phone_number'] ?? json['phoneNumber'] ?? '') as String,
      isTestCar: json['isTestCar'] as bool? ?? false,
      cargonomicaId: (json['cargonomica_id'] ?? json['cargonomicaId']) == null
          ? null
          : ((json['cargonomica_id'] ?? json['cargonomicaId']) as num).toInt(),
      personalityName:
          (json['personality_name'] ?? json['personalityName'] ?? '') as String,
      personalityType:
          (json['personality_type'] ?? json['personalityType'] ?? '') as String,
      year: json['year'] == null ? null : (json['year'] as num).toInt(),
      generation: (json['generation'] ?? '') as String,
      supplyVoltageV: parseJsonIntOr(
        json['supply_voltage_v'] ?? json['supplyVoltageV'],
        12,
      ),
      useMiles: json['use_miles'] == true || json['useMiles'] == true,
      createdAt: _parseDate(json['created_at'] ?? json['createdAt']),
    );
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    return DateTime.tryParse(raw.toString());
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nickname': nickname,
      'brand': brand,
      'model': model,
      'licensePlate': licensePlate,
      'vin': vin,
      'color': color,
      'generation': generation,
      'currentMileage': currentMileage,
      'initialOdometer': initialOdometer,
      'oilChangeInterval': oilChangeInterval,
      'maintenanceInterval': maintenanceInterval,
      'deviceId': deviceId,
      'phoneNumber': phoneNumber,
      'isTestCar': isTestCar,
      'cargonomicaId': cargonomicaId,
      'personalityName': personalityName,
      'personalityType': personalityType,
      if (year != null) 'year': year,
      'supplyVoltageV': supplyVoltageV,
      'useMiles': useMiles,
      'use_miles': useMiles,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    };
  }
}
