/// Одна позиция работы или запчасти в ремонте
class RepairServiceItem {
  final String name;
  final int cost;

  RepairServiceItem({required this.name, required this.cost});

  Map<String, dynamic> toJson() => {'name': name, 'cost': cost};

  static RepairServiceItem fromJson(Map<String, dynamic> json) {
    return RepairServiceItem(
      name: json['name'] as String? ?? '',
      cost: (json['cost'] is int) ? json['cost'] as int : int.tryParse(json['cost']?.toString() ?? '0') ?? 0,
    );
  }
}

/// Запись о визите в сервис (ручная или от партнёра)
class RepairEntry {
  final String id;
  final String date; // dd.MM.yyyy
  final int mileage;
  final String station;
  final String? phone;
  final String? telegram;
  final String? email;
  final List<RepairServiceItem> services;
  final List<RepairServiceItem> parts;
  final int cost;
  final bool isManual;

  RepairEntry({
    required this.id,
    required this.date,
    required this.mileage,
    required this.station,
    this.phone,
    this.telegram,
    this.email,
    required this.services,
    this.parts = const [],
    required this.cost,
    this.isManual = false,
  });

  static int sumItems(Iterable<RepairServiceItem> items) =>
      items.fold<int>(0, (sum, e) => sum + e.cost);

  int get computedCost => sumItems(services) + sumItems(parts);

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date,
      'mileage': mileage,
      'station': station,
      'phone': phone,
      'telegram': telegram,
      'email': email,
      'services': services.map((s) => s.toJson()).toList(),
      'parts': parts.map((s) => s.toJson()).toList(),
      'cost': cost,
      'isManual': isManual,
    };
  }

  static RepairEntry fromJson(Map<String, dynamic> json) {
    final servicesList = json['services'] as List<dynamic>? ?? [];
    final partsList = json['parts'] as List<dynamic>? ?? [];
    final services = servicesList
        .map((e) => RepairServiceItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final parts = partsList
        .map((e) => RepairServiceItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final storedCost =
        (json['cost'] is int) ? json['cost'] as int : int.tryParse(json['cost']?.toString() ?? '0') ?? 0;
    final computed = sumItems(services) + sumItems(parts);
    return RepairEntry(
      id: json['id'] as String? ?? '',
      date: json['date'] as String? ?? '',
      mileage: (json['mileage'] is int) ? json['mileage'] as int : int.tryParse(json['mileage']?.toString() ?? '0') ?? 0,
      station: json['station'] as String? ?? '',
      phone: json['phone'] as String?,
      telegram: json['telegram'] as String?,
      email: json['email'] as String?,
      services: services,
      parts: parts,
      cost: computed > 0 ? computed : storedCost,
      isManual: json['isManual'] as bool? ?? false,
    );
  }

  RepairEntry copyWith({
    String? id,
    String? date,
    int? mileage,
    String? station,
    String? phone,
    String? telegram,
    String? email,
    List<RepairServiceItem>? services,
    List<RepairServiceItem>? parts,
    int? cost,
    bool? isManual,
  }) {
    return RepairEntry(
      id: id ?? this.id,
      date: date ?? this.date,
      mileage: mileage ?? this.mileage,
      station: station ?? this.station,
      phone: phone ?? this.phone,
      telegram: telegram ?? this.telegram,
      email: email ?? this.email,
      services: services ?? this.services,
      parts: parts ?? this.parts,
      cost: cost ?? this.cost,
      isManual: isManual ?? this.isManual,
    );
  }
}
