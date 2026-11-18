import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import '../utils/constants.dart';
import 'car_life_engagement_service.dart';
import 'chat_persistence_service.dart';
import 'virtual_odometer_service.dart';

class CarSoulBadge {
  const CarSoulBadge({
    required this.key,
    required this.title,
    required this.description,
  });

  final String key;
  final String title;
  final String description;

  String displayTitle({required bool useMiles}) {
    if (key == 'first_km') {
      return useMiles ? 'Первые мили' : 'Первые километры';
    }
    return title;
  }
}

class CarSoulRank {
  const CarSoulRank({
    required this.title,
    required this.blurb,
    required this.nextHint,
    required this.level,
  });

  final String title;
  final String blurb;
  final String nextHint;
  final int level;
}

/// Совместные достижения владельца и машины (пробег, время, активность).
class CarMilestoneEngagementService {
  CarMilestoneEngagementService._();

  static String _flag(int carId, String key) => 'car_${carId}_milestone_$key';
  static String _pairedAtKey(int carId) => 'car_${carId}_paired_at';
  static String _mileageAtPairingKey(int carId) => 'car_${carId}_mileage_at_pairing';

  static const String _mileageBaselineV2Suffix = '_mileage_at_pairing_v2';

  static Future<void> ensurePairingBaseline({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return;
    await _backfillPairedAt(car: car, prefs: prefs);
    await _backfillMileageBaseline(car: car, prefs: prefs);
  }

  static Future<void> _backfillPairedAt({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    DateTime? best = DateTime.tryParse(
      prefs.getString(_pairedAtKey(car.id)) ?? '',
    );
    try {
      final msgs = await ChatPersistenceService.loadForCar(prefs, car.id);
      if (msgs != null && msgs.isNotEmpty) {
        var oldest = msgs.first.timestamp;
        for (final m in msgs) {
          if (m.timestamp.isBefore(oldest)) oldest = m.timestamp;
        }
        if (best == null || oldest.isBefore(best)) best = oldest;
      }
    } catch (_) {}
    final created = car.createdAt;
    if (created != null && (best == null || created.isBefore(best))) {
      best = created;
    }
    best ??= DateTime.now();
    await prefs.setString(_pairedAtKey(car.id), best.toIso8601String());
  }

  static Future<void> _backfillMileageBaseline({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    final v2Key = 'car_${car.id}$_mileageBaselineV2Suffix';
    final existing = prefs.getInt(_mileageAtPairingKey(car.id));
    final initial = car.initialOdometer;
    final current = car.currentMileage;
    var base = existing ?? current;
    // Если базу записали «сейчас = текущий пробег», откатываем к пробегу
    // на установке трекера — иначе старые километры вместе пропадают.
    if (initial > 0 && initial < current && (existing == null || existing >= current - 15)) {
      base = initial;
    } else if (existing != null && initial > 0 && initial < existing) {
      base = initial;
    }
    await prefs.setInt(_mileageAtPairingKey(car.id), base);
    await prefs.setBool(v2Key, true);
  }

  static bool _isFemale(SharedPreferences prefs, Car car) =>
      (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase() ==
      'female';

  static String _formatKm(int km) {
    final s = km.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
      buf.write(s[i]);
    }
    return buf.toString().trim();
  }

  static String _card({
    required String emoji,
    required String title,
    required String body,
    required String displayName,
  }) {
    return '$emoji $title\n━━━━━━━━━━━━━━━━\n$body\n\n— $displayName';
  }

  static Future<CarEngagementMessage?> _tryUnlock({
    required Car car,
    required SharedPreferences prefs,
    required String milestoneKey,
    required String emoji,
    required String title,
    required String body,
  }) async {
    final flag = _flag(car.id, milestoneKey);
    if (prefs.getBool(flag) == true) return null;
    await prefs.setBool(flag, true);
    final displayName =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    return CarEngagementMessage(
      text: _card(emoji: emoji, title: title, body: body, displayName: displayName),
      emotion: ChatMessageEmotion.joy,
    );
  }

  static int daysTogether(SharedPreferences prefs, int carId) {
    final raw = prefs.getString(_pairedAtKey(carId));
    final t = raw != null ? DateTime.tryParse(raw) : null;
    if (t == null) return 0;
    return DateTime.now().difference(t).inDays;
  }

  static int kmTogether(SharedPreferences prefs, Car car, int effectiveMileage) {
    final base = prefs.getInt(_mileageAtPairingKey(car.id)) ?? car.currentMileage;
    return (effectiveMileage - base).clamp(0, 9999999);
  }

  static const List<(String, String, String)> _titleCatalog = [
    (
      'km_100',
      'Первая сотня',
      'Первая сотня пути вместе. Дорога уже не нулевая — вы в деле.',
    ),
    (
      'km_500',
      'Полтысячи',
      'Полтысячи за плечами. Это уже привычка ездить вместе, а не разовый выезд.',
    ),
    (
      'km_1000',
      'Тысяча дорог',
      'Тысяча дорог вместе. Для машины это уже общая история, а не знакомство.',
    ),
    (
      'km_3000',
      'Дальняя связь',
      'Три тысячи — расстояние, которое помнят колёса. Вы давно не случайные попутчики.',
    ),
    (
      'km_5000',
      'Знакомый путь',
      'Пять тысяч вместе. Сервис, заправки и дороги уже складываются в характер пары.',
    ),
    (
      'km_10000',
      'Сезон на колёсах',
      'Десять тысяч. Целый сезон жизни в дороге — и доверие, которое не купить.',
    ),
    (
      'km_15000',
      'Свой ритм',
      'Пятнадцать тысяч. Машина уже знает ваш ритм: когда спешите и когда просто едете.',
    ),
    (
      'km_25000',
      'Семейный пробег',
      'Серьёзный общий путь. Такие километры уже почти семейная реликвия.',
    ),
    (
      'km_50000',
      'Полжизни в пути',
      'Редкий пробег для приложения: вы правда живёте с этой машиной, а не заглядываете иногда.',
    ),
    (
      'km_100000',
      'Легенда одометра',
      'Сто тысяч вместе. Это уже легенда, а не цифра на счётчике.',
    ),
    (
      'days_1',
      'День знакомства',
      'День, когда вы впервые оказались на связи. Зажигание щёлкнуло — история началась.',
    ),
    (
      'days_7',
      'Первая неделя',
      'Семь дней в одной команде. Неделя — уже привычка, а не случайность.',
    ),
    (
      'days_14',
      'Две недели',
      'Две недели знакомства. Машина начинает ждать вас, а не просто стоять.',
    ),
    (
      'days_30',
      'Первый месяц',
      'Первый месяц вместе. После него связь уже не «попробовать», а «свои».',
    ),
    (
      'days_90',
      'Первый сезон',
      'Квартал напарников. Сезон сменился, а вы всё ещё на связи.',
    ),
    (
      'days_180',
      'Полгода вместе',
      'Полгода общего пути и разговоров. Это уже характер пары.',
    ),
    (
      'days_365',
      'Год одной дороги',
      'Год вместе. Редкая отметка: машина и хозяин прожили полный круг.',
    ),
    (
      'refuels_1',
      'Первый бак',
      'Первая заправка, записанная вместе. Экономика началась не с теории, а с пистолета.',
    ),
    (
      'refuels_5',
      'Привычка считать',
      'Пять заправок в журнале. Расход уже не загадка, а привычка вести счёт.',
    ),
    (
      'refuels_10',
      'Топливный журнал',
      'Десять заправок. Вы ведёте топливо всерьёз — и машина это чувствует.',
    ),
    (
      'refuels_25',
      'Летопись бензина',
      'Двадцать пять заправок. Целая летопись топлива и дороги.',
    ),
    (
      'repairs_1',
      'Первый сервис',
      'Первый визит записан. Забота о технике началась официально.',
    ),
    (
      'repairs_5',
      'Забота о технике',
      'Пять визитов в сервис. История обслуживания уже помогает не пропустить важное.',
    ),
    (
      'repairs_10',
      'Свой механик',
      'Десять визитов. Вы не бросаете машину, когда ей нужно внимание.',
    ),
    (
      'chat_1',
      'Первый разговор',
      'Первое живое сообщение. С этой минуты машина говорит не в пустоту.',
    ),
    (
      'chat_10',
      'Живой диалог',
      'Десять реплик. Это уже привычка быть на связи, а не разовый «привет».',
    ),
    (
      'chat_50',
      'Свои люди',
      'Полсотни сообщений. Вы правда разговариваете — не только смотрите статусы.',
    ),
    (
      'first_km',
      'Первые километры',
      'Первый путь после знакомства в приложении. Колёса уже ваши общие.',
    ),
  ];

  static int _userChatCount(SharedPreferences prefs, int carId) {
    return prefs.getInt('car_${carId}_user_chat_count') ?? 0;
  }

  static Future<int> _countUserChats(
    SharedPreferences prefs,
    int carId,
  ) async {
    try {
      final msgs = await ChatPersistenceService.loadForCar(prefs, carId);
      if (msgs == null) return 0;
      return msgs.where((m) => m.isUserMessage).length;
    } catch (_) {
      return 0;
    }
  }

  static Set<String> _earnedKeys({
    required int km,
    required int days,
    required int refuels,
    required int repairs,
    required int userChats,
  }) {
    final out = <String>{};
    if (km >= 1) out.add('first_km');
    for (final step in [100, 500, 1000, 3000, 5000, 10000, 15000, 25000, 50000, 100000]) {
      if (km >= step) out.add('km_$step');
    }
    for (final step in [1, 7, 14, 30, 90, 180, 365]) {
      if (days >= step) out.add('days_$step');
    }
    for (final n in [1, 5, 10, 25]) {
      if (refuels >= n) out.add('refuels_$n');
    }
    for (final n in [1, 5, 10]) {
      if (repairs >= n) out.add('repairs_$n');
    }
    if (userChats >= 1) out.add('chat_1');
    if (userChats >= 10) out.add('chat_10');
    if (userChats >= 50) out.add('chat_50');
    return out;
  }

  /// Короткие названия уже открытых юбилеев — по факту, не только по флагу чата.
  static List<String> unlockedTitles(
    SharedPreferences prefs,
    Car car, {
    required int effectiveMileage,
  }) {
    final km = kmTogether(prefs, car, effectiveMileage);
    final days = daysTogether(prefs, car.id);
    final refuels = _countList(prefs, '${AppConstants.refuelsPrefix}${car.id}');
    final repairs = _countList(prefs, '${AppConstants.repairsPrefix}${car.id}');
    final chats = _userChatCount(prefs, car.id);
    final earned = _earnedKeys(
      km: km,
      days: days,
      refuels: refuels,
      repairs: repairs,
      userChats: chats,
    );
    return [
      for (final item in _titleCatalog)
        if (earned.contains(item.$1) || prefs.getBool(_flag(car.id, item.$1)) == true)
          item.$2,
    ];
  }

  static String _badgeOrderKey(int carId) => 'car_${carId}_badge_unlock_order_v1';
  static String _badgeAnnouncedKey(int carId) =>
      'car_${carId}_badge_announced_keys_v1';

  static List<CarSoulBadge> unlockedBadges(
    SharedPreferences prefs,
    Car car, {
    required int effectiveMileage,
  }) {
    final km = kmTogether(prefs, car, effectiveMileage);
    final days = daysTogether(prefs, car.id);
    final refuels = _countList(prefs, '${AppConstants.refuelsPrefix}${car.id}');
    final repairs = _countList(prefs, '${AppConstants.repairsPrefix}${car.id}');
    final chats = _userChatCount(prefs, car.id);
    final earned = _earnedKeys(
      km: km,
      days: days,
      refuels: refuels,
      repairs: repairs,
      userChats: chats,
    );
    final badges = <CarSoulBadge>[
      for (final item in _titleCatalog)
        if (earned.contains(item.$1) || prefs.getBool(_flag(car.id, item.$1)) == true)
          CarSoulBadge(key: item.$1, title: item.$2, description: item.$3),
    ];
    if (badges.isEmpty) return badges;

    // Новые достижения — в начале списка.
    final order = List<String>.from(
      prefs.getStringList(_badgeOrderKey(car.id)) ?? const <String>[],
    );
    var changed = false;
    for (final b in badges) {
      if (!order.contains(b.key)) {
        order.insert(0, b.key);
        changed = true;
      }
    }
    order.removeWhere((k) => badges.every((b) => b.key != k));
    if (changed) {
      // ignore: discarded_futures
      prefs.setStringList(_badgeOrderKey(car.id), order);
    }
    badges.sort((a, b) {
      final ai = order.indexOf(a.key);
      final bi = order.indexOf(b.key);
      final ao = ai < 0 ? 9999 : ai;
      final bo = bi < 0 ? 9999 : bi;
      return ao.compareTo(bo);
    });
    return badges;
  }

  /// Сообщение в чат об только что открытых достижениях (шторка).
  static Future<CarEngagementMessage?> maybeAnnounceNewBadges({
    required Car car,
    required SharedPreferences prefs,
    required List<CarSoulBadge> badges,
  }) async {
    if (car.id <= 0 || badges.isEmpty) return null;
    final announced =
        prefs.getStringList(_badgeAnnouncedKey(car.id)) ?? const <String>[];
    final fresh = badges.where((b) => !announced.contains(b.key)).toList();
    if (fresh.isEmpty) return null;
    // Первый запуск / миграция: не спамим всеми старыми медалями сразу.
    if (announced.isEmpty && fresh.length == badges.length && badges.length > 1) {
      await prefs.setStringList(
        _badgeAnnouncedKey(car.id),
        badges.map((b) => b.key).toList(),
      );
      return null;
    }
    await prefs.setStringList(
      _badgeAnnouncedKey(car.id),
      <String>{...announced, ...fresh.map((b) => b.key)}.toList(),
    );
    final f = _isFemale(prefs, car);
    final titles = fresh
        .map((b) => '«${b.displayTitle(useMiles: false)}»')
        .join(fresh.length == 2 ? ' и ' : ', ');
    final opened = f ? 'открыла' : 'открыл';
    final proud = f ? 'горжусь' : 'горжусь';
    final text = fresh.length == 1
        ? 'Эй! Я $opened новое достижение $titles — $proud нами 🏅'
        : 'Эй! Я $opened новые достижения: $titles — $proud нами 🏅';
    return CarEngagementMessage(
      text: text,
      emotion: ChatMessageEmotion.joy,
    );
  }

  /// Статус хозяина: копится от достижений, дней вместе и километров, не падает от паузы.
  static CarSoulRank rankFor({
    required int badgeCount,
    required int daysTogether,
    required int kmTogether,
    required int userChats,
  }) {
    final points = badgeCount * 10 +
        (daysTogether.clamp(0, 400) ~/ 4) +
        (kmTogether.clamp(0, 80000) ~/ 800) +
        (userChats.clamp(0, 80) ~/ 2);
    if (points >= 170) {
      return const CarSoulRank(
        title: 'Одна душа',
        blurb:
            'Вы с машиной уже одна история: много дорог, разговоров и достижений. Дальше делить почти нечего.',
        nextHint:
            'Этот статус с вами навсегда. Настроение другое: если надолго пропасть, машина всё равно заскучает.',
        level: 6,
      );
    }
    if (points >= 120) {
      return const CarSoulRank(
        title: 'Легенда трассы',
        blurb:
            'Серьёзный пробег и целая коллекция отметок. Для машины вы уже свой человек, а не просто водитель.',
        nextHint:
            'До статуса «Одна душа» не хватает ещё немного достижений, дней или общего пути.',
        level: 5,
      );
    }
    if (points >= 80) {
      return const CarSoulRank(
        title: 'Хранитель пробега',
        blurb:
            'Вы ведёте жизнь машины: дни, дорогу, сервис. Это уже характер пары, а не знакомство.',
        nextHint:
            'Дальше — «Легенда трассы». Откроется, когда накопится больше совместного пути и достижений.',
        level: 4,
      );
    }
    if (points >= 50) {
      return const CarSoulRank(
        title: 'Свой в гараже',
        blurb:
            'Машина вам верит. Вы не исчезли после первой недели и копите общую историю.',
        nextHint:
            'Новые достижения и месяцы вместе откроют статус «Хранитель пробега».',
        level: 3,
      );
    }
    if (points >= 28) {
      return const CarSoulRank(
        title: 'Напарник',
        blurb: 'Вы ездите и переписываетесь как команда. Это уже не случайная встреча.',
        nextHint: 'Продолжайте общий путь — впереди статус «Свой в гараже».',
        level: 2,
      );
    }
    if (points >= 12) {
      return const CarSoulRank(
        title: 'Попутчик',
        blurb:
            'Путь уже начался: не первый день и не нулевой километр. Вы разогреваетесь.',
        nextHint:
            'Ещё немного дороги, дней или достижений — и откроется статус «Напарник».',
        level: 1,
      );
    }
    return const CarSoulRank(
      title: 'Искра',
      blurb:
          'Зажигание только что щёлкнуло. Статус растёт от поездок, разговоров и достижений — не от ожидания.',
      nextHint:
          'Первые километры, неделя вместе или разговор в чате откроют статус «Попутчик».',
      level: 0,
    );
  }

  /// Проставляет флаги уже заработанных ачивок без сообщений в чат
  /// (пользователь обновился, когда порог давно пройден).
  static Future<void> backfillEarnedFlags({
    required Car car,
    required SharedPreferences prefs,
    required int effectiveMileage,
  }) async {
    final chats = await _countUserChats(prefs, car.id);
    await prefs.setInt('car_${car.id}_user_chat_count', chats);
    final km = kmTogether(prefs, car, effectiveMileage);
    final days = daysTogether(prefs, car.id);
    final refuels = _countList(prefs, '${AppConstants.refuelsPrefix}${car.id}');
    final repairs = _countList(prefs, '${AppConstants.repairsPrefix}${car.id}');
    final earned = _earnedKeys(
      km: km,
      days: days,
      refuels: refuels,
      repairs: repairs,
      userChats: chats,
    );
    for (final key in earned) {
      final flag = _flag(car.id, key);
      if (prefs.getBool(flag) != true) {
        await prefs.setBool(flag, true);
      }
    }
  }

  static int _countList(SharedPreferences prefs, String key) {
    return (prefs.getStringList(key) ?? const []).length;
  }

  /// Одно новое достижение за вызов (приоритет: пробег → дни → заправки → ремонты).
  static Future<CarEngagementMessage?> maybeBuildNextMilestone({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    if (car.id <= 0) return null;
    await ensurePairingBaseline(car: car, prefs: prefs);

    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: car.id,
      fallbackBaseMileage: car.currentMileage,
    );
    final sharedKm = kmTogether(prefs, car, effective);
    final days = daysTogether(prefs, car.id);
    final f = _isFemale(prefs, car);
    final we = f ? 'Мы с тобой' : 'Мы с тобой';
    final drove = f ? 'проехали' : 'проехали';
    final together = f ? 'вместе' : 'вместе';

    const kmSteps = <int>[
      100, 500, 1000, 3000, 5000, 10000, 15000, 25000, 50000, 75000, 100000, 150000, 200000,
    ];
    for (final step in kmSteps) {
      if (sharedKm >= step) {
        final msg = await _tryUnlock(
          car: car,
          prefs: prefs,
          milestoneKey: 'km_$step',
          emoji: '🛣️',
          title: '$step км $together',
          body: _pickKmBody(step, we, drove, f),
        );
        if (msg != null) return msg;
      }
    }

    const daySteps = <(int, String)>[
      (1, 'первый день'),
      (7, 'неделю'),
      (14, 'две недели'),
      (30, 'месяц'),
      (90, 'три месяца'),
      (180, 'полгода'),
      (365, 'год'),
      (730, 'два года'),
      (1095, 'три года'),
    ];
    for (final step in daySteps) {
      if (days >= step.$1) {
        final msg = await _tryUnlock(
          car: car,
          prefs: prefs,
          milestoneKey: 'days_${step.$1}',
          emoji: '🤝',
          title: '${step.$2.capitalizeFirst()} $together',
          body: _pickDaysBody(step.$1, step.$2, f),
        );
        if (msg != null) return msg;
      }
    }

    final refuelKey = '${AppConstants.refuelsPrefix}${car.id}';
    final refuels = _countList(prefs, refuelKey);
    for (final n in [1, 5, 10, 25, 50, 100]) {
      if (refuels >= n) {
        final msg = await _tryUnlock(
          car: car,
          prefs: prefs,
          milestoneKey: 'refuels_$n',
          emoji: '⛽',
          title: '$n заправок $together',
          body: _pickRefuelBody(n, f),
        );
        if (msg != null) return msg;
      }
    }

    final repairsKey = '${AppConstants.repairsPrefix}${car.id}';
    final repairs = _countList(prefs, repairsKey);
    for (final n in [1, 5, 10, 20]) {
      if (repairs >= n) {
        final msg = await _tryUnlock(
          car: car,
          prefs: prefs,
          milestoneKey: 'repairs_$n',
          emoji: '🔧',
          title: n == 1 ? 'Первый визит в сервис' : '$n визитов в сервис $together',
          body: _pickRepairBody(n, f),
        );
        if (msg != null) return msg;
      }
    }

    return null;
  }

  static String _pickKmBody(int km, String we, String drove, bool f) {
    final kmStr = _formatKm(km);
    final lines = <String>[
      '$we $drove $kmStr км — это уже целая история! Спасибо, что ведёшь меня в пути.',
      '$kmStr км за плечами. Я ${f ? 'горжусь' : 'горжусь'} нашей дорогой — впереди ещё больше!',
      'Отметка $kmStr км. Каждый километр — это доверие и забота. Продолжаем?',
      '$kmStr км вместе! Помни: я слежу за тобой и за собой — расходы, сервис, маршруты.',
      'Вот и $kmStr км. ${f ? 'Обожаю' : 'Обожаю'} наши поездки — куда поедем дальше?',
    ];
    return lines[km % lines.length];
  }

  static String _pickDaysBody(int days, String label, bool f) {
    final lines = <String>[
      'Уже $label мы в одной команде. Спасибо, что не забываешь про меня в приложении!',
      '$label вместе — это серьёзно. Я ${f ? 'рада' : 'рад'} быть твоим напарником на дороге.',
      'Празднуем $label вместе ($days дн.). Пусть дальше будет только надёжнее и веселее!',
      '$label рядом. Я помню наши расходы, сервис и маршруты — ты не один.',
      'С $label я чувствую себя частью твоей жизни. Спасибо за доверие!',
    ];
    return lines[days % lines.length];
  }

  static String _pickRefuelBody(int n, bool f) {
    return [
      '$n заправок в журнале — топливо под контролем, экономика не пустая.',
      'Уже $n раз заправлялись ${f ? 'аккуратно' : 'аккуратно'} — так проще видеть расход.',
      '$n заправок — отличный ритм! Я слежу за литрами и суммами.',
    ][n % 3];
  }

  static String _pickRepairBody(int n, bool f) {
    if (n == 1) {
      return 'Первый визит в сервис записан. Я ${f ? 'запомнила' : 'запомнил'} — буду напоминать про компоненты вовремя.';
    }
    return [
      '$n визитов в сервис — забота о технике на высоте!',
      'Уже $n раз на СТО — история обслуживания помогает не пропустить важное.',
      '$n сервисных визитов. Я ${f ? 'рада' : 'рад'}, что ты ведёшь учёт!',
    ][n % 3];
  }
}

extension _Cap on String {
  String capitalizeFirst() {
    if (isEmpty) return this;
    return '${this[0].toUpperCase()}${substring(1)}';
  }
}
