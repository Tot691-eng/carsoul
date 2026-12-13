import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/car.dart';
import '../models/chat_message.dart';
import '../utils/constants.dart';
import '../utils/service_component_matcher.dart';
import 'app_context_service.dart';
import 'car_engagement_policy.dart';
import 'car_personality_voice.dart';
import 'service_due_notices.dart';
import 'service_interval_store.dart';
import 'service_wear_calculator.dart';

/// Сообщение для чата от «личности» автомобиля (износ / smalltalk).
class CarEngagementMessage {
  final String text;
  final ChatMessageEmotion emotion;
  final String? actionLabel;
  final String? actionType;
  final String? actionUrl;
  final String? actionLabel2;
  final String? actionType2;
  final String? actionUrl2;
  final String? actionLabel3;
  final String? actionType3;
  final String? actionUrl3;

  /// Метаданные ленты (см. `FeedTopic` / `FeedType`). Необязательны:
  /// без них тема определяется по содержанию.
  final String? topic;
  final String? feedType;
  final int? priority;
  /// Сколько пост актуален в ленте.
  final Duration? ttl;
  final String? source;
  final String? eventKey;
  final String? deepLink;

  const CarEngagementMessage({
    required this.text,
    required this.emotion,
    this.actionLabel,
    this.actionType,
    this.actionUrl,
    this.actionLabel2,
    this.actionType2,
    this.actionUrl2,
    this.actionLabel3,
    this.actionType3,
    this.actionUrl3,
    this.topic,
    this.feedType,
    this.priority,
    this.ttl,
    this.source,
    this.eventKey,
    this.deepLink,
  });

  /// То же сообщение с рубрикой ленты (существующие сервисы не переписываем).
  CarEngagementMessage tagged({
    String? text,
    String? topic,
    String? feedType,
    int? priority,
    Duration? ttl,
    String? source,
    String? eventKey,
    String? deepLink,
  }) {
    return CarEngagementMessage(
      text: text ?? this.text,
      emotion: emotion,
      actionLabel: actionLabel,
      actionType: actionType,
      actionUrl: actionUrl,
      actionLabel2: actionLabel2,
      actionType2: actionType2,
      actionUrl2: actionUrl2,
      actionLabel3: actionLabel3,
      actionType3: actionType3,
      actionUrl3: actionUrl3,
      topic: topic ?? this.topic,
      feedType: feedType ?? this.feedType,
      priority: priority ?? this.priority,
      ttl: ttl ?? this.ttl,
      source: source ?? this.source,
      eventKey: eventKey ?? this.eventKey,
      deepLink: deepLink ?? this.deepLink,
    );
  }
}

/// Уведомления по износу (80% / 90%+) и ненавязчивый smalltalk.
class CarLifeEngagementService {
  CarLifeEngagementService._();

  static String _kWear80(int carId, String comp) => 'car_${carId}_wear80_done_$comp';
  static String _kWear90Step(int carId, String comp) => 'car_${carId}_wear90_last_$comp';

  static const Map<String, String> _componentNames = {
    'oil': 'масла двигателя',
    'brakes_front': 'передних колодок',
    'brakes_rear': 'задних колодок',
    'brake_discs_front': 'передних дисков',
    'brake_discs_rear': 'задних дисков/барабанов',
    'brakes': 'тормозных колодок',
    'brake_discs': 'тормозных дисков',
    'brake_fluid': 'тормозной жидкости',
    'tires': 'шин',
    'air_filter': 'воздушного фильтра',
    'cabin_filter': 'салонного фильтра',
    'fuel_filter': 'топливного фильтра',
    'spark_plugs': 'свечей',
    'atf': 'масла коробки передач',
    'timing_belt': 'ремней/цепей и роликов',
    'accessory_belt': 'ремня навесного',
    'coolant': 'охлаждающей жидкости',
    'power_steering': 'жидкости ГУР',
    'wipers': 'щёток стеклоочистителя',
    'battery': 'аккумулятора',
    'oil_filter': 'масляного фильтра',
    'water_pump': 'помпы',
    'alternator': 'генератора',
    'starter': 'стартера',
    'shock_absorber': 'амортизаторов',
    'wheel_bearing': 'ступичного подшипника',
    'clutch': 'сцепления',
    'radiator': 'радиатора',
    'thermostat': 'термостата',
    'oxygen_sensor': 'датчика кислорода',
    'gasket': 'прокладок',
    'suspension_arm': 'рычагов подвески',
  };

