import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Недавние пункты назначения (не путать с историей поездок / saved places).
class DestinationHistoryEntry {
  const DestinationHistoryEntry({
    required this.label,
    required this.lat,
    required this.lon,
    required this.usedAtMs,
    this.kind = 'recent',
  });

  final String label;
  final double lat;
  final double lon;
  final int usedAtMs;
  final String kind;

  Map<String, dynamic> toJson() => {
        'label': label,
        'lat': lat,
        'lon': lon,
        'usedAtMs': usedAtMs,
        'kind': kind,
      };

  factory DestinationHistoryEntry.fromJson(Map<String, dynamic> j) {
    return DestinationHistoryEntry(
      label: (j['label'] as String?)?.trim() ?? 'Место',
      lat: (j['lat'] as num?)?.toDouble() ?? 0,
      lon: (j['lon'] as num?)?.toDouble() ?? 0,
      usedAtMs: (j['usedAtMs'] as num?)?.toInt() ?? 0,
      kind: (j['kind'] as String?) ?? 'recent',
    );
  }

  bool get isValid =>
      label.isNotEmpty &&
      lat.isFinite &&
      lon.isFinite &&
      lat.abs() <= 90 &&
      lon.abs() <= 180;
}

class DestinationHistoryStore {
  DestinationHistoryStore._();

  static const int maxEntries = 15;

  static String _key(String userEmail) {
    final e = userEmail.trim().isEmpty ? 'anon' : userEmail.trim().toLowerCase();
    return 'nav_dest_history_v1_$e';
  }

  static Future<List<DestinationHistoryEntry>> load({
    required SharedPreferences prefs,
    required String userEmail,
  }) async {
    final raw = prefs.getStringList(_key(userEmail));
    if (raw == null || raw.isEmpty) return const [];
    final out = <DestinationHistoryEntry>[];
    for (final s in raw) {
      try {
        final e = DestinationHistoryEntry.fromJson(
          Map<String, dynamic>.from(jsonDecode(s) as Map),
        );
        if (e.isValid) out.add(e);
      } catch (_) {}
    }
    out.sort((a, b) => b.usedAtMs.compareTo(a.usedAtMs));
    return out;
  }

  static Future<void> remember({
    required SharedPreferences prefs,
    required String userEmail,
    required String label,
    required double lat,
    required double lon,
    String kind = 'recent',
  }) async {
    final entry = DestinationHistoryEntry(
      label: label.trim().isEmpty ? 'Место' : label.trim(),
      lat: lat,
      lon: lon,
      usedAtMs: DateTime.now().millisecondsSinceEpoch,
      kind: kind,
    );
    if (!entry.isValid) return;
    final prev = await load(prefs: prefs, userEmail: userEmail);
    final dedup = <DestinationHistoryEntry>[entry];
    for (final p in prev) {
      final sameGeo = (p.lat - entry.lat).abs() < 1e-4 &&
          (p.lon - entry.lon).abs() < 1e-4;
      final sameLabel =
          p.label.toLowerCase() == entry.label.toLowerCase();
      if (sameGeo || sameLabel) continue;
      dedup.add(p);
      if (dedup.length >= maxEntries) break;
    }
    await prefs.setStringList(
      _key(userEmail),
      [for (final e in dedup) jsonEncode(e.toJson())],
    );
  }

  static Future<void> clear({
    required SharedPreferences prefs,
    required String userEmail,
  }) async {
    await prefs.remove(_key(userEmail));
  }
}
