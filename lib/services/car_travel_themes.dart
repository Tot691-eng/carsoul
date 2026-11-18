/// Тематики мест отдыха для автопутешествий (OSM-теги + настроения).
enum TravelMood {
  rest,
  adventure,
  culture,
  nature,
  romance,
  family,
  cityTrip,
  any,
}

class TravelTheme {
  final String id;
  final String title;
  final String emojiHint;
  /// Overpass filter body without surrounding node/way wrappers.
  final String overpassFilter;
  final Set<TravelMood> moods;
  final double preferredRadiusKm;

  const TravelTheme({
    required this.id,
    required this.title,
    required this.emojiHint,
    required this.overpassFilter,
    required this.moods,
    this.preferredRadiusKm = 80,
  });
}

/// 35+ тематик. В чат уходит только 1–2 случайных/по настроению.
class CarTravelThemes {
  CarTravelThemes._();

  static const List<TravelTheme> all = [
    TravelTheme(
      id: 'camping',
      title: 'Кемпинги',
      emojiHint: 'палатки',
      overpassFilter: '["tourism"="camp_site"]',
      moods: {TravelMood.rest, TravelMood.nature, TravelMood.adventure, TravelMood.family},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'glamping',
      title: 'Глэмпинги и шале',
      emojiHint: 'комфорт на природе',
      overpassFilter: '["tourism"="chalet"]',
      moods: {TravelMood.rest, TravelMood.romance, TravelMood.nature},
      preferredRadiusKm: 100,
    ),
    TravelTheme(
      id: 'chalet',
      title: 'Домики и шале',
      emojiHint: 'домик',
      overpassFilter: '["tourism"="chalet"]',
      moods: {TravelMood.rest, TravelMood.romance, TravelMood.family},
      preferredRadiusKm: 100,
    ),
    TravelTheme(
      id: 'trails',
      title: 'Туристические тропы',
      emojiHint: 'тропа',
      overpassFilter: '["route"="hiking"]',
      moods: {TravelMood.adventure, TravelMood.nature},
      preferredRadiusKm: 90,
    ),
    TravelTheme(
      id: 'cities',
      title: 'Города и городки',
      emojiHint: 'город',
      overpassFilter: '["place"~"town|city"]',
      moods: {TravelMood.cityTrip, TravelMood.culture, TravelMood.family},
      preferredRadiusKm: 150,
    ),
    TravelTheme(
      id: 'estates',
      title: 'Усадьбы и поместья',
      emojiHint: 'усадьба',
      overpassFilter: '["historic"~"manor|castle"]',
      moods: {TravelMood.culture, TravelMood.romance, TravelMood.cityTrip},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'attractions',
      title: 'Интересные места',
      emojiHint: 'аттракцион',
      overpassFilter: '["tourism"="attraction"]',
      moods: {TravelMood.any, TravelMood.cityTrip, TravelMood.family, TravelMood.culture},
      preferredRadiusKm: 80,
    ),
    TravelTheme(
      id: 'nature',
      title: 'Природные достопримечательности',
      emojiHint: 'природа',
      overpassFilter: '["natural"~"peak|cliff|spring|cave_entrance|volcano"]["name"]',
      moods: {TravelMood.nature, TravelMood.adventure, TravelMood.rest},
      preferredRadiusKm: 100,
    ),
    TravelTheme(
      id: 'parks',
      title: 'Парки',
      emojiHint: 'парк',
      overpassFilter: '["leisure"="park"]["name"]',
      moods: {TravelMood.rest, TravelMood.family, TravelMood.nature, TravelMood.romance},
      preferredRadiusKm: 60,
    ),
    TravelTheme(
      id: 'hotels',
      title: 'Отели',
      emojiHint: 'отель',
      overpassFilter: '["tourism"="hotel"]',
      moods: {TravelMood.rest, TravelMood.romance, TravelMood.cityTrip},
      preferredRadiusKm: 80,
    ),
    TravelTheme(
      id: 'guest_house',
      title: 'Гостевые дома',
      emojiHint: 'гостевой дом',
      overpassFilter: '["tourism"="guest_house"]',
      moods: {TravelMood.rest, TravelMood.romance, TravelMood.nature},
      preferredRadiusKm: 100,
    ),
    TravelTheme(
      id: 'museums',
      title: 'Музеи',
      emojiHint: 'музей',
      overpassFilter: '["tourism"="museum"]',
      moods: {TravelMood.culture, TravelMood.cityTrip, TravelMood.family},
      preferredRadiusKm: 90,
    ),
    TravelTheme(
      id: 'castles',
      title: 'Замки и крепости',
      emojiHint: 'замок',
      overpassFilter: '["historic"="castle"]',
      moods: {TravelMood.culture, TravelMood.adventure, TravelMood.romance},
      preferredRadiusKm: 140,
    ),
    TravelTheme(
      id: 'monasteries',
      title: 'Монастыри и храмы',
      emojiHint: 'монастырь',
      overpassFilter: '["historic"~"monastery|church"]',
      moods: {TravelMood.culture, TravelMood.rest, TravelMood.cityTrip},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'beaches',
      title: 'Пляжи',
      emojiHint: 'пляж',
      overpassFilter: '["natural"="beach"]',
      moods: {TravelMood.rest, TravelMood.family, TravelMood.romance, TravelMood.nature},
      preferredRadiusKm: 150,
    ),
    TravelTheme(
      id: 'lakes',
      title: 'Озёра',
      emojiHint: 'озеро',
      overpassFilter: '["natural"="water"]["water"="lake"]["name"]',
      moods: {TravelMood.nature, TravelMood.rest, TravelMood.romance, TravelMood.family},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'viewpoints',
      title: 'Смотровые площадки',
      emojiHint: 'вид',
      overpassFilter: '["tourism"="viewpoint"]',
      moods: {TravelMood.nature, TravelMood.romance, TravelMood.adventure, TravelMood.cityTrip},
      preferredRadiusKm: 90,
    ),
    TravelTheme(
      id: 'waterfalls',
      title: 'Водопады',
      emojiHint: 'водопад',
      overpassFilter: '["waterway"="waterfall"]',
      moods: {TravelMood.nature, TravelMood.adventure, TravelMood.romance},
      preferredRadiusKm: 150,
    ),
    TravelTheme(
      id: 'caves',
      title: 'Пещеры',
      emojiHint: 'пещера',
      overpassFilter: '["natural"="cave_entrance"]',
      moods: {TravelMood.adventure, TravelMood.nature},
      preferredRadiusKm: 140,
    ),
    TravelTheme(
      id: 'zoos',
      title: 'Зоопарки',
      emojiHint: 'зоопарк',
      overpassFilter: '["tourism"="zoo"]',
      moods: {TravelMood.family},
      preferredRadiusKm: 100,
    ),
    TravelTheme(
      id: 'theme_parks',
      title: 'Парки развлечений',
      emojiHint: 'аттракционы',
      overpassFilter: '["tourism"="theme_park"]',
      moods: {TravelMood.family, TravelMood.adventure},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'gardens',
      title: 'Ботанические сады',
      emojiHint: 'сад',
      overpassFilter: '["leisure"="garden"]["name"]',
      moods: {TravelMood.nature, TravelMood.romance, TravelMood.rest, TravelMood.culture},
      preferredRadiusKm: 80,
    ),
    TravelTheme(
      id: 'picnic',
      title: 'Пикниковые зоны',
      emojiHint: 'пикник',
      overpassFilter: '["tourism"="picnic_site"]',
      moods: {TravelMood.family, TravelMood.rest, TravelMood.nature},
      preferredRadiusKm: 70,
    ),
    TravelTheme(
      id: 'ruins',
      title: 'Руины и древности',
      emojiHint: 'руины',
      overpassFilter: '["historic"="ruins"]',
      moods: {TravelMood.culture, TravelMood.adventure},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'monuments',
      title: 'Памятники',
      emojiHint: 'памятник',
      overpassFilter: '["historic"~"monument|memorial"]["name"]',
      moods: {TravelMood.culture, TravelMood.cityTrip},
      preferredRadiusKm: 70,
    ),
    TravelTheme(
      id: 'galleries',
      title: 'Галереи и выставки',
      emojiHint: 'галерея',
      overpassFilter: '["tourism"="gallery"]',
      moods: {TravelMood.culture, TravelMood.cityTrip},
      preferredRadiusKm: 80,
    ),
    TravelTheme(
      id: 'spas',
      title: 'Спа и бани',
      emojiHint: 'спа',
      overpassFilter: '["amenity"~"spa|sauna"]',
      moods: {TravelMood.rest, TravelMood.romance},
      preferredRadiusKm: 80,
    ),
    TravelTheme(
      id: 'farmstay',
      title: 'Агротуризм',
      emojiHint: 'ферма',
      overpassFilter: '["tourism"="farm"]',
      moods: {TravelMood.family, TravelMood.rest, TravelMood.nature},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'vineyards',
      title: 'Винодельни и виноградники',
      emojiHint: 'вино',
      // Только производство/лозы — не бары и не магазины.
      overpassFilter:
          '["craft"="winery"];["landuse"="vineyard"];["tourism"="wine_cellar"]',
      moods: {TravelMood.romance, TravelMood.culture, TravelMood.rest},
      preferredRadiusKm: 150,
    ),
    TravelTheme(
      id: 'hot_springs',
      title: 'Горячие источники',
      emojiHint: 'термы',
      overpassFilter: '["natural"="hot_spring"]',
      moods: {TravelMood.rest, TravelMood.nature, TravelMood.romance},
      preferredRadiusKm: 200,
    ),
    TravelTheme(
      id: 'fishing',
      title: 'Места для рыбалки',
      emojiHint: 'рыбалка',
      overpassFilter: '["leisure"="fishing"]',
      moods: {TravelMood.rest, TravelMood.nature, TravelMood.adventure},
      preferredRadiusKm: 100,
    ),
    TravelTheme(
      id: 'birdwatching',
      title: 'Наблюдение за птицами',
      emojiHint: 'птицы',
      overpassFilter: '["leisure"="bird_hide"]',
      moods: {TravelMood.nature, TravelMood.rest},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'horse',
      title: 'Конные прогулки',
      emojiHint: 'лошади',
      overpassFilter: '["sport"="equestrian"]',
      moods: {TravelMood.adventure, TravelMood.family, TravelMood.romance},
      preferredRadiusKm: 100,
    ),
    TravelTheme(
      id: 'cycling',
      title: 'Веломаршруты',
      emojiHint: 'велосипед',
      overpassFilter: '["route"="bicycle"]',
      moods: {TravelMood.adventure, TravelMood.nature},
      preferredRadiusKm: 80,
    ),
    TravelTheme(
      id: 'towers',
      title: 'Смотровые башни',
      emojiHint: 'башня',
      overpassFilter: '["man_made"="tower"]["tourism"]',
      moods: {TravelMood.adventure, TravelMood.cityTrip, TravelMood.nature},
      preferredRadiusKm: 100,
    ),
    TravelTheme(
      id: 'reservoirs',
      title: 'Водохранилища',
      emojiHint: 'водоём',
      overpassFilter: '["landuse"="reservoir"]["name"]',
      moods: {TravelMood.nature, TravelMood.rest, TravelMood.adventure},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'artwork',
      title: 'Уличное искусство',
      emojiHint: 'арт',
      overpassFilter: '["tourism"="artwork"]["name"]',
      moods: {TravelMood.culture, TravelMood.cityTrip},
      preferredRadiusKm: 50,
    ),
    TravelTheme(
      id: 'aquarium',
      title: 'Океанариумы',
      emojiHint: 'океанариум',
      overpassFilter: '["tourism"="aquarium"]',
      moods: {TravelMood.family, TravelMood.cityTrip},
      preferredRadiusKm: 120,
    ),
    TravelTheme(
      id: 'wilderness_hut',
      title: 'Приюты в горах',
      emojiHint: 'приют',
      overpassFilter: '["tourism"="wilderness_hut"]',
      moods: {TravelMood.adventure, TravelMood.nature},
      preferredRadiusKm: 180,
    ),
    TravelTheme(
      id: 'caravan',
      title: 'Стоянки для автодомов',
      emojiHint: 'автодом',
      overpassFilter: '["tourism"="caravan_site"]',
      moods: {TravelMood.adventure, TravelMood.rest, TravelMood.nature},
      preferredRadiusKm: 150,
    ),
  ];

  static TravelTheme? byId(String id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return null;
  }

  static List<TravelTheme> forMood(TravelMood mood) {
    if (mood == TravelMood.any) return List<TravelTheme>.from(all);
    final matched = all.where((t) => t.moods.contains(mood) || t.moods.contains(TravelMood.any)).toList();
    return matched.isEmpty ? List<TravelTheme>.from(all) : matched;
  }
}