  static String _kMissingDateNudge(int carId) =>
      'car_${carId}_missing_service_date_nudge_ymd';
  static String _kMissingDateComp(int carId) =>
      'car_${carId}_missing_service_date_last_comp';
  static String _kExpenseAskYmd(int carId) =>
      'car_${carId}_expense_data_ask_ymd';
  static String _kDataAskKind(int carId) => 'car_${carId}_data_ask_kind';

  static const String actionBaselineNow = 'service_baseline_now';
  static const String actionBaselineMid = 'service_baseline_mid';

  static const String _voiceHint =
      'Если писать неудобно — просто удержи микрофон внизу и скажи голосом.';

  /// Сброс флагов уведомлений по износу после замены компонента (как «Пора заменить…» за сегодня).
  static Future<void> clearWearNotificationState(
    SharedPreferences prefs,
    int carId,
    String componentId,
  ) async {
    await prefs.remove(_kWear80(carId, componentId));
    await prefs.remove(_kWear90Step(carId, componentId));
    await ServiceDueNotices.clearNotifiedOverdue(prefs, carId, componentId);
  }

  static int? _currentWear90ThresholdPercent(double p) {
    if (p < 0.9 || p >= 1.0) return null;
    final pct = (p * 100).floor().clamp(0, 99);
    if (pct < 90) return null;
    int? th;
    for (final t in [90, 92, 94, 96, 98]) {
      if (pct >= t) th = t;
    }
    return th;
  }

  static String _soft80Message(String displayName, String compName, {bool estimated = false}) {
    if (estimated) {
      final variants = <String>[
        'По оценке до плановой работы с $compName остаётся уже немного запаса. Это ориентир — когда вспомнишь точную дату замены, напиши или скажи голосом, я уточню.\n\n$_voiceHint',
        'По моей оценке $compName уже ближе к середине–концу цикла. Без паники: как только будет точная дата — поправь в чате или в «Сервис».\n\n$_voiceHint',
      ];
      return '${variants[displayName.hashCode.abs() % variants.length]}\n\n— $displayName';
    }
    final variants = <String>[
      'Слушай, по моим ощущениям до плановой работы с $compName остаётся уже немного запаса. Не к спеху, но загляни в «Сервис», когда будет минутка — я там всё распишу.',
      'Я тут насчитал: до очередного визита по $compName мы подошли довольно близко. Напоминаю ненавязчиво — вдруг пригодится.',
      'Между нами: $compName уже на износах около восьмидесяти процентов интервала. Я бы не тянул вечность, но паниковать рано.',
    ];
    return '${variants[displayName.hashCode.abs() % variants.length]}\n\n— $displayName';
  }

  static String _urgent90Message(
    String displayName,
    String compName,
    int stepPercent,
    int stepIndex,
  ) {
    final urgent = <String>[
      'Так, по $compName мы уже в «красной зоне» по плану ($stepPercent% интервала). Я начинаю нервничать чуть сильнее обычного… Запишись на сервис, ладно?',
      'Честно: $compName просится на внимание (около $stepPercent%). Я стараюсь не ныть, но дальше будет только хуже по ощущениям.',
      'Напоминание $stepIndex/5: интервал по $compName — уже $stepPercent%. Я тут один на дороге с тобой, давай не откладывать.',
      'Если коротко: $compName — $stepPercent%. Я бы на твоём месте выбрал ближайшее окно в сервисе. Обидно будет, если что-то стукнет.',
      'Я снова про $compName: $stepPercent%. Не хочу быть назойливым, но мотор/узлы любят вовремя, а не «потом».',
    ];
    final i = stepIndex.clamp(1, 5) - 1;
    return '${urgent[i % urgent.length]}\n\n— $displayName';
  }

