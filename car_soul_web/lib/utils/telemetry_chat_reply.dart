/// Локальные ответы по телематике в чате (slim Android TelemetryChatReply).
enum TelemetryChatAspect {
  voltage,
  location,
  speed,
  ignition,
}

class TelemetryChatReply {
  TelemetryChatReply._();

  static String _norm(String s) => s.toLowerCase().replaceAll('ё', 'е');

  static Set<TelemetryChatAspect> detectAspects(String text) {
    final t = _norm(text);
    final out = <TelemetryChatAspect>{};
    final advice = RegExp(
      r'почему|разряжа|что\s+делать|советуй|объясн',
    ).hasMatch(t);

    if (!advice &&
        RegExp(r'напряжен|бортов\w*\s+напряжен|акб|аккумулятор|сколько\s+вольт')
            .hasMatch(t) &&
        !RegExp(r'когда\s+менять|пора\s+менять').hasMatch(t)) {
      out.add(TelemetryChatAspect.voltage);
    }
    if (RegExp(
      r'где\s+ты|где\s+наход|адрес|местополож|координат',
    ).hasMatch(t)) {
      out.add(TelemetryChatAspect.location);
    }
    if (RegExp(r'скорост|едешь|движешь|в\s+пути').hasMatch(t)) {
      out.add(TelemetryChatAspect.speed);
    }
    final ignitionPart = RegExp(r'катушк|свеч\w*\s+зажиган').hasMatch(t);
    if (!ignitionPart &&
        RegExp(
          r'зажиган|на\s+холост|мотор\s+завед|работает\s+двиг',
        ).hasMatch(t)) {
      out.add(TelemetryChatAspect.ignition);
    }
    if (out.isEmpty && RegExp(r'телемат|датчик').hasMatch(t)) {
      out.add(TelemetryChatAspect.voltage);
    }
    return out;
  }

  static String? formatFromSnapshot({
    required Set<TelemetryChatAspect> aspects,
    required Map<String, dynamic> merged,
    required Map<String, String> prefsLines,
  }) {
    if (aspects.isEmpty) return null;
    final lines = <String>[];

    if (aspects.contains(TelemetryChatAspect.voltage)) {
      final volt = _parseVoltage(merged);
      if (volt != null) {
        lines.add('Бортовое напряжение: ${volt.toStringAsFixed(1)} В.');
      } else {
        final cached = prefsLines['last_voltage_v'];
        if (cached != null && cached.isNotEmpty) {
          lines.add('Бортовое напряжение (последнее известное): $cached В.');
        } else {
          lines.add(
            'Напряжение с трекера сейчас не пришло. Открой «Карту» или подожди обновления полосы телематики.',
          );
        }
      }
    }

    if (aspects.contains(TelemetryChatAspect.speed)) {
      final state = prefsLines['motion_state'];
      final speed = prefsLines['last_speed_kmh'];
      if (state != null && state.isNotEmpty) {
        var line = 'Статус: $state';
        if (speed != null && speed.isNotEmpty) {
          line += ', ~$speed км/ч';
        }
        lines.add('$line.');
      } else if (speed != null && speed.isNotEmpty) {
        lines.add('Скорость по телематике: ~$speed км/ч.');
      }
    }

    if (aspects.contains(TelemetryChatAspect.location)) {
      final addr = (merged['address'] ?? prefsLines['last_address'])?.toString();
      if (addr != null && addr.trim().isNotEmpty) {
        lines.add('Адрес: ${addr.trim()}.');
      } else {
        lines.add(
          'Точный адрес не определён — нет свежих координат. Загляни на карту.',
        );
      }
    }

    if (aspects.contains(TelemetryChatAspect.ignition)) {
      final ign = prefsLines['last_ignition'];
      if (ign == 'on') {
        lines.add('Зажигание: включено.');
      } else if (ign == 'off') {
        lines.add('Зажигание: выключено.');
      }
    }

    final ts = prefsLines['last_telemetry_ts'];
    if (ts != null && ts.isNotEmpty) {
      final at = DateTime.tryParse(ts);
      if (at != null) {
        final age = DateTime.now().difference(at);
        if (age < const Duration(hours: 6)) {
          lines.add(
            'Снимок ~${age.inMinutes < 1 ? 1 : age.inMinutes} мин назад.',
          );
        }
      }
    }

    return lines.isEmpty ? null : lines.join('\n');
  }

  static double? _parseVoltage(Map<String, dynamic> merged) {
    final inputs = merged['inputs'] is Map
        ? Map<String, dynamic>.from(merged['inputs'] as Map)
        : <String, dynamic>{};
    final raw = inputs['power_voltage_v'] ??
        inputs['voltage'] ??
        merged['power_voltage_v'] ??
        merged['voltage'];
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw?.toString().trim() ?? '');
  }
}