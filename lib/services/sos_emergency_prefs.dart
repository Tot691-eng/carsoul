import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class EmergencyContactEntry {
  const EmergencyContactEntry({
    required this.id,
    required this.name,
    required this.phone,
    this.primary = false,
  });

  final int id;
  final String name;
  final String phone;
  final bool primary;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'primary': primary,
      };

  factory EmergencyContactEntry.fromJson(Map<String, dynamic> json) {
    return EmergencyContactEntry(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      primary: json['primary'] == true,
    );
  }
}

class SosEmergencyPrefs {
  static const _key = 'sos_emergency_contacts_v1';
  static const maxContacts = 3;

  static Future<List<EmergencyContactEntry>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => EmergencyContactEntry.fromJson(Map<String, dynamic>.from(e)))
          .take(maxContacts)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<EmergencyContactEntry> items) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = items.take(maxContacts).toList();
    await prefs.setString(
      _key,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
  }
}
