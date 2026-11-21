import '../services/car_auto_news_service.dart';
import '../services/carsoul_command_registry.dart';
import '../services/conversation_intelligence.dart';
import '../services/car_routine_engagement_service.dart';
import '../services/car_travel_ideas_service.dart';
import '../services/place_info_service.dart';
import '../services/service_interval_voice.dart';
import '../navigation/navigation_voice.dart';
import '../services/music_voice_query.dart';
import '../services/voice_action_router.dart';
import '../utils/chat_intent.dart';

/// Куда направить сообщение пользователя до вызова AI/сети.
enum ChatMessageRoute {
  /// Экстренный SOS — выше LLM и обычного диалога.
  sos,

  /// Старт / стоп записи поездки (PhoneRouteRecorder).
  tripRecord,

  /// Открыть существующий раздел (вкладка MainScreen / настройки).
  openScreen,

  /// Объяснить конкретную функцию из реестра.
  featureExplain,

  /// «Домой на ночь» / «ещё в пути» после вечернего вопроса.
  eveningTripReply,

  /// «Новости авто» / «что нового».
  newsRequest,

  /// «Да» / «подробнее» к отложенной новости.
  newsDetail,

  /// Справка о месте / достопримечательности (Wikipedia, без GPS).
  placeInfo,

  /// Идея автопутешествия / «куда поехать».
  travelRequest,

  /// «Привет», «как дела» без команд.
  casualGreeting,

  /// «Что ты умеешь?» — ответ про функции приложения.
  appCapabilities,

  /// Локальная команда Galileo/SMS (заведи, заглуши…).
  localRemoteCommand,

  /// Локальные отчёты (расходы, пробег за период).
  localReports,

  /// Погода у машины.
  localWeather,

  /// Напряжение, адрес, скорость по телематике.
  localTelemetry,

  /// Ближайшие АЗС / СТО / техосмотр.
  localNearbyPoi,

  /// Просьба построить маршрут. Расчёт дорог пока не подключён.
  navigationAsk,

  /// Управление музыкой телефона (MediaSession).
  musicControl,

  /// Запись в сервис/экономику («замена масла 5000»).
  localServiceExpense,

  /// Напоминание или план. В журнал как выполненная работа не пишется.
  planReminder,

  /// Поиск запчастей ZZap.
  partsSearch,

  /// Подсказка / переход к расчёту ОСАГО.
  osagoHelp,

  /// Износ / «когда менять масло».
  localWear,

  /// Смена / скрытие сервисного интервала с подтверждением.
  serviceIntervalUpdate,

  /// Диагностика по базе неисправностей.
  localDiagnostic,

  /// Диагностика не сработала — показать fallback.
  diagnosticUnavailable,

  /// Полный AI (/ai/command или /ai/chat).
  aiAssistant,
}

/// Вход для маршрутизатора (без BuildContext — легко тестировать).
class ChatRouteContext {
  const ChatRouteContext({
    required this.text,
    required this.eveningAwaitingTripReply,
    required this.hasPendingNewsArticle,
    required this.inDiagnosticSession,
    this.diagnosticModeOptedIn = false,
  });

  final String text;
  final bool eveningAwaitingTripReply;
  final bool hasPendingNewsArticle;
  /// В ветке 🔧 (после явного входа или follow-up в сессии).
  final bool inDiagnosticSession;
  /// Пользователь нажал «Диагностика по базе».
  final bool diagnosticModeOptedIn;
}

/// Единая таблица приоритетов чата: parts ≠ diagnostic ≠ remote command.
class ChatMessageRouter {
  ChatMessageRouter._();

