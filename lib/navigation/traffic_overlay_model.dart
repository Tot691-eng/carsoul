// Задел под будущую визуализацию пробок.
// На этом этапе модель есть, рисование — нет.
// Не выводить цвет «heavy» без достоверных сегментных данных.

enum TrafficCongestionLevel {
  free,
  moderate,
  heavy,
  unknown,
}

enum TrafficDataKind {
  /// Официальный ETA поставщика по маршруту — не покраска участков.
  providerEta,

  /// TI-оценка (в т.ч. derived) — только с confidence ≠ NO_DATA.
  tiDerived,

  /// Собственные GPS-наблюдения (после согласия).
  ownGps,

  unknown,
}

class TrafficOverlaySegment {
  const TrafficOverlaySegment({
    required this.geometry,
    this.congestion = TrafficCongestionLevel.unknown,
    this.dataSource = '',
    this.dataTimestamp,
    this.confidence = 'NO_DATA',
    this.dataKind = TrafficDataKind.unknown,
  });

  final List<({double lat, double lon})> geometry;
  final TrafficCongestionLevel congestion;
  final String dataSource;
  final String? dataTimestamp;
  final String confidence;
  final TrafficDataKind dataKind;

  /// Можно ли красить сегмент на карте в будущем.
  bool get mayPaint {
    if (confidence == 'NO_DATA') return false;
    if (congestion == TrafficCongestionLevel.unknown) return false;
    if (dataKind == TrafficDataKind.unknown) return false;
    if (dataKind == TrafficDataKind.providerEta) return false;
    return geometry.length >= 2;
  }
}

class TrafficOverlayModel {
  const TrafficOverlayModel({
    this.segments = const [],
    this.routeBoundOnly = true,
  });

  final List<TrafficOverlaySegment> segments;
  final bool routeBoundOnly;

  static const empty = TrafficOverlayModel();

  /// Пока всегда пусто: Traffic Flow Overlay — следующий этап.
  List<TrafficOverlaySegment> get paintableSegments =>
      segments.where((s) => s.mayPaint).toList();
}