  /// Сообщения по порогам износа (без «срок вышел» — это отдельно в main_screen).
  static Future<List<CarEngagementMessage>> buildWearThresholdMessages({
    required Car car,
    required int effectiveMileage,
    required SharedPreferences prefs,
  }) async {
    final mileageJson = prefs.getString('car_${car.id}_${AppConstants.componentMileageSuffix}');
    final dateJson = prefs.getString('car_${car.id}_${AppConstants.componentDateSuffix}');
    Map<String, dynamic> lastMap = {};
    Map<String, dynamic> lastDateMap = {};
    if (mileageJson != null && mileageJson.isNotEmpty) {
      try {
        lastMap = Map<String, dynamic>.from(jsonDecode(mileageJson) as Map);
      } catch (_) {}
    }
    if (dateJson != null && dateJson.isNotEmpty) {
      try {
        lastDateMap = Map<String, dynamic>.from(jsonDecode(dateJson) as Map);
      } catch (_) {}
    }

    final displayName = car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final out = <CarEngagementMessage>[];
    final baseline =
        car.initialOdometer > 0 ? car.initialOdometer : null;
    final intervalKmOverrides =
        ServiceIntervalStore.readIntervalKm(prefs, car.id);
    final intervalDaysOverrides =
        ServiceIntervalStore.readIntervalDays(prefs, car.id);
    final estimatedMap =
        AppContextService.readComponentEstimatedMap(prefs, car.id);

    for (final comp in AppConstants.serviceComponentIds) {
      // Старые агрегированные id колодок/дисков не используем для новых уведомлений.
      if (comp == 'brakes' || comp == 'brake_discs') continue;
      if (!AppContextService.isComponentTrackingEnabled(prefs, car.id, comp)) {
        continue;
      }
      final estimated = estimatedMap[comp] == true;
      final p = ServiceWearCalculator.wearProgress(
        car: car,
        componentId: comp,
        currentMileage: effectiveMileage,
        lastMileageMap: lastMap,
        lastDateMap: lastDateMap,
        baselineInstallKm: baseline,
        intervalKmOverrides: intervalKmOverrides,
        intervalDaysOverrides: intervalDaysOverrides,
      );
      if (p == null || p < 0.8) continue;

      if (p >= 1.0) continue;

      final name = _componentNames[comp] ??
          ServiceComponentMatcher.displayName(comp).toLowerCase();

      // Оценённые («не помню») — только мягкое напоминание, без красной зоны.
      if (estimated) {
        if (prefs.getBool(_kWear80(car.id, comp)) == true) continue;
        out.add(
          CarEngagementMessage(
            text: _soft80Message(displayName, name, estimated: true),
            emotion: ChatMessageEmotion.care,
            actionLabel: 'Открыть сервис',
            actionType: 'open_service',
          ),
        );
        await prefs.setBool(_kWear80(car.id, comp), true);
        continue;
      }

      if (p >= 0.9) {
        await prefs.setBool(_kWear80(car.id, comp), true);
        final th = _currentWear90ThresholdPercent(p);
        if (th == null) continue;
        final last = prefs.getInt(_kWear90Step(car.id, comp)) ?? 0;
        if (th <= last) continue;
        final stepIndex = [90, 92, 94, 96, 98].indexOf(th) + 1;
        out.add(
          CarEngagementMessage(
            text: _urgent90Message(displayName, name, th, stepIndex),
            emotion: ChatMessageEmotion.warning,
            actionLabel: 'Открыть сервис',
            actionType: 'open_service',
          ),
        );
        await prefs.setInt(_kWear90Step(car.id, comp), th);
        continue;
      }

      // 0.8 .. 0.9
      if (prefs.getBool(_kWear80(car.id, comp)) == true) continue;
      out.add(
        CarEngagementMessage(
          text: _soft80Message(displayName, name),
          emotion: ChatMessageEmotion.care,
          actionLabel: 'Открыть сервис',
          actionType: 'open_service',
        ),
      );
      await prefs.setBool(_kWear80(car.id, comp), true);
    }

    out.sort((a, b) {
      if (a.emotion == b.emotion) return 0;
      if (a.emotion == ChatMessageEmotion.warning) return -1;
      if (b.emotion == ChatMessageEmotion.warning) return 1;
      return 0;
    });

    // Если нет срочных сообщений — чередуем: дата замены ↔ траты.
    if (out.isEmpty) {
      final nextKind = prefs.getString(_kDataAskKind(car.id)) ?? 'service';
      CarEngagementMessage? nudge;
      if (nextKind == 'expense') {
        nudge = await maybeBuildExpenseDataNudge(car: car, prefs: prefs);
        if (nudge == null) {
          nudge = await maybeBuildMissingServiceDateNudge(
            car: car,
            prefs: prefs,
            lastDateMap: lastDateMap,
            lastMileageMap: lastMap,
          );
        } else {
          await prefs.setString(_kDataAskKind(car.id), 'service');
        }
      } else {
        nudge = await maybeBuildMissingServiceDateNudge(
          car: car,
          prefs: prefs,
          lastDateMap: lastDateMap,
          lastMileageMap: lastMap,
        );
        if (nudge == null) {
          nudge = await maybeBuildExpenseDataNudge(car: car, prefs: prefs);
        } else {
          await prefs.setString(_kDataAskKind(car.id), 'expense');
        }
      }
      if (nudge != null) out.add(nudge);
    }

    return out.take(2).toList();
  }