  static ChatMessageRoute resolve(ChatRouteContext ctx) {
    final text = ctx.text.trim();
    if (text.isEmpty) return ChatMessageRoute.aiAssistant;

    // SOS — до LLM и вечерних реплик.
    if (CarsoulCommandRegistry.isSos(text)) {
      return ChatMessageRoute.sos;
    }

    if (CarsoulCommandRegistry.isTripStart(text) ||
        CarsoulCommandRegistry.isTripStop(text)) {
      return ChatMessageRoute.tripRecord;
    }

    if (ctx.eveningAwaitingTripReply) {
      final ev = CarRoutineEngagementService.interpretEveningReply(text);
      if (ev != EveningTripReply.unclear) {
        return ChatMessageRoute.eveningTripReply;
      }
    }

    // Сервисные интервалы раньше музыки: «поставь … масла на 7000» ≠ трек.
    if (ServiceIntervalVoice.looksLike(text) &&
        ServiceIntervalVoice.parse(text) != null) {
      return ChatMessageRoute.serviceIntervalUpdate;
    }

    // Навигация / АЗС / СТО раньше музыки (иначе «маршрут до…» уходит в Яндекс Музыку).
    if (NavigationVoice.looksLikeRouteRequest(text) ||
        NavigationVoice.cancels(text) ||
        NavigationVoice.asksRemaining(text)) {
      return ChatMessageRoute.navigationAsk;
    }

    // Разговор / приветствие раньше музыки — иначе «Привет» уходит в Яндекс Музыку
    // при активном music follow-up контексте.
    if (MusicVoiceParse.looksLikeGeneralConversation(text) ||
        looksLikeCasualGreeting(text)) {
      if (looksLikeCasualGreeting(text) ||
          ChatIntent.isCasualAcknowledgement(text)) {
        return ChatMessageRoute.casualGreeting;
      }
      return ChatMessageRoute.aiAssistant;
    }

    // Музыка до openScreen/AI — иначе «включи музыку» уходит в LLM («сейчас включу»).
    if (VoiceActionRouter.resolve(text).isMusic) {
      return ChatMessageRoute.musicControl;
    }

    final openCmd = CarsoulCommandRegistry.matchOpenOrAction(text);
    if (openCmd != null) {
      return ChatMessageRoute.openScreen;
    }

    final explain = CarsoulCommandRegistry.matchExplain(text);
    if (explain != null) {
      return ChatMessageRoute.featureExplain;
    }

    if (CarAutoNewsService.looksLikeNewsRequest(text)) {
      return ChatMessageRoute.newsRequest;
    }

    if (ctx.hasPendingNewsArticle &&
        CarAutoNewsService.looksLikeDetailAffirmative(text)) {
      return ChatMessageRoute.newsDetail;
    }

    if (PlaceInfoService.looksLikePlaceInfoRequest(text)) {
      return ChatMessageRoute.placeInfo;
    }

    if (CarTravelIdeasService.looksLikeTravelRequest(text) ||
        _looksLikeTravelMore(text)) {
      return ChatMessageRoute.travelRequest;
    }

    if (ChatIntent.isAppCapabilitiesQuestion(text)) {
      return ChatMessageRoute.appCapabilities;
    }

    // Сначала предметные запросы — иначе «привет, когда масло» уходит в приветствие.
    if (ChatIntent.isRemoteCommand(text)) {
      return ChatMessageRoute.localRemoteCommand;
    }

    if (ChatIntent.isExpenseReportQuery(text)) {
      return ChatMessageRoute.localReports;
    }

    if (ChatIntent.isPlanOrReminder(text)) {
      return ChatMessageRoute.planReminder;
    }

    if (ChatIntent.isEconomyEntryRequest(text) ||
        ChatIntent.needsFullAiCommand(text)) {
      return ChatMessageRoute.localServiceExpense;
    }

    if (ChatIntent.isWeatherQuery(text)) {
      return ChatMessageRoute.localWeather;
    }

    if (ChatIntent.isNearbyPoiQuery(text) ||
        ChatIntent.isNearestBrandOrPlaceQuery(text)) {
      return ChatMessageRoute.localNearbyPoi;
    }

    if (ChatIntent.isOsagoHelp(text)) {
      return ChatMessageRoute.osagoHelp;
    }

    // Запчасти раньше телеметрии: «катушка зажигания» не должна уходить в статус зажигания.
    if (ChatIntent.isPartsSearch(text)) {
      return ChatMessageRoute.partsSearch;
    }

    // «Тоже», «почему», «да», «а дальше» — продолжение реплики, не новая команда.
    if (ConversationIntelligence.isConversationalFollowUp(text)) {
      return ChatMessageRoute.aiAssistant;
    }

    // АКБ / ток утечки — всегда GPT (не failure-DB).
    if (ChatIntent.isAdviceOrWhyQuery(text) &&
        !ChatIntent.isEconomyEntryRequest(text) &&
        !ChatIntent.isExpenseReportQuery(text)) {
      return ChatMessageRoute.aiAssistant;
    }

    final diagMode = ctx.diagnosticModeOptedIn || ctx.inDiagnosticSession;

    // Failure-DB только после явного входа в режим диагностики.
    if (diagMode &&
        (ChatIntent.isDiagnosticFollowUp(text) ||
            ChatIntent.isDiagnosticHowTo(text) ||
            ChatIntent.isDiagnostic(text)) &&
        !ChatIntent.isTechnicalHowToAdvice(text) &&
        !ChatIntent.isAdviceOrWhyQuery(text)) {
      return ChatMessageRoute.localDiagnostic;
    }

    // «Как проверить…» вне режима 🔧 — GPT.
    if (!diagMode && ChatIntent.isStandaloneHowToOutsideDiagnostic(text)) {
      return ChatMessageRoute.aiAssistant;
    }

    if (ChatIntent.isTelemetryStatusQuery(text)) {
      return ChatMessageRoute.localTelemetry;
    }

    if (ChatIntent.isWearOrMaintenanceQuery(text)) {
      return ChatMessageRoute.localWear;
    }

    // Симптомы без opt-in → GPT (потом предложим кнопку «Диагностика по базе»).
    if (!ChatIntent.isCasualAcknowledgement(text) &&
        !ChatIntent.isExpenseReportQuery(text) &&
        !ChatIntent.isEconomyEntryRequest(text) &&
        !ChatIntent.isWeatherQuery(text) &&
        !ChatIntent.isTelemetryStatusQuery(text) &&
        !ChatIntent.isPartsSearch(text) &&
        !ChatIntent.isAdviceOrWhyQuery(text) &&
        ChatIntent.isDiagnostic(text)) {
      return ChatMessageRoute.aiAssistant;
    }

    if (looksLikeCasualGreeting(text) ||
        ChatIntent.isCasualAcknowledgement(text)) {
      return ChatMessageRoute.casualGreeting;
    }

    return ChatMessageRoute.aiAssistant;
  }

