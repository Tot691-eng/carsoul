import 'dart:convert';

/// Разбор широты/долготы из ответа телематики (разные поля и вложенный inputs).
class TelemetryCoordsUtils {
  TelemetryCoordsUtils._();

  static double? parseCoord(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) {
      final t = v.trim().replaceAll(',', '.');
      if (t.isEmpty) return null;
      return double.tryParse(t);
    }
    return null;
  }

  static ({double? lat, double? lon}) parseLatLon(Map<String, dynamic> m) {
    var lat = parseCoord(m['latitude'] ?? m['lat']);
    var lon = parseCoord(m['longitude'] ?? m['lon'] ?? m['lng']);

    if (lat != null && lon != null) {
      return (lat: lat, lon: lon);
    }

    final fromInputs = _fromInputs(m['inputs']);
    if (fromInputs.lat != null && fromInputs.lon != null) {
      return fromInputs;
    }

    return (lat: lat, lon: lon);
  }

  static ({double? lat, double? lon}) _fromInputs(dynamic raw) {
    Map<String, dynamic>? map;
    if (raw is Map) {
      map = Map<String, dynamic>.from(raw);
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          map = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    if (map == null) return (lat: null, lon: null);

    final lat = parseCoord(
      map['latitude'] ?? map['lat'] ?? map['LAT'] ?? map['y'],
    );
    final lon = parseCoord(
      map['longitude'] ?? map['lon'] ?? map['lng'] ?? map['LON'] ?? map['x'],
    );
    return (lat: lat, lon: lon);
  }
}
