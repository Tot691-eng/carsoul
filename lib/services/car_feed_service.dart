import '../models/chat_message.dart';
import '../models/feed_meta.dart';
import 'car_engagement_policy.dart';
import 'hub_daily_insights_service.dart';

/// Пост ленты на главном экране. Это вид на сообщение чата
/// ([messageId]) либо живая строка состояния ([transient]), которая
/// становится сообщением чата при первом открытии.
class HubFeedPost {
  const HubFeedPost({
    required this.id,
    required this.topic,
    required this.text,
    this.feedType = FeedType.information,
    this.priority = 6,
    this.messageId,
    this.deepLink,
    this.transient = false,
    this.at,
    this.sketchPoints = const [],
  });

  final String id;
  final String topic;
  final String text;
  final String feedType;
  final int priority;
  final String? messageId;
  final String? deepLink;
  final bool transient;
  final DateTime? at;

  /// Мини-скетч поездки (lat/lon) для карточки «Как прошёл день».
  final List<({double lat, double lon})> sketchPoints;

  bool get critical => feedType == FeedType.criticalWarning;
  bool get hasSketch => sketchPoints.length >= 2;

  /// Рубрика ленты. Пусто — обычная реплика без ярлыка.
  String get header => FeedTopic.label(topic);

  /// Сколько показывать при автолистании; ноль — ждать, пока прочтут.
  Duration get showFor => FeedTiming.showFor(text, type: feedType);
}

/// Собирает ленту из единственного источника — сообщений чата — и живых
/// строк состояния. Своей базы сообщений у ленты нет.
class CarFeedService {
  CarFeedService._();

  /// Сколько раз пост показывается в автолистании, прежде чем уйти из ленты.
  static const int maxShows = 6;
  static const Duration untaggedTtl = Duration(hours: 24);
  static const Duration taggedTtl = Duration(hours: 48);

  /// Рубрика существующих проактивных сообщений.
  static String topicForKind(CasualEngagementKind kind) {
    switch (kind) {
      case CasualEngagementKind.routineMorning:
      case CasualEngagementKind.routineMidday:
      case CasualEngagementKind.routineEvening:
        return FeedTopic.day;
      case CasualEngagementKind.contentNews:
        return FeedTopic.news;
      case CasualEngagementKind.contentTravel:
        return FeedTopic.travel;
      case CasualEngagementKind.contentDigest:
        return FeedTopic.state;
      case CasualEngagementKind.contentHint:
        return FeedTopic.tips;
      case CasualEngagementKind.contentPersonality:
        return FeedTopic.care;
      case CasualEngagementKind.contentWeather:
      case CasualEngagementKind.alertWeather:
        return FeedTopic.world;
    }
  }

  static String typeForKind(CasualEngagementKind kind) {
    switch (kind) {
      case CasualEngagementKind.alertWeather:
        return FeedType.warning;
      case CasualEngagementKind.contentWeather:
        return FeedType.prediction;
      case CasualEngagementKind.contentHint:
        return FeedType.education;
      case CasualEngagementKind.contentTravel:
        return FeedType.recommendation;
      case CasualEngagementKind.routineMorning:
      case CasualEngagementKind.routineMidday:
      case CasualEngagementKind.routineEvening:
      case CasualEngagementKind.contentPersonality:
        return FeedType.dailyCare;
      case CasualEngagementKind.contentNews:
      case CasualEngagementKind.contentDigest:
        return FeedType.information;
    }
  }

  static bool _has(String low, List<String> words) {
    for (final w in words) {
      if (low.contains(w)) return true;
    }
    return false;
  }

  /// «шины / шина» — но не подстрока в «машины».
  static bool _hasTireStem(String low) {
    if (low.contains('шиномонтаж') || low.contains('покрышк')) return true;
    return RegExp(
      r'(?:^|[^а-яa-z])шин(?:а|ы|у|е|ой|ами|ам|ах)?(?:$|[^а-яa-z])',
    ).hasMatch(low);
  }