  /// После локальной диагностики: если handler вернул false — показать ошибку сети.
  static ChatMessageRoute afterFailedLocalDiagnostic(ChatRouteContext ctx) {
    if (ChatIntent.isDiagnostic(ctx.text) || ctx.inDiagnosticSession) {
      return ChatMessageRoute.diagnosticUnavailable;
    }
    return ChatMessageRoute.aiAssistant;
  }

  static bool looksLikeCasualGreeting(String text) {
    final t = text.trim().toLowerCase().replaceAll('ё', 'е');
    if (t.isEmpty) return false;
    final isGreeting = t.contains('привет') ||
        t.contains('здравств') ||
        RegExp(r'добрый\s+(день|вечер|утро)').hasMatch(t) ||
        t.contains('как дела') ||
        t.contains('не спиш') ||
        t.contains('спишь') ||
        t == 'пока' ||
        t.startsWith('пока ') ||
        ChatIntent.isCasualAcknowledgement(text);
    if (!isGreeting) return false;
    if (ChatIntent.isRemoteCommand(text) ||
        ChatIntent.isWearOrMaintenanceQuery(text) ||
        ChatIntent.isExpenseReportQuery(text) ||
        ChatIntent.isEconomyEntryRequest(text) ||
        CarTravelIdeasService.looksLikeTravelRequest(text)) {
      return false;
    }
    if (ChatIntent.isPartsSearch(t)) return false;
    if (ChatIntent.isRemoteCommand(t)) return false;
    if (RegExp(
      r'(запиши|внеси|отметь|добавь|заведи|заглуши|открой|закрой)',
      caseSensitive: false,
    ).hasMatch(t)) {
      return false;
    }
    return true;
  }

  static bool _looksLikeTravelMore(String text) {
    final l = text.trim().toLowerCase().replaceAll('ё', 'е');
    if (l.length > 48) return false;
    return l.contains('ещё иде') ||
        l.contains('еще иде') ||
        l.contains('другую иде') ||
        l.contains('другой вариант поезд') ||
        l.contains('ещё вариант') ||
        l.contains('еще вариант') ||
        l == 'ещё идею' ||
        l == 'еще идею';
  }
}