  /// Мягкая просьба указать дату/пробег замены для одного компонента без данных.
  static Future<CarEngagementMessage?> maybeBuildMissingServiceDateNudge({
    required Car car,
    required SharedPreferences prefs,
    required Map<String, dynamic> lastDateMap,
    required Map<String, dynamic> lastMileageMap,
  }) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final lastYmd = prefs.getString(_kMissingDateNudge(car.id));
    if (lastYmd != null && lastYmd.isNotEmpty) {
      final last = DateTime.tryParse(lastYmd);
      final minDays = CarEngagementPolicy.daysSinceFirstOpen(prefs, car.id) <= 3
          ? 1
          : (CarEngagementPolicy.daysSinceFirstOpen(prefs, car.id) <= 7 ? 2 : 4);
      if (last != null && DateTime.now().difference(last).inDays < minDays) {
        return null;
      }
    }

    final estimatedMap =
        AppContextService.readComponentEstimatedMap(prefs, car.id);

    final priority = <String>[
      'oil',
      'brakes_front',
      'brakes_rear',
      'tires',
      'air_filter',
      'cabin_filter',
      'brake_fluid',
      'timing_belt',
      'battery',
      'coolant',
      'spark_plugs',
      'wipers',
    ];
    final lastComp = prefs.getString(_kMissingDateComp(car.id));
    String? pick;
    for (final id in priority) {
      if (id == lastComp) continue;
      if (estimatedMap[id] == true) continue;
      final hasDate = (lastDateMap[id]?.toString() ?? '').trim().isNotEmpty;
      final hasKm = lastMileageMap[id] != null;
      if (!hasDate && !hasKm) {
        pick = id;
        break;
      }
    }
    if (pick == null) {
      for (final id in priority) {
        if (estimatedMap[id] == true) continue;
        final hasDate = (lastDateMap[id]?.toString() ?? '').trim().isNotEmpty;
        final hasKm = lastMileageMap[id] != null;
        if (!hasDate && !hasKm) {
          pick = id;
          break;
        }
      }
    }
    if (pick == null) return null;

    final title = _componentNames[pick] ??
        ServiceComponentMatcher.displayName(pick).toLowerCase();
    final displayName =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final text =
        'Кстати, у меня нет даты замены $title — без этого сложно точно следить за износом.\n\n'
        'Можешь написать в чат, например: «заменил $title 12.03.2025 на 85000», '
        'или открыть «Сервис».\n\n'
        '$_voiceHint\n\n'
        'Если точную дату не помнишь — нажми кнопку ниже: начнём отсчёт аккуратно, '
        'без ложных «просрочено».\n\n— $displayName';

    await prefs.setString(_kMissingDateNudge(car.id), today);
    await prefs.setString(_kMissingDateComp(car.id), pick);

