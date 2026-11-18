/// Покрытие базы неисправностей (failure-DB) для предложения режима 🔧.
class FailureDiagnosticCoverage {
  final String brand;
  final String model;
  final int? yearFrom;
  final int? yearTo;
  final int cases;

  const FailureDiagnosticCoverage({
    required this.brand,
    required this.model,
    this.yearFrom,
    this.yearTo,
    this.cases = 0,
  });

  String get label {
    final years = _yearsLabel();
    return years == null ? '$brand $model' : '$brand $model ($years)';
  }

  String? _yearsLabel() {
    if (yearFrom == null && yearTo == null) return null;
    if (yearFrom != null && yearTo != null) {
      if (yearFrom == yearTo) return '$yearFrom';
      return '$yearFrom–$yearTo';
    }
    if (yearFrom != null) return 'с $yearFrom';
    return 'до $yearTo';
  }

  factory FailureDiagnosticCoverage.fromJson(Map<String, dynamic> m) {
    return FailureDiagnosticCoverage(
      brand: (m['brand'] ?? '').toString().trim(),
      model: (m['model'] ?? '').toString().trim(),
      yearFrom: (m['year_from'] as num?)?.toInt(),
      yearTo: (m['year_to'] as num?)?.toInt(),
      cases: (m['cases'] as num?)?.toInt() ?? 0,
    );
  }
}

class FailureDiagnosticCoverageCatalog {
  FailureDiagnosticCoverageCatalog._();

  /// Локальный fallback (как в docs/FAILURE_DATA_PIPELINE.md), если API недоступен.
  static const List<FailureDiagnosticCoverage> fallbackModels = [
    FailureDiagnosticCoverage(brand: 'Jeep', model: 'Wrangler TJ', yearFrom: 1996, yearTo: 2006),
    FailureDiagnosticCoverage(brand: 'Citroen', model: 'C4'),
    FailureDiagnosticCoverage(brand: 'Lada', model: 'Vesta Cross'),
    FailureDiagnosticCoverage(brand: 'Lada', model: '2105'),
    FailureDiagnosticCoverage(brand: 'Hyundai', model: 'Solaris', yearFrom: 2010, yearTo: 2026),
    FailureDiagnosticCoverage(brand: 'Opel', model: 'Astra H'),
    FailureDiagnosticCoverage(brand: 'Mitsubishi', model: 'Lancer 9'),
    FailureDiagnosticCoverage(brand: 'Mitsubishi', model: 'Lancer 10'),
    FailureDiagnosticCoverage(brand: 'Chevrolet', model: 'Cruze', yearFrom: 2009, yearTo: 2015),
  ];

  static const String expandingNote =
      'База типичных неисправностей пока для ограниченного списка моделей и постепенно расширяется.';

  static bool matchesCar({
    required String brand,
    required String model,
    int? year,
    required List<FailureDiagnosticCoverage> catalog,
  }) {
    final b = brand.trim().toLowerCase();
    final m = model.trim().toLowerCase();
    if (b.isEmpty || m.isEmpty) return false;
    for (final c in catalog) {
      final cb = c.brand.toLowerCase();
      final cm = c.model.toLowerCase();
      final brandOk = b.contains(cb) || cb.contains(b);
      final modelOk = m.contains(cm) || cm.contains(m) ||
          m.replaceAll(' ', '').contains(cm.replaceAll(' ', ''));
      if (!brandOk || !modelOk) continue;
      if (year != null) {
        if (c.yearFrom != null && year < c.yearFrom!) continue;
        if (c.yearTo != null && year > c.yearTo!) continue;
      }
      return true;
    }
    return false;
  }

  static String formatList(List<FailureDiagnosticCoverage> models, {int maxItems = 8}) {
    final labels = models.map((e) => e.label).where((s) => s.trim().isNotEmpty).toList();
    if (labels.isEmpty) return 'список пока уточняется';
    if (labels.length <= maxItems) return labels.join(', ');
    final head = labels.take(maxItems).join(', ');
    return '$head и ещё ${labels.length - maxItems}';
  }
}
