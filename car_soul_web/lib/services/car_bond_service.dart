import 'package:shared_preferences/shared_preferences.dart';

import '../local_store.dart';
import 'tow_charge_alerts.dart';
import 'virtual_odometer_service.dart';

class CarSoulBadge {
  const CarSoulBadge({
    required this.key,
    required this.title,
    required this.description,
    this.unlocked = false,
  });

  final String key;
  final String title;
  final String description;
  final bool unlocked;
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

class CarBondSnapshot {
  const CarBondSnapshot({
    required this.score,
    required this.label,
    required this.daysTogether,
    required this.kmTogether,
    required this.drivenToday,
    required this.badges,
    required this.neglectedDays,
    required this.moodKey,
    required this.moodLabel,
    required this.moodTip,
    required this.rank,
    required this.userChats,
    this.towAlertActive = false,
    this.batteryAlertActive = false,
  });

  final int score;
  final String label;
  final int daysTogether;
  final int kmTogether;
  final bool drivenToday;
  final List<CarSoulBadge> badges;
  final int neglectedDays;
  final String moodKey;
  final String moodLabel;
  final String moodTip;
  final CarSoulRank rank;
  final int userChats;
  final bool towAlertActive;
  final bool batteryAlertActive;

  int get unlockedCount => badges.where((b) => b.unlocked).length;
}

/// Локальная шкала «Связь» 0–100 (Android `CarBondService`, без server sync).
///
/// Источники Web: VirtualOdometer, LocalStore expenses/repairs, prefs chat/open.
class CarBondService {
  CarBondService._();

  static String lastUserChatKey(int carId) => 'car_${carId}_last_user_chat_ts';
  static String userChatCountKey(int carId) => 'car_${carId}_user_chat_count';
  static String lastOpenTsKey(int carId) => 'car_${carId}_last_open_ts';
  static String pairedAtKey(int carId) => 'car_${carId}_paired_at';
  static String mileageAtPairingKey(int carId) =>
      'car_${carId}_mileage_at_pairing';
  static String lastDriveAtKey(int carId) => 'car_${carId}_last_drive_at';

  static const _catalog = <(String, String, String)>[
    ('days_1', 'День знакомства', 'Первый день на связи с машиной.'),
    ('days_7', 'Первая неделя', 'Семь дней вместе.'),
    ('days_30', 'Месяц рядом', 'Тридцать дней общей истории.'),
    ('km_100', 'Первая сотня', '100 км пути вместе.'),
    ('km_500', 'Полтысячи', '500 км за плечами.'),
    ('km_1000', 'Тысяча дорог', '1000 км общей дороги.'),
    ('chat_1', 'Первый разговор', 'Написали машине в чат.'),
    ('chat_10', 'Собеседник', '10 сообщений в чате.'),
    ('economy_1', 'Экономист', 'Добавлен хотя бы один расход.'),
    ('economy_3', 'Учётчик', 'Три расхода в журнале.'),
    ('repair_1', 'Сервисный журнал', 'Отмечен ремонт или замена.'),
    ('first_drive', 'Первая поездка', 'Есть пробег или запись поездки.'),
  ];

  static Future<void> touchOpened(int carId) async {
    if (carId <= 0) return;
    final prefs = await LocalStore.sharedPreferences();
    await prefs.setString(
      lastOpenTsKey(carId),
      DateTime.now().toIso8601String(),
    );
  }

  static Future<void> recordUserChat(int carId) async {
    if (carId <= 0) return;
    final prefs = await LocalStore.sharedPreferences();
    final now = DateTime.now().toIso8601String();
    await prefs.setString(lastUserChatKey(carId), now);
    final n = prefs.getInt(userChatCountKey(carId)) ?? 0;
    await prefs.setInt(userChatCountKey(carId), n + 1);
  }

  static Future<void> markDrivenToday(int carId) async {
    if (carId <= 0) return;
    final prefs = await LocalStore.sharedPreferences();
    await prefs.setString(
      lastDriveAtKey(carId),
      DateTime.now().toIso8601String(),
    );
  }