  /// Рубрика сообщения без явной темы — по содержанию (старые сообщения
  /// и ответы существующих сервисов). Ничего не меняет в самом сообщении.
  static String inferTopic(ChatMessage m) {
    final explicit = m.topic;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final low = m.text.toLowerCase().replaceAll('ё', 'е');
    final act = (m.actionType ?? '').toLowerCase();
    if (_has(low, ['эвакуатор', 'буксир', 'угон', 'sos', 'везут'])) {
      return FeedTopic.safety;
    }
    if (act.contains('news') || _has(low, ['новост'])) return FeedTopic.news;
    if (act.contains('travel') || _has(low, ['куда поехать', 'идея поездки'])) {
      return FeedTopic.travel;
    }
    if (act.contains('document') ||
        _has(low, ['осаго', 'каско', 'полис', 'страхов', 'диагностическ', 'документ'])) {
      return FeedTopic.documents;
    }
    if (_has(low, ['напряжени', 'аккумулятор', 'акб', ' вольт', 'зарядк'])) {
      return FeedTopic.state;
    }
    // Связь / SIM / удалённые команды — раньше «needs»: иначе «машины»
    // ложно цепляло подстроку «шин» → ярлык «О чём попросить».
    if (_has(low, [
      'блок не на связи',
      'не на связи',
      'нет связи',
      'номер sim',
      'sim трекер',
      'sim трекера',
      'sim-карт',
      'sim карт',
      'экстренн',
      'команда не уйдет',
      'запуска',
      'заглуш',
      'двигатель запущен',
      'невозможности запуска',
      'не могу завести',
      'не завед',
      'блокир',
      'команд',
      'прогрев',
    ])) {
      return FeedTopic.control;
    }
    if (act == 'open_service' ||
        act.contains('baseline') ||
        _has(low, ['масл', 'колодк', 'фильтр', 'обслуживани', 'износ', 'замен']) ||
        _hasTireStem(low)) {
      return FeedTopic.needs;
    }
    if (_has(low, ['погод', 'дожд', 'снег', 'гололед', 'гололёд', 'мороз', 'ветер', 'туман', 'жара'])) {
      return FeedTopic.world;
    }
    if (act == 'open_economy' ||
        _has(low, ['₽', 'руб', 'заправ', 'расход', 'эконом', 'топлив'])) {
      return FeedTopic.economy;
    }
    if (_has(low, ['поездк', 'маршрут', 'проехали', 'километр', ' км'])) {
      return FeedTopic.trips;
    }
    if (_has(low, ['достижен', 'значок', 'ранг', 'уровень'])) {
      return FeedTopic.achievements;
    }
    if (_has(low, ['музык', 'трек', 'плейлист'])) return FeedTopic.music;
    if (_has(low, ['мы дома', 'на работе', 'на даче', 'хорошей дороги'])) {
      return FeedTopic.care;
    }
    return FeedTopic.talk;
  }

  static String inferType(ChatMessage m, {required DateTime now}) {
    final explicit = m.feedType;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    switch (m.emotion) {
      case ChatMessageEmotion.alert:
        // Свежая непрочитанная тревога держится на экране, пока её не откроют.
        final fresh = now.difference(m.timestamp) < const Duration(hours: 6);
        return (fresh && m.readAt == null)
            ? FeedType.criticalWarning
            : FeedType.warning;
      case ChatMessageEmotion.warning:
        return FeedType.warning;
      case ChatMessageEmotion.care:
        return FeedType.dailyCare;
      case ChatMessageEmotion.joy:
      case ChatMessageEmotion.neutral:
      case null:
        return FeedType.information;
    }
  }