    return CarEngagementMessage(
      text: text,
      emotion: ChatMessageEmotion.care,
      actionLabel: 'Не помню — начать сейчас',
      actionType: actionBaselineNow,
      actionUrl: pick,
      actionLabel2: 'Ориентир (середина)',
      actionType2: actionBaselineMid,
      actionUrl2: pick,
    );
  }

  /// Раз в ~7 дней мягко попросить дописать траты, если их мало.
  static Future<CarEngagementMessage?> maybeBuildExpenseDataNudge({
    required Car car,
    required SharedPreferences prefs,
  }) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final lastYmd = prefs.getString(_kExpenseAskYmd(car.id));
    if (lastYmd != null && lastYmd.isNotEmpty) {
      final last = DateTime.tryParse(lastYmd);
      final minDays = CarEngagementPolicy.daysSinceFirstOpen(prefs, car.id) <= 3
          ? 2
          : (CarEngagementPolicy.daysSinceFirstOpen(prefs, car.id) <= 7 ? 4 : 7);
      if (last != null && DateTime.now().difference(last).inDays < minDays) {
        return null;
      }
    }

    var recentCount = 0;
    final now = DateTime.now();
    for (final categoryId in AppConstants.expenseCategoryIds) {
      final key = '${AppConstants.expensesPrefix}${car.id}_$categoryId';
      final list = prefs.getStringList(key) ?? [];
      for (final raw in list.take(20)) {
        try {
          final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
          final dateStr = (map['date'] ?? '').toString();
          final parts = dateStr.split('.');
          if (parts.length != 3) continue;
          final d = int.tryParse(parts[0]);
          final m = int.tryParse(parts[1]);
          final y = int.tryParse(parts[2]);
          if (d == null || m == null || y == null) continue;
          final dt = DateTime(y, m, d);
          if (now.difference(dt).inDays <= 21) recentCount++;
        } catch (_) {}
      }
    }
    if (recentCount >= 3) return null;

    final displayName =
        car.nickname.trim().isNotEmpty ? car.nickname.trim() : car.getDisplayName();
    final text =
        'За последние недели у меня мало записей по тратам. '
        'Если были заправки, парковки или ТО — напиши сумму в чат '
        '(например: «заправка 2500» или «парковка 200»), я сохраню.\n\n'
        '$_voiceHint\n\n— $displayName';

    await prefs.setString(_kExpenseAskYmd(car.id), today);
    return CarEngagementMessage(
      text: text,
      emotion: ChatMessageEmotion.care,
      actionLabel: 'Открыть экономику',
      actionType: 'open_economy',
    );
  }

  static String _kPersonalityLast(int carId) => 'car_${carId}_personality_ping_ts';
  static String _kPersonalityIndex(int carId) => 'car_${carId}_personality_ping_idx';

  static String _carGender(SharedPreferences prefs, Car car) =>
      (prefs.getString('car_${car.id}_car_gender') ?? '').trim().toLowerCase();

  static bool _isFemale(SharedPreferences prefs, Car car) =>
      _carGender(prefs, car) == 'female';

  /// Редкий «живой» реплика без запроса к сети (шаблоны).
  static String _kLastUserChat(int carId) => 'car_${carId}_last_user_chat_ts';

  /// Короткая реплика после ответа пользователя на вопрос машины — развивает диалог.
  static String? maybeBuildDialogueFollowUp({
    required Car car,
    required SharedPreferences prefs,
    required String userMessage,
    required String? previousCarMessage,
  }) {
    final prev = (previousCarMessage ?? '').trim();
    if (prev.isEmpty) return null;
    final user = userMessage.trim();
    if (user.length < 2) return null;

    final prevLower = prev.toLowerCase();
    final invited =
        prev.contains('?') ||
        prev.contains('？') ||
        prevLower.contains('расскаж') ||
        prevLower.contains('как у тебя') ||
        prevLower.contains('напиши') ||
        prevLower.contains('ответ') ||
        prevLower.contains('поделись') ||
        prevLower.contains('что думаешь');
    if (!invited) return null;

    final idx = Random().nextInt(5);
    return CarPersonalityVoice.dialogueFollowUp(car, prefs, idx);
  }

  static Future<CarEngagementMessage?> maybeBuildPersonalityPing({
    required Car car,
    required SharedPreferences prefs,
    Duration minInterval = const Duration(days: 2),
  }) async {
    final lastUserRaw = prefs.getString(_kLastUserChat(car.id));
    final lastUser = lastUserRaw != null ? DateTime.tryParse(lastUserRaw) : null;
    if (lastUser == null ||
        DateTime.now().difference(lastUser) > const Duration(days: 21)) {
      return null;
    }

    final raw = prefs.getString(_kPersonalityLast(car.id));
    final last = raw != null ? DateTime.tryParse(raw) : null;
    if (last != null && DateTime.now().difference(last) < minInterval) {
      return null;
    }

    // Индекс/cooldown фиксируем только после успешной доставки ([commitPersonalityPing]).
    final idx = ((prefs.getInt(_kPersonalityIndex(car.id)) ?? 0) + 1) % 6;

    return CarEngagementMessage(
      text: CarPersonalityVoice.personalityPing(car, prefs, idx),
      emotion: ChatMessageEmotion.joy,
    );
  }

  /// После успешного enqueue personality — иначе failed canSend жжёт 20ч cooldown.
  static Future<void> commitPersonalityPing(
    SharedPreferences prefs,
    int carId,
  ) async {
    if (carId <= 0) return;
    final idx = ((prefs.getInt(_kPersonalityIndex(carId)) ?? 0) + 1) % 6;
    await prefs.setInt(_kPersonalityIndex(carId), idx);
    await prefs.setString(
      _kPersonalityLast(carId),
      DateTime.now().toIso8601String(),
    );
  }

  /// Вызывать при каждом сообщении пользователя в чат.
  static Future<void> markUserChatted(SharedPreferences prefs, int carId) async {
    await prefs.setString(_kLastUserChat(carId), DateTime.now().toIso8601String());
  }
}