  static Future<CarBondSnapshot> load({
    required int carId,
    required Map<String, dynamic>? car,
  }) async {
    if (carId <= 0) {
      return _empty();
    }
    final prefs = await LocalStore.sharedPreferences();
    await _ensurePairingBaseline(prefs: prefs, carId: carId, car: car);

    final mileageRaw = car?['mileage'] ?? car?['odometer_km'] ?? 0;
    final fallback = mileageRaw is num
        ? mileageRaw.round()
        : int.tryParse('$mileageRaw') ?? 0;
    final effective = await VirtualOdometerService.getEffectiveMileage(
      carId: carId,
      fallbackBaseMileage: fallback,
    );
    final base = prefs.getInt(mileageAtPairingKey(carId)) ?? fallback;
    final km = (effective - base).clamp(0, 9999999);
    final days = _daysTogether(prefs, carId);

    final chatAt = _parseTs(prefs.getString(lastUserChatKey(carId)));
    final driveAt = _parseTs(prefs.getString(lastDriveAtKey(carId)));
    final now = DateTime.now();
    final drivenToday = driveAt != null &&
        driveAt.year == now.year &&
        driveAt.month == now.month &&
        driveAt.day == now.day;
    // Virtual odo bump today also counts as driven.
    final driven =
        drivenToday || await VirtualOdometerService.hasDrivenToday(carId);

    final lastContact = _later(chatAt, driveAt);
    final neglectedDays = lastContact == null
        ? days.clamp(0, 60)
        : now.difference(lastContact).inDays.clamp(0, 60);

    final expenses = await LocalStore.loadExpenses(carId);
    final repairs = await LocalStore.loadRepairs(carId);
    final economyToday = _hasExpenseOnDay(expenses, now);
    final daysSinceEconomy = _daysSinceExpense(expenses, now);
    final chats = prefs.getInt(userChatCountKey(carId)) ?? 0;
    final towAlert = await TowChargeAlerts.isTowAlertFresh(carId);
    final bat = await TowChargeAlerts.batteryAlarm(carId);

    var score = 18;
    score += (days * 1).clamp(0, 22);
    score += (km ~/ 100).clamp(0, 18);
    if (driven) score += 14;
    if (chatAt != null && now.difference(chatAt) <= const Duration(hours: 24)) {
      score += 16;
    } else if (chatAt != null &&
        now.difference(chatAt) <= const Duration(days: 3)) {
      score += 8;
    }
    if (economyToday) {
      score += 14;
    } else if (daysSinceEconomy <= 3) {
      score += 7;
    }
    score -= (neglectedDays * 6).clamp(0, 42);
    if (neglectedDays >= 3 && !driven) score -= 6;
    if (towAlert) score -= 22;
    if (bat.battery) score -= bat.critical ? 18 : 10;
    score = score.clamp(5, 100);

    final badges = _badges(
      km: km,
      days: days,
      chats: chats,
      expenseCount: expenses.length,
      repairCount: repairs.length,
      hasDrive: driven || km > 0,
    );
    final rank = _rankFor(
      badgeCount: badges.where((b) => b.unlocked).length,
      daysTogether: days,
      kmTogether: km,
      userChats: chats,
    );
    final mood = _moodFromScore(
      score,
      neglectedDays: neglectedDays,
      drivenToday: driven,
      economyToday: economyToday,
      towAlert: towAlert,
      batteryAlert: bat.battery,
      batteryCritical: bat.critical,
    );

    return CarBondSnapshot(
      score: score,
      label: _labelFor(score),
      daysTogether: days,
      kmTogether: km,
      drivenToday: driven,
      badges: badges,
      neglectedDays: neglectedDays,
      moodKey: mood.$1,
      moodLabel: mood.$2,
      towAlertActive: towAlert,
      batteryAlertActive: bat.battery,
      moodTip: _tip(
        moodKey: mood.$1,
        neglectedDays: neglectedDays,
        drivenToday: driven,
        economyToday: economyToday,
        chats: chats,
      ),
      rank: rank,
      userChats: chats,
    );
  }

