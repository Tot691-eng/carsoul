import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/distance_unit_provider.dart';

/// Хранение пробега всегда в км; на экране — км или мили.
class DistanceFormat {
  const DistanceFormat({required this.useMiles});

  final bool useMiles;

  static const double kmToMiles = 0.621371192;

  factory DistanceFormat.of(BuildContext context, {bool listen = true}) {
    final p = listen
        ? context.watch<DistanceUnitProvider>()
        : context.read<DistanceUnitProvider>();
    return DistanceFormat(useMiles: p.useMiles);
  }

  String get unit => useMiles ? 'миль' : 'км';

  String get unitPerDay => useMiles ? 'миль/день' : 'км/день';

  String get perUnitTitle => useMiles ? '1 мили' : '1 км';

  double fromKm(num km) => useMiles ? km.toDouble() * kmToMiles : km.toDouble();

  int fromKmInt(num km) => fromKm(km).round();

  /// Ввод с экрана → км для сохранения.
  int toKmInt(num display) {
    if (!useMiles) return display.round();
    return (display.toDouble() / kmToMiles).round();
  }

  String mileage(num km, {int? decimals}) {
    final v = fromKm(km);
    final abs = v.abs();
    String numStr;
    if (decimals != null) {
      numStr = v.toStringAsFixed(decimals);
    } else if (abs >= 100 || useMiles && abs >= 10) {
      numStr = v.round().toString();
    } else if (abs >= 10) {
      numStr = v.toStringAsFixed(1);
    } else {
      numStr = v.toStringAsFixed(abs < 1 && abs > 0 ? 2 : 1);
    }
    return '$numStr $unit';
  }

  String number(num km, {int? decimals}) {
    final v = fromKm(km);
    if (decimals != null) return v.toStringAsFixed(decimals);
    if (v.abs() >= 100) return v.round().toString();
    if (v.abs() >= 10) return v.toStringAsFixed(1);
    return v.toStringAsFixed(1);
  }

  /// Подписи вроде «10 000 км» / «25–35 000 км» → мили при необходимости.
  String rewriteKm(String text) {
    if (!useMiles) return text;
    return text.replaceAllMapped(
      RegExp(r'(\d[\d\s]*)(?:\s*[–-]\s*(\d[\d\s]*))?(\+)?\s*км'),
      (m) {
        int parse(String? raw) {
          if (raw == null) return 0;
          return int.tryParse(raw.replaceAll(RegExp(r'\s+'), '')) ?? 0;
        }

        String fmt(int km) {
          final n = fromKmInt(km);
          final s = n.toString();
          if (s.length <= 3) return s;
          final buf = StringBuffer();
          for (var i = 0; i < s.length; i++) {
            if (i > 0 && (s.length - i) % 3 == 0) buf.write('\u00a0');
            buf.write(s[i]);
          }
          return buf.toString();
        }

        final a = parse(m.group(1));
        final bRaw = m.group(2);
        final plus = m.group(3) ?? '';
        if (bRaw != null) {
          return '${fmt(a)}–${fmt(parse(bRaw))}$plus миль';
        }
        return '${fmt(a)}$plus миль';
      },
    );
  }
}
