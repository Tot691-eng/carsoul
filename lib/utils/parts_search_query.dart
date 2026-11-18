import '../models/car.dart';
import 'parts_vocab.dart';

/// Фрагмент ссылки на машину в запросе («для птички», «на ласточку»…).
String? extractCarReferenceFromPartsQuery(String userText) {
  final t = userText.trim();
  if (t.isEmpty) return null;

  final m1 = RegExp(r'\s+для\s+(.+)$', caseSensitive: false).firstMatch(t);
  if (m1 != null) {
    final ref = m1.group(1)?.trim();
    if (ref != null && ref.isNotEmpty) return ref;
  }

  final m2 = RegExp(
    r'\s+на\s+([^\s,.!?-]+(?:\s+[^\s,.!?-]+){0,2})$',
    caseSensitive: false,
  ).firstMatch(t);
  if (m2 != null) {
    final ref = m2.group(1)?.trim();
    if (ref != null && ref.isNotEmpty) return ref;
  }

  return null;
}

int _scoreCarMatch({
  required Car car,
  required String normFull,
  required List<String> tokens,
  String? explicitRef,
}) {
  final nick = car.nickname.trim().toLowerCase().replaceAll('ё', 'е');
  final brand = car.brand.trim().toLowerCase().replaceAll('ё', 'е');
  final model = car.model.trim().toLowerCase().replaceAll('ё', 'е');
  final display = car.getDisplayName().toLowerCase().replaceAll('ё', 'е');
  final generation = car.generation.trim().toLowerCase().replaceAll('ё', 'е');

  var score = 0;

  if (nick.isNotEmpty) {
    if (nick == normFull) score += 140;
    if (normFull.contains(nick)) score += 100;
    for (final t in tokens) {
      if (t.length >= 3 && nick == t) score += 90;
      if (t.length >= 3 && nick.contains(t)) score += 50;
      if (t.length >= 3 && t.contains(nick)) score += 40;
      if (t.length >= 4 && _stemMatch(nick, t)) score += 70;
    }
  }

  if (explicitRef != null) {
    final normRef = explicitRef.toLowerCase().replaceAll('ё', 'е');
    if (nick.isNotEmpty) {
      if (nick == normRef) score += 120;
      if (nick.contains(normRef) || normRef.contains(nick)) score += 80;
      if (_stemMatch(nick, normRef)) score += 90;
    }
    if (brand.isNotEmpty && normRef.contains(brand)) score += 25;
    if (model.isNotEmpty && normRef.contains(model)) score += 25;
    if (display.contains(normRef) || normRef.contains(display)) score += 30;
    if (generation.isNotEmpty && normRef.contains(generation)) score += 20;
  }

  if (brand.isNotEmpty && normFull.contains(brand)) score += 25;
  if (model.isNotEmpty && normFull.contains(model)) score += 25;
  if (display.contains(normFull) || normFull.contains(display)) score += 20;
  if (generation.isNotEmpty && normFull.contains(generation)) score += 15;

  return score;
}

bool _stemMatch(String a, String b) {
  if (a.length < 4 || b.length < 4) return false;
  final stemA = a.substring(0, 4);
  final stemB = b.substring(0, 4);
  return stemA == stemB || a.startsWith(stemB) || b.startsWith(stemA);
}

/// Подбирает машину из гаража по нику/названию из фразы.
Car resolveCarForPartsQuery({
  required List<Car> cars,
  required String userText,
  required Car fallback,
}) {
  if (cars.isEmpty) return fallback;

  final explicitRef = extractCarReferenceFromPartsQuery(userText);
  if (explicitRef == null) return fallback;

  final normFull = userText.toLowerCase().replaceAll('ё', 'е');
  final tokens = normFull
      .split(RegExp(r'[\s,.!?-]+'))
      .where((t) => t.length >= 2)
      .toList();

  Car? best;
  var bestScore = 0;
  for (final car in cars) {
    final score = _scoreCarMatch(
      car: car,
      normFull: normFull,
      tokens: tokens,
      explicitRef: explicitRef,
    );
    if (score > bestScore) {
      bestScore = score;
      best = car;
    }
  }

  if (best != null && bestScore >= 40) {
    if (best.id == fallback.id) return best;
    final fallbackScore = _scoreCarMatch(
      car: fallback,
      normFull: normFull,
      tokens: tokens,
      explicitRef: explicitRef,
    ) + 35;
    if (bestScore >= fallbackScore) return best;
    return fallback;
  }
  return fallback;
}