  static CarBondSnapshot _empty() {
    return const CarBondSnapshot(
      score: 0,
      label: 'Связь —',
      daysTogether: 0,
      kmTogether: 0,
      drivenToday: false,
      badges: [],
      neglectedDays: 0,
      moodKey: 'calm',
      moodLabel: 'Мне спокойно',
      moodTip: 'Выбери машину — и я подскажу, что улучшит настроение.',
      rank: CarSoulRank(
        title: 'Искра',
        blurb: 'Зажигание только что щёлкнуло.',
        nextHint: 'Первые километры или разговор откроют статус «Попутчик».',
        level: 0,
      ),
      userChats: 0,
    );
  }

  static Future<void> _ensurePairingBaseline({
    required SharedPreferences prefs,
    required int carId,
    required Map<String, dynamic>? car,
  }) async {
    DateTime? best = _parseTs(prefs.getString(pairedAtKey(carId)));
    final created = DateTime.tryParse('${car?['created_at'] ?? ''}');
    if (created != null && (best == null || created.isBefore(best))) {
      best = created;
    }
    best ??= DateTime.now();
    await prefs.setString(pairedAtKey(carId), best.toIso8601String());

    if (!prefs.containsKey(mileageAtPairingKey(carId))) {
      final mileageRaw = car?['mileage'] ?? car?['odometer_km'] ?? 0;
      final current = mileageRaw is num
          ? mileageRaw.round()
          : int.tryParse('$mileageRaw') ?? 0;
      final initialRaw = car?['initial_odometer'] ?? car?['odometer_at_install'];
      final initial = initialRaw is num
          ? initialRaw.round()
          : int.tryParse('$initialRaw') ?? 0;
      final base =
          (initial > 0 && initial < current) ? initial : current;
      await prefs.setInt(mileageAtPairingKey(carId), base);
    }
  }

  static int _daysTogether(SharedPreferences prefs, int carId) {
    final t = _parseTs(prefs.getString(pairedAtKey(carId)));
    if (t == null) return 0;
    return DateTime.now().difference(t).inDays.clamp(0, 100000);
  }

  static List<CarSoulBadge> _badges({
    required int km,
    required int days,
    required int chats,
    required int expenseCount,
    required int repairCount,
    required bool hasDrive,
  }) {
    final earned = <String>{};
    if (days >= 1) earned.add('days_1');
    if (days >= 7) earned.add('days_7');
    if (days >= 30) earned.add('days_30');
    if (km >= 100) earned.add('km_100');
    if (km >= 500) earned.add('km_500');
    if (km >= 1000) earned.add('km_1000');
    if (chats >= 1) earned.add('chat_1');
    if (chats >= 10) earned.add('chat_10');
    if (expenseCount >= 1) earned.add('economy_1');
    if (expenseCount >= 3) earned.add('economy_3');
    if (repairCount >= 1) earned.add('repair_1');
    if (hasDrive) earned.add('first_drive');

    return [
      for (final item in _catalog)
        CarSoulBadge(
          key: item.$1,
          title: item.$2,
          description: item.$3,
          unlocked: earned.contains(item.$1),
        ),
    ];
  }

  static CarSoulRank _rankFor({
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
        blurb: 'Вы с машиной уже одна история.',
        nextHint: 'Этот статус с вами навсегда.',
        level: 6,
      );
    }
    if (points >= 120) {
      return const CarSoulRank(
        title: 'Легенда трассы',
        blurb: 'Серьёзный пробег и коллекция отметок.',
        nextHint: 'До «Одна душа» — ещё немного достижений или пути.',
        level: 5,
      );
    }
    if (points >= 80) {
      return const CarSoulRank(
        title: 'Хранитель пробега',
        blurb: 'Вы ведёте жизнь машины: дни и дорогу.',
        nextHint: 'Дальше — «Легенда трассы».',
        level: 4,
      );
    }
    if (points >= 50) {
      return const CarSoulRank(
        title: 'Свой в гараже',
        blurb: 'Машина вам верит — общая история копится.',
        nextHint: 'Новые достижения откроют «Хранитель пробега».',
        level: 3,
      );
    }
    if (points >= 28) {
      return const CarSoulRank(
        title: 'Напарник',
        blurb: 'Вы ездите и переписываетесь как команда.',
        nextHint: 'Впереди статус «Свой в гараже».',
        level: 2,
      );
    }
    if (points >= 12) {
      return const CarSoulRank(
        title: 'Попутчик',
        blurb: 'Путь уже начался — не нулевой километр.',
        nextHint: 'Ещё немного дороги — и «Напарник».',
        level: 1,
      );
    }
    return const CarSoulRank(
      title: 'Искра',
      blurb: 'Зажигание только что щёлкнуло.',
      nextHint: 'Первые километры или чат откроют «Попутчик».',
      level: 0,
    );
  }

