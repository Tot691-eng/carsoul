/// Запись о заправке (ручной ввод или от партнёра)
class RefuelEntry {
  static const String defaultPlaceLabel = 'Заправка';

  final String id;
  final String date; // dd.MM.yyyy
  final String place; // название АЗС / адрес
  final double volumeLiters;
  final int costRub;
  final int? mileageKm; // пробег на момент заправки, опционально

  RefuelEntry({
    required this.id,
    required this.date,
    required this.place,
    required this.volumeLiters,
    required this.costRub,
    this.mileageKm,
  });

  /// Подпись в списке заправок: без «—» и без текста из чата по умолчанию.
  String get displayPlace => formatDisplayPlace(place);

  static String normalizePlace(String raw) {
    final t = raw.trim();
    if (t.isEmpty || _isMissingPlace(t)) return defaultPlaceLabel;
    return t;
  }

  static String formatDisplayPlace(String raw) {
    return normalizePlace(raw);
  }

  static bool _isMissingPlace(String t) {
    const missing = {'—', '-', '–', 'нет', 'не указано', 'неизвестно'};
    return missing.contains(t.toLowerCase());
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'place': place,
        'volumeLiters': volumeLiters,
        'costRub': costRub,
        'mileageKm': mileageKm,
      };

  static RefuelEntry fromJson(Map<String, dynamic> json) => RefuelEntry(
        id: json['id'] as String? ?? '',
        date: json['date'] as String? ?? '',
        place: json['place'] as String? ?? '',
        volumeLiters: (json['volumeLiters'] is num)
            ? (json['volumeLiters'] as num).toDouble()
            : double.tryParse(json['volumeLiters']?.toString() ?? '') ?? 0,
        costRub: (json['costRub'] is int)
            ? json['costRub'] as int
            : int.tryParse(json['costRub']?.toString() ?? '') ?? 0,
        mileageKm: json['mileageKm'] as int?,
      );
}