/// Убирает из фразы чата служебные слова («подбери», «найди»…), оставляет название запчасти.
String extractPartsQueryFromChat(String userText) {
  var t = userText.trim();
  if (t.isEmpty) return t;

  var lower = t.toLowerCase();
  const stripStarts = [
    'сможешь найти',
    'можешь найти',
    'подбери мне',
    'подбери',
    'подобрать',
    'найди мне',
    'найди',
    'найти',
    'ищу',
    'нужны',
    'нужна',
    'нужно',
    'нужен',
    'закажи',
    'купи',
    'поиск',
  ];
  for (final p in stripStarts) {
    if (lower.startsWith(p)) {
      t = t.substring(p.length).trim();
      lower = t.toLowerCase();
      break;
    }
  }

  t = t.replaceFirst(
    RegExp(
      r'^(для|на|мне|пожалуйста|плиз)\s+',
      caseSensitive: false,
    ),
    '',
  ).trim();

  t = t.replaceFirst(
    RegExp(r'\s+для\s+.+$', caseSensitive: false),
    '',
  ).trim();
  t = t.replaceFirst(
    RegExp(
      r'\s+на\s+[^\s,.!?-]+(?:\s+[^\s,.!?-]+){0,2}$',
      caseSensitive: false,
    ),
    '',
  ).trim();

  final m = PartsVocab.match(t);
  if (m != null) {
    final canonical = m.$2;
    final normT = t.toLowerCase().replaceAll('ё', 'е');
    final normCanon = canonical.toLowerCase().replaceAll('ё', 'е');
    final words = normT.split(RegExp(r'\s+')).where((w) => w.length > 2).toList();
    final hasExtraSpec = words.length >= 2 ||
        normT.contains('мотор') ||
        normT.contains('насос') ||
        normT.contains('рейк') ||
        normT.contains('тяг') ||
        normT.contains('подшипник') ||
        normT.contains('передн') ||
        normT.contains('задн');
    final isShortAlias = normT.length <= normCanon.length + 10;
    if (!hasExtraSpec && (normT == normCanon || isShortAlias)) {
      t = canonical;
    }
  }

  return t.isEmpty ? userText.trim() : t;
}

/// Нормализация запроса подборa запчастей с учётом авто пользователя.
String buildPartsSearchQuery({
  required String userText,
  required Car car,
}) {
  final raw = userText.trim();
  if (raw.isEmpty) return raw;

  final brand = car.brand.trim();
  final model = car.model.trim();
  final generation = car.generation.trim();
  final year = car.year;
  final lower = raw.toLowerCase();

  final hasBrand = brand.isNotEmpty &&
      (lower.contains(brand.toLowerCase()) ||
          _brandAliases(brand).any(lower.contains));
  final hasModel = model.isNotEmpty && lower.contains(model.toLowerCase());
  final hasGeneration = generation.isNotEmpty &&
      lower.contains(generation.toLowerCase());
  final hasYear = year != null && lower.contains('$year');

  final buf = StringBuffer();
  // Сначала деталь — каталог чаще целит в нужный узел; марка/модель/год — уточнение.
  buf.write(raw);
  if (brand.isNotEmpty && !hasBrand) buf.write(' $brand');
  if (model.isNotEmpty && !hasModel) buf.write(' $model');
  if (generation.isNotEmpty && !hasGeneration) buf.write(' $generation');
  if (year != null && !hasYear) buf.write(' $year');
  return buf.toString().trim();
}

/// VIN для подбора: из карточки или локального хранилища.
Future<String> resolveVinForCar(Car car, Future<String?> Function(int carId) loadStoredVin) async {
  final fromCar = car.vin.trim();
  if (fromCar.length == 17) return fromCar.toUpperCase();
  final stored = (await loadStoredVin(car.id))?.trim() ?? '';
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