  static String _labelFor(int score) {
    if (score >= 80) return 'Мы на одной волне';
    if (score >= 58) return 'Связь живая';
    if (score >= 40) return 'Я рядом';
    if (score >= 22) return 'Я скучаю';
    return 'Давно не виделись';
  }

  static (String, String) _moodFromScore(
    int score, {
    required int neglectedDays,
    required bool drivenToday,
    required bool economyToday,
    bool towAlert = false,
    bool batteryAlert = false,
    bool batteryCritical = false,
  }) {
    if (towAlert) {
      return ('alert', 'Мне нужна помощь');
    }
    if (batteryAlert) {
      return batteryCritical
          ? ('alert', 'Я переживаю за АКБ')
          : ('tired', 'Я переживаю');
    }
    var key = 'sleepy';
    var label = 'Я рядом';
    if (score >= 75) {
      key = 'joyful';
      label = drivenToday ? 'Я рад нашей поездке' : 'Я доволен';
    } else if (score >= 55) {
      key = 'calm';
      label = 'Мне спокойно';
    } else if (score >= 40 || neglectedDays >= 5 || score < 22) {
      key = 'tired';
      label = 'Я скучаю';
    }
    if (economyToday && (key == 'tired' || key == 'sleepy')) {
      key = 'calm';
      label = 'Мне спокойно';
    }
    return (key, label);
  }

  static String _tip({
    required String moodKey,
    required int neglectedDays,
    required bool drivenToday,
    required bool economyToday,
    required int chats,
  }) {
    if (moodKey == 'alert') {
      return 'Проверь питание и положение машины по телематике.';
    }
    if (moodKey == 'tired' || neglectedDays >= 3) {
      return 'Напиши в чат или отметь поездку — связь оживает.';
    }
    if (!drivenToday && chats == 0) {
      return 'Короткий разговор в чате поднимет настроение.';
    }
    if (!economyToday) {
      return 'Запиши расход — это тоже забота о машине.';
    }
    return 'Так держать: мы на связи.';
  }

  static bool _hasExpenseOnDay(
    List<Map<String, dynamic>> expenses,
    DateTime day,
  ) {
    final dmy =
        '${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}.${day.year}';
    final iso =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    for (final m in expenses) {
      final d = '${m['date'] ?? ''}'.trim();
      if (d == dmy || d.startsWith(iso)) return true;
    }
    return false;
  }

  static int _daysSinceExpense(
    List<Map<String, dynamic>> expenses,
    DateTime now,
  ) {
    DateTime? latest;
    for (final m in expenses) {
      final raw = '${m['date'] ?? ''}'.trim();
      DateTime? d = DateTime.tryParse(raw);
      if (d == null && RegExp(r'^\d{2}\.\d{2}\.\d{4}$').hasMatch(raw)) {
        final p = raw.split('.');
        d = DateTime(
          int.parse(p[2]),
          int.parse(p[1]),
          int.parse(p[0]),
        );
      }
      if (d == null) continue;
      if (latest == null || d.isAfter(latest)) latest = d;
    }
    if (latest == null) return 999;
    return now.difference(latest).inDays.clamp(0, 999);
  }

  static DateTime? _parseTs(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static DateTime? _later(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }
}
