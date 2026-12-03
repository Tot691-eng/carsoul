/// Разбор полей телематики с учётом `inputs` (Galileo/DTM), как Android
/// `CarTelemetryCache.resolveVoltage` / speed / ignition.
class TelemetryFields {
  TelemetryFields._();

  static Map<String, dynamic> merge(
    Map<String, dynamic>? location,
    Map<String, dynamic>? sensors,
  ) {
    final out = <String, dynamic>{};
    if (location != null) out.addAll(location);
    if (sensors != null) {
      for (final e in sensors.entries) {
        if (e.key == 'inputs' && e.value is Map && out['inputs'] is Map) {
          out['inputs'] = {
            ...Map<String, dynamic>.from(out['inputs'] as Map),
            ...Map<String, dynamic>.from(e.value as Map),
          };
        } else if (e.key == 'sensors' && out['sensors'] == null) {
          out[e.key] = e.value;
        } else if (!out.containsKey(e.key) || out[e.key] == null) {
          out[e.key] = e.value;
        }
      }
    }
    return out;
  }

  static Map<String, dynamic> _inputs(Map<String, dynamic> m) {
    final raw = m['inputs'];
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {};
  }

  static double? _asVolts(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse('$v'.replaceAll(',', '.'));
  }

  static double? _voltsFromMv(dynamic v) {
    final n = _asVolts(v);
    if (n == null) return null;
    return n / 1000.0;
  }

  /// Бортовое питание: `inputs.power_voltage_v` раньше battery трекера.
  static double? resolveVoltage(Map<String, dynamic> merged) {
    final inputs = _inputs(merged);
    for (final key in [
      'power_voltage_v',
      'voltage',
      'battery_voltage_v',
      'power_voltage_mv',
      'battery_voltage_mv',
    ]) {
      final fromInputs = inputs[key];
      final fromRoot = merged[key];
      final v = key.endsWith('_mv')
          ? (_voltsFromMv(fromInputs) ?? _voltsFromMv(fromRoot))
          : (_asVolts(fromInputs) ?? _asVolts(fromRoot));
      if (v != null && v >= 5.0 && v <= 45.0) return v;
    }
    // sensors[] list fallback
    final list = merged['sensors'];
    if (list is List) {
      for (final s in list) {
        if (s is! Map) continue;
        final type = '${s['sensor_type'] ?? s['type'] ?? ''}'.toLowerCase();
        if (type.contains('power_voltage') ||
            type.contains('voltage') ||
            type.contains('battery')) {
          final v = _asVolts(s['value'] ?? s['val']);
          if (v != null && v >= 5.0 && v <= 45.0) return v;
        }
      }
    }
    return null;
  }

  static double? resolveSpeed(Map<String, dynamic> merged) {
    final inputs = _inputs(merged);
    for (final k in ['speed', 'speed_kmh', 'speedKmh']) {
      final v = _asVolts(merged[k] ?? inputs[k]);
      if (v != null && v >= 0 && v < 400) return v;
    }
    return null;
  }

  /// DTM: зажигание по маске `inputs.pin` (биты 0 и 2), как Android.
  static bool? _ignitionFromDtmPin(dynamic pinRaw) {
    final pin = pinRaw is num
        ? pinRaw.toInt()
        : int.tryParse('${pinRaw ?? ''}');
    if (pin == null) return null;
    return (pin & 0x5) != 0;
  }

  static bool? resolveIgnition(Map<String, dynamic> merged) {
    final inputs = _inputs(merged);
    for (final src in [merged['ignition'], merged['ignition_on'], inputs['ignition']]) {
      if (src == true) return true;
      if (src == false) return false;
      if (src == 1 || src == '1') return true;
      if (src == 0 || src == '0') return false;
    }
    return _ignitionFromDtmPin(inputs['pin']);
  }
}
