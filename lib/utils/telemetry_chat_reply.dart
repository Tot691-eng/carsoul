/// Локальные ответы по телематике в чате (напряжение, адрес, движение).
enum TelemetryChatAspect {
  voltage,
  location,
  speed,
  ignition,
}

class TelemetryChatReply {
  TelemetryChatReply._();

  static String _norm(String s) => s.toLowerCase().replaceAll('ё', 'е');

  /// «Почему / что может / разряжается» — не сырой статус, а разбор через GPT.
  static bool looksLikeAdviceNotStatus(String text) {
    final t = _norm(text);
    return RegExp(
      r'почему|из[-\s]?за\s+чего|по\s+какой\s+причин|разряжа|'
      r'что\s+может|какие\s+проблем|чем\s+грозит|как\s+не\s+допуст|'
      r'что\s+делать|как\s+быть|может\s+ли|причин[аы]|советуй|'
      r'объясн|разбер',
    ).hasMatch(t);
  }

  static Set<TelemetryChatAspect> detectAspects(String text) {
    final t = _norm(text);
    final out = <TelemetryChatAspect>{};
    final advice = looksLikeAdviceNotStatus(t);

    // «Какое напряжение?» — цифры. «Почему разряжается АКБ?» — не сюда.
    final asksVoltageReading = RegExp(
      r'какое\s+напряжен|сколько\s+вольт|бортов\w*\s+напряжен|'
      r'покажи\s+напряжен|напряжение\s+(сейчас|сейчас\s+какое)|'
      r'какой\s+заряд',
    ).hasMatch(t);
    if (!advice &&
        RegExp(r'напряжен|бортов\w*\s+напряжен|акб|аккумулятор').hasMatch(t) &&
        !RegExp(r'когда\s+менять|когда\s+замен|пора\s+менять|ресурс').hasMatch(t)) {
      out.add(TelemetryChatAspect.voltage);
    } else if (asksVoltageReading) {
      out.add(TelemetryChatAspect.voltage);
    }
    if (RegExp(
      r'где\s+ты|где\s+наход|где\s+сейчас|адрес|координат|местополож|локац|'
      r'какой\s+адрес',
    ).hasMatch(t)) {
      out.add(TelemetryChatAspect.location);
    }
    if (RegExp(r'скорост|едешь|движешь|движется|в\s+пути').hasMatch(t)) {
      out.add(TelemetryChatAspect.speed);
    }
    // «катушка/свечи зажигания» — запчасти, не статус зажигания.
    final ignitionPart = RegExp(
      r'катушк|свеч\w*\s+зажиган|зажиган\w*\s+свеч|ignition\s+coil|spark\s+plug',
    ).hasMatch(t);
    if (!ignitionPart &&
        RegExp(
          r'(включен[оа]?\s+ли\s+)?зажиган|'
          r'статус\s+зажиган|'
          r'зажиган\w*\s+(вкл|выкл|есть|нет)|'
          r'на\s+холост|'
          r'работает\s+двиг|'
          r'мотор\s+завед',
        ).hasMatch(t)) {
      out.add(TelemetryChatAspect.ignition);
    }

    if (out.isEmpty &&
        RegExp(r'телемат|датчик|параметр').hasMatch(t)) {
      out.addAll([
        TelemetryChatAspect.voltage,
        TelemetryChatAspect.location,
        TelemetryChatAspect.speed,
      ]);
    }
    return out;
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

  static String _voltageAssessment({
    required double v,
    required int supplyV,
    required bool running,
  }) {
    if (supplyV >= 24) {
      if (!running) {
        if (v < 22.2) return 'низкое для стоянки (24 В бортсеть)';
        if (v < 24.5) return 'допустимо для стоянки';
        return 'хороший заряд на стоянке';
      }
      if (v < 25.2) return 'ниже нормы при работе двигателя';
      if (v > 29.6) return 'повышенное при работе';
      return 'в норме при работе двигателя';
    }
    if (!running) {
      if (v < 11.0) return 'низкое для стоянки';
      if (v < 12.4) return 'допустимо для стоянки';
      return 'хороший заряд на стоянке';
    }
    if (v < 12.6) return 'ниже нормы при работе двигателя';
    if (v > 14.8) return 'повышенное при работе';
    return 'в норме при работе двигателя';
  }

  static String? format({
    required Set<TelemetryChatAspect> aspects,
    required Map<String, dynamic> merged,
    required Map<String, dynamic> prefsSnapshot,
    required int supplyVoltageV,
  }) {
    if (aspects.isEmpty) return null;

    final lines = <String>[];
    final ignition = prefsSnapshot['last_ignition_on'] == true;
    final running = ignition ||
        prefsSnapshot['motion_confirmed'] == true ||
        ((double.tryParse(prefsSnapshot['last_speed_kmh']?.toString() ?? '') ??
                0) >=
            5.0);

    if (aspects.contains(TelemetryChatAspect.voltage)) {
      final v = _parseVoltage(merged);
      if (v != null) {
        final assess =
            _voltageAssessment(v: v, supplyV: supplyVoltageV, running: running);
        lines.add(
          'Бортовое напряжение: ${v.toStringAsFixed(2)} В ($assess).',
        );
      } else {
        final cached = prefsSnapshot['last_voltage_v']?.toString().trim();
        if (cached != null && cached.isNotEmpty) {
          lines.add('Бортовое напряжение (последний снимок): $cached.');
        } else {
          lines.add('Напряжение сейчас не пришло с трекера. Открой вкладку «Карта» — обновлю данные.');
        }
      }
    }

    if (aspects.contains(TelemetryChatAspect.location) ||
        aspects.contains(TelemetryChatAspect.speed)) {
      final lat = (merged['latitude'] as num?)?.toDouble() ??
          double.tryParse(merged['latitude']?.toString() ?? '');
      final lon = (merged['longitude'] as num?)?.toDouble() ??
          double.tryParse(merged['longitude']?.toString() ?? '');
      final address = (merged['address'] ??
              merged['addr'] ??
              merged['location_address'] ??
              prefsSnapshot['last_address'])
          ?.toString()
          .trim();

      final statusRaw = prefsSnapshot['movement_status']?.toString() ?? '';
      final status = statusRaw.replaceFirst('Статус:', '').trim();
      final speedStr = prefsSnapshot['last_speed_kmh']?.toString().trim();

      if (aspects.contains(TelemetryChatAspect.speed)) {
        if (status.isNotEmpty) {
          var move = 'Статус: $status';
          if (speedStr != null && speedStr.isNotEmpty) {
            move += ', скорость ~$speedStr км/ч';
          }
          lines.add('$move.');
        } else if (speedStr != null && speedStr.isNotEmpty) {
          lines.add('Скорость по телематике: ~$speedStr км/ч.');
        }
      }

      if (aspects.contains(TelemetryChatAspect.location)) {
        if (address != null && address.isNotEmpty) {
          lines.add('Адрес: $address.');
        }
        if (lat != null && lon != null) {
          lines.add(
            'Координаты: ${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}.',
          );
        } else if (address == null || address.isEmpty) {
          lines.add(
            'Точный адрес пока не определён — нет свежих координат с трекера. '
            'Открой «Карту», чтобы подтянуть местоположение.',
          );
        }
      }
    }

    if (aspects.contains(TelemetryChatAspect.ignition)) {
      if (prefsSnapshot['last_ignition_on'] == true) {
        lines.add('Зажигание: включено.');
      } else if (prefsSnapshot['last_ignition_on'] == false) {
        lines.add('Зажигание: выключено.');
      }
    }

    final ts = prefsSnapshot['last_telemetry_ts']?.toString().trim();
    if (ts != null && ts.isNotEmpty) {
      final at = DateTime.tryParse(ts);
      if (at != null) {
        final age = DateTime.now().difference(at);
        if (age < const Duration(hours: 2)) {
          lines.add(
            'Данные телематики обновлены ${age.inMinutes < 1 ? 'только что' : '~${age.inMinutes} мин назад'}.',
          );
        }
      }
    }

    return lines.isEmpty ? null : lines.join('\n');
  }
}