  static bool _expired(ChatMessage m, DateTime now) {
    final ex = m.expiresAt;
    if (ex != null) return !now.isBefore(ex);
    final tagged = m.topic != null && m.topic!.isNotEmpty;
    return now.difference(m.timestamp) > (tagged ? taggedTtl : untaggedTtl);
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  static List<HubFeedPost> build({
    required List<ChatMessage> messages,
    String? alertText,
    String feelingText = '',
    HubInsights insights = const HubInsights(),
    String Function(String raw)? clean,
    DateTime? now,
    int maxPosts = 9,
  }) {
    final t0 = now ?? DateTime.now();
    String tidy(String raw) {
      final c = clean == null ? raw : clean(raw);
      final t = c.trim();
      return t.isEmpty ? raw.trim() : t;
    }

    final seen = <String>{};
    final head = <HubFeedPost>[];
    final rest = <HubFeedPost>[];

    void put(List<HubFeedPost> to, HubFeedPost p) {
      if (p.text.isEmpty) return;
      if (!seen.add(_norm(p.text))) return;
      to.add(p);
    }

    final alarm = (alertText ?? '').trim();
    if (alarm.isNotEmpty) {
      put(
        head,
        HubFeedPost(
          id: 'alarm',
          topic: FeedTopic.safety,
          text: alarm,
          feedType: FeedType.criticalWarning,
          priority: 0,
          transient: true,
          at: t0,
        ),
      );
    }

    // Сообщения чата: последнее — всегда, остальные проактивные — пока свежи.
    var latestTaken = false;
    var chatPosts = 0;
    final from = messages.length - 1;
    final to = messages.length > 80 ? messages.length - 80 : 0;
    for (var i = from; i >= to; i--) {
      final m = messages[i];
      if (m.isUserMessage) continue;
      final text = tidy(m.text);
      if (text.isEmpty) continue;
      // Просроченные (в т.ч. снятые статусы команд) — никогда в ленте,
      // даже если это «последнее» сообщение чата.
      if (_expired(m, t0)) continue;
      final isLatest = !latestTaken;
      if (!isLatest) {
        if (chatPosts >= 6) break;
        final tagged = m.topic != null &&
            m.topic!.isNotEmpty &&
            m.topic != FeedTopic.talk;
        final afterUser = i > 0 && messages[i - 1].isUserMessage;
        // Ответ на вопрос владельца — это диалог, а не пост ленты.
        if (!tagged && afterUser) continue;
        if (m.shownCount >= maxShows) continue;
        if ((m.reaction ?? '').isNotEmpty) continue;
        final read = m.readAt;
        if (read != null && t0.difference(read) > const Duration(hours: 1)) {
          continue;
        }
      }
      final type = inferType(m, now: t0);
      final post = HubFeedPost(
        id: 'm:${m.id}',
        topic: inferTopic(m),
        text: text,
        feedType: type,
        priority: m.priority ?? FeedType.defaultPriority(type),
        messageId: m.id,
        deepLink: m.deepLink,
        at: m.timestamp,
      );
      if (isLatest) {
        latestTaken = true;
        put(head, post);
      } else {
        put(rest, post);
      }
      chatPosts += 1;
    }

    void live(
      String id,
      String topic,
      String? raw, {
      String? type,
      int? priority,
      List<({double lat, double lon})> sketch = const [],
    }) {
      final text = (raw ?? '').trim();
      if (text.isEmpty) return;
      final ft = type ?? FeedType.information;
      put(
        rest,
        HubFeedPost(
          id: id,
          topic: topic,
          text: text,
          feedType: ft,
          priority: priority ?? FeedType.defaultPriority(ft),
          transient: true,
          at: t0,
          sketchPoints: sketch,
        ),
      );
    }

    live('live:feeling', FeedTopic.state, feelingText);
    live('live:morning', FeedTopic.day, insights.morningText,
        type: FeedType.dailyCare);
    live(
      'live:summary',
      FeedTopic.day,
      insights.summaryText,
      sketch: insights.daySketch,
    );
    live('live:forecast', FeedTopic.needs, insights.forecastText,
        type: FeedType.prediction);
    final progress = (insights.progressText ?? '').trim();
    live(
      'live:progress',
      progress.contains('₽') ? FeedTopic.economy : FeedTopic.needs,
      progress,
    );
    live('live:care', FeedTopic.care, insights.careText,
        type: FeedType.dailyCare);
    live('live:weekly', FeedTopic.trips, insights.weeklyText);
    live('live:docs', FeedTopic.documents, insights.docsHint,
        type: FeedType.reminder);
    live('live:event', FeedTopic.history, insights.eventText,
        type: FeedType.memory);

    // Срочное выше; при равном приоритете — свежее выше. Порядок стабилен.
    final indexed = <(int, HubFeedPost)>[
      for (var i = 0; i < rest.length; i++) (i, rest[i]),
    ];
    indexed.sort((a, b) {
      final p = a.$2.priority.compareTo(b.$2.priority);
      if (p != 0) return p;
      return a.$1.compareTo(b.$1);
    });

    final out = <HubFeedPost>[...head, for (final e in indexed) e.$2];
    return out.length > maxPosts ? out.sublist(0, maxPosts) : out;
  }
}
