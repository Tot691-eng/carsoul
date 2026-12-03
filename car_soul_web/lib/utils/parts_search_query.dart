// Нормализация запроса подбора запчастей с учётом авто — паритет Android
// buildPartsSearchQuery (без chat-only helpers).

String buildPartsSearchQuery({
  required String userText,
  required Map<String, dynamic> car,
}) {
  final raw = userText.trim();
  if (raw.isEmpty) return raw;

  final brand = (car['brand'] ?? '').toString().trim();
  final model = (car['model'] ?? '').toString().trim();
  final generation = (car['generation'] ?? '').toString().trim();
  final yearRaw = car['year'];
  final year = yearRaw is int ? yearRaw : int.tryParse('$yearRaw');
  final lower = raw.toLowerCase();

  final hasBrand = brand.isNotEmpty &&
      (lower.contains(brand.toLowerCase()) ||
          _brandAliases(brand).any(lower.contains));
  final hasModel = model.isNotEmpty && lower.contains(model.toLowerCase());
  final hasGeneration =
      generation.isNotEmpty && lower.contains(generation.toLowerCase());
  final hasYear = year != null && lower.contains('$year');

  final buf = StringBuffer(raw);
  if (brand.isNotEmpty && !hasBrand) buf.write(' $brand');
  if (model.isNotEmpty && !hasModel) buf.write(' $model');
  if (generation.isNotEmpty && !hasGeneration) buf.write(' $generation');
  if (year != null && !hasYear) buf.write(' $year');
  return buf.toString().trim();
}

Future<String> resolveVinForCarMap(
  Map<String, dynamic> car,
  Future<String?> Function(Object? carId) loadStoredVin,
) async {
  final fromCar = (car['vin'] ?? '').toString().trim();
  if (fromCar.length == 17) return fromCar.toUpperCase();
  final id = car['id'];
  final stored = (await loadStoredVin(id))?.trim() ?? '';
  return stored.length == 17 ? stored.toUpperCase() : '';
}

List<String> _brandAliases(String brand) {
  final b = brand.toLowerCase();
  const map = {
    'citroen': ['citroen', 'ситроен', 'ситроён'],
    'citroën': ['citroen', 'ситроен', 'ситроён'],
    'peugeot': ['peugeot', 'пежо'],
    'renault': ['renault', 'рено'],
    'toyota': ['toyota', 'тойота'],
    'lexus': ['lexus', 'лексус'],
    'bmw': ['bmw', 'бмв'],
    'mercedes': ['mercedes', 'мерседес', 'мерс'],
    'volkswagen': ['volkswagen', 'vw', 'фольксваген', 'фолькс'],
    'skoda': ['skoda', 'шкода'],
    'hyundai': ['hyundai', 'хендай', 'хёндай'],
    'kia': ['kia', 'киа'],
    'lada': ['lada', 'ваз', 'лада'],
    'nissan': ['nissan', 'ниссан'],
  };
  for (final e in map.entries) {
    if (b.contains(e.key)) return e.value;
  }
  return [b];
}
