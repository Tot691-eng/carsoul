import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/action_draft_store.dart';
import '../services/car_speech_service.dart';
import '../services/voice_endpoint.dart';
import '../services/voice_listen_policy.dart';
import '../services/voice_playback_watch.dart';
import '../services/voice_session_gate.dart';
import '../services/voice_trace.dart';
import '../services/voice_turn_clock.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:geolocator/geolocator.dart';
import '../models/car.dart';
import '../models/geo_point.dart';
import '../models/chat_message.dart';
import '../models/polis_osago_offer.dart';
import '../models/repair_entry.dart';
import '../models/expense_entry.dart';
import '../models/refuel_entry.dart';
import '../services/api_service.dart';
import '../services/avatar_manager.dart';
import '../services/app_context_service.dart';
import '../ui/avatar_setup_screen.dart';
import '../services/virtual_odometer_service.dart';
import '../services/saved_route_map_preview.dart';
import '../services/saved_routes_store.dart';
import 'trip_history_screen.dart';
import 'hub_tab_host_screen.dart';
import '../models/saved_route.dart';
import '../widgets/routes_menu_sheet.dart';
import '../services/widget_data_service.dart';
import '../services/mileage_sync_service.dart';
import '../services/telemetry_snapshot_service.dart';
import '../services/telemetry_track_loader.dart';
import '../services/telemetry_poll_gate.dart';
import '../navigation/active_route_session.dart';
import '../navigation/navigation_task.dart';
import '../navigation/route_from_pending_store.dart';
import '../navigation/navigation_voice.dart';
import '../navigation/vehicle_position_settings.dart';
import '../services/voice_dialog_context.dart';
import '../services/chat_message_router.dart';
import '../services/voice_screen_launcher.dart';
import '../services/music_player_ui.dart';
import '../services/music_voice_actions.dart';
import '../services/music_voice_query.dart';
import '../services/now_playing_media_service.dart';
import '../services/voice_action_router.dart';
import '../services/voice_intent_resolver.dart';
import '../widgets/music_source_sheet.dart';
import '../services/odometer_refresh_coordinator.dart';
import '../services/car_life_engagement_service.dart';
import '../services/car_telemetry_cache.dart';
import '../services/car_routine_engagement_service.dart';
import '../services/service_due_notices.dart';
import '../services/car_bond_service.dart';
import '../services/car_soul_presence.dart';
import '../services/car_voice_wave.dart';
import '../services/continuous_call_ear.dart';
import '../services/assistant_tier_policy.dart';
import '../services/chat_onboarding_service.dart';
import '../services/demo_mode_prompt.dart';
import '../services/car_felt_age_service.dart';
import '../services/car_park_case_service.dart';
import '../services/car_milestone_engagement_service.dart';
import '../services/car_day_close_service.dart';
import '../services/car_weather_engagement_service.dart';
import '../services/backend_geocoding_service.dart';
import '../services/car_chat_digest_service.dart';
import '../navigation/route_plan.dart';
import '../services/service_interval_store.dart';
import '../services/app_update_service.dart';
import '../services/app_icon_badge_service.dart';
import '../services/car_auto_news_service.dart';
import '../services/place_info_service.dart';
import '../services/car_travel_ideas_service.dart';
import '../services/car_engagement_policy.dart';
import '../services/car_midday_status_service.dart';
import '../services/car_capability_hint_service.dart';
import '../services/feature_discovery_service.dart';
import '../services/carsoul_command_registry.dart';
import '../services/service_interval_voice.dart';
import '../services/car_cloud_sync_service.dart';
import 'app_settings_screen.dart';
import '../services/car_documents_hint_service.dart';
import '../services/free_tier_mileage_engagement_service.dart';
import '../services/hub_daily_insights_service.dart';
import '../services/phone_day_km_service.dart';
import '../services/car_push_notification_service.dart';
import '../services/car_background_alert_service.dart';
import '../services/voltage_hub_alert.dart';
import '../services/car_fcm_service.dart';
import '../services/sos_client.dart';
import '../services/my_garage_activity_service.dart';
import '../services/nearby_poi_service.dart';
import '../services/car_place_geofence_service.dart';
import '../services/chat_persistence_service.dart';
import '../utils/write_once_guard.dart';
import '../services/proactive_chat_delivery.dart';
import '../services/proactive_gpt_polisher.dart';
import '../services/telemetry_alert_prefs.dart';
import '../services/car_personality_voice.dart';
import '../services/conversation_intelligence.dart';
import '../services/osago_calculation_job_service.dart';
import '../utils/car_gender_grammar.dart';
import '../utils/constants.dart';
import '../utils/cars_cache.dart';
import '../utils/feature_flags.dart';
import '../utils/distance_format.dart';
import '../utils/chat_thread_context.dart';
import '../utils/chat_intent.dart';
import '../utils/voice_text.dart';
import '../utils/chat_emotion_tags.dart';
import '../utils/money_parse.dart';
import 'tracker_benefits_screen.dart';
import '../utils/diagnostic_context.dart';
import '../utils/diagnostic_reply_formatter.dart';
import '../utils/failure_diagnostic_coverage.dart';
import '../utils/weather_chat_reply.dart';
import '../utils/command_delivery.dart';
import '../utils/galileo_remote_command_local.dart';
import '../utils/telemetry_link.dart';
import '../utils/telemetry_time_utils.dart';
import '../utils/time_aware_greeting.dart';
import '../utils/service_component_matcher.dart';
import '../utils/telemetry_chat_reply.dart';
import '../utils/parts_vocab.dart';
import '../utils/chat_safety.dart';
import 'service_screen.dart';
import 'history_screen.dart';
import 'economy_screen.dart';
import 'economy_fuel_deals_screen.dart';
import 'economy_insurance_deals_screen.dart';
import 'economy_savings_screen.dart';
import '../widgets/economy_actions_panel.dart';
import 'map_screen.dart';
import 'car_selection_screen.dart';
import 'car_details_screen.dart';
import 'app_settings_screen.dart';
import 'login_screen.dart';
import 'chat_header.dart';
import 'car_soul_profile_screen.dart';
import 'osago_offers_screen.dart';
import 'my_garage_screen.dart';
import 'kasko_request_screen.dart';
import 'car_document_editor_screen.dart';
import '../models/car_document.dart';
import '../services/car_document_voice_open.dart';
import '../services/car_documents_store.dart';
import '../services/document_scan_service.dart';
import '../widgets/document_scan_flow.dart';
import '../widgets/diagnostic_message_body.dart';
import '../widgets/drive_controls_sheet.dart';
import '../services/phone_route_recorder.dart';
import '../widgets/sos_help_sheet.dart';
import '../widgets/home_hub_view.dart';
import '../widgets/outline_voice_button.dart';
import '../ui/hub_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/distance_unit_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'parts_search_screen.dart';
import '../services/zzap_region_service.dart';
import '../utils/parts_lookup_utils.dart';
import '../utils/parts_search_query.dart';
import '../widgets/vin_entry_sheet.dart';
import '../services/feature_tour_service.dart';
import '../widgets/feature_tour_overlay.dart';
import '../models/feature_tour_step.dart';

import '../models/feed_meta.dart';
import '../models/saved_place.dart';
import '../utils/saved_places_storage.dart';
import '../services/engine_run_state.dart';
import '../services/car_memory_service.dart';
import '../services/car_habit_analyzer.dart';
import '../services/car_care_engine.dart';
import '../services/car_feed_service.dart';
import '../utils/hub_feed_cleanup.dart';
import 'car_memory_screen.dart';

part 'main_screen_chat.part.dart';
part 'main_screen_world.part.dart';

/// Главный экран с чатом
class MainScreen extends StatefulWidget {
  final Car car;

  const MainScreen({super.key, required this.car});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MarqueeHint extends StatefulWidget {
  final String text;
  const _MarqueeHint(this.text);

  @override
  State<_MarqueeHint> createState() => _MarqueeHintState();
}

class _MarqueeHintState extends State<_MarqueeHint> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  double _textW = 0;
  double _viewW = 0;
  bool _needsScroll = false;

  static const _gap = 72.0;
  static const _pauseMs = 2200;
  static const _pxPerSec = 26.0;

  TextStyle _style(BuildContext context) => TextStyle(
        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55),
        fontStyle: FontStyle.italic,
        fontSize: 14,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncAnimation());
  }

  @override
  void didUpdateWidget(covariant _MarqueeHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _disposeController();
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncAnimation());
    }
  }

  void _disposeController() {
    _controller?.dispose();
    _controller = null;
  }

  void _syncAnimation() {
    if (!mounted) return;
    final style = _style(context);
    final tp = TextPainter(
      text: TextSpan(text: widget.text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: double.infinity);
    final textW = tp.width;
    final viewW = _viewW > 0 ? _viewW : textW;
    final needsScroll = textW > viewW - 12;

    if (!needsScroll) {
      _disposeController();
      setState(() {
        _textW = textW;
        _needsScroll = false;
      });
      return;
    }

    final segment = textW + _gap;
    final scrollMs = ((segment / _pxPerSec) * 1000).round().clamp(9000, 32000);
    final totalMs = _pauseMs * 2 + scrollMs;

    if (_controller != null &&
        _needsScroll &&
        (_textW - textW).abs() < 1 &&
        (_controller!.duration?.inMilliseconds ?? 0) == totalMs) {
      return;
    }

    _disposeController();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    )..repeat();

    setState(() {
      _textW = textW;
      _needsScroll = true;
    });
  }

  double _offsetForProgress(double progress, double segment, int scrollMs, int totalMs) {
    final ms = (progress * totalMs).round();
    if (ms <= _pauseMs) return 0;
    if (ms <= _pauseMs + scrollMs) {
      final p = (ms - _pauseMs) / scrollMs;
      return -p * segment;
    }
    return -segment;
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = _style(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        if (w <= 0) return const SizedBox.shrink();

        if (_viewW != w) {
          _viewW = w;
          WidgetsBinding.instance.addPostFrameCallback((_) => _syncAnimation());
        }

        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: double.infinity);
        final textW = tp.width;
        final lineH = tp.height.clamp(16.0, 22.0);

        if (!_needsScroll || textW <= w - 12 || _controller == null) {
          return SizedBox(
            height: lineH,
            width: w,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.text,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          );
        }

        final segment = textW + _gap;
        final scrollMs =
            ((_controller!.duration!.inMilliseconds - _pauseMs * 2).clamp(1000, 60000));
        final totalMs = _controller!.duration!.inMilliseconds;

        return ClipRect(
          child: SizedBox(
            width: w,
            height: lineH,
            child: AnimatedBuilder(
              animation: _controller!,
              builder: (context, _) {
                final x = _offsetForProgress(_controller!.value, segment, scrollMs, totalMs);
                return Transform.translate(
                  offset: Offset(x, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.text, style: style, maxLines: 1, softWrap: false),
                      SizedBox(width: _gap),
                      Text(widget.text, style: style, maxLines: 1, softWrap: false),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _ChatDaySeparator {
  final DateTime dayLocal;
  const _ChatDaySeparator(this.dayLocal);
}

class _MainScreenState extends State<MainScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  ChatMessage? _replyToMessage;
  bool _debugOverlayEnabled = false;
  String _debugLastParse = '';
  bool _isLoading = false;
  /// Незавершённая запись: «сорок» продолжает заправку, а не обслуживание.
  String? _pendingEntryKind;
  String? _pendingCategoryId;
  String? _pendingComponentId;
  String? _pendingServiceName;
  int? _pendingCarId;
  String? _parkedEntryKind;
  String? _parkedCategoryId;
  String? _parkedComponentId;
  String? _parkedServiceName;
  int? _parkedCarId;
  String _draftOp = '';
  String _parkedOp = '';
  final WriteOnceGuard _writeOnce = WriteOnceGuard();
  bool _isListening = false;
  int _currentIndex = 0;
  /// Home Hub: чат открыт поверх хаба (START) или закрыт (STOP).
  bool _chatOpen = false;
  /// Свайп с края ведёт карту за пальцем. Короткий жест возвращается назад.
  bool _edgeSwipeArmed = false;
  double _edgeSwipeDx = 0;
  double _edgeSwipeDy = 0;
  double _mapDragPx = 0;
  bool _mapSwipeLive = false;
  bool _mapSwipeCommit = false;
  int _mapSwipeEpoch = 0;
  double _mapDragFrom = 0;
  double _mapDragTo = 0;
  AnimationController? _mapSwipeSettle;
  final GlobalKey _edgeSwipeKey = GlobalKey();
  /// Палец, начавший жест с кромки — трекаем глобально, без full-screen overlay
  /// (иначе pan карты блокируется, а зум ещё проходит).
  int? _edgeSwipePointer;
  /// После первого открытия чата в этой сессии показываем last message, не greeting.
  bool _hubUsedChatInSession = false;
  double? _hubSpeedKmh;
  double? _hubVoltageV;
  bool? _hubIgnitionOn;
  /// «Едет» / «На холостых» / «Припаркован» — для порогов АКБ на хабе.
  String _hubMovementLabel = '';
  /// Флаг: при открытии карты сразу запустить поиск СТО (кнопка «Показать на карте» в ближайших СТО).
  bool _mapScreenInitialSearchSto = false;
  /// Адрес из чата → сразу на карту с геокодером (как nearby/STO).
  String? _mapPendingRouteQuery;
  /// Ожидающий внутренний POI-поиск на карте (голос / хаб).
  String? _mapPendingNearbyQuery;
  /// Подтверждение смены сервисного интервала: componentId → km.
  String? _pendingServiceIntervalComponentId;
  int? _pendingServiceIntervalKm;
  bool _mapFocusParkCase = false;
  /// После «Внести расходы» из вечернего финала — предложить закрыть день с учётом трат.
  bool _pendingEveningCloseAfterEconomy = false;
  late Car _car;
  final SpeechToText _speech = SpeechToText();
  final CarSpeechService _carSpeech = CarSpeechService();
  bool _voiceResponseEnabled = false;
  DateTime? _lastUserSendAt;
  /// Антидубль голосового SOS (см. `_handleVoiceSos`).
  DateTime? _lastVoiceSosAt;
  bool _suppressOnboardingResume = false;
  /// Голосовой круг на главной: слушаем и отвечаем, не открывая чат.
  bool _hubVoiceLoop = false;
  final VoiceSessionGate _voiceGate = VoiceSessionGate();
  bool _waveHoldActive = false;
  String _waveHoldText = '';
  bool _hubVoiceGotWords = false;
  bool _hubTtsActive = false;
  bool _hubTurnScheduledSpeech = false;
  bool _hubCurrentTurnUsesTts = false;
  bool _hubSttHandoff = false;
  bool _speechEngineReady = false;
  DateTime? _hubListenStartedAt;
  bool _composerDictation = false;
  Timer? _hubUtteranceTimer;
  Timer? _hubRelistenTimer;
  final VoicePlaybackWatch _voiceWatch = VoicePlaybackWatch();
  String _hubPartial = '';
  bool _hubPhraseClosing = false;
  /// Пока true — микрофон закрыт (озвучка и хвост эха).
  bool _sttHardMute = false;
  DateTime? _sttMutedUntil;
  String _lastSpokenPlain = '';
  DateTime? _lastSpokenEndedAt;
  int _hubVoiceContinueToken = 0;
  int _micOwner = 0;
  final _placeholderIndex = ValueNotifier<int>(0);
  Timer? _placeholderTimer;
  SharedPreferences? _prefs;
  /// Живая карта. Сброс только при смене машины, SOS, парковке или поиске СТО.
  GlobalKey? _mapStateKey;
  int? _mapSlotCarId;
  Timer? _odometerCatchupTimer;
  Timer? _motionHintTimer;
  int _motionSlowSamples = 0;
  DateTime? _motionPromptAt;
  bool _odometerCatchupRunning = false;
  bool _widgetTelemetryRefreshRunning = false;
  String? _cachedDeviceType;
  final Set<int> _watchedCommandIds = <int>{};
  final ValueNotifier<DriveSheetSnapshot> _driveSheet =
      ValueNotifier<DriveSheetSnapshot>(DriveSheetSnapshot.empty);
  Set<String>? _driveMenuKeys;
  /// Пока уходит команда из меню Старт — блокируем повторные тапы.
  bool _driveCmdBusy = false;
  /// Меню Старт уже открывается/открыто — не плодим несколько bottom sheet.
  bool _driveSheetOpen = false;
  bool _driveSosSheetOpen = false;
  bool _pushConsumeBusy = false;
  bool _pushConsumeAgain = false;
  /// Free / без трекера уже показали своё сообщение — не дублируем fail.
  bool _remoteCommandUserNotified = false;
  // --- Мир автомобиля: двигатель по фактам, лента, память, события ---
  Timer? _engineWatchTimer;
  int _engineWatchStep = 0;
  Timer? _worldTickTimer;
  Timer? _feedPersistTimer;
  bool _worldAnalyzing = false;
  DateTime? _worldLastAnalysisAt;
  bool _worldStoryBusy = false;
  String _worldLastMovement = '';
  /// Есть ли у машины дистанционный запуск (спрашиваем сервер один раз).
  bool? _worldRemoteStartOk;
  CarStatusKind _chatStatusKind = CarStatusKind.parked;
  String _chatStatusText = 'нет данных';
  static const MethodChannel _widgetChannel = MethodChannel('com.example.car_soul_flutter/widget');
  static const MethodChannel _activityChannel =
      MethodChannel('com.example.car_soul_flutter/activity');
  /// Увеличивается после добавления данных из чата — перезагружает История/Экономика
  int _dataVersion = 0;
  /// Смена ключа шапки чата после обновления фото в «Данные автомобиля»
  int _chatHeaderEpoch = 0;
  final _chatHeaderKey = GlobalKey<ChatHeaderState>();
  Car? _partsTargetCar;
  int? _partsVinCarId;
  CarMoodKind? _chatMoodKindOverride;
  String? _chatMoodTextOverride;
  int? _bondScore;
  String? _bondLabel;
  int _bondDaysTogether = 0;
  int _bondKmTogether = 0;
  bool _bondDrivenToday = false;
  List<CarSoulBadge> _bondBadges = const [];
  CarSoulRank? _bondRank;
  int _bondNeglectedDays = 0;
  int _bondOverdueCount = 0;
  String? _bondMoodTip;
  String? _bondMoodKey;
  String? _bondMoodLabel;
  bool _bondTowAlert = false;
  bool _hubChargeOrTow = false;
  bool _bondBatteryAlert = false;
  /// Аларм из виджета/фона (critical/warning), для полоски телематики на хабе.
  String? _hubCachedAlarmLine;
  /// Перепробег обслуживания: виден в телематике, пока не закроют замену.
  String? _serviceAlertLine;
  /// Короткие факты для карточки хаба (итог дня, документы, события) + «Закрыть день».
  HubInsights _hubInsights = const HubInsights();
  NowPlayingSnapshot _hubNowPlaying = NowPlayingSnapshot.empty;
  bool _bondCarFemale = true;
  int? _feltRealAgeYears;
  double? _feltAgeYears;
  String? _feltAgeLabel;
  String? _feltAgeTip;
  Timer? _personalityPingTimer;
  Timer? _newsTravelTimer;
  Timer? _garageActivityTimer;
  Timer? _sosPollTimer;
  bool _socialEngagementRunning = false;
  String? _osagoDoneSnackHash;
  bool _travelIdeasReplyRunning = false;
  Timer? _placeGeofenceTimer;
  Timer? _placeGeofenceWarmupTimer;
  late final ProactiveChatDelivery _proactiveDelivery;
  /// Имя владельца из онбординга (обращение в чате и в промпте AI).
  String _ownerDisplayName = '';
  /// Явный вход в режим failure-DB («Диагностика по базе»).
  bool _failureDiagnosticOptIn = false;
  String? _pendingFailureDiagnosticSymptom;
  List<FailureDiagnosticCoverage>? _failureCoverageCache;
  bool _appUpdateAvailable = false;

  bool _featureTourVisible = false;
  int _featureTourStepIndex = 0;
  final _tourKeyChatInput = GlobalKey();
  final _tourKeySettings = GlobalKey();
  final _tourKeyHubChat = GlobalKey();
  final _tourKeyHubCar = GlobalKey();
  final _tourKeyHubWave = GlobalKey();
  final _tourKeyHubComposer = GlobalKey();
  final _tourKeyHubPlus = GlobalKey();
  final _tourKeyHubDock = GlobalKey();
  final _tourKeyHubMap = GlobalKey();
  final _tourKeyHubService = GlobalKey();
  final _tourKeyHubHistory = GlobalKey();
  final _tourKeyHubEconomy = GlobalKey();
  List<FeatureTourStep> get _featureTourSteps => FeatureTourService.steps();

  Timer? _chatTelemetryInsightTimer;
  Timer? _movementStatusTimer;
  Timer? _appUpdateBadgeTimer;
  Timer? _chatPersistDebounce;
  double? _insightPrevVoltage;
  double? _insightPrevCabinTemp;
  bool _insightEngineUpAnnounced = false;
  bool _insightWarmingAnnounced = false;
  bool _insightTargetReachedAnnounced = false;
  bool _insightWasRunning = false;
  DateTime? _insightTowWarningAt;
  DateTime? _insightVoltageInsightAt;
  String? _insightVoltageInsightKey;
  bool _dailyDigestRunning = false;
  DateTime? _lastResumeDigestAttemptAt;

  /// Повтор одного и того же телеметрического предупреждения, пока условие не снялось.
  static const Duration _kTelemetryWarningRepeat = Duration(hours: 4);
  static const Duration _kTelemetryAlertRepeat = Duration(minutes: 45);
  static const Duration _kTowAlertRepeat = Duration(minutes: 30);
  static const String _kDismissTelemetryAlertAction = 'dismiss_telemetry_alert';

  /// Подсказки в поле ввода (как будто пишет сама машина)
  static const List<String> _inputPlaceholders = [
    'Спроси: «где ты сейчас?» — я на связи и отвечу.',
    '«Скрипит при торможении» — помогу разобраться с неисправностью.',
    '«Заправка 500 ₽» — запишу в экономику сама.',
    'Спроси: «когда менять масло или колодки?» — подскажу по пробегу.',
    'Не забудем про страховку: «когда заканчивается КАСКО?»',
    'Я могу считать парковку и платные дороги — просто напиши суммы.',
    'Спроси: «какой сейчас износ шин и дворников?»',
    'Если давно не писал — напиши, я уже начинаю скучать.',
    'Могу записать пробег и ремонт: опиши, что сделали с машиной.',
    'Хочешь увидеть экономику поездок за неделю или месяц — просто спроси.',
  ];

  @override
  void initState() {
    super.initState();
    _mapSwipeSettle = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    // Deeplink от виджета: открыть нужную вкладку (чат/сервис).
    _widgetChannel.setMethodCallHandler((call) async {
      if (call.method == 'openTab') {
        final tab = (call.arguments?.toString() ?? '').toLowerCase().trim();
        if (!mounted) return;
        _openTabFromPush(tab == 'service' ? 'service' : 'chat');
      } else if (call.method == 'widgetAction') {
        unawaited(_consumeWidgetTripAction());
      }
      return;
    });
    // Виджет/пуш — только после хаба холодного старта (см. microtask),
    // иначе MapKit поднимается на первых кадрах и процесс может закрыться.
    // Push open — поверх хаба холодного старта.
    CarPushNotificationService.onNavigateTab = (_) {
      unawaited(_consumePendingPushOpen());
    };
    SosClient.onFriendSosReceived = () {
      if (mounted) unawaited(_mergeChatFromStorage());
    };
    OsagoCalculationJobService.instance.addListener(_onOsagoJobChanged);
    NowPlayingMediaService.instance.addListener(_onHubNowPlayingChanged);
    MusicPlayerUi.instance.addListener(_onHubMusicUiChanged);
    _car = widget.car;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Platform.isAndroid) unawaited(ContinuousCallEar.instance.warm());
      unawaited(_loadActionDraft());
      unawaited(NowPlayingMediaService.instance.start());
      context.read<DistanceUnitProvider>().bindCar(
            _car.id,
            fromServer: _car.useMiles,
          );
    });
    _proactiveDelivery = ProactiveChatDelivery(
      casualGap: CarEngagementPolicy.casualMinGap,
      onDeliver: _deliverProactiveMessage,
      onSpeak: _speakResponse,
    );
    // Демо-очистка — только после облачного restore (см. microtask ниже).
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() async {
      _prefs = await SharedPreferences.getInstance();
      await CarEngagementPolicy.ensureFirstOpen(_prefs!, _car.id);
      await _loadLocalCarProfile();
      if (!mounted) return;
      unawaited(_refreshAppUpdateBadge(force: true));
      // Холодный старт всегда с хаба. Карта — только по пушу SOS / явному табу.
      await _resetColdStartToHub();
      if (!mounted) return;
      // Пуш/виджет имеют приоритет → чат (или сервис/SOS-карта).
      await _consumePendingPushOpen();
      await _consumePendingOpenTab();
      await _consumeWidgetTripAction();
      // Запись маршрута (FGS) — после разрешения уведомлений, не на первом кадре.
      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final api = auth.apiService;
      if (!auth.isOfflineStyleAccount &&
          api.token != null &&
          api.token != 'demo_token' &&
          api.token != 'test2_token') {
        final serverOk = await api.resolveServerRoot();
        if (!serverOk && mounted) {
          final prefs = await SharedPreferences.getInstance();
          final lastWarn = prefs.getInt('server_unreachable_warn_ms') ?? 0;
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (nowMs - lastWarn > const Duration(minutes: 30).inMilliseconds) {
            await prefs.setInt('server_unreachable_warn_ms', nowMs);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(api.serverUnreachableMessage()),
                duration: const Duration(seconds: 10),
              ),
            );
          }
        }
      }
      if (!auth.isOfflineStyleAccount) {
        unawaited(Future<void>.delayed(const Duration(seconds: 6), () {
          if (mounted) unawaited(ZzapRegionService.resolve(api));
        }));
      }
      // Облачный бэкап локальных данных (ремонты/экономика/документы/аватар/чат)
      // — чтобы после смены телефона всё восстановилось при логине.
      var cloudRestored = false;
      if (!auth.isOfflineStyleAccount && _car.id > 0) {
        try {
          cloudRestored =
              await CarCloudSyncService.syncOnLogin(api, _car.id);
          if (cloudRestored && mounted) {
            final prefs = await SharedPreferences.getInstance();
            await CarMilestoneEngagementService.ensurePairingBaseline(
              car: _car,
              prefs: prefs,
            );
            final mileage = await VirtualOdometerService.getEffectiveMileage(
              carId: _car.id,
              fallbackBaseMileage: _car.currentMileage,
            );
            await CarMilestoneEngagementService.backfillEarnedFlags(
              car: _car,
              prefs: prefs,
              effectiveMileage: mileage,
            );
            setState(() => _dataVersion++);
          }
        } catch (_) {}
      }
      if (!cloudRestored) {
        await AppContextService.clearDemoDataIfNeededForRealCar(_car);
      }
      final restored = await _restoreChatFromStorage();
      if (!mounted) return;
      final tourUserId = auth.userId;
      final showTour = await FeatureTourService.shouldShow(userId: tourUserId);
      if (!restored && !cloudRestored) {
        await _addWelcomeMessage(deferCapabilities: showTour);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _refreshMovementStatus();
        });
      }
      unawaited(_refreshBondScore());
      // Пока идёт обучение — не сыпем дайджесты/соц.реплики.
      if (showTour) {
        await Future.delayed(const Duration(milliseconds: 900));
        if (mounted) _startFeatureTour();
      } else {
        await Future.delayed(const Duration(seconds: 4));
        if (!mounted) return;
        unawaited(_pushChatDigests());
        if (auth.isFreeTier) {
          unawaited(_maybePushFreeTierMileagePrompt());
        }
        if (mounted) {
          Future.delayed(const Duration(seconds: 12), () {
            if (mounted) unawaited(_restartChatTelemetryTimer());
          });
        }
      }
      await _initPushNotifications();
      if (mounted) {
        unawaited(PhoneRouteRecorder.instance.restoreIfActive());
      }
      unawaited(_tickGarageActivity(notify: false));
    });
    Future<void>.delayed(const Duration(seconds: 6), () {
      if (mounted) unawaited(_syncDynamicMileageAndNotify());
    });
    _syncServerBaseMileage();
    Future<void>.delayed(const Duration(seconds: 8), () {
      if (mounted) _startOdometerCatchupDeferred();
    });
    // Обновляем данные домашнего виджета после инициализации экрана
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetDataService.updateWidgetData(_car);
      Future<void>.delayed(const Duration(seconds: 35), () {
        if (mounted) unawaited(_refreshWidgetTelemetryCache());
      });
    });
    _placeholderTimer = Timer.periodic(const Duration(seconds: 24), (_) {
      if (!mounted || _currentIndex != 0) return;
      if (_messageController.text.trim().isNotEmpty) return;
      _placeholderIndex.value =
          (_placeholderIndex.value + 1) % _inputPlaceholders.length;
    });
    _personalityPingTimer = Timer.periodic(const Duration(hours: 2), (_) {
      if (!TelemetryPollGate.appInForeground) return;
      unawaited(_tickSocialEngagement());
    });
    _newsTravelTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (!mounted || _featureTourVisible) return;
      if (!TelemetryPollGate.appInForeground) return;
      unawaited(_tickNewsAndTravelEngagement());
    });
    Future<void>.delayed(const Duration(seconds: 6), () {
      if (mounted && _currentIndex == 0) {
        unawaited(_tickNewsAndTravelEngagement());
      }
    });
    _garageActivityTimer = Timer.periodic(const Duration(minutes: 20), (_) {
      unawaited(_tickGarageActivity(notify: true));
    });
    _sosPollTimer = Timer.periodic(const Duration(seconds: 90), (_) {
      if (!TelemetryPollGate.appInForeground) return;
      unawaited(_pollFriendSos());
    });
    _appUpdateBadgeTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (!TelemetryPollGate.appInForeground) return;
      unawaited(_refreshAppUpdateBadge(force: true));
    });
    _scheduleDeferredHeavyStartupWork();
    _worldInit();
    _initTts();
  }

  /// GPS, геозоны и SOS — не в первые секунды после открытия (греет CPU и батарею).
  void _scheduleDeferredHeavyStartupWork() {
    Future<void>.delayed(const Duration(seconds: 28), () {
      if (!mounted || !TelemetryPollGate.appInForeground) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (auth.isOfflineStyleAccount) return;
      unawaited(_startActivityRecognition());
      _startPlaceGeofenceTimer();
      unawaited(_pollFriendSos());
    });
  }

  Future<void> _pollFriendSos() async {
    if (!mounted) return;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final api = auth.apiService;
      final myId = auth.userId;
      if (myId == null ||
          api.token == null ||
          api.token == 'demo_token' ||
          api.token == 'test2_token') {
        return;
      }
      await SosClient.pollFriendSosAlerts(
        api: api,
        myUserId: myId,
        carId: _car.id,
      );
    } catch (_) {}
  }

  (CarMoodKind, String) _moodFromProactiveEmotion(ChatMessageEmotion e) {
    switch (e) {
      case ChatMessageEmotion.care:
        return (CarMoodKind.calm, 'Заботливое');
      case ChatMessageEmotion.warning:
        return (CarMoodKind.alert, 'Тревожное');
      case ChatMessageEmotion.alert:
        return (CarMoodKind.alert, 'Встревоженное');
      case ChatMessageEmotion.joy:
        return (CarMoodKind.joyful, 'Радостное');
      case ChatMessageEmotion.neutral:
        return (CarMoodKind.calm, 'Спокойное');
    }
  }

  Future<void> _maybeAddWearEngagementMessages(int effectiveMileage) async {
    if (!mounted || _car.id <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    if (!CarEngagementPolicy.allowServiceWarnings(prefs)) return;
    if (!CarRoutineEngagementService.shouldAllowCasualProactive(prefs, _car.id)) return;
    if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
    if (await FeatureTourService.shouldShow(
      userId: Provider.of<AuthProvider>(context, listen: false).userId,
    )) {
      return;
    }
    final batch = await CarLifeEngagementService.buildWearThresholdMessages(
      car: _car,
      effectiveMileage: effectiveMileage,
      prefs: prefs,
    );
    if (batch.isEmpty || !mounted) return;
    // Не более одного wear-сообщения за раз (остальные — через 5+ мин).
    await CarEngagementPolicy.markCasualGap(prefs, _car.id);
    _proactiveDelivery.enqueueEngagement(
      batch.first.tagged(
        topic: FeedTopic.needs,
        feedType: FeedType.reminder,
        source: 'service',
      ),
    );
  }

  Future<void> _maybeAddWeatherEngagementMessage() async {
    // Critical weather: любая вкладка + push; не зависит от quiet/daily-fact.
    if (!mounted || _car.id <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    const kind = CasualEngagementKind.alertWeather;
    final skip = CarEngagementPolicy.skipReason(prefs, _car.id, kind);
    if (skip != null) {
      debugPrint('carsoul.wx_alert skip=$skip car=${_car.id}');
      return;
    }
    if (!CarEngagementPolicy.canSend(prefs, _car.id, kind)) return;

    final peek = await CarWeatherEngagementService.peekWeatherAlert(
      car: _car,
      prefs: prefs,
    );
    if (peek == null || !mounted) return;

    await CarWeatherEngagementService.markWeatherAlertSent(
      prefs,
      _car.id,
      peek.priority,
    );
    await CarEngagementPolicy.markSent(prefs, _car.id, kind);
    _proactiveDelivery.enqueueEngagement(
      peek.message.tagged(
        topic: FeedTopic.world,
        feedType: FeedType.warning,
        source: 'weather',
        ttl: const Duration(hours: 12),
      ),
    );

    final name = _car.nickname.trim().isNotEmpty
        ? _car.nickname.trim()
        : _car.getDisplayName();
    final body = peek.message.text;
    final wxMirrorChat =
        !TelemetryPollGate.appInForeground || _currentIndex != 0;
    unawaited(
      CarPushNotificationService.showAlert(
        carId: _car.id,
        title: name,
        body: body.length > 180 ? '${body.substring(0, 177)}…' : body,
        summary: 'Погода',
        subText: name,
        topic: 'weather',
        chatBody: wxMirrorChat ? body : '',
        critical: peek.priority >= 4,
      ),
    );
    debugPrint('carsoul.wx_alert delivered sev=${peek.priority} car=${_car.id}');
  }

  Future<void> _maybeAddTomorrowWeatherBriefing() async {
    if (!mounted || _car.id <= 0) return;
    if (!CarWeatherEngagementService.inTomorrowBriefingWindow(DateTime.now())) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    const kind = CasualEngagementKind.contentWeather;
    final skip = CarEngagementPolicy.skipReason(prefs, _car.id, kind);
    if (skip != null) {
      debugPrint('carsoul.wx_tomorrow skip=$skip car=${_car.id}');
      return;
    }
    if (!CarEngagementPolicy.canSend(prefs, _car.id, kind)) return;
    if (!CarRoutineEngagementService.shouldAllowCasualProactive(prefs, _car.id)) {
      return;
    }

    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final data = await auth.apiService.getTelemetryWeatherForecast(_car.id, days: 3);
      final items = data['items'];
      if (items is! List || items.isEmpty) return;
      final days = items
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(growable: false);
      final msg = await CarWeatherEngagementService.maybeBuildTomorrowBriefing(
        car: _car,
        prefs: prefs,
        forecastDays: days,
      );
      if (msg == null || !mounted) return;
      final sent = await _enqueueContentEngagement(msg, kind);
      if (sent) {
        await CarWeatherEngagementService.markTomorrowBriefingDelivered(
          prefs,
          _car.id,
        );
        debugPrint('carsoul.wx_tomorrow delivered car=${_car.id}');
      }
    } catch (e) {
      debugPrint('carsoul.wx_tomorrow error=$e car=${_car.id}');
    }
  }

  Future<bool> _enqueueContentEngagement(
    CarEngagementMessage msg,
    CasualEngagementKind kind,
  ) async {
    if (!mounted) return false;
    final prefs = await SharedPreferences.getInstance();
    if (!CarEngagementPolicy.canSend(prefs, _car.id, kind)) return false;
    // Новости / travel / подсказки с кнопками не перефразируем — ломается смысл.
    final text = kind == CasualEngagementKind.contentPersonality
        ? await _polishCasualProactive(msg.text)
        : msg.text;
    if (!mounted) return false;
    _proactiveDelivery.enqueueEngagement(
      CarEngagementMessage(
        text: text,
        emotion: msg.emotion,
        actionLabel: msg.actionLabel,
        actionType: msg.actionType,
        actionUrl: msg.actionUrl,
        actionLabel2: msg.actionLabel2,
        actionType2: msg.actionType2,
        actionUrl2: msg.actionUrl2,
        topic: msg.topic ?? CarFeedService.topicForKind(kind),
        feedType: msg.feedType ?? CarFeedService.typeForKind(kind),
        ttl: msg.ttl,
        source: msg.source,
        eventKey: msg.eventKey,
        deepLink: msg.deepLink,
      ),
    );
    await CarEngagementPolicy.markSent(prefs, _car.id, kind);
    if (kind == CasualEngagementKind.contentNews ||
        kind == CasualEngagementKind.contentTravel) {
      final name = _car.nickname.trim().isNotEmpty
          ? _car.nickname.trim()
          : _car.getDisplayName();
      final summary = kind == CasualEngagementKind.contentNews
          ? 'Автоновость'
          : 'Идея поездки';
      final topic =
          kind == CasualEngagementKind.contentNews ? 'news' : 'travel';
      // Уже в чате — chatBody пустой, иначе тап по push дублирует строку.
      final mirrorChat = !TelemetryPollGate.appInForeground || _currentIndex != 0;
      unawaited(
        CarPushNotificationService.showAlert(
          carId: _car.id,
          title: name,
          body: text.length > 180 ? '${text.substring(0, 177)}…' : text,
          summary: summary,
          subText: name,
          topic: topic,
          chatBody: mirrorChat ? text : '',
        ),
      );
    }
    if (kind == CasualEngagementKind.contentNews) {
      await CarAutoNewsService.markProactiveDelivered(prefs, _car.id);
    }
    if (kind == CasualEngagementKind.contentTravel &&
        (msg.actionType == CarTravelIdeasService.actionTypeOpenRoute ||
            msg.actionType2 == CarTravelIdeasService.actionTypeMoreIdeas)) {
      await CarTravelIdeasService.markProactiveDelivered(prefs, _car.id);
    }
    return true;
  }

  /// GPT-оживление некритичных реплик; при сбое — исходный текст.
  Future<String> _polishCasualProactive(String draft, {String? facts}) async {
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      return await ProactiveGptPolisher.polish(
        api: auth.apiService,
        car: _car,
        draft: draft,
        ownerName: _ownerDisplayName,
        extraFacts: facts,
      );
    } catch (_) {
      return draft;
    }
  }

  Future<void> _initPushNotifications() async {
    if (_car.id <= 0) return;
    try {
      await CarBackgroundAlertService.persistCarMeta(
        carId: _car.id,
        displayName: _car.nickname.trim().isNotEmpty
            ? _car.nickname.trim()
            : _car.getDisplayName(),
        supplyVoltageV: _car.supplyVoltageV,
      );
      await CarPushNotificationService.initialize();
      final granted = await CarPushNotificationService.requestPermissionIfNeeded();
      if (!granted) return;
      final name = _car.nickname.trim().isNotEmpty
          ? _car.nickname.trim()
          : _car.getDisplayName();
      await CarPushNotificationService.scheduleDailyRoutine(
        carId: _car.id,
        carDisplayName: name,
      );
      unawaited(_scheduleTodayMorningGreetingPush());
      // Сразу проверить критические состояния (и в фоне дальше каждые ~15 мин).
      unawaited(CarBackgroundAlertService.checkAndNotify().then((_) {
        if (mounted) unawaited(_mergeChatFromStorage());
      }));
      // Мгновенные алерты через FCM (если Firebase сконфигурирован).
      final auth = Provider.of<AuthProvider>(context, listen: false);
      unawaited(CarFcmService.registerWithBackend(auth.apiService));
    } catch (_) {}
  }

  Future<void> _scheduleTodayMorningGreetingPush() async {
    if (_car.id <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (CarEngagementPolicy.areNotificationsOff(prefs)) return;
      if (CarRoutineEngagementService.morningAlreadyDone(prefs, _car.id)) {
        await CarPushNotificationService.cancelMorningGreeting();
        return;
      }
      final when =
          await CarRoutineEngagementService.ensureMorningSlotWhen(prefs, _car.id);
      final text =
          CarRoutineEngagementService.buildMorningGreetingText(_car, prefs);
      final name = _car.nickname.trim().isNotEmpty
          ? _car.nickname.trim()
          : _car.getDisplayName();
      await CarPushNotificationService.scheduleMorningGreetingPush(
        carId: _car.id,
        title: name,
        body: text,
        when: when,
      );
    } catch (_) {}
  }

  Future<void> _tickGarageActivity({required bool notify}) async {
    if (!mounted) return;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final api = auth.apiService;
      final userId = auth.userId;
      if (auth.isOfflineStyleAccount ||
          userId == null ||
          userId <= 0 ||
          api.token == null ||
          api.token == 'demo_token' ||
          api.token == 'test2_token') {
        MyGarageActivityService.badgeCount.value = 0;
        return;
      }
      await MyGarageActivityService.refresh(
        api,
        currentUserId: userId,
        carId: _car.id,
        notify: notify,
      );
    } catch (_) {}
  }

  /// Новости и идеи поездок — отдельно от рутины, без паузы casual gap.
  Future<void> _tickNewsAndTravelEngagement() async {
    if (!mounted || _featureTourVisible) return;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final api = auth.apiService;
      if (auth.isOfflineStyleAccount ||
          api.token == null ||
          api.token == 'demo_token' ||
          api.token == 'test2_token') {
        return;
      }
      if (_car.id <= 0) return;
      final prefs = await SharedPreferences.getInstance();
      if (CarEngagementPolicy.areNotificationsOff(prefs)) return;
      // Новости/поездки — не блокируем туром и ночным quiet.

      final newsAllowed = CarEngagementPolicy.canSend(
        prefs,
        _car.id,
        CasualEngagementKind.contentNews,
      );
      if (newsAllowed) {
        final news = await CarAutoNewsService.maybeBuildNewsMessage(
          car: _car,
          prefs: prefs,
        );
        if (news != null && mounted) {
          await _enqueueContentEngagement(
            news,
            CasualEngagementKind.contentNews,
          );
        }
      }

      final travelAllowed = CarEngagementPolicy.canSend(
        prefs,
        _car.id,
        CasualEngagementKind.contentTravel,
      );
      if (travelAllowed) {
        var travel = await CarTravelIdeasService.maybeBuildTravelMessage(
          car: _car,
          prefs: prefs,
          resolveLocation: _resolveTravelLocation,
        );
        var fortnightNudge = false;
        if (travel == null) {
          travel = await CarTravelIdeasService.maybeBuildFortnightTripNudge(
            car: _car,
            prefs: prefs,
          );
          fortnightNudge = travel != null;
        }
        if (travel != null && mounted) {
          final sent = await _enqueueContentEngagement(
            travel,
            CasualEngagementKind.contentTravel,
          );
          if (sent && fortnightNudge) {
            await CarTravelIdeasService.markFortnightNudgeDelivered(
              prefs,
              _car.id,
            );
          }
        }
      }
    } catch (_) {}
  }

  /// Проактивные реплики: утро/день/вечер + редкий контент.
  Future<void> _tickSocialEngagement() async {
    if (!mounted) return;
    if (_socialEngagementRunning) return;
    if (_featureTourVisible) return;
    _socialEngagementRunning = true;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final api = auth.apiService;
      if (auth.isOfflineStyleAccount ||
          api.token == null ||
          api.token == 'demo_token' ||
          api.token == 'test2_token') {
        return;
      }
      if (_car.id <= 0) return;
      final prefs = await SharedPreferences.getInstance();
      if (CarEngagementPolicy.areNotificationsOff(prefs)) return;

      // Новости/поездки — даже до завершения тура и в quiet-часы.
      await _tickNewsAndTravelEngagement();

      if (await FeatureTourService.shouldShow(userId: auth.userId)) return;

      // Утро — на любой вкладке (и при свёрнутом UI через push).
      if (!CarRoutineEngagementService.shouldAllowCasualProactive(prefs, _car.id)) {
        await _tryPushMorningRoutine(prefs);
        return;
      }
      await CarRoutineEngagementService.clearStaleEveningAwaiting(prefs, _car.id);
      await _tryPushMorningRoutine(prefs);

      // Остальной casual — только на вкладке чата/хаба.
      if (_currentIndex != 0) return;

      await _tryPushMiddayRoutine(prefs);
      await _maybeAddTomorrowWeatherBriefing();
      await _tryPushEveningRoutine(prefs);
      await _tryPushParkCase(prefs);

      if (!CarEngagementPolicy.canSendContent(prefs, _car.id)) return;

      final widgetHint = await CarCapabilityHintService.maybeBuildWidgetHint(
        car: _car,
        prefs: prefs,
      );
      if (widgetHint != null && mounted) {
        final sent = await _enqueueContentEngagement(
          widgetHint,
          CasualEngagementKind.contentHint,
        );
        if (sent) return;
      }

      final ping = await CarLifeEngagementService.maybeBuildPersonalityPing(
        car: _car,
        prefs: prefs,
        minInterval: CarEngagementPolicy.personalityPingInterval,
      );
      if (ping != null && mounted) {
        final sent = await _enqueueContentEngagement(
          ping,
          CasualEngagementKind.contentPersonality,
        );
        if (sent) {
          await CarLifeEngagementService.commitPersonalityPing(prefs, _car.id);
          return;
        }
      }
    } finally {
      _socialEngagementRunning = false;
    }
  }

  Future<void> _tryPushMiddayRoutine(SharedPreferences prefs) async {
    if (!mounted || _currentIndex != 0) return;
    final skip = CarEngagementPolicy.skipReason(
      prefs,
      _car.id,
      CasualEngagementKind.routineMidday,
    );
    if (skip != null) {
      debugPrint('carsoul.midday skip=$skip car=${_car.id}');
      return;
    }
    if (!CarEngagementPolicy.canSend(
      prefs,
      _car.id,
      CasualEngagementKind.routineMidday,
    )) {
      return;
    }
    final msg = await CarMiddayStatusService.maybeBuildMiddayStatus(
      car: _car,
      prefs: prefs,
    );
    if (msg == null || !mounted || _currentIndex != 0) return;
    final polished = await _polishCasualProactive(msg.text);
    if (!mounted || _currentIndex != 0) return;
    _proactiveDelivery.enqueueEngagement(
      CarEngagementMessage(
        text: polished,
        emotion: msg.emotion,
        actionLabel: msg.actionLabel,
        actionType: msg.actionType,
        actionUrl: msg.actionUrl,
        actionLabel2: msg.actionLabel2,
        actionType2: msg.actionType2,
        actionUrl2: msg.actionUrl2,
      ),
    );
    await CarMiddayStatusService.markDelivered(prefs, _car.id);
    await CarEngagementPolicy.markSent(
      prefs,
      _car.id,
      CasualEngagementKind.routineMidday,
    );
  }

  Future<({double lat, double lon})?> _resolveTravelLocation() async {
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final loc = await TelemetrySnapshotService.fetchLocation(
        api: auth.apiService,
        carId: _car.id,
      );
      final latRaw = loc['latitude'] ?? loc['lat'];
      final lonRaw = loc['longitude'] ?? loc['lon'];
      final lat = latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');
      final lon = lonRaw is num ? lonRaw.toDouble() : double.tryParse('$lonRaw');
      if (lat != null && lon != null) return (lat: lat, lon: lon);
    } catch (_) {}
    try {
      final pos = await NearbyPoiService.currentPosition();
      if (pos != null) return (lat: pos.latitude, lon: pos.longitude);
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble('car_${_car.id}_last_geo_lat') ??
          prefs.getDouble('map_${_car.id}_car_lat');
      final lon = prefs.getDouble('car_${_car.id}_last_geo_lon') ??
          prefs.getDouble('map_${_car.id}_car_lon');
      if (lat != null && lon != null) return (lat: lat, lon: lon);
    } catch (_) {}
    return null;
  }

  Future<void> _handleTravelIdeasChatRequest(String userText) async {
    if (_travelIdeasReplyRunning) return;
    _travelIdeasReplyRunning = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final msg = await CarTravelIdeasService.fetchTravelMessage(
        car: _car,
        prefs: prefs,
        resolveLocation: _resolveTravelLocation,
        forceOnRequest: true,
        userText: userText,
      );
      final finalMsg = msg ??
          CarTravelIdeasService.buildUnavailableMessage(
            _car,
            prefs,
            onRequest: true,
          );
      if (!mounted) return;

      final lastAi = _messages.reversed
          .firstWhere((m) => !m.isUserMessage, orElse: () => ChatMessage.ai(''));
      if (CarTravelIdeasService.isDuplicateTravelReply(lastAi.text, finalMsg.text)) {
        return;
      }

      setState(() {
        _messages.add(ChatMessage.ai(
          finalMsg.text,
          emotion: finalMsg.emotion,
          actionLabel: finalMsg.actionLabel,
          actionType: finalMsg.actionType,
          actionUrl: finalMsg.actionUrl,
          actionLabel2: finalMsg.actionLabel2,
          actionType2: finalMsg.actionType2,
          actionUrl2: finalMsg.actionUrl2,
        ));
      });
      await _speakResponse(finalMsg.text);
    } finally {
      _travelIdeasReplyRunning = false;
    }
  }

  Future<void> _tryPushMorningRoutine(SharedPreferences prefs) async {
    if (!mounted) return;
    if (!CarEngagementPolicy.canSend(
      prefs,
      _car.id,
      CasualEngagementKind.routineMorning,
    )) {
      return;
    }
    if (!await CarRoutineEngagementService.shouldFireScheduledMorning(prefs, _car.id)) {
      return;
    }
    if (CarRoutineEngagementService.morningAlreadyDone(prefs, _car.id)) return;
    await CarRoutineEngagementService.markMorningShown(prefs, _car.id);
    await CarPushNotificationService.cancelMorningGreeting();
    final text = CarRoutineEngagementService.buildMorningGreetingText(_car, prefs);
    if (!mounted) return;
    final polished = await _polishCasualProactive(text);
    if (!mounted) return;
    _proactiveDelivery.enqueueMessage(
      ChatMessage.ai(polished, emotion: ChatMessageEmotion.joy),
    );
  }

  Future<void> _tryPushEveningRoutine(SharedPreferences prefs) async {
    if (!mounted || _currentIndex != 0) return;
    if (!CarEngagementPolicy.canSend(
      prefs,
      _car.id,
      CasualEngagementKind.routineEvening,
    )) {
      return;
    }
    final pack = await CarRoutineEngagementService.maybeBuildEveningPrompt(
      car: _car,
      prefs: prefs,
    );
    if (pack == null || !mounted || _currentIndex != 0) return;
    await CarRoutineEngagementService.commitEveningPromptShown(prefs, _car.id);
    final polishedLead = await _polishCasualProactive(pack.lead);
    if (!mounted || _currentIndex != 0) return;
    final name = _car.nickname.trim().isNotEmpty
        ? _car.nickname.trim()
        : _car.getDisplayName();
    final text = CarRoutineEngagementService.composeEveningPromptText(
      lead: polishedLead,
      recap: pack.recap,
      cta: pack.cta,
      displayName: name,
    );
    _proactiveDelivery.enqueueMessage(
      ChatMessage.ai(
        text,
        emotion: pack.emotion,
        actionLabel: pack.actionLabel,
        actionType: pack.actionType,
        actionLabel2: pack.actionLabel2,
        actionType2: pack.actionType2,
        actionLabel3: pack.actionLabel3,
        actionType3: pack.actionType3,
      ),
    );
    unawaited(
      CarPushNotificationService.showAlert(
        title: name,
        body:
            'Можно внести расходы за сегодня и закрыть день. Если ещё поедешь — в чате есть «Пока рано».',
        summary: 'Финал дня: расходы',
        carId: _car.id,
        topic: 'chat',
        critical: false,
        chatBody:
            'Вечерний финал дня: если удобно — внеси расходы и нажми «Закрыть день». '
            'Если ещё поедешь — открой чат и нажми «Пока рано».',
      ),
    );
  }

  Future<void> _onEveningConfirmHomeTap() async {
    final prefs = await SharedPreferences.getInstance();
    await CarRoutineEngagementService.completeEveningGoodNight(prefs, _car.id);
    final snapshot = await CarDayCloseService.load(car: _car, prefs: prefs);
    final lead = CarRoutineEngagementService.buildEveningGoodNightText(_car, prefs);
    final polishedLead = await _polishCasualProactive(
      lead,
      facts: snapshot.factsForPolish,
    );
    if (!mounted) return;
    final name = _car.nickname.trim().isNotEmpty
        ? _car.nickname.trim()
        : _car.getDisplayName();
    final recap = snapshot.goodNightRecap.trim();
    final text = CarRoutineEngagementService.composeSignedBody(
      body: polishedLead,
      extra: recap,
      displayName: name,
    );
    setState(() {
      _messages.add(ChatMessage.ai(text, emotion: ChatMessageEmotion.joy));
      final mood = _moodFromProactiveEmotion(ChatMessageEmotion.joy);
      _chatMoodKindOverride = mood.$1;
      _chatMoodTextOverride = mood.$2;
    });
    _scrollToBottom();
    _schedulePersistChat();
    await _speakResponse(text);
  }

  Future<void> _onEveningStillOutTap() async {
    final prefs = await SharedPreferences.getInstance();
    await CarRoutineEngagementService.dismissEveningTripAwaiting(prefs, _car.id);
    final text = CarRoutineEngagementService.buildEveningStillOutAck(_car, prefs);
    final polished = await _polishCasualProactive(text);
    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage.ai(polished, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();
    await _speakResponse(polished);
  }

  Future<void> _onEveningTooEarlyTap() async {
    final prefs = await SharedPreferences.getInstance();
    await CarRoutineEngagementService.snoozeEveningPrompt(prefs, _car.id);
    final text = CarRoutineEngagementService.buildEveningTooEarlyAck(_car, prefs);
    final polished = await _polishCasualProactive(text);
    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage.ai(polished, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();
    await _speakResponse(polished);
  }

  /// После возврата из «Экономики» — анализ с учётом только что внесённых трат.
  Future<void> _promptEveningCloseAfterExpenses() async {
    _pendingEveningCloseAfterEconomy = false;
    final prefs = await SharedPreferences.getInstance();
    if (!CarRoutineEngagementService.isEveningAwaiting(prefs, _car.id)) return;
    final snapshot = await CarDayCloseService.load(car: _car, prefs: prefs);
    final name = _car.nickname.trim().isNotEmpty
        ? _car.nickname.trim()
        : _car.getDisplayName();
    final spendLine = snapshot.spendRub > 0
        ? 'Учёл сегодняшние траты: ${snapshot.spendRub} ₽'
            '${snapshot.spendCount > 1 ? ' (${snapshot.spendCount} записей)' : ''}.'
        : 'Если трат не было — ничего страшного.';
    final body =
        '$spendLine\nМожно закрыть день — соберу итог с пробегом и расходами.';
    final text = CarRoutineEngagementService.composeSignedBody(
      body: body,
      displayName: name,
    );
    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage.ai(
        text,
        emotion: ChatMessageEmotion.care,
        actionLabel: 'Закрыть день',
        actionType: 'evening_confirm_home',
        actionLabel2: 'Пока рано',
        actionType2: 'evening_too_early',
      ));
    });
    _scrollToBottom();
    _schedulePersistChat();
  }

  Future<void> _samplePhoneDayKm() async {
    if (!mounted || _car.id <= 0) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isFreeTier && FeatureFlags.carHasTracker(_car)) return;
    await PhoneDayKmService.sample(_car.id);
  }

  /// Утро или вечер: одна реплика с фактом. Алармы этим слотом не занимаются.
  Future<void> _maybeSpeakDailyFact(
    SharedPreferences prefs,
    HubInsights ins,
  ) async {
    if (!CarEngagementPolicy.canSendDailyFact(prefs, _car.id)) return;
    if (!CarRoutineEngagementService.shouldAllowCasualProactive(prefs, _car.id)) {
      return;
    }
    final now = DateTime.now();
    final inWindow = CarRoutineEngagementService.inMorningWindow(now) ||
        CarRoutineEngagementService.inEveningPromptWindow(now);
    if (!inWindow) return;

    if (ins.askTodayKm) {
      await _pushEngagementMessage(
        const CarEngagementMessage(
          text:
              'Сколько километров проехал сегодня? Напиши одним числом — запишу этот день.',
          emotion: ChatMessageEmotion.care,
        ),
      );
      return;
    }

    // Масло/ТО уже могло уйти утром на хабе или wear/service — не дублируем.
    final morning = (ins.morningText ?? '').toLowerCase();
    final oilAlready =
        morning.contains('до замены') || morning.contains('масло');
    final candidates = [
      ins.docsHint,
      if (!oilAlready) ins.forecastText,
      ins.careText,
      ins.summaryText,
    ];
    String fact = '';
    for (final c in candidates) {
      final t = (c ?? '').trim();
      if (t.isEmpty) continue;
      final low = t.toLowerCase();
      if (oilAlready &&
          (low.contains('до замены') || low.contains('на горизонте обслужив'))) {
        continue;
      }
      fact = t;
      break;
    }
    if (fact.isEmpty) return;
    await _pushEngagementMessage(
      CarEngagementMessage(text: fact, emotion: ChatMessageEmotion.care),
    );
  }

  Future<void> _refreshHubInsights(
    SharedPreferences prefs,
    int kmTogether,
    int daysTogether,
  ) async {
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final ins = await HubDailyInsightsService.load(
        car: _car,
        prefs: prefs,
        kmTogether: kmTogether,
        daysTogether: daysTogether,
        neglectedDays: _bondNeglectedDays,
        overdueCount: _bondOverdueCount,
        batteryAlert: _bondBatteryAlert,
        hasTracker: !auth.isFreeTier && FeatureFlags.carHasTracker(_car),
      );
      if (!mounted) return;
      setState(() => _hubInsights = ins);
      // Юбилей / сезон / итог недели — через очередь + policy (не в quiet/tour).
      for (final (line, topic, type, kind) in [
        (
          (ins.eventText ?? '').trim(),
          FeedTopic.history,
          FeedType.memory,
          CasualEngagementKind.contentDigest,
        ),
        (
          (ins.weeklyText ?? '').trim(),
          FeedTopic.trips,
          FeedType.information,
          CasualEngagementKind.contentDigest,
        ),
      ]) {
        if (line.isEmpty) continue;
        if (!CarEngagementPolicy.canSend(prefs, _car.id, kind)) continue;
        final dup = _messages.any(
          (m) => !m.isUserMessage && m.text.trim() == line,
        );
        if (dup) continue;
        await CarEngagementPolicy.markSent(prefs, _car.id, kind);
        _proactiveDelivery.enqueueMessage(
          ChatMessage.ai(
            line,
            emotion: ChatMessageEmotion.joy,
            topic: topic,
            feedType: type,
            source: 'hub',
          ),
        );
      }
      await _maybeSpeakDailyFact(prefs, ins);
    } catch (_) {}
  }

  Future<void> _refreshBondScore() async {
    if (_car.id <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
    await CarBondService.touchOpened(prefs, _car.id);
    final bond = await CarBondService.load(car: _car, prefs: prefs);
    final feltAge = await CarFeltAgeService.load(car: _car, prefs: prefs);
      if (!mounted) return;
      setState(() {
        _bondScore = bond.score;
        _bondLabel = bond.label;
        _bondDaysTogether = bond.daysTogether;
        _bondKmTogether = bond.kmTogether;
        _bondDrivenToday = bond.drivenToday;
        _bondBadges = bond.badges;
        _bondRank = bond.rank;
        _bondNeglectedDays = bond.neglectedDays;
        _bondOverdueCount = bond.overdueCount;
        _bondMoodTip = bond.moodTip;
        _bondMoodKey = bond.moodKey;
        _bondMoodLabel = bond.moodLabel;
        _bondTowAlert = bond.towAlertActive;
        _bondBatteryAlert = bond.batteryAlertActive;
        final critical =
            (prefs.getString('car_${_car.id}_widget_critical_line') ?? '')
                .trim();
        final lastMsg =
            (prefs.getString('car_${_car.id}_widget_last_message') ?? '')
                .trim();
        final level =
            (prefs.getString('car_${_car.id}_widget_last_message_level') ?? '')
                .trim();
        _hubCachedAlarmLine = critical.isNotEmpty
            ? critical
            : ((level == 'warning' || level == 'critical') && lastMsg.isNotEmpty
                ? lastMsg
                : null);
        final serviceLine =
            (prefs.getString(ServiceDueNotices.lineKey(_car.id)) ?? '').trim();
        _serviceAlertLine = serviceLine.isEmpty ? null : serviceLine;
        _bondCarFemale =
            (prefs.getString('car_${_car.id}_car_gender') ?? '')
                .trim()
                .toLowerCase() !=
            'male';
        _feltRealAgeYears = feltAge.realAgeYears;
        _feltAgeYears = feltAge.feltAgeYears;
        _feltAgeLabel = feltAge.feltAgeLabel;
        _feltAgeTip = feltAge.tip;
      });
      // Фраза настроения для виджета — та же, что на главной.
      final moodPhrase = bond.moodTip.trim();
      if (moodPhrase.isNotEmpty) {
        await prefs.setString('car_${_car.id}_hub_mood_phrase', moodPhrase);
      }
      await prefs.setString('car_${_car.id}_hub_mood_key', bond.moodKey);
      unawaited(_refreshHubInsights(prefs, bond.kmTogether, bond.daysTogether));
      final badgeMsg = await CarMilestoneEngagementService.maybeAnnounceNewBadges(
        car: _car,
        prefs: prefs,
        badges: bond.badges,
      );
      if (badgeMsg != null && mounted) {
        _proactiveDelivery.enqueueEngagement(badgeMsg);
      }
    } catch (_) {}
  }

  Future<void> _tryPushParkCase(SharedPreferences prefs) async {
    if (!mounted || _currentIndex != 0) return;
    if (!CarEngagementPolicy.canSend(
      prefs,
      _car.id,
      CasualEngagementKind.contentDigest,
    )) {
      return;
    }
    final loc = await _resolveTravelLocation();
    final msg = await CarParkCaseService.maybeBuildAfterParking(
      car: _car,
      prefs: prefs,
      lat: loc?.lat,
      lon: loc?.lon,
    );
    if (msg == null || !mounted) return;
    await _enqueueContentEngagement(msg, CasualEngagementKind.contentDigest);
  }

  Future<void> _maybeMorningGreetOnMotion({
    required SharedPreferences prefs,
    required bool runningNow,
  }) async {
    if (!runningNow) {
      _insightWasRunning = false;
      return;
    }
    if (_insightWasRunning) return;
    _insightWasRunning = true;

    if (CarRoutineEngagementService.morningAlreadyDone(prefs, _car.id)) return;
    if (CarRoutineEngagementService.inNightQuietHours(prefs, _car.id)) return;
    if (!TimeAwareGreeting.isMorning(DateTime.now())) return;

    await CarRoutineEngagementService.markDrivenToday(prefs, _car.id);
    await CarRoutineEngagementService.markMorningShown(prefs, _car.id);

    final text =
        CarRoutineEngagementService.buildInMotionMorningGreetingText(_car, prefs);
    final name = _car.nickname.trim().isNotEmpty
        ? _car.nickname.trim()
        : _car.getDisplayName();
    unawaited(
      CarPushNotificationService.showMorningGreetingNow(
        carId: _car.id,
        title: name,
        body: text,
      ),
    );

    if (!mounted) return;
    final polished = await _polishCasualProactive(
      text,
      facts: 'Подтверждённое движение по телематике утром.',
    );
    if (!mounted) return;
    _proactiveDelivery.enqueueMessage(
      ChatMessage.ai(polished, emotion: ChatMessageEmotion.joy),
    );
  }

  Future<void> _deliverNewsDetailReply() async {
    final prefs = await SharedPreferences.getInstance();
    final pending = await CarAutoNewsService.loadPendingArticle(prefs, _car.id);
    if (pending == null) {
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Не нашёл, какую именно новость раскрыть. Попроси «Новости» ещё раз — предложу свежую.',
          emotion: ChatMessageEmotion.neutral,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      return;
    }

    setState(() => _isLoading = true);
    final excerpt = await CarAutoNewsService.fetchArticleExcerpt(
      pending.link,
      rssDescription: pending.description,
    );
    final prompt = CarAutoNewsService.buildDetailSummaryPrompt(
      car: _car,
      title: pending.title,
      articleExcerpt: excerpt,
    );
    String body;
    try {
      final raw = await Provider.of<AuthProvider>(context, listen: false)
          .apiService
          .sendChatMessage(prompt);
      body = raw.trim().length >= 40
          ? raw.trim()
          : CarAutoNewsService.excerptFallback(pending.title, excerpt);
    } catch (_) {
      body = CarAutoNewsService.excerptFallback(pending.title, excerpt);
    }
    await CarAutoNewsService.clearPendingArticle(prefs, _car.id);
    if (!mounted) return;
    final reply = CarAutoNewsService.buildNewsDetailText(
      car: _car,
      title: pending.title,
      link: pending.link,
      body: body,
    );
    setState(() {
      _isLoading = false;
      _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();
    await _speakResponse(reply);
  }

  Future<SharedPreferences> _ensurePrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<void> _refreshWidgetTelemetryCache({bool bypassThrottle = false}) async {
    if (!mounted || _widgetTelemetryRefreshRunning) return;
    _widgetTelemetryRefreshRunning = true;
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      if (api.token == null || api.token == 'demo_token' || api.token == 'test2_token') {
        return;
      }

      final prefs = await _ensurePrefs();
      final tsKey = 'car_${_car.id}_widget_telemetry_cache_ts';
      final lastTs = DateTime.tryParse(prefs.getString(tsKey) ?? '');
      if (!bypassThrottle &&
          lastTs != null &&
          DateTime.now().difference(lastTs) < const Duration(seconds: 20)) {
        await WidgetDataService.updateWidgetData(_car);
        return;
      }

      await WidgetDataService.updateWidgetData(_car);

      final merged = await TelemetrySnapshotService.fetchMerged(
        api: api,
        carId: _car.id,
        force: bypassThrottle,
      );
      await TelemetrySnapshotService.persistMergedLocally(
        carId: _car.id,
        merged: merged,
        prefs: prefs,
        carForWidget: _car,
      );

      try {
        final wx = await api.getTelemetryWeather(_car.id);
        await CarWeatherEngagementService.persistSnapshot(
          prefs,
          _car.id,
          Map<String, dynamic>.from(wx),
        );
        if (mounted) {
          await _maybeAddWeatherEngagementMessage();
          await _maybeAddTomorrowWeatherBriefing();
        }
      } catch (e) {
        debugPrint('carsoul.wx_fetch error=$e car=${_car.id}');
      }

      await prefs.setString(tsKey, DateTime.now().toIso8601String());
      await WidgetDataService.updateWidgetData(_car);
    } finally {
      _widgetTelemetryRefreshRunning = false;
    }
  }

  /// Запись поездки с телефона — только когда трекера нет.
  /// С трекером маршрут уже пишется на сервере, спрашивать не нужно.
  bool _phoneTripPromptAllowed() {
    if (_car.id <= 0) return false;
    return !FeatureFlags.carHasTracker(_car);
  }

  Future<void> _startActivityRecognition() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount) return;
    if (!_phoneTripPromptAllowed()) return;
    if (defaultTargetPlatform != TargetPlatform.android) {
      _startGpsMotionFallback();
      return;
    }
    final status = await Permission.activityRecognition.request();
    if (!status.isGranted) {
      _startGpsMotionFallback();
      return;
    }
    _activityChannel.setMethodCallHandler((call) async {
      if (call.method != 'activity') return;
      final raw = call.arguments;
      if (raw is! Map) return;
      final type = '${raw['type'] ?? ''}';
      final confidence = (raw['confidence'] as num?)?.toInt() ?? 0;
      await _onDetectedActivity(type, confidence);
    });
    try {
      await _activityChannel.invokeMethod<bool>('start');
    } catch (_) {
      _startGpsMotionFallback();
    }
  }

  /// Activity Recognition решает, предлагать ли запись. Скорость GPS только
  /// подтверждает слабый «в машине», чтобы не спрашивать на парковке.
  Future<void> _onDetectedActivity(String type, int confidence) async {
    if (!mounted || _chatOpen) return;
    if (!_phoneTripPromptAllowed()) return;
    final last = _motionPromptAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 8)) {
      return;
    }
    final recording = PhoneRouteRecorder.instance.recording;
    if (!recording && type == 'in_vehicle') {
      if (confidence < 50) return;
      if (confidence < 75 && !await _phoneIsMoving()) return;
      _motionPromptAt = DateTime.now();
      await _askMotion(
        'Хозяин, кажется, мы отправились в путь. Начать запись?',
        'Поехали',
        () => unawaited(_togglePhoneRouteRecording()),
      );
      return;
    }
    if (recording && type == 'still' && confidence >= 70) {
      _motionPromptAt = DateTime.now();
      await _askMotion(
        'Похоже, мы приехали. Завершить поездку?',
        'Приехали',
        () => unawaited(_togglePhoneRouteRecording()),
      );
    }
  }

  Future<bool> _phoneIsMoving() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      final speedKmh = pos.speed < 0 ? 0.0 : pos.speed * 3.6;
      return speedKmh > 8;
    } catch (_) {
      return false;
    }
  }

  void _startGpsMotionFallback() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount) return;
    if (!_phoneTripPromptAllowed()) return;
    _motionHintTimer?.cancel();
    _motionHintTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!TelemetryPollGate.appInForeground) return;
      unawaited(_sampleGpsMotionFallback());
    });
  }

  Future<void> _sampleGpsMotionFallback() async {
    if (!mounted || _chatOpen) return;
    if (!_phoneTripPromptAllowed()) return;
    final last = _motionPromptAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 8)) {
      return;
    }
    final moving = await _phoneIsMoving();
    if (!mounted) return;
    final recording = PhoneRouteRecorder.instance.recording;
    if (!recording && moving) {
      _motionPromptAt = DateTime.now();
      await _askMotion(
        'Хозяин, кажется, мы отправились в путь. Начать запись?',
        'Поехали',
        () => unawaited(_togglePhoneRouteRecording()),
      );
      return;
    }
    if (recording && !moving) {
      _motionSlowSamples += 1;
      if (_motionSlowSamples >= 3) {
        _motionSlowSamples = 0;
        _motionPromptAt = DateTime.now();
        await _askMotion(
          'Похоже, мы приехали. Завершить поездку?',
          'Приехали',
          () => unawaited(_togglePhoneRouteRecording()),
        );
      }
    } else {
      _motionSlowSamples = 0;
    }
  }

  Future<void> _askMotion(String text, String yes, VoidCallback onYes) async {
    if (!mounted) return;
    final answer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Не сейчас'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(yes),
          ),
        ],
      ),
    );
    if (answer == true) onYes();
  }

  Future<void> _consumeWidgetTripAction() async {
    try {
      final action =
          await _widgetChannel.invokeMethod<String>('getPendingWidgetAction');
      if (!mounted) return;
      final a = (action ?? '').trim();
      if (a.isEmpty) return;
      await _widgetChannel.invokeMethod<void>('clearPendingWidgetAction');
      if (a == 'sos') {
        await _sendMapSosFromDrive(null);
      } else if (a == 'go' && !PhoneRouteRecorder.instance.recording) {
        await _togglePhoneRouteRecording();
      } else if (a == 'stop' && PhoneRouteRecorder.instance.recording) {
        await _togglePhoneRouteRecording();
      }
    } catch (_) {}
  }

  Future<void> _consumePendingOpenTab() async {
    try {
      final tab = await _widgetChannel.invokeMethod<String>('getPendingOpenTab');
      if (!mounted) return;
      final t = (tab ?? '').toLowerCase().trim();
      if (t.isNotEmpty) {
        _openTabFromPush(t == 'service' ? 'service' : (t == 'map' ? 'map' : 'chat'));
        await _widgetChannel.invokeMethod<void>('clearPendingOpenTab');
      }
    } catch (_) {}
  }

  void _openTabFromPush(String tab) {
    if (!mounted) return;
    final t = tab.toLowerCase().trim();
    if (t == 'service') {
      setState(() {
        _currentIndex = 2;
        _chatOpen = false;
        TelemetryPollGate.mapTabActive = false;
      });
      unawaited(_restartChatTelemetryTimer());
      unawaited(_mergeChatFromStorage());
      return;
    }
    if (t == 'map') {
      // Даём хабу отрисоваться, затем карта. Не сбрасываем уже живой MapScreen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future<void>.delayed(const Duration(milliseconds: 350), () {
          if (!mounted) return;
          setState(() {
            _currentIndex = 1;
            _chatOpen = false;
            if (_mapSlotCarId != _car.id) {
              _resetMapSlot();
            }
            TelemetryPollGate.mapTabActive = true;
          });
          unawaited(_restartChatTelemetryTimer());
          unawaited(_mergeChatFromStorage());
          unawaited(_tickSocialEngagement());
        });
      });
      return;
    }
    // Автоновости и прочие алерты → чат + прокрутка к сообщению.
    _openChatFromHub();
    unawaited(_mergeChatFromStorage());
    unawaited(_tickSocialEngagement());
  }

  Future<void> _consumePendingPushOpen() async {
    if (_pushConsumeBusy) {
      _pushConsumeAgain = true;
      return;
    }
    _pushConsumeBusy = true;
    try {
      do {
        _pushConsumeAgain = false;
        await _consumePendingPushOpenBody();
      } while (_pushConsumeAgain && mounted);
    } finally {
      _pushConsumeBusy = false;
    }
  }

  Future<void> _consumePendingPushOpenBody() async {
    final pending = await CarPushNotificationService.consumePendingPushOpen();
    if (!mounted || !pending.hasAny) return;

    if (pending.carId != null &&
        pending.carId! > 0 &&
        pending.carId != _car.id) {
      final switched = await _switchToCarById(pending.carId!);
      if (!mounted) return;
      // Даже если машину не переключили — всё равно открываем нужную вкладку.
      if (!switched) {
        debugPrint(
          'Push open: car ${pending.carId} unavailable, stay on ${_car.id}',
        );
      }
    }

    if (pending.tab != null && pending.tab!.isNotEmpty) {
      _openTabFromPush(pending.tab!);
    } else if ((pending.chatBody ?? '').isNotEmpty ||
        (pending.notice ?? '').isNotEmpty) {
      // Контентный пуш без явного tab → чат с сообщением.
      _openTabFromPush('chat');
    }

    final route = (pending.route ?? '').trim();
    if (route == 'garage' && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const MyGarageScreen()),
      );
    } else if (route == 'settings' && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AppSettingsScreen()),
      );
    } else if (route == 'osago' && mounted) {
      final job = OsagoCalculationJobService.instance;
      final hash = (job.draftHash ?? '').trim();
      if (hash.length >= 8 && (job.carId == null || job.carId == _car.id)) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => OsagoOffersScreen(
              car: _car,
              draftHash: hash,
              offers: List<PolisOsagoOffer>.from(job.offers),
              initialNotice: job.notice,
            ),
          ),
        );
      }
    }

    final notice = (pending.notice ?? '').trim();
    if (notice.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(notice),
          duration: const Duration(seconds: 8),
        ),
      );
    }

    // Алерт уже записан в чат нужной машины в requestOpenFromPayload.
    await _mergeChatFromStorage();
  }

  Future<bool> _switchToCarById(int carId, {Car? known}) async {
    if (carId <= 0 || carId == _car.id) return true;

    final auth = Provider.of<AuthProvider>(context, listen: false);
    Car? picked;

    final prefs = await SharedPreferences.getInstance();
    final cacheRaw = prefs.getString(
      carsCacheStorageKey(auth.email, auth.apiService.token),
    );
    if (cacheRaw != null && cacheRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(cacheRaw) as List<dynamic>;
        for (final e in decoded) {
          final c = Car.fromJson(Map<String, dynamic>.from(e as Map));
          if (c.id == carId) {
            picked = c;
            break;
          }
        }
      } catch (_) {}
    }

    if (picked == null && !auth.isOfflineStyleAccount) {
      try {
        final json = await auth.apiService.getCarById(carId);
        if (json.isNotEmpty) {
          picked = Car.fromJson(json);
        }
      } catch (_) {}
    }

    picked ??= known;
    if (picked == null || !mounted) return false;

    await _flushPersistChat();
    await prefs.setInt(AppConstants.selectedCarIdKey, carId);
    if (mounted) {
      await context.read<DistanceUnitProvider>().bindCar(
            carId,
            fromServer: picked.useMiles,
          );
    }

    if (!mounted) return false;
    setState(() {
      _car = picked!;
      _messages.clear();
      _chatMoodKindOverride = null;
      _chatMoodTextOverride = null;
      _chatHeaderEpoch++;
      _resetMapSlot();
      _dataVersion++;
      _partsTargetCar = null;
      _partsVinCarId = null;
    });

    AppContextService.clearDemoDataIfNeededForRealCar(_car);
    unawaited(_loadLocalCarProfile());
    unawaited(_refreshBondScore());
    unawaited(WidgetDataService.updateWidgetData(_car));
    return true;
  }

  void _onOsagoJobChanged() {
    final job = OsagoCalculationJobService.instance;
    if (!mounted) return;
    if (job.phase != OsagoJobPhase.done) return;
    if (job.carId != _car.id) return;
    final hash = (job.draftHash ?? '').trim();
    if (hash.length < 8) return;
    if (_osagoDoneSnackHash == hash) return;
    _osagoDoneSnackHash = hash;
    final offers = List<PolisOsagoOffer>.from(job.offers);
    final notice = job.notice;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          offers.any((o) => o.isSelectable)
              ? 'ОСАГО: готовы предложения (${offers.length})'
              : (notice ?? 'Расчёт ОСАГО завершён'),
        ),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Открыть',
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => OsagoOffersScreen(
                  car: _car,
                  draftHash: hash,
                  offers: offers,
                  initialNotice: notice,
                ),
              ),
            );
            // Не clear(): предложения сохраняем, чтобы вернуться без нового расчёта.
          },
        ),
      ),
    );
  }

  Future<void> _syncServerBaseMileage() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final serverMileage = await MileageSyncService.syncBaseMileageFromServer(
      auth: auth,
      carId: _car.id,
      fallbackBaseMileage: _car.currentMileage,
    );
    if (!mounted || serverMileage == null) return;
    if (serverMileage != _car.currentMileage) {
      setState(() {
        _car = _copyCarWithMileage(_car, serverMileage);
        _dataVersion++;
      });
    }
  }

  Future<void> _loadLocalCarProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final keyPrefix = 'car_${_car.id}_';
    final personalityType = prefs.getString('${keyPrefix}personality_type') ?? _car.personalityType;
    final personalityName = prefs.getString('${keyPrefix}personality_name') ?? _car.personalityName;
    final plate = prefs.getString('${keyPrefix}license_plate') ?? _car.licensePlate;
    final yearRaw = (prefs.getString('${keyPrefix}year') ?? '').trim();
    final yearFromPrefs = int.tryParse(yearRaw);
    final year = yearFromPrefs ?? _car.year;
    final owner =
        (prefs.getString('$keyPrefix${AppConstants.ownerNameSuffix}') ?? '').trim();
    if (!mounted) return;
    setState(() {
      _ownerDisplayName = owner;
      _car = Car(
        id: _car.id,
        nickname: _car.nickname,
        brand: _car.brand,
        model: _car.model,
        generation: _car.generation,
        licensePlate: plate,
        vin: _car.vin,
        color: _car.color,
        currentMileage: _car.currentMileage,
        oilChangeInterval: _car.oilChangeInterval,
        maintenanceInterval: _car.maintenanceInterval,
        deviceId: _car.deviceId,
        phoneNumber: _car.phoneNumber,
        isTestCar: _car.isTestCar,
        cargonomicaId: _car.cargonomicaId,
        personalityName: personalityName,
        personalityType: personalityType,
        year: year,
        initialOdometer: _car.initialOdometer,
        supplyVoltageV: _car.supplyVoltageV,
        useMiles: _car.useMiles,
        createdAt: _car.createdAt,
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      TelemetryPollGate.appInForeground = false;
      _chatTelemetryInsightTimer?.cancel();
      _chatTelemetryInsightTimer = null;
      _placeGeofenceTimer?.cancel();
      _placeGeofenceTimer = null;
      _placeGeofenceWarmupTimer?.cancel();
      _placeGeofenceWarmupTimer = null;
      _motionHintTimer?.cancel();
      _movementStatusTimer?.cancel();
      _odometerCatchupTimer?.cancel();
      _odometerCatchupTimer = null;
      unawaited(() async {
        await _mergeChatFromStorage();
        await _flushPersistChat();
      }());
      if (_hubVoiceLoop && state != AppLifecycleState.inactive) {
        unawaited(ContinuousCallEar.instance.pause(flushClosed: true));
      }
    }
    if (state == AppLifecycleState.resumed) {
      TelemetryPollGate.appInForeground = true;
      _chatHeaderKey.currentState?.restoreDefaultSheet();
      Future<void>.delayed(const Duration(seconds: 4), () {
        if (!mounted) return;
        unawaited(_syncServerBaseMileage());
        unawaited(_syncDynamicMileageAndNotify());
        WidgetDataService.updateWidgetData(_car);
        unawaited(_refreshWidgetTelemetryCache());
        unawaited(_restartChatTelemetryTimer());
        final auth = Provider.of<AuthProvider>(context, listen: false);
        if (!auth.isOfflineStyleAccount) {
          _startPlaceGeofenceTimer();
        }
      });
      _startOdometerCatchupDeferred();
      unawaited(_tickSocialEngagement());
      unawaited(_tickPlaceGeofence());
      unawaited(_samplePhoneDayKm());
      unawaited(_refreshAppUpdateBadge(force: true));
      unawaited(_maybePushChatDigestsOnResume());
      unawaited(_tickGarageActivity(notify: false));
      unawaited(_consumePendingPushOpen());
      unawaited(() async {
        await _mergeChatFromStorage();
        await _flushPersistChat();
      }());
      if (_voiceGate.mayTouchMic(
        epoch: _voiceGate.generation,
        screenAlive: mounted && _hubVoiceLoop && !_isLoading && !_hubTtsActive,
      )) {
        _scheduleHubListenResume(delay: const Duration(milliseconds: 400));
      }
    }
  }

  void _startPlaceGeofenceTimer() {
    _placeGeofenceTimer?.cancel();
    _placeGeofenceWarmupTimer?.cancel();
    _placeGeofenceTimer = Timer.periodic(const Duration(seconds: 180), (_) {
      if (!TelemetryPollGate.appInForeground) return;
      unawaited(_tickPlaceGeofence());
    });
    // Не сразу при старте — чтобы не сыпались реплики вместе с дайджестами.
    _placeGeofenceWarmupTimer = Timer(const Duration(seconds: 90), () {
      _placeGeofenceWarmupTimer = null;
      if (mounted && TelemetryPollGate.appInForeground) {
        unawaited(_tickPlaceGeofence());
      }
    });
  }

  void _deliverProactiveMessage(ChatMessage msg, {required bool speak}) {
    if (!mounted) return;
    if (msg.text.contains('одним числом') &&
        msg.text.toLowerCase().contains('километ')) {
      unawaited(
        SharedPreferences.getInstance().then((prefs) {
          return FreeTierMileageEngagementService.selectTodayMode(
            prefs: prefs,
            carId: _car.id,
          );
        }),
      );
    }
    // Погода — повод быть внимательнее, но не тревога: сцену не красим.
    final weather = CarFeedService.inferTopic(msg) == FeedTopic.world;
    setState(() {
      _messages.add(msg);
      final mood = _moodFromProactiveEmotion(
        weather
            ? ChatMessageEmotion.care
            : (msg.emotion ?? ChatMessageEmotion.neutral),
      );
      _chatMoodKindOverride = mood.$1;
      _chatMoodTextOverride = mood.$2;
    });
    if (_currentIndex == 0) {
      _scrollToBottom();
      unawaited(AppIconBadgeService.clearChatUnread());
    } else {
      unawaited(AppIconBadgeService.incrementChatUnread());
    }
    _schedulePersistChat();
    unawaited(
      WidgetDataService.publishAssistantLine(
        _car.id,
        text: msg.text,
        emotion: msg.emotion,
      ),
    );
    if (ProactiveChatDelivery.isUrgent(msg.emotion)) {
      unawaited(WidgetDataService.updateWidgetData(_car));
    }
  }

  Future<void> _pushEngagementMessage(
    CarEngagementMessage msg, {
    bool speakAloud = false,
  }) async {
    if (!ProactiveChatDelivery.isUrgent(msg.emotion)) {
      final prefs = await SharedPreferences.getInstance();
      if (!CarEngagementPolicy.canSendDailyFact(prefs, _car.id)) return;
      if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
      await CarEngagementPolicy.markDailyFact(prefs, _car.id);
      await CarEngagementPolicy.markCasualGap(prefs, _car.id);
    }
    _proactiveDelivery.enqueueEngagement(msg, speak: speakAloud);
  }

  /// Вход в геозону сохранённого места (дом, работа…) — реплика в чат + TTS.
  Future<void> _tickPlaceGeofence() async {
    if (!mounted || _car.id <= 0) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final api = auth.apiService;
    if (api.token == null || api.token == 'demo_token' || api.token == 'test2_token') {
      return;
    }

    Map<String, dynamic> loc;
    try {
      loc = await TelemetrySnapshotService.fetchLocation(
        api: api,
        carId: _car.id,
      );
    } catch (_) {
      return;
    }

    final latRaw = loc['latitude'] ?? loc['lat'];
    final lonRaw = loc['longitude'] ?? loc['lon'];
    final lat = latRaw is num
        ? latRaw.toDouble()
        : double.tryParse('$latRaw');
    final lon = lonRaw is num
        ? lonRaw.toDouble()
        : double.tryParse('$lonRaw');
    if (lat == null || lon == null) return;

    final prefs = await SharedPreferences.getInstance();
    final email = auth.email ?? '';
    final msg = await CarPlaceGeofenceService.maybeBuildEnterMessage(
      car: _car,
      prefs: prefs,
      userEmail: email,
      latitude: lat,
      longitude: lon,
    );
    if (msg == null || !mounted) return;
    // Геозона — свой слот: не жжём daily-fact («факт дня»).
    _proactiveDelivery.enqueueEngagement(
      msg.tagged(
        topic: FeedTopic.care,
        feedType: FeedType.dailyCare,
        source: 'places',
        ttl: const Duration(hours: 3),
      ),
      speak: true,
    );
  }

  Future<void> _maybePushChatDigestsOnResume() async {
    if (!mounted) return;
    // Дайджесты трогаем только на вкладке чата и не на каждый resume,
    // чтобы не «дёргать» prefs/сервисы при частых сворачиваниях.
    if (_currentIndex != 0) return;
    final now = DateTime.now();
    final last = _lastResumeDigestAttemptAt;
    if (last != null && now.difference(last) < const Duration(minutes: 2)) return;
    _lastResumeDigestAttemptAt = now;
    await _pushChatDigests();
  }

  Future<bool> _isCarFemale() async {
    try {
      return CarGenderGrammar.isCarFemaleForVoice(_car);
    } catch (_) {
      return true;
    }
  }

  Future<void> _refreshBondCarFemaleFromPrefs() async {
    try {
      final prefs = await _ensurePrefs();
      final female = CarGenderGrammar.isFemaleForVoice(
        prefs.getString('car_${_car.id}_car_gender') ?? '',
      );
      if (mounted) _bondCarFemale = female;
    } catch (_) {}
  }

  /// При открытии приложения — основная часть (хаб), не карта.
  /// Иначе MapKit поднимается на холодном старте и процесс часто падает.
  Future<void> _resetColdStartToHub() async {
    if (!mounted) return;
    try {
      final prefs = await _ensurePrefs();
      await prefs.setInt(AppConstants.lastMainNavIndexKey, 0);
    } catch (_) {}
    if (!mounted) return;
    if (_currentIndex != 0 || _chatOpen) {
      setState(() {
        _currentIndex = 0;
        _chatOpen = false;
        TelemetryPollGate.mapTabActive = false;
      });
    } else {
      TelemetryPollGate.mapTabActive = false;
    }
  }

  void _startFeatureTour({int fromStep = 0}) {
    if (!mounted) return;
    setState(() {
      _featureTourStepIndex = fromStep.clamp(0, _featureTourSteps.length - 1);
      _featureTourVisible = true;
    });
    _applyFeatureTourStep();
  }

  void _applyFeatureTourStep() {
    if (!_featureTourVisible || !mounted) return;
    final step = _featureTourSteps[_featureTourStepIndex];
    final tab = step.tabIndex ?? 0;
    final needChat = step.openChat;
    final needHub = !needChat &&
        (step.target == FeatureTourTarget.hubChat ||
            step.target == FeatureTourTarget.hubCar ||
            step.target == FeatureTourTarget.hubWave ||
            step.target == FeatureTourTarget.hubComposer ||
            step.target == FeatureTourTarget.hubPlus ||
            step.target == FeatureTourTarget.hubDock ||
            step.target == FeatureTourTarget.hubMap ||
            step.target == FeatureTourTarget.hubService ||
            step.target == FeatureTourTarget.hubHistory ||
            step.target == FeatureTourTarget.hubEconomy ||
            step.target == FeatureTourTarget.none ||
            step.target == FeatureTourTarget.appBarSettings);

    void applyNav() {
      if (!mounted) return;
      setState(() {
        _currentIndex = tab;
        TelemetryPollGate.mapTabActive = tab == 1;
        if (needChat) {
          _chatOpen = true;
          _hubUsedChatInSession = true;
        } else if (needHub) {
          _chatOpen = false;
        }
      });
    }

    applyNav();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Второй кадр — после открытия чата/хаба ключи успевают привязаться.
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    });
  }

  void _nextFeatureTourStep() {
    if (_featureTourStepIndex >= _featureTourSteps.length - 1) {
      unawaited(_finishFeatureTour());
      return;
    }
    setState(() => _featureTourStepIndex++);
    _applyFeatureTourStep();
  }

  Future<void> _skipFeatureTour() async {
    final uid = Provider.of<AuthProvider>(context, listen: false).userId;
    await FeatureTourService.markCompleted(userId: uid);
    if (!mounted) return;
    setState(() => _featureTourVisible = false);
    unawaited(_afterFeatureTourEngagement());
  }

  Future<void> _finishFeatureTour() async {
    final uid = Provider.of<AuthProvider>(context, listen: false).userId;
    await FeatureTourService.markCompleted(userId: uid);
    if (!mounted) return;
    setState(() {
      _featureTourVisible = false;
      _chatOpen = false;
      _currentIndex = 0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Обучение завершено. Вернуться к нему можно в настройках.'),
        duration: Duration(seconds: 3),
      ),
    );
    unawaited(_afterFeatureTourEngagement());
  }

  /// После тура — не сразу пачка сообщений; одно через паузу.
  Future<void> _afterFeatureTourEngagement() async {
    if (!mounted) return;
    Future.delayed(const Duration(seconds: 12), () {
      if (mounted) unawaited(_restartChatTelemetryTimer());
    });
    // Следующее casual — не раньше чем через 5 минут после приветствия/тура.
    Future.delayed(CarEngagementPolicy.casualMinGap, () {
      if (mounted) unawaited(_pushChatDigests());
    });
  }

  Rect? _currentFeatureTourTargetRect() {
    if (!_featureTourVisible) return null;
    final step = _featureTourSteps[_featureTourStepIndex];
    return resolveFeatureTourTargetRect(
      context: context,
      target: step.target,
      chatInputKey: _tourKeyChatInput,
      settingsKey: _tourKeySettings,
      hubChatKey: _tourKeyHubChat,
      hubCarKey: _tourKeyHubCar,
      hubWaveKey: _tourKeyHubWave,
      hubComposerKey: _tourKeyHubComposer,
      hubPlusKey: _tourKeyHubPlus,
      hubDockKey: _tourKeyHubDock,
      hubMapKey: _tourKeyHubMap,
      hubServiceKey: _tourKeyHubService,
      hubHistoryKey: _tourKeyHubHistory,
      hubEconomyKey: _tourKeyHubEconomy,
    );
  }

  Future<void> _refreshAppUpdateBadge({bool force = false}) async {
    final show = await AppUpdateService.shouldShowBadge(force: force);
    if (!mounted) return;
    if (show != _appUpdateAvailable) {
      setState(() => _appUpdateAvailable = show);
    }
    unawaited(AppIconBadgeService.setUpdateAvailable(show));
    if (show) {
      unawaited(_maybeAnnounceAppUpdate());
    }
  }

  /// Один раз на билд: сообщение в чат + локальный push про новую версию.
  Future<void> _maybeAnnounceAppUpdate() async {
    if (!mounted || _car.id <= 0) return;
    final remote = await AppUpdateService.fetchLatest();
    if (remote == null || remote.build <= AppUpdateService.localBuild) return;

    final prefs = await _ensurePrefs();
    const key = 'app_update_announced_build';
    final announced = prefs.getInt(key) ?? 0;
    if (announced >= remote.build) return;
    await prefs.setInt(key, remote.build);

    final dn = _car.nickname.trim().isNotEmpty
        ? _car.nickname.trim()
        : _car.getDisplayName();
    final notes = remote.notes.trim();
    final notesLine = notes.isNotEmpty ? '\n$notes' : '';
    final text =
        'Вышла новая версия приложения ${remote.label}.$notesLine\n'
        'Скачать APK можно в настройках — открой раздел обновлений.\n\n— $dn';

    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage.ai(
        text,
        emotion: ChatMessageEmotion.joy,
        actionLabel: 'Открыть настройки',
        actionType: 'open_app_settings',
      ));
    });
    _scrollToBottom();
    _schedulePersistChat();

    try {
      await CarPushNotificationService.showAlert(
        carId: _car.id,
        title: dn,
        summary: 'Обновление ${remote.label}',
        body: notes.isNotEmpty
            ? notes
            : 'Новая версия ${remote.label}. Нажми — откроются настройки, там скачивание APK.',
        chatBody: '',
        topic: 'settings',
      );
    } catch (_) {}
  }

  Future<void> _restartChatTelemetryTimer() async {
    _chatTelemetryInsightTimer?.cancel();
    _chatTelemetryInsightTimer = null;
    if (!mounted || _currentIndex != 0) return;
    if (!TelemetryPollGate.appInForeground) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isFreeTier || auth.isOfflineStyleAccount) return;
    final prefs = await SharedPreferences.getInstance();
    final enhanced =
        prefs.getBool(AppConstants.enhancedTelemetryControlKey) ?? false;
    // На слабых телефонах 6с убивает батарею/UI. Хаб — редко; чат — умеренно.
    final Duration interval;
    if (_chatOpen && enhanced) {
      interval = const Duration(seconds: 30);
    } else if (_chatOpen) {
      interval = const Duration(seconds: 120);
    } else {
      interval = const Duration(seconds: 240);
    }
    _chatTelemetryInsightTimer = Timer.periodic(interval, (_) {
      unawaited(_tickChatTelemetryInsights());
    });
    Future.delayed(Duration(seconds: _chatOpen ? 5 : 12), () {
      if (mounted) unawaited(_tickChatTelemetryInsights());
    });
  }

  /// Ежедневная карточка, недельный снимок, погодные советы — сообщения в чат.
  Future<void> _pushChatDigests() async {
    if (!mounted || _dailyDigestRunning || _car.id <= 0) return;
    if (_featureTourVisible) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final api = auth.apiService;
    if (api.token == null || api.token == 'demo_token' || api.token == 'test2_token') return;
    if (await FeatureTourService.shouldShow(userId: auth.userId)) return;

    _dailyDigestRunning = true;
    try {
      final prefs = await _ensurePrefs();
      if (CarEngagementPolicy.areNotificationsOff(prefs)) return;
      if (!CarRoutineEngagementService.shouldAllowCasualProactive(prefs, _car.id)) return;

      Future<void> pushOne(
        Future<CarEngagementMessage?> Function() fn,
        CasualEngagementKind kind, {
        Future<void> Function()? onDelivered,
      }) async {
        if (!mounted) return;
        final skip = CarEngagementPolicy.skipReason(prefs, _car.id, kind);
        if (skip != null) {
          debugPrint('carsoul.digest skip=$skip kind=${kind.name} car=${_car.id}');
          return;
        }
        if (!CarEngagementPolicy.canSend(prefs, _car.id, kind)) return;
        final msg = await fn();
        if (msg == null || !mounted) return;
        if (kind == CasualEngagementKind.contentNews ||
            kind == CasualEngagementKind.contentTravel ||
            kind == CasualEngagementKind.contentWeather) {
          final sent = await _enqueueContentEngagement(msg, kind);
          if (sent) await onDelivered?.call();
          return;
        }
        await CarEngagementPolicy.markSent(prefs, _car.id, kind);
        _proactiveDelivery.enqueueEngagement(msg);
        await onDelivered?.call();
      }

      // Новости/поездки раньше digest — dedicated не зависит от casual gap.
      await pushOne(
        () => CarAutoNewsService.maybeBuildNewsMessage(car: _car, prefs: prefs),
        CasualEngagementKind.contentNews,
      );
      await pushOne(
        () => CarTravelIdeasService.maybeBuildTravelMessage(
          car: _car,
          prefs: prefs,
          resolveLocation: _resolveTravelLocation,
        ),
        CasualEngagementKind.contentTravel,
      );
      await pushOne(
        () => CarTravelIdeasService.maybeBuildFortnightTripNudge(
          car: _car,
          prefs: prefs,
        ),
        CasualEngagementKind.contentTravel,
        onDelivered: () =>
            CarTravelIdeasService.markFortnightNudgeDelivered(prefs, _car.id),
      );
      await pushOne(
        () => CarChatDigestService.maybeDailyCarMessage(car: _car, prefs: prefs),
        CasualEngagementKind.contentDigest,
        onDelivered: () => CarChatDigestService.markDailyDelivered(prefs, _car.id),
      );
      if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
      await pushOne(
        () => CarMilestoneEngagementService.maybeBuildNextMilestone(
          car: _car,
          prefs: prefs,
        ),
        CasualEngagementKind.contentDigest,
      );
      if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
      await pushOne(
        () => CarChatDigestService.maybeWeeklySnapshotMessage(car: _car, prefs: prefs),
        CasualEngagementKind.contentDigest,
      );
      if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
      await pushOne(
        () => CarWeatherEngagementService.maybeBuildWeatherUtilityHint(car: _car, prefs: prefs),
        CasualEngagementKind.contentWeather,
      );
      if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
      await pushOne(
        () => CarCapabilityHintService.maybeBuildWeeklyHint(car: _car, prefs: prefs),
        CasualEngagementKind.contentHint,
      );
      if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
      await pushOne(
        () => FeatureDiscoveryService.maybeBuildNext(car: _car, prefs: prefs),
        CasualEngagementKind.contentHint,
      );
      if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
      await pushOne(
        () => FeatureDiscoveryService.maybeBuildAskCapabilitiesNudge(
          car: _car,
          prefs: prefs,
        ),
        CasualEngagementKind.contentHint,
      );
      if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
      await pushOne(
        () => CarDocumentsHintService.maybeBuildHint(car: _car, prefs: prefs),
        CasualEngagementKind.contentHint,
      );
    } catch (_) {
    } finally {
      _dailyDigestRunning = false;
    }
  }

  Future<void> _maybePushFreeTierMileagePrompt() async {
    if (!mounted || _car.id <= 0) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isFreeTier) return;
    try {
      final prefs = await _ensurePrefs();
      if (CarEngagementPolicy.areNotificationsOff(prefs)) return;
      final msg = await FreeTierMileageEngagementService.maybeBuildPrompt(
        car: _car,
        prefs: prefs,
      );
      if (msg == null || !mounted) return;
      _proactiveDelivery.enqueueEngagement(msg);
    } catch (_) {}
  }

  Future<void> _maybeShowFirstWowMoment({
    required String kind,
    String? actionLabel,
    String? actionType,
  }) async {
    if (!mounted || _car.id <= 0) return;
    try {
      final prefs = await _ensurePrefs();
      final key = 'car_${_car.id}_wow_first_$kind';
      if (prefs.getBool(key) == true) return;
      await prefs.setBool(key, true);
      final isFemale = await _isCarFemale();
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Супер. Я это ${isFemale ? 'запомнила' : 'запомнил'} — дальше будет проще следить за машиной и тратами.',
          emotion: ChatMessageEmotion.joy,
          actionLabel: actionLabel,
          actionType: actionType,
        ));
        _chatMoodKindOverride = CarMoodKind.joyful;
        _chatMoodTextOverride = 'Довольное';
      });
      _scrollToBottom();
      _schedulePersistChat();
    } catch (_) {}
  }

  void _schedulePersistChat() {
    _chatPersistDebounce?.cancel();
    _chatPersistDebounce = Timer(const Duration(milliseconds: 400), () {
      unawaited(_flushPersistChat());
    });
  }

  Future<void> _flushPersistChat({List<ChatMessage>? snapshot}) async {
    if (_car.id <= 0) return;
    try {
      final prefs = await _ensurePrefs();
      final key = ChatPersistenceService.storageKeyForCar(_car.id);
      final list = snapshot ?? _messages;
      await ChatPersistenceService.save(prefs, key, list);
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (!auth.isOfflineStyleAccount) {
        CarCloudSyncService.schedulePush(auth.apiService, _car.id);
      }
    } catch (_) {}
  }

  Future<void> _restoreChatIfEmpty() async {
    if (_messages.length > 2) return;
    await _restoreChatFromStorage();
  }

  /// Подтянуть в UI алерты, которые фон/FCM записали в prefs, пока чат был открыт.
  Future<void> _mergeChatFromStorage() async {
    if (_car.id <= 0 || !mounted) return;
    try {
      final prefs = await _ensurePrefs();
      final email = prefs.getString(AppConstants.userEmailKey);
      final stored =
          await ChatPersistenceService.loadForCar(prefs, _car.id, userEmail: email);
      if (stored == null || stored.isEmpty || !mounted) return;
      if (_messages.isEmpty) {
        setState(() {
          _messages.addAll(
            ServiceDueNotices.collapseOverdueReminders(stored),
          );
        });
        _scrollToBottom();
        return;
      }
      final knownIds = _messages.map((m) => m.id).toSet();
      final knownFp = _messages
          .map((m) => '${m.timestamp.toIso8601String()}|${m.text}')
          .toSet();
      final missing = <ChatMessage>[];
      for (final m in stored) {
        if (knownIds.contains(m.id)) continue;
        final fp = '${m.timestamp.toIso8601String()}|${m.text}';
        if (knownFp.contains(fp)) continue;
        missing.add(m);
      }
      if (missing.isEmpty || !mounted) return;
      missing.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      final merged = ServiceDueNotices.collapseOverdueReminders([
        ..._messages,
        ...missing,
      ]);
      setState(() {
        _messages
          ..clear()
          ..addAll(merged);
      });
      _scrollToBottom();
    } catch (_) {}
  }

  Future<void> _clearChatHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Очистить чат?'),
        content: const Text(
          'Вся переписка с ассистентом для этой машины будет удалена. '
          'Память машины, поездки, расходы и история обслуживания останутся.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Очистить')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(AppConstants.userEmailKey);
    await ChatPersistenceService.clearForCar(prefs, _car.id, userEmail: email);
    if (!mounted) return;
    setState(() {
      _messages.clear();
      _chatMoodKindOverride = null;
      _chatMoodTextOverride = null;
    });
    await _addWelcomeMessage();
    _scrollToBottom();
    _schedulePersistChat();
  }

  Future<bool> _restoreChatFromStorage() async {
    if (_car.id <= 0) return false;
    try {
      final prefs = await _ensurePrefs();
      final email = prefs.getString(AppConstants.userEmailKey);
      final list = await ChatPersistenceService.loadForCar(prefs, _car.id, userEmail: email);
      if (list == null || list.isEmpty) return false;
      if (!mounted) return false;
      final cleaned = ServiceDueNotices.collapseOverdueReminders(list);
      setState(() {
        _messages
          ..clear()
          ..addAll(cleaned);
      });
      if (cleaned.length != list.length) {
        _schedulePersistChat();
      }
      _scheduleScrollChatToEnd();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _startOdometerCatchupDeferred() {
    _odometerCatchupTimer?.cancel();
    unawaited(_runOdometerCatchupSync());
    _odometerCatchupTimer = Timer.periodic(
      OdometerRefreshCoordinator.uiTickInterval,
      (_) {
        if (!TelemetryPollGate.appInForeground) return;
        unawaited(_runOdometerCatchupSync());
      },
    );
  }

  void _startOdometerCatchup() {
    _odometerCatchupTimer?.cancel();
    unawaited(_runOdometerCatchupSync(force: true));
    _odometerCatchupTimer = Timer.periodic(
      OdometerRefreshCoordinator.uiTickInterval,
      (_) {
        if (!TelemetryPollGate.appInForeground) return;
        unawaited(_runOdometerCatchupSync());
      },
    );
  }

  Future<void> _runOdometerCatchupSync({bool force = false}) async {
    if (!mounted || _odometerCatchupRunning || _car.id <= 0) return;
    _odometerCatchupRunning = true;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final effective = await OdometerRefreshCoordinator.syncWithServerIfDue(
        auth: auth,
        carId: _car.id,
        fallbackMileage: _car.currentMileage,
        force: force,
      );
      if (!mounted || effective == null) return;
      if (effective != _car.currentMileage) {
        setState(() {
          _car = _copyCarWithMileage(_car, effective);
          // Не трогаем _dataVersion — иначе Service/History/Economy
          // пересоздаются каждые ~30с и тормозят слабые телефоны.
        });
      }
      await _maybeAddWearEngagementMessages(effective);
      await _maybeAddProactiveServiceNotice(effective);
    } catch (_) {
      // Фоновая задача: ошибки сети/авторизации не показываем как шум.
    } finally {
      _odometerCatchupRunning = false;
    }
  }

  Car _copyCarWithMileage(Car source, int mileage) {
    return Car(
      id: source.id,
      nickname: source.nickname,
      brand: source.brand,
      model: source.model,
      generation: source.generation,
      licensePlate: source.licensePlate,
      vin: source.vin,
      color: source.color,
      currentMileage: mileage,
      oilChangeInterval: source.oilChangeInterval,
      maintenanceInterval: source.maintenanceInterval,
      deviceId: source.deviceId,
      phoneNumber: source.phoneNumber,
      isTestCar: source.isTestCar,
      cargonomicaId: source.cargonomicaId,
        personalityName: source.personalityName,
        personalityType: source.personalityType,
        year: source.year,
        initialOdometer: source.initialOdometer,
        supplyVoltageV: source.supplyVoltageV,
        useMiles: source.useMiles,
        createdAt: source.createdAt,
    );
  }

  Future<void> _syncDynamicMileageAndNotify() async {
    final effectiveMileage = await VirtualOdometerService.getEffectiveMileage(
      carId: _car.id,
      fallbackBaseMileage: _car.currentMileage,
    );
    if (!mounted) return;
    if (effectiveMileage != _car.currentMileage) {
      setState(() {
        _car = _copyCarWithMileage(_car, effectiveMileage);
      });
    }
    await _maybeAddWearEngagementMessages(effectiveMileage);
    await _maybeAddProactiveServiceNotice(effectiveMileage);
  }

  Future<void> _maybeAddProactiveServiceNotice(int effectiveMileage) async {
    final prefs = await SharedPreferences.getInstance();
    final notices = ServiceDueNotices.collect(
      car: _car,
      prefs: prefs,
      mileage: effectiveMileage,
    );
    final line = ServiceDueNotices.stripLine(notices);
    await ServiceDueNotices.saveLine(prefs, _car.id, line);
    if (mounted) setState(() => _serviceAlertLine = line);
    if (notices.isEmpty) return;
    if (!CarEngagementPolicy.allowServiceWarnings(prefs)) return;
    if (CarRoutineEngagementService.inNightQuietHours(prefs, _car.id)) return;

    ServiceDueNotice? pick;
    for (final notice in notices) {
      // Не дублируем масло/ТО, если уже ушла wear-реплика по тому же узлу.
      final wear80 =
          prefs.getBool('car_${_car.id}_wear80_done_${notice.componentId}');
      final wear90 =
          prefs.getInt('car_${_car.id}_wear90_last_${notice.componentId}');
      if (wear80 == true || (wear90 != null && wear90 > 0)) {
        await ServiceDueNotices.markNotifiedOverdue(
          prefs,
          carId: _car.id,
          componentId: notice.componentId,
          overdueKm: notice.overdueKm,
        );
        continue;
      }
      if (!ServiceDueNotices.shouldNotifyOverdue(
        prefs,
        carId: _car.id,
        componentId: notice.componentId,
        overdueKm: notice.overdueKm,
      )) {
        // Миграция со старого daily-gate: закрепить текущий перепробег.
        final hasKm = prefs.getInt(
              ServiceDueNotices.notifiedOverdueKmKey(
                _car.id,
                notice.componentId,
              ),
            ) ==
            null;
        if (hasKm) {
          await ServiceDueNotices.markNotifiedOverdue(
            prefs,
            carId: _car.id,
            componentId: notice.componentId,
            overdueKm: notice.overdueKm,
          );
        }
        continue;
      }
      pick = notice;
      break;
    }
    if (pick == null || !mounted) return;

    final eventKey = ServiceDueNotices.eventKeyFor(pick.componentId);
    // Одно событие — один пост: убираем старые «перепробег N км» по этому узлу.
    if (_messages.any((m) => m.eventKey == eventKey) ||
        _messages.any(
          (m) => ServiceDueNotices.overdueComponentId(m) == pick!.componentId,
        )) {
      setState(() {
        _messages.removeWhere(
          (m) =>
              m.eventKey == eventKey ||
              ServiceDueNotices.overdueComponentId(m) == pick!.componentId,
        );
      });
    }

    final extra = notices.length > 1 ? ' Ещё ${notices.length - 1}.' : '';
    final body = '${pick.spoken}$extra';

    _proactiveDelivery.enqueueMessage(
      ChatMessage.ai(
        body,
        emotion: ChatMessageEmotion.warning,
        actionLabel: 'Открыть сервис',
        actionType: 'open_service',
        topic: FeedTopic.needs,
        feedType: FeedType.reminder,
        source: 'service',
        eventKey: eventKey,
        deepLink: 'service',
      ),
    );
    await ServiceDueNotices.markNotifiedOverdue(
      prefs,
      carId: _car.id,
      componentId: pick.componentId,
      overdueKm: pick.overdueKm,
    );
    await CarEngagementPolicy.markCasualGap(prefs, _car.id);
    final carLabel = _car.nickname.trim().isNotEmpty
        ? _car.nickname.trim()
        : _car.getDisplayName();
    final svcMirrorChat =
        !TelemetryPollGate.appInForeground || _currentIndex != 0;
    await CarPushNotificationService.showAlert(
      carId: _car.id,
      title: carLabel,
      body: body,
      summary: 'Пора менять ${pick.title}',
      subText: carLabel,
      topic: 'service',
      chatBody: svcMirrorChat ? body : '',
    );
  }

  Future<void> _initTts() async {
    _carSpeech.onAudibleChunk = _armVoicePlaybackWatchdog;
    await _carSpeech.init(
      onStart: () {
        _hubTtsActive = true;
        CarVoiceWave.instance.speaking();
      },
      onComplete: () {
        _voiceWatch.cancel();
        _voiceGate.endPlayback();
        _hubTtsActive = false;
        _hubTurnScheduledSpeech = false;
        _sttHardMute = false;
        _lastSpokenEndedAt = DateTime.now();
        _sttMutedUntil = DateTime.now().add(const Duration(milliseconds: 900));
        if (_hubVoiceLoop && mounted) {
          CarVoiceWave.instance.listening(force: true);
          _scheduleHubListenResume(delay: const Duration(milliseconds: 900));
        } else {
          CarVoiceWave.instance.idle();
        }
      },
      onCancel: () {
        _releaseVoiceAfterPlayback(resume: true);
      },
      onError: (_) {
        CarVoiceWave.instance.error();
        _releaseVoiceAfterPlayback(resume: true);
      },
      onWord: (text, start, end, word) {
        CarVoiceWave.instance.onSpokenWord(word);
      },
    );
  }

  bool _isTransientSttError(String msg) {
    final m = msg.toLowerCase();
    return m.contains('busy') ||
        m.contains('error_speech_timeout') ||
        m.contains('speech_timeout') ||
        m.contains('no_match') ||
        m.contains('error_no_match') ||
        m.contains('error_client');
  }

  bool _sttMutedNow() {
    if (_sttHardMute || _hubTtsActive || _hubTurnScheduledSpeech) return true;
    final until = _sttMutedUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  String _normHeard(String raw) {
    return raw
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'[^a-zа-я0-9 ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _wordClose(String a, String b) {
    if (a == b) return true;
    if (a.length < 4 || b.length < 4) return false;
    final n = a.length < b.length ? a.length : b.length;
    final cut = n >= 5 ? 5 : 4;
    return a.substring(0, cut) == b.substring(0, cut);
  }

  bool _overlapsSaid(String heard, String said) {
    if (heard.length < 6 || said.isEmpty) return false;
    if (said.contains(heard) || heard.contains(said)) return true;
    final words = heard.split(' ').where((w) => w.length > 2).toList();
    if (words.isEmpty) return false;
    final saidWords = said.split(' ').where((w) => w.length > 2).toList();
    var hit = 0;
    for (final w in words) {
      if (saidWords.any((s) => _wordClose(w, s))) hit++;
    }
    if (words.length == 1) return hit == 1 && words.first.length >= 8;
    return hit / words.length >= 0.6;
  }

  /// Общий кусок хвоста фразы машины: «всё в порядке» → «строить о порядке».
  bool _sharesSpokenTail(String heard, String said) {
    if (said.length < 8 || heard.length < 6) return false;
    final tail = said.length <= 24 ? said : said.substring(said.length - 24);
    for (var i = 0; i + 6 <= tail.length; i++) {
      if (heard.contains(tail.substring(i, i + 6))) return true;
    }
    final heardWords = heard.split(' ').where((w) => w.length >= 5).toList();
    final saidWords = said.split(' ').where((w) => w.length >= 5).toList();
    if (heardWords.isEmpty || saidWords.isEmpty) return false;
    final lastHeard = heardWords.last;
    final lastSaid = saidWords.last;
    return _wordClose(lastHeard, lastSaid);
  }

  /// Хвост только что сказанной фразы, который микрофон принял за голос владельца.
  bool _isSpeakerEcho(String text) {
    final heard = _normHeard(text);
    final said = _normHeard(_lastSpokenPlain);
    if (_overlapsSaid(heard, said)) return true;
    final chunks = said.split(RegExp(r'[.!?]+'));
    String last = '';
    for (var i = chunks.length - 1; i >= 0; i--) {
      final tail = chunks[i].trim();
      if (tail.length < 6) continue;
      last = tail;
      if (_overlapsSaid(heard, tail)) return true;
      break;
    }
    final ended = _lastSpokenEndedAt;
    final fresh = ended != null &&
        DateTime.now().difference(ended) < const Duration(seconds: 8);
    if (!fresh) return false;
    if (_sharesSpokenTail(heard, said)) return true;
    return last.length >= 6 && _sharesSpokenTail(heard, last);
  }

  /// Один перезапуск сессии. Статус notListening и ошибка приходят вместе с done,
  /// поэтому слушаем только done и схлопываем повторы в один таймер.
  void _armHubRelisten() {
    if (_voiceGate.ignoreSystemStatus()) return;
    final epoch = _voiceGate.generation;
    if (!_voiceGate.mayTouchMic(
      epoch: epoch,
      screenAlive: mounted && _hubVoiceLoop,
    )) {
      VoiceTrace.event(
        'mic_resume_rejected',
        reason: _voiceGate.denyReason(
          epoch: epoch,
          screenAlive: mounted && _hubVoiceLoop,
        ),
      );
      return;
    }
    if (VoiceListenPolicy.relistenBlocked(
      loading: _isLoading,
      handoff: _hubSttHandoff,
      mutedNow: _sttMutedNow(),
      gotWords: _hubVoiceGotWords,
      systemListening: _speech.isListening,
      partialPending: _hubPartial.trim().length >= 2 || _hubPhraseClosing,
    )) {
      return;
    }
    final started = _hubListenStartedAt;
    final young = started != null &&
        DateTime.now().difference(started) < const Duration(milliseconds: 700);
    _hubRelistenTimer?.cancel();
    final op = ++_hubVoiceContinueToken;
    VoiceTrace.event('mic_resume_scheduled', reason: 'stt_restart');
    _hubRelistenTimer = Timer(
      young ? const Duration(milliseconds: 900) : const Duration(milliseconds: 280),
      () {
        if (op != _hubVoiceContinueToken || epoch != _voiceGate.generation) {
          VoiceTrace.event('mic_resume_cancelled', reason: 'stale');
          return;
        }
        unawaited(_resumeHubListening(epoch: epoch));
      },
    );
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (_waveHoldActive) return;

    if (_voiceGate.ignoreSystemStatus()) return;
    if (_hubVoiceLoop) {
      if (status == 'listening') {
        if (!_sttMutedNow() && !_hubTtsActive) {
          CarVoiceWave.instance.listening(force: true);
        }
        return;
      }
      // Плагин шлёт notListening и сразу следом done на одно и то же
      // закрытие сессии. Перезапуск на notListening открывает микрофон
      // второй раз и значок в шторке мигает.
      if (status != 'done') return;
      if (!_voiceGate.active) {
        VoiceTrace.event('mic_resume_rejected', reason: 'stopped');
        return;
      }
      _armHubRelisten();
      return;
    }

    final done = status == 'done' || status == 'notListening';
    if (!done) return;
    if (_composerDictation) {
      _composerDictation = false;
    }

    setState(() => _isListening = false);
    CarVoiceWave.instance.idle();
  }

  void _onSpeechError(SpeechRecognitionError error) {
    if (!mounted) return;
    if (_waveHoldActive) return;
    final msg = error.errorMsg;
    VoiceTrace.event('stt_error', reason: _isTransientSttError(msg) ? 'transient' : 'stt');
    if (_hubVoiceLoop) {
      if (_voiceGate.ignoreSystemStatus()) return;
      if (_isTransientSttError(msg) && _voiceGate.active) _armHubRelisten();
      return;
    }
    setState(() => _isListening = false);
    CarVoiceWave.instance.error();
    if (!_isTransientSttError(msg)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка распознавания: $msg')),
      );
    }
  }

  Future<bool> _ensureSpeechEngine() async {
    if (_speechEngineReady) return true;
    final available = await _speech.initialize(
      onStatus: _onSpeechStatus,
      onError: _onSpeechError,
    );
    _speechEngineReady = available;
    return available;
  }

  Future<void> _onHubSpeechFinal(String text) async {
    if (!_hubVoiceLoop || text.isEmpty || _hubVoiceGotWords || _isLoading) return;
    if (_sttMutedNow() || _isSpeakerEcho(text)) {
      return;
    }
    VoiceTurnClock.commitStt();
    _hubVoiceGotWords = true;
    _hubPhraseClosing = false;
    _hubSttHandoff = true;
    if (ContinuousCallEar.instance.isRunning) {
      await ContinuousCallEar.instance.pause();
    } else {
      try {
        if (_speech.isListening) await _speech.stop();
      } catch (_) {}
    }
    if (!mounted || !_hubVoiceLoop) return;
    CarVoiceWave.instance.thinking();
    _sendTextFromHub(text);
  }

  SpeechListenOptions get _hubListenOptions => SpeechListenOptions(
        partialResults: true,
        cancelOnError: false,
        listenMode: ListenMode.dictation,
      );

  bool _micTicket(int epoch) {
    return _voiceGate.mayTouchMic(
      epoch: epoch,
      screenAlive: mounted && _hubVoiceLoop,
    );
  }

  void _rejectMic(int epoch, String fallback) {
    VoiceTrace.event(
      'mic_resume_rejected',
      reason: _voiceGate.denyReason(
        epoch: epoch,
        screenAlive: mounted && _hubVoiceLoop,
      ) == 'ok'
          ? fallback
          : _voiceGate.denyReason(
              epoch: epoch,
              screenAlive: mounted && _hubVoiceLoop,
            ),
    );
  }

  Future<void> _resumeHubListening({
    Duration delay = Duration.zero,
    int? epoch,
  }) async {
    final ticket = epoch ?? _voiceGate.generation;
    if (!_micTicket(ticket)) {
      _rejectMic(ticket, 'blocked');
      return;
    }
    if (VoiceListenPolicy.earBlocked(
      loading: _isLoading,
      handoff: _hubSttHandoff,
      mutedNow: _sttMutedNow(),
    )) {
      VoiceTrace.event('mic_resume_rejected', reason: 'muted');
      return;
    }
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
      if (!_micTicket(ticket)) {
        _rejectMic(ticket, 'stale');
        return;
      }
      if (VoiceListenPolicy.earBlocked(
        loading: _isLoading,
        handoff: _hubSttHandoff,
        mutedNow: _sttMutedNow(),
      )) {
        VoiceTrace.event('mic_resume_rejected', reason: 'muted');
        return;
      }
    }
    _hubVoiceGotWords = false;
    _hubSttHandoff = false;
    VoiceTurnClock.noteMicResume();
    if (VoiceListenPolicy.preferOpenEar(
      earRunning: ContinuousCallEar.instance.isRunning,
    ) ||
        _voiceGate.recognizer == VoiceRecognizer.vosk) {
      if (!_isListening && mounted) {
        setState(() => _isListening = true);
      }
      CarVoiceWave.instance.listening(force: true);
      VoiceTrace.event('mic_start_requested', reason: 'resume_vosk');
      await ContinuousCallEar.instance.resume();
      if (!_micTicket(ticket)) {
        if (ticket == _voiceGate.generation) {
          await ContinuousCallEar.instance.pause();
        }
        _rejectMic(ticket, 'stale_after_resume');
        return;
      }
      VoiceTrace.event('mic_started', reason: 'vosk', result: 'ok');
      return;
    }
    if (!VoiceListenPolicy.allowSystemListen(
      systemListening: _speech.isListening,
    )) {
      VoiceTrace.event('mic_resume_rejected', reason: 'already');
      return;
    }
    final claim = _voiceGate.claim(
      epoch: ticket,
      screenAlive: mounted && _hubVoiceLoop,
      want: VoiceRecognizer.system,
    );
    if (!claim.granted) {
      VoiceTrace.event('mic_resume_rejected', reason: claim.reason);
      return;
    }

    final available = await _ensureSpeechEngine();
    if (!available || !_micTicket(ticket)) {
      if (_voiceGate.recognizer == VoiceRecognizer.system) {
        _voiceGate.recognizer = VoiceRecognizer.none;
      }
      _rejectMic(ticket, 'engine');
      return;
    }

    _hubListenStartedAt = DateTime.now();
    if (!_isListening && mounted) {
      setState(() => _isListening = true);
    }
    CarVoiceWave.instance.listening(force: true);
    if (!_micTicket(ticket)) {
      if (_voiceGate.recognizer == VoiceRecognizer.system) {
        _voiceGate.recognizer = VoiceRecognizer.none;
      }
      _rejectMic(ticket, 'stale');
      return;
    }
    VoiceTrace.event('mic_start_requested', reason: 'system');
    _micOwner = ticket;
    await _speech.listen(
      onSoundLevelChange: CarVoiceWave.instance.listeningLevel,
      onResult: (result) {
        if (!mounted || !_hubVoiceLoop || _sttMutedNow()) return;
        final text = result.recognizedWords.trim();
        if (text.length < 2 || _isSpeakerEcho(text)) return;
        if (result.finalResult) {
          _hubPartial = text;
          VoiceTurnClock.touchSpeechEnd();
          _hubUtteranceTimer?.cancel();
          _hubUtteranceTimer = Timer(
            VoiceEndpoint.delayFor(text, segmentClosed: true),
            () {
              final phrase = _hubPartial.trim();
              _hubPhraseClosing = true;
              _hubPartial = '';
              if (phrase.length < 2) {
                _hubPhraseClosing = false;
                return;
              }
              unawaited(_onHubSpeechFinal(phrase));
            },
          );
          return;
        }
        if (text == _hubPartial && (_hubUtteranceTimer?.isActive ?? false)) return;
        _hubPartial = text;
        VoiceTurnClock.touchSpeechEnd();
        _hubUtteranceTimer?.cancel();
        _hubUtteranceTimer = Timer(VoiceEndpoint.delayFor(text), () {
          final phrase = _hubPartial.trim();
          _hubPhraseClosing = true;
          _hubPartial = '';
          if (phrase.length < 2) {
            _hubPhraseClosing = false;
            return;
          }
          unawaited(_onHubSpeechFinal(phrase));
        });
      },
      localeId: 'ru_RU',
      listenFor: const Duration(minutes: 10),
      pauseFor: const Duration(seconds: 60),
      listenOptions: _hubListenOptions,
    );
    if (!_micTicket(ticket)) {
      if (_micOwner == ticket) {
        VoiceTrace.event('mic_stop_requested', reason: 'stale_after_listen');
        await _cancelAllSpeechListening(reason: 'stale');
      } else {
        VoiceTrace.event('mic_resume_rejected', reason: 'stale');
      }
      return;
    }
    VoiceTrace.event('mic_started', reason: 'system', result: 'ok');
  }

  Future<void> _startVoiceInput() async {
    final epoch = _voiceGate.generation;
    if (!_micTicket(epoch)) {
      _rejectMic(epoch, 'stopped');
      return;
    }
    if (VoiceListenPolicy.startBlocked(
      ttsActive: _hubTtsActive,
      turnScheduled: _hubTurnScheduledSpeech,
      handoff: _hubSttHandoff,
      systemListening: _speech.isListening,
    )) {
      return;
    }
    if (Platform.isAndroid) {
      final claim = _voiceGate.claim(
        epoch: epoch,
        screenAlive: mounted && _hubVoiceLoop,
        want: VoiceRecognizer.vosk,
      );
      if (!claim.granted && claim.reason != 'already') {
        VoiceTrace.event('mic_resume_rejected', reason: claim.reason);
        return;
      }
    }
    final status = await Permission.microphone.request();
    if (!_micTicket(epoch)) {
      _rejectMic(epoch, 'stopped');
      return;
    }
    if (!status.isGranted && !status.isLimited) {
      if (_voiceGate.generation == epoch &&
          _voiceGate.recognizer == VoiceRecognizer.vosk) {
        _voiceGate.recognizer = VoiceRecognizer.none;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Для голосового ввода нужен доступ к микрофону. Включите в настройках.'),
            action: SnackBarAction(label: 'Настройки', onPressed: openAppSettings),
          ),
        );
      }
      return;
    }
    if (await _startContinuousEar()) return;
    if (!_micTicket(epoch)) {
      _rejectMic(epoch, 'stopped');
      return;
    }
    final available = await _ensureSpeechEngine();
    if (!available || !mounted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Голосовой ввод недоступен. Проверьте микрофон и разрешения.')),
        );
      }
      return;
    }
    await _resumeHubListening(epoch: epoch);
  }

  /// Одна запись на весь звонок. Пока она жива, системный распознаватель не включается.
  Future<bool> _startContinuousEar() async {
    final epoch = _voiceGate.generation;
    if (!Platform.isAndroid || !_micTicket(epoch)) return false;
    final claim = _voiceGate.claim(
      epoch: epoch,
      screenAlive: mounted && _hubVoiceLoop,
      want: VoiceRecognizer.vosk,
    );
    if (!claim.granted && claim.reason != 'already') {
      VoiceTrace.event('mic_resume_rejected', reason: claim.reason);
      return false;
    }
    VoiceTrace.event('mic_start_requested', reason: 'vosk');
    CarVoiceWave.instance.thinking();
    final ready = await ContinuousCallEar.instance.hasModel();
    if (!ready && mounted && _hubVoiceLoop) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Первый раз скачиваю слух на телефон. Потом микрофон останется включённым на весь разговор.',
          ),
          duration: Duration(seconds: 4),
        ),
      );
    }
    final error = await ContinuousCallEar.instance.start(
      onUtterance: (text) {
        if (!mounted) return;
        unawaited(_onHubSpeechFinal(text));
      },
    );
    if (!_micTicket(epoch)) {
      if (_voiceGate.generation != epoch) {
        VoiceTrace.event('mic_resume_rejected', reason: 'stale');
        return true;
      }
      VoiceTrace.event('mic_stop_requested', reason: 'stopped');
      await ContinuousCallEar.instance.stop();
      _voiceGate.recognizer = VoiceRecognizer.none;
      return true;
    }
    if (error != null) {
      if (_voiceGate.generation == epoch &&
          _voiceGate.recognizer == VoiceRecognizer.vosk) {
        _voiceGate.recognizer = VoiceRecognizer.none;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error)),
        );
      }
      return false;
    }
    // Микрофон уже пишет. Короткий щелчок — только когда запись реально идёт,
    // иначе первое слово уходит в пустоту, пока открывается слух.
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (!_micTicket(epoch)) return true;
    VoiceTrace.event('mic_started', reason: 'vosk', result: 'ok');
    HapticFeedback.lightImpact();
    if (!_isListening) {
      setState(() => _isListening = true);
    }
    CarVoiceWave.instance.listening(force: true);
    return true;
  }

  Future<void> _cancelAllSpeechListening({String reason = 'cancel'}) async {
    VoiceTrace.event('stt_cancelled', reason: reason);
    _hubUtteranceTimer?.cancel();
    _hubPartial = '';
    _hubPhraseClosing = false;
    _hubVoiceGotWords = false;
    _hubSttHandoff = false;
    try {
      if (_speech.isListening) {
        await _speech.cancel();
      } else {
        await _speech.stop();
      }
    } catch (_) {}
    if (mounted) setState(() => _isListening = false);
  }

  Future<void> _stopVoiceInput({bool preserveWavePhase = false}) async {
    await _cancelAllSpeechListening();
    if (!preserveWavePhase) {
      CarVoiceWave.instance.idle();
    }
  }

  @override
  void dispose() {
    _clearEdgeSwipePointerRoute();
    _mapSwipeSettle?.dispose();
    CarPushNotificationService.onNavigateTab = null;
    SosClient.onFriendSosReceived = null;
    OsagoCalculationJobService.instance.removeListener(_onOsagoJobChanged);
    NowPlayingMediaService.instance.removeListener(_onHubNowPlayingChanged);
    MusicPlayerUi.instance.removeListener(_onHubMusicUiChanged);
    WidgetsBinding.instance.removeObserver(this);
    _chatPersistDebounce?.cancel();
    unawaited(_flushPersistChat(snapshot: List<ChatMessage>.from(_messages)));
    _placeholderTimer?.cancel();
    _placeholderIndex.dispose();
    _driveSheet.dispose();
    _chatTelemetryInsightTimer?.cancel();
    _movementStatusTimer?.cancel();
    _appUpdateBadgeTimer?.cancel();
    _placeGeofenceTimer?.cancel();
    _placeGeofenceWarmupTimer?.cancel();
    _worldDispose();
    _proactiveDelivery.clear();
    _personalityPingTimer?.cancel();
    _newsTravelTimer?.cancel();
    _garageActivityTimer?.cancel();
    _sosPollTimer?.cancel();
    _odometerCatchupTimer?.cancel();
    _motionHintTimer?.cancel();
    _hubUtteranceTimer?.cancel();
    _voiceWatch.cancel();
    _hubRelistenTimer?.cancel();
    if (_hubVoiceLoop) {
      _voiceGate.stop();
      _hubVoiceLoop = false;
      _hubVoiceContinueToken = _voiceGate.generation;
      VoiceTrace.session = _voiceGate.generation;
      VoiceTrace.event('voice_session_stopped', reason: 'dispose');
      unawaited(_speech.stop());
      unawaited(_carSpeech.stop());
      unawaited(ContinuousCallEar.instance.stop());
    }
    unawaited(_carSpeech.dispose());
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _stopTts() async {
    _hubTtsActive = false;
    _hubTurnScheduledSpeech = false;
    await _carSpeech.stop();
    CarVoiceWave.instance.idle();
  }

  Future<void> _appendChatOnboardingResumeIfNeeded() async {
    if (_suppressOnboardingResume || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!await ChatOnboardingService.isActive(
      car: _car,
      auth: auth,
      prefs: prefs,
    )) {
      return;
    }
    if (!ChatOnboardingService.resumePending(prefs, _car.id)) return;
    final nudge = ChatOnboardingService.resumeNudge(_car, prefs);
    if (nudge.trim().isEmpty) {
      await ChatOnboardingService.clearResumePending(prefs, _car.id);
      return;
    }
    await ChatOnboardingService.clearResumePending(prefs, _car.id);
    if (!mounted) return;
  setState(() {
      _messages.add(ChatMessage.ai(
        nudge,
        emotion: ChatMessageEmotion.care,
      ));
    });
    _scrollToBottom();
    _schedulePersistChat();
    _suppressOnboardingResume = true;
    await _speakResponse(nudge);
    _suppressOnboardingResume = false;
  }

  String _speechMoodKey() {
    final live = _liveVoltageHubAlert();
    if (live != null && live.active) {
      return live.critical ? 'alert' : 'tired';
    }
    final key = (_bondMoodKey ?? '').trim();
    return key.isEmpty ? 'calm' : key;
  }

  Future<void> _speakResponse(String text, {bool navigation = false}) async {
    final sentAt = _lastUserSendAt;
    final answersUser = sentAt != null &&
        DateTime.now().difference(sentAt) < const Duration(seconds: 90);
    if ((!_hubVoiceLoop && !(_voiceResponseEnabled && answersUser)) ||
        text.isEmpty) {
      CarVoiceWave.instance.idleIfThinking();
      _continueHubVoiceAfterReply();
      await _appendChatOnboardingResumeIfNeeded();
      return;
    }
    final clean = CarSpeechService.cleanForSpeech(text);
    if (clean.isEmpty) {
      CarVoiceWave.instance.idleIfThinking();
      _continueHubVoiceAfterReply();
      return;
    }
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    _lastSpokenPlain = '$text $clean';
    _sttHardMute = true;
    _voiceGate.beginPlayback();
    _armVoicePlaybackWatchdog();
    _hubTurnScheduledSpeech = true;
    _hubTtsActive = true;
    _hubCurrentTurnUsesTts = true;
    _sttMutedUntil = DateTime.now().add(const Duration(seconds: 30));
    if (ContinuousCallEar.instance.isRunning) {
      await ContinuousCallEar.instance.pause();
    } else if (_isListening || _speech.isListening) {
      await _cancelAllSpeechListening();
    }
    await _refreshBondCarFemaleFromPrefs();
    final female = _bondCarFemale;
    try {
      final spoke = await _carSpeech.speak(
        clean,
        api: api,
        female: female,
        carId: _car.id,
        moodKey: _speechMoodKey(),
        navigation: navigation,
      );
      if (!spoke &&
          !CarSpeechService.suppressNonPreview &&
          _hubVoiceLoop &&
          mounted &&
          _voiceGate.active) {
        _releaseVoiceAfterPlayback(resume: true);
      }
    } catch (_) {
      _hubTurnScheduledSpeech = false;
      _hubTtsActive = false;
      _sttHardMute = false;
      _voiceGate.endPlayback();
      _hubCurrentTurnUsesTts = false;
      _sttMutedUntil = DateTime.now().add(const Duration(milliseconds: 800));
      CarVoiceWave.instance.idleIfThinking();
      _continueHubVoiceAfterReply();
    }
    await _appendChatOnboardingResumeIfNeeded();
  }

  Future<void> _addWelcomeMessage({bool deferCapabilities = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final isFree = auth.isFreeTier;
    if (auth.isDemoAccount) {
      final female = await CarGenderGrammar.isCarFemaleForVoice(_car);
      final greeting = DemoModePrompt.welcomeMessage(_car, female: female);
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage.ai(greeting, emotion: ChatMessageEmotion.joy));
      });
      await CarEngagementPolicy.markCasualGap(prefs, _car.id);
      _schedulePersistChat();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_refreshMovementStatus());
      });
      return;
    }
    if (await ChatOnboardingService.isActive(
      car: _car,
      auth: auth,
      prefs: prefs,
    )) {
      var greeting = ChatOnboardingService.openingMessage(_car);
      if (ChatOnboardingService.welcomeDone(prefs, _car.id)) {
        final q = await ChatOnboardingService.nextQuestionOrComplete(_car, prefs);
        if (q != null) greeting = '$greeting\n\n$q';
      } else {
        greeting = '$greeting\n\nНапиши, когда готов — начнём.';
      }
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage.ai(greeting, emotion: ChatMessageEmotion.joy));
      });
      await CarEngagementPolicy.markCasualGap(prefs, _car.id);
      _schedulePersistChat();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_refreshMovementStatus());
      });
      if (!deferCapabilities) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _addCapabilitiesMessageIfAny();
        });
      }
      return;
    }
    final useMorning = !isFree &&
        CarRoutineEngagementService.inMorningWindow(DateTime.now()) &&
        !CarRoutineEngagementService.morningAlreadyDone(prefs, _car.id);
    if (useMorning) {
      await CarRoutineEngagementService.markMorningShown(prefs, _car.id);
      final morning = CarRoutineEngagementService.buildMorningGreetingText(_car, prefs);
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage.ai(morning, emotion: ChatMessageEmotion.joy));
      });
    } else {
      final name = _ownerDisplayName.trim();
      final timeGreet =
          TimeAwareGreeting.shortGreeting(DateTime.now()).replaceAll('.', '');
      final dn = _car.getDisplayName();
      final String greeting;
      if (isFree) {
        final aiNote = AssistantTierPolicy.freeTierWelcomeNote();
        greeting = name.isEmpty
            ? '$timeGreet! Я $dn — ваш автомобильный ежедневник в режиме Free. '
                'Помогу с расходами, обслуживанием, документами и ОСАГО. '
                'Карта и телематика автомобиля откроются после подключения трекера.\n\n$aiNote'
            : '$timeGreet, $name! Я $dn — на связи в режиме Free. '
                'Веду учёт расходов, сервиса и документов. '
                'Карта и телематика автомобиля станут доступны после подключения трекера.\n\n$aiNote';
      } else {
        greeting = name.isEmpty
            ? '$timeGreet! Я $dn — твой автомобиль, и я наконец могу говорить. '
                'Знаю, где мы и что с нами происходит. Напиши — помогу с сервисом, расходами или если что-то беспокоит.'
            : '$timeGreet, $name! Я $dn — твой автомобиль на связи. '
                'Скажи, если нужна помощь с сервисом, расходами или неисправностью.';
      }
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage.ai(
          greeting,
          emotion: ChatMessageEmotion.joy,
        ));
      });
    }
    await CarEngagementPolicy.markCasualGap(prefs, _car.id);
    _schedulePersistChat();

    // Второе приветствие про возможности — только если нет тура и прошла пауза (через очередь).
    if (!deferCapabilities) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _addCapabilitiesMessageIfAny();
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refreshMovementStatus());
      Future<void>.delayed(const Duration(seconds: 8), () {
        if (mounted && _currentIndex == 0) {
          unawaited(_tickChatTelemetryInsights());
        }
      });
    });
    if (!auth.isOfflineStyleAccount && !auth.isFreeTier) {
      _movementStatusTimer?.cancel();
      _movementStatusTimer = Timer.periodic(const Duration(seconds: 150), (_) {
        if (!mounted || _currentIndex != 0) return;
        if (!TelemetryPollGate.appInForeground) return;
        unawaited(_refreshMovementStatus());
      });
    }
  }

  Future<void> _openCartoonAvatarSetup() async {
    // Функция мультяшного аватара отключена — качество не соответствует стилю mood-арта.
    return;
  }

  Future<void> _refreshMovementStatus() async {
    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isFreeTier) return;
    final api = auth.apiService;
    if (api.token == null || api.token == 'demo_token' || api.token == 'test2_token') return;
    if (_car.id <= 0) return;

    try {
      final sensors = await api.getTelemetrySensors(_car.id);
      final merged = Map<String, dynamic>.from(sensors);
      try {
        final loc = await api.getTelemetryLocation(_car.id);
        merged.addAll(loc);
      } catch (_) {}

      final speed = CarTelemetryCache.resolveSpeed(merged);
      final ignition = CarTelemetryCache.resolveIgnition(merged);
      final (lat, lon) = CarTelemetryCache.resolveCoordinates(merged);

      final pointAt = TelemetryTimeUtils.parseUtc(merged['timestamp']);
      final voltage = CarTelemetryCache.resolveAlertVoltage(merged);
      final sp = await SharedPreferences.getInstance();
      await CarTelemetryCache.writeMotion(
        carId: _car.id,
        speedKmh: speed,
        ignitionOn: ignition,
        latitude: lat,
        longitude: lon,
        voltage: voltage,
        supplyVoltageV: _car.supplyVoltageV >= 24 ? 24 : 12,
        observedAt: pointAt,
      );
      await CarTelemetryCache.persistLastVoltage(
        prefs: sp,
        carId: _car.id,
        voltage: voltage,
      );
      await CarBackgroundAlertService.evaluateAndNotify(
        carId: _car.id,
        prefs: sp,
        sensors: merged,
      );
      final statusLine =
          sp.getString('car_${_car.id}_movement_status') ?? 'Статус: —';
      final text = statusLine.replaceFirst('Статус:', '').trim();
      final heardAt = TelemetryTimeUtils.parseUtc(
        sp.getString('car_${_car.id}_last_telemetry_ts'),
      );
      final kind = text == 'Едет'
          ? CarStatusKind.driving
          : (text == 'На холостых'
              ? CarStatusKind.parked
              : CarStatusKind.parked);

      if (!mounted) return;
      setState(() {
        _chatStatusKind = kind;
        _chatStatusText = TelemetryLink.homeStatus(
          movement: text,
          kind: TelemetryLink.classify(heardAt, now: DateTime.now()),
          pointAt: heardAt,
          now: DateTime.now(),
        );
        final shownSpeed = double.tryParse(
              sp.getString(CarTelemetryCache.candidateSpeedKey(_car.id)) ?? '',
            ) ??
            speed;
        _hubSpeedKmh = (shownSpeed != null &&
                (speed == null || shownSpeed > speed))
            ? shownSpeed
            : speed;
        _hubMovementLabel = text;
        _hubIgnitionOn =
            sp.getBool('car_${_car.id}_last_ignition_on') ?? ignition;
        _hubVoltageV = voltage ?? CarTelemetryCache.resolveVoltage(merged);
        _hubChargeOrTow =
            sp.getBool('car_${_car.id}_charge_or_tow_live') ?? false;
      });
      unawaited(_engineRunTick());
      _worldOnMovementLabel(text);
      final liveV = _hubVoltageV;
      if (liveV != null &&
          liveV > 0 &&
          (_liveVoltageHubAlert() == null ||
              !_liveVoltageHubAlert()!.active)) {
        _expireResolvedVoltageAlerts();
        await WidgetDataService.clearVoltageCriticalBanner(_car.id);
      }
      if (!_hubChargeOrTow) {
        _expireResolvedTowAlerts();
      }
      await _refreshBondScore();
    } catch (_) {}
  }

  VoltageHubAlert? _liveVoltageHubAlert() {
    final v = _hubVoltageV;
    if (v == null || v <= 0) return null;
    return VoltageHubAlertLogic.fromTelemetry(
      voltageV: v,
      supplyVoltageV: _car.supplyVoltageV,
      engineRunning: VoltageHubAlertLogic.resolveEngineRunning(
        prefs: _prefs,
        carId: _car.id,
        ignitionOn: _hubIgnitionOn,
        speedKmh: _hubSpeedKmh,
        voltageV: v,
        supplyVoltageV: _car.supplyVoltageV,
        movementLabel: _hubMovementLabel,
      ),
    );
  }

  Future<void> _addCapabilitiesMessageIfAny() async {
    if (!mounted) return;
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == null || api.token == 'demo_token' || api.token == 'test2_token') return;
    if (_car.id <= 0) return;

    final prefs = await SharedPreferences.getInstance();
    if (!CarEngagementPolicy.canSendCasualGap(prefs, _car.id)) return;
    if (await FeatureTourService.shouldShow(
      userId: Provider.of<AuthProvider>(context, listen: false).userId,
    )) {
      return;
    }

    String? deviceType;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isFreeTier || !FeatureFlags.carHasTracker(_car)) {
      if (!mounted) return;
      await CarEngagementPolicy.markCasualGap(prefs, _car.id);
      _proactiveDelivery.enqueueMessage(
        ChatMessage.ai(
          'Сейчас я в режиме ежедневника (Free): помогаю с расходами, сервисом, '
          'документами, ОСАГО и новостями. Карта автомобиля и телематика в реальном '
          'времени откроются после подключения трекера.',
          emotion: ChatMessageEmotion.care,
          actionLabel: 'Возможности трекера',
          actionType: 'open_tracker_benefits',
        ),
      );
      return;
    }

    try {
      final sensors = await api.getTelemetrySensors(_car.id);
      deviceType = sensors['device_type']?.toString();
    } catch (_) {
      deviceType = null;
    }
    _cachedDeviceType = deviceType;

    String msg;
    final dt = (deviceType ?? '').toLowerCase().trim();
    if (dt == 'dtm_lock' || dt == 'dtm+lock' || dt == 'dtm_locking') {
      msg =
          'Я на связи: вижу пробег, место и поездки. '
          'Спроси о сервисе, расходах или неисправности — помогу. '
          'Также доступна блокировка запуска двигателя.';
    } else if (dt == 'dtm') {
      msg =
          'Я на связи и помогаю с сервисом, расходами и диагностикой. '
          'Блокировка запуска — если она подключена у вашего авто.';
    } else if (dt == 'galileosky') {
      msg =
          'Я знаю, где мы и как едем — и могу об этом рассказать. '
          'Спроси о сервисе, тратах или командах управления (прогрев и др., если настроено).';
    } else if (_car.phoneNumber.trim().isNotEmpty) {
      msg =
          'Я на связи с вами. '
          'Спроси о месте, сервисе, расходах или управлении — если это подключено.';
    } else {
      return;
    }

    if (!mounted) return;
    await CarEngagementPolicy.markCasualGap(prefs, _car.id);
    _proactiveDelivery.enqueueMessage(
      ChatMessage.ai(msg, emotion: ChatMessageEmotion.joy),
    );
  }

  Future<String> _carVinForParts(Car car) async {
    final fromCar = car.vin.trim();
    if (fromCar.length == 17) return fromCar.toUpperCase();
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString('car_${car.id}_vin') ?? '').trim().toUpperCase();
  }

  Future<List<Car>> _loadCachedCars() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final prefs = await SharedPreferences.getInstance();
    final cacheRaw = prefs.getString(
      carsCacheStorageKey(auth.email, auth.apiService.token),
    );
    if (cacheRaw == null || cacheRaw.isEmpty) {
      return [_carWithLocalOverrides(_car, prefs)];
    }
    try {
      final decoded = jsonDecode(cacheRaw) as List<dynamic>;
      final cars = decoded
          .map((e) => _carWithLocalOverrides(
                Car.fromJson(Map<String, dynamic>.from(e as Map)),
                prefs,
              ))
          .toList();
      final active = _carWithLocalOverrides(_car, prefs);
      if (cars.isEmpty) return [active];
      if (!cars.any((c) => c.id == active.id)) {
        return [...cars, active];
      }
      return cars;
    } catch (_) {
      return [_carWithLocalOverrides(_car, prefs)];
    }
  }

  Car _carWithLocalOverrides(Car car, SharedPreferences prefs) {
    final keyPrefix = 'car_${car.id}_';
    return Car(
      id: car.id,
      nickname: prefs.getString('${keyPrefix}nickname') ?? car.nickname,
      brand: prefs.getString('${keyPrefix}brand') ?? car.brand,
      model: prefs.getString('${keyPrefix}model') ?? car.model,
      licensePlate: car.licensePlate,
      vin: prefs.getString('${keyPrefix}vin') ?? car.vin,
      color: car.color,
      generation: prefs.getString('${keyPrefix}generation') ?? car.generation,
      currentMileage: car.currentMileage,
      oilChangeInterval: car.oilChangeInterval,
      maintenanceInterval: car.maintenanceInterval,
      deviceId: car.deviceId,
      phoneNumber: car.phoneNumber,
      isTestCar: car.isTestCar,
      cargonomicaId: car.cargonomicaId,
      year: car.year,
      personalityName:
          prefs.getString('${keyPrefix}personality_name') ?? car.personalityName,
      personalityType:
          prefs.getString('${keyPrefix}personality_type') ?? car.personalityType,
      supplyVoltageV: car.supplyVoltageV,
      initialOdometer: car.initialOdometer,
      useMiles: car.useMiles,
      createdAt: car.createdAt,
    );
  }

  Future<void> _handlePartsChatRequest(String userText) async {
    _proactiveDelivery.pause(const Duration(seconds: 45));
    final cars = await _loadCachedCars();
    final targetCar = resolveCarForPartsQuery(
      cars: cars,
      userText: userText,
      fallback: _carWithLocalOverrides(
        _car,
        await SharedPreferences.getInstance(),
      ),
    );
    _partsTargetCar = targetCar;
    final carLabel = targetCar.nickname.trim().isNotEmpty
        ? targetCar.nickname.trim()
        : '${targetCar.brand} ${targetCar.model}'.trim();
    setState(() {
      _messages.add(ChatMessage.ai(
        'Ищу запчасть для $carLabel…',
        emotion: ChatMessageEmotion.care,
      ));
    });
    _scrollToBottom();

    final vin = await _carVinForParts(targetCar);
    if (vin.length != 17 && mounted) {
      _partsVinCarId = targetCar.id;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Для более точного подбора укажите VIN автомобиля${targetCar.id == _car.id ? '' : ' ($carLabel)'}',
          emotion: ChatMessageEmotion.care,
          actionLabel: 'Ввести VIN',
          actionType: 'enter_vin',
        ));
      });
      _scrollToBottom();
    }

    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final region = await ZzapRegionService.codeRegion(api);
      final extracted = extractPartsQueryFromChat(userText);
      final partPhrase = buildPartsSearchQuery(userText: extracted, car: targetCar);
      // Один запрос lookup на backend (там уже enrich + retry по suggest).
      final res = await api.lookupParts(
        query: partPhrase,
        codeRegion: region,
        carBrand: targetCar.brand,
        carModel: targetCar.model,
        carGeneration: targetCar.generation,
        carYear: targetCar.year,
        vin: vin.length == 17 ? vin : null,
      );
      if (!mounted) return;
      if (!isPartsLookupFound(res)) {
        final msg = res['message']?.toString() ??
            'По запросу «$partPhrase» ничего не нашёл. Откройте «Подобрать запчасть» и уточните название.';
        setState(() {
          _messages.add(ChatMessage.ai(
            msg,
            emotion: ChatMessageEmotion.warning,
            actionLabel: 'Подобрать запчасть',
            actionType: 'open_parts_search',
          ));
        });
        _scrollToBottom();
        _schedulePersistChat();
        await _speakResponse(msg);
        return;
      }
      final pn = res['partnumber']?.toString() ?? '';
      final man = res['class_man']?.toString() ?? '';
      final cat = res['class_cat']?.toString() ?? '';
      final best = res['best_offer'];
      final regionLabel = res['class_region']?.toString();
      final buf = StringBuffer()
        ..writeln('Подбор:');
      if (regionLabel != null && regionLabel.isNotEmpty) {
        buf.writeln('Регион: $regionLabel');
      }
      buf
        ..writeln('Артикул: $pn ($man)');
      if (cat.isNotEmpty) buf.writeln(cat);
      if (best is Map) {
        final price = best['price_text'] ?? best['price_v2'];
        if (price != null) buf.writeln('Лучшее предложение: $price');
        final del = best['delivery_text'];
        if (del != null && del.toString().isNotEmpty) {
          buf.writeln('Срок: $del');
        }
      }
      buf
        ..writeln()
        ..writeln(
          'Перед заказом перепроверьте артикул у менеджера магазина — '
          'каталоги иногда ошибаются, и лучше лишний раз сверить номер.',
        );
      final orderUrl = res['order_url']?.toString();
      setState(() {
        _messages.add(ChatMessage.ai(
          buf.toString().trim(),
          emotion: ChatMessageEmotion.care,
          actionLabel: 'Заказать',
          actionType: 'order_part',
          actionUrl: orderUrl,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      final price = best is Map ? (best['price_text'] ?? best['price_v2']) : null;
      final found = _bondCarFemale ? 'Нашла' : 'Нашёл';
      final spoken = StringBuffer('$found запчасть');
      if (cat.isNotEmpty) spoken.write(': $cat');
      spoken.write('.');
      if (pn.isNotEmpty) spoken.write(' Артикул $pn.');
      if (price != null && price.toString().trim().isNotEmpty) {
        spoken.write(' Лучшее предложение: $price.');
      }
      if (vin.length != 17) {
        spoken.write(' Для точного подбора лучше указать вин.');
      }
      await _speakResponse(spoken.toString());
    } catch (e) {
      if (!mounted) return;
      // Понятное сообщение, если ZZap недоступен или ключ не настроен на сервере.
      final um = ApiService.userMessage(e);
      final text = um.contains('ZZAP_API_KEY')
          ? 'Не удалось обратиться к каталогу запчастей ZZap: на сервере не настроен ключ API. '
              'Сообщите об этом разработчику или попробуйте позже.'
          : um.contains('Сервер Car Soul не отвечает')
              ? '$um\n\nКаталог запчастей и телематика тоже идут через этот сервер.'
              : 'Не удалось сейчас связаться с каталогом запчастей ZZap. Попробуйте ещё раз чуть позже.';
      setState(() {
        _messages.add(ChatMessage.ai(text, emotion: ChatMessageEmotion.warning));
      });
      _scrollToBottom();
      _schedulePersistChat();
      await _speakResponse(text);
    }
  }

  Future<void> _handleOsagoHelpChatRequest() async {
    // Голос «открой ОСАГО» уже уходит в openScreen; сюда — советы и мягкий переход.
    if (!mounted) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => EconomyInsuranceDealsScreen(car: _car),
        ),
      ),
    );
    const reply =
        'Открыл оформление ОСАГО для выбранного автомобиля. '
        'Оформить день в день можно, но надёжнее дата начала через 1–3 дня.';
    setState(() {
      _messages.add(ChatMessage.ai(
        reply,
        emotion: ChatMessageEmotion.care,
        actionLabel: 'Рассчитать ОСАГО',
        actionType: 'open_osago',
      ));
    });
    await _speakResponse(reply);
  }

  void _openPartsSearchFromPanel({String? initialQuery, Car? car}) {
    final target = car ?? _car;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PartsSearchScreen(car: target, initialQuery: initialQuery),
      ),
    );
  }

  Future<void> _handleChatAction(ChatMessage message, {int actionSlot = 0}) async {
    final t = actionSlot == 0
        ? message.actionType
        : (actionSlot == 1 ? message.actionType2 : message.actionType3);
    final actionUrl = actionSlot == 0
        ? message.actionUrl
        : (actionSlot == 1 ? message.actionUrl2 : message.actionUrl3);
    // Память и забота: подтверждение фактов, мест, рассказа.
    if (await _worldHandleChatAction(message, t, actionUrl)) return;
    if (!mounted) return;
    if (t == 'send_sms_command') {
      final cmd = (actionUrl ?? '').trim();
      if (cmd.isEmpty) return;
      await _sendSmsCommand(cmd);
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Открыла SMS с командой запуска. Пока блок не ответит, запуск не считаю подтверждённым.',
          emotion: ChatMessageEmotion.warning,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
    } else if (t == 'open_service') {
      setState(() => _currentIndex = 2);
    } else if (t == 'open_app_settings') {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AppSettingsScreen()),
      );
      if (mounted) unawaited(_refreshAppUpdateBadge(force: true));
    } else if (t == CarLifeEngagementService.actionBaselineNow ||
        t == CarLifeEngagementService.actionBaselineMid) {
      await _applyServiceBaselineFromChat(
        componentId: (actionUrl ?? '').trim(),
        midCycle: t == CarLifeEngagementService.actionBaselineMid,
      );
    } else if (t == 'open_economy') {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (CarRoutineEngagementService.isEveningAwaiting(prefs, _car.id)) {
          _pendingEveningCloseAfterEconomy = true;
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() => _currentIndex = 4);
    } else if (t == CarDocumentsHintService.actionTypeOpenDocuments) {
      if (!mounted) return;
      await _showDocumentsFromHub();
    } else if (t == 'open_tracker_benefits') {
      if (!mounted) return;
      await TrackerBenefitsScreen.open(context);
    } else if (t == 'open_history') {
      setState(() => _currentIndex = 3);
    } else if (t == CarAutoNewsService.actionTypeDetailMore) {
      unawaited(_deliverNewsDetailReply());
    } else if (t == PlaceInfoService.actionTypeOpenMaps) {
      final url = (actionUrl ?? '').trim();
      if (url.isNotEmpty) {
        final uri = Uri.tryParse(url);
        if (uri != null) {
          try {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          } catch (_) {}
        }
      }
    } else if (t == CarTravelIdeasService.actionTypeOpenRoute) {
      final prefs = await SharedPreferences.getInstance();
      final idx = int.tryParse(actionUrl ?? '0') ?? 0;
      final ok = await CarTravelIdeasService.openRouteAtIndex(prefs, _car.id, idx);
      if (!mounted) return;
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Не удалось открыть навигатор. Скажи «куда поехать» ещё раз.',
            ),
          ),
        );
      }
    } else if (t == CarTravelIdeasService.actionTypeMoreIdeas) {
      await _handleTravelIdeasChatRequest('ещё идею');
      if (mounted) {
        _scrollToBottom();
        _schedulePersistChat();
      }
    } else if (t == 'capability_hint_parts') {
      _messageController.text = 'найди колодки';
      await _sendMessage();
    } else if (t == FreeTierMileageEngagementService.actionTypeDelta ||
        t == FreeTierMileageEngagementService.actionTypeFull) {
      final prefs = await _ensurePrefs();
      await FreeTierMileageEngagementService.selectEntryMode(
        prefs: prefs,
        carId: _car.id,
        delta: t == FreeTierMileageEngagementService.actionTypeDelta,
      );
      final mode = prefs.getString(
        FreeTierMileageEngagementService.awaitingModeKey(_car.id),
      );
      final prompt = FreeTierMileageEngagementService.promptForMode(mode);
      if (!mounted || prompt == null) return;
      setState(() {
        _messages.add(ChatMessage.ai(
          prompt,
          emotion: ChatMessageEmotion.care,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
    } else if (t == 'open_parts_search') {
      _openPartsSearchFromPanel();
    } else if (t == 'open_cartoon_avatar_setup') {
      // Мультяшный аватар отключён.
    } else if (t == 'open_osago') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => EconomyInsuranceDealsScreen(car: _car),
        ),
      );
    } else if (t == 'enter_vin') {
      final vinCarId = _partsVinCarId ?? _car.id;
      final vin = await showVinEntrySheet(context, carId: vinCarId);
      if (vin != null && vin.length == 17 && mounted) {
        setState(() {
          _messages.add(ChatMessage.ai(
            'VIN сохранён. Можете снова попросить подобрать запчасть.',
            emotion: ChatMessageEmotion.joy,
          ));
        });
        _scrollToBottom();
        _schedulePersistChat();
      }
    } else if (t == 'order_part') {
      final url = message.actionUrl;
      if (url != null && url.isNotEmpty) {
        final uri = Uri.tryParse(url);
        if (uri != null) {
          try {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
            return;
          } catch (_) {
            // Если по какой-то причине не удалось открыть — мягко игнорируем,
            // пользователь всё равно может воспользоваться экраном подбора запчастей.
          }
        }
      }
    } else if (t == 'start_failure_diagnostic') {
      final symptom = (actionUrl ?? '').trim();
      unawaited(_enterFailureDiagnosticMode(
        symptom: symptom.isNotEmpty ? symptom : null,
      ));
    } else if (t == 'evening_confirm_home') {
      unawaited(_onEveningConfirmHomeTap());
    } else if (t == 'evening_still_out' || t == 'evening_too_early') {
      if (t == 'evening_too_early') {
        unawaited(_onEveningTooEarlyTap());
      } else {
        unawaited(_onEveningStillOutTap());
      }
    } else if (t == CarParkCaseService.actionTypeOpenMap) {
      setState(() {
        _currentIndex = 1;
        _mapFocusParkCase = true;
        _resetMapSlot();
      });
    } else if (t == 'open_sos_map') {
      final raw = (message.actionUrl ?? '').trim();
      final parts = raw.split(';');
      final sosId = int.tryParse(parts.isNotEmpty ? parts[0] : raw) ?? 0;
      final lat = parts.length > 1 ? double.tryParse(parts[1]) : null;
      final lon = parts.length > 2 ? double.tryParse(parts[2]) : null;
      if (sosId > 0) {
        await SosClient.storePendingFocus(sosId: sosId, lat: lat, lon: lon);
      }
      setState(() {
        _currentIndex = 1;
        _resetMapSlot();
      });
    } else if (t == _kDismissTelemetryAlertAction) {
      final key = message.actionUrl?.trim();
      if (key != null && key.isNotEmpty) {
        await TelemetryAlertPrefs.dismiss(_car.id, key);
        if (!mounted) return;
        setState(() {
          _messages.add(ChatMessage.ai(
            'Хорошо, это предупреждение больше не буду повторять.',
            emotion: ChatMessageEmotion.neutral,
          ));
        });
        _scrollToBottom();
        _schedulePersistChat();
      }
    }
  }

  Future<void> _applyServiceBaselineFromChat({
    required String componentId,
    required bool midCycle,
  }) async {
    if (componentId.isEmpty || _car.id <= 0) return;
    final mileage = await VirtualOdometerService.getEffectiveMileage(
      carId: _car.id,
      fallbackBaseMileage: _car.currentMileage,
    );
    if (midCycle) {
      await AppContextService.applyServiceBaselineMidCycle(
        car: _car,
        componentId: componentId,
        currentMileage: mileage,
      );
    } else {
      await AppContextService.applyServiceBaselineNow(
        carId: _car.id,
        componentId: componentId,
        currentMileage: mileage,
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await CarLifeEngagementService.clearWearNotificationState(
      prefs,
      _car.id,
      componentId,
    );
    final title = ServiceComponentMatcher.displayName(componentId);
    final reply = midCycle
        ? 'Ок. Для «$title» поставил ориентир — середина типичного интервала '
            '($mileage км сейчас). Это оценка, не точная история: критичных '
            '«просрочено» по ней не будет. Когда вспомнишь реальную дату — '
            'напиши или скажи голосом, поправлю.\n\n'
            'Если писать неудобно — удержи микрофон внизу.'
        : 'Ок. Для «$title» начинаю отсчёт с сейчас ($mileage км). '
            'Это стартовая точка «не помню», без ложной просрочки. '
            'Когда появится точная дата замены — напиши или скажи голосом.\n\n'
            'Если писать неудобно — удержи микрофон внизу.';
    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage.ai(
        reply,
        emotion: ChatMessageEmotion.joy,
        actionLabel: 'Открыть сервис',
        actionType: 'open_service',
      ));
    });
    _scrollToBottom();
    _schedulePersistChat();
    setState(() => _dataVersion++);
  }

  /// Примитивный локальный разбор команд Galileosky / DTM из текста чата.
  /// Для Galileo — TCP/SMS по полному набору кодов; ответ сразу в чат, без AI.
  Future<bool> _maybeHandleLocalRemoteCommand(String text) async {
    if (ChatIntent.isAppCapabilitiesQuestion(text)) {
      return false;
    }
    if (GalileoRemoteCommandLocal.isInformationalVehicleQuestion(text)) {
      return false;
    }
    final lower = text.toLowerCase().replaceAll(',', ' ');
    var dt = (_cachedDeviceType ?? '').toLowerCase().trim();
    final isDtmLock = dt == 'dtm_lock' || dt == 'dtm+lock' || dt == 'dtm_locking';
    var isGalileoFamily = dt == 'galileosky' || dt == 'galileo';

    if (!isGalileoFamily &&
        (dt.isEmpty || dt == 'unknown') &&
        !ChatIntent.isRemoteCommand(text)) {
      try {
        final api = Provider.of<AuthProvider>(context, listen: false).apiService;
        final sensors = await api.getTelemetrySensors(_car.id);
        final inferred = (sensors['device_type'] ?? sensors['deviceType'] ?? sensors['type'])?.toString();
        if (inferred != null && inferred.trim().isNotEmpty) {
          _cachedDeviceType = inferred.trim();
          dt = inferred.trim().toLowerCase();
          isGalileoFamily = dt == 'galileosky' || dt == 'galileo';
        }
      } catch (_) {}
    }

    final explicitGalileoCode = RegExp(
      r'\b(hotkeep15|stopkeep|hot20|hot15|unlock|lock|start|stop)\b',
    ).hasMatch(lower);

    // «заблокируй» содержит «запуск» только как чужое слово, но раньше любая
    // удалённая команда без точного кода становилась прогревом (start).
    final wantsUnblock = RegExp(
      r'(разблок|сними\s+блок|снять\s+блок|разреш\w{0,8}\s+запуск)',
    ).hasMatch(lower);
    final wantsBlock = !wantsUnblock &&
        RegExp(
          r'(заблок|блокир|иммобил|запрет\w{0,8}\s+запуск)',
        ).hasMatch(lower);
    if ((wantsBlock || wantsUnblock) && !isGalileoFamily) {
      if (dt.isEmpty || dt == 'unknown') {
        try {
          final api = Provider.of<AuthProvider>(context, listen: false).apiService;
          final sensors = await api.getTelemetrySensors(_car.id);
          final inferred = (sensors['device_type'] ?? sensors['deviceType'] ?? sensors['type'])
              ?.toString();
          if (inferred != null && inferred.trim().isNotEmpty) {
            _cachedDeviceType = inferred.trim();
            dt = inferred.trim().toLowerCase();
            isGalileoFamily = dt == 'galileosky' || dt == 'galileo';
          }
        } catch (_) {}
      }
      if (!isGalileoFamily) {
        final r = await _sendCommandPreferTcpThenMaybeSms(
          wantsBlock ? 'dtm:out0=1' : 'dtm:out0=0',
        );
        if (!mounted) return true;
        _addCommandDelivery(
          transportOk: r.ok,
          reachedDevice: r.reachedDevice,
          viaSms: r.viaSms,
          commandId: r.commandId,
          action: wantsBlock
              ? 'Блокирую запуск двигателя.'
              : 'Разблокирую запуск двигателя.',
          fail: wantsBlock
              ? 'Не удалось отправить команду блокировки.'
              : 'Не удалось отправить команду разблокировки.',
        );
        return true;
      }
    }

    var resolved = GalileoRemoteCommandLocal.resolve(lower);
    if (resolved == null &&
        !wantsBlock &&
        !wantsUnblock &&
        RegExp(r'(заведи|запусти|прогрей|прогрев)').hasMatch(lower)) {
      resolved = 'start';
    }
    if (resolved != null && GalileoRemoteCommandLocal.codes.contains(resolved)) {
      final cmd = resolved;
      final allowGalileoLocal =
          isGalileoFamily || explicitGalileoCode || ChatIntent.isRemoteCommand(text);
      if (allowGalileoLocal) {
        await _rememberWarmupTargetForCommand(cmd);
        final r = await _sendCommandPreferTcpThenMaybeSms(cmd);
        if (!mounted) return true;
        _addCommandDelivery(
          transportOk: r.ok,
          reachedDevice: r.reachedDevice,
          viaSms: r.viaSms,
          commandId: r.commandId,
          action: GalileoRemoteCommandLocal.describeForUser(cmd),
          fail: 'Не удалось отправить команду на блок. Проверь связь с трекером или номер SIM для SMS.',
          remoteCommand: cmd,
        );
        return true;
      }
    }

    // DTM+lock: перехватываем команды блокировки/разблокировки локально.
    //
    // Важно: в момент первого сообщения чата `_cachedDeviceType` может ещё не успеть
    // загрузиться (capabilities подтягиваются асинхронно). Чтобы не отдавать такие
    // команды в AI (и не получать ответ "про двери"), считаем эти фразы локальными
    // и дополнительно пытаемся лениво подтянуть тип устройства.
    const cmdBlock = 'dtm:out0=1';
    const cmdUnblock = 'dtm:out0=0';

    // «разблокируй» содержит подстроку «блокир» — нельзя матчить блокировку раньше разблокировки.
    final unblockRegex = RegExp(r'(разблок|сними блок|снять блок|разреш(и|ить)? запуск|разрешение запуска)');
    // Dart RegExp не поддерживает lookbehind, поэтому никаких `(?<!...)`.
    // "разблок..." отсекаем отдельным `unblockRegex` выше (порядок важен).
    // В Dart RegExp нет lookaround (например (?!...)), поэтому не используем их.
    final blockRegex = RegExp(
      // `\b` кириллицу не видит, а здесь основы слов — граница не нужна.
      r'(блокир|заблок|иммобил|immobil|запрет(и|ить)?\s+запуск|запрет\s+запуска)',
    );

    final isLockIntent = blockRegex.hasMatch(lower) || unblockRegex.hasMatch(lower);
    if (isLockIntent && !isDtmLock && (dt.isEmpty || dt == 'unknown')) {
      // Попробуем синхронно уточнить тип устройства прямо перед отправкой команды.
      try {
        final api = Provider.of<AuthProvider>(context, listen: false).apiService;
        final sensors = await api.getTelemetrySensors(_car.id);
        final inferred = (sensors['device_type'] ?? sensors['deviceType'] ?? sensors['type'])?.toString();
        if (inferred != null && inferred.trim().isNotEmpty) {
          _cachedDeviceType = inferred.trim();
        }
      } catch (_) {
        // Если не получилось — всё равно отправим команду через backend;
        // дальнейшая валидация/отказ будет на серверной стороне.
      }
    }

    // Галилео: «разблокируй» относится к дверям (SMS unlock), не к DTM out0.
    if (!isGalileoFamily && (isDtmLock || dt == 'dtm' || isLockIntent)) {
      // DTM+lock: нативные TCP-команды через наш backend queue -> DTM receiver (SERVER_COM).
      // out0=1/0 соответствует U0 / OUT_0 enable/disable из протокола.
      if (unblockRegex.hasMatch(lower)) {
        final r = await _sendCommandPreferTcpThenMaybeSms(cmdUnblock);
        if (!mounted) return true;
        _addCommandDelivery(
          transportOk: r.ok,
          reachedDevice: r.reachedDevice,
          viaSms: r.viaSms,
          commandId: r.commandId,
          action: 'Разблокирую запуск двигателя.',
          fail: 'Не удалось отправить команду разблокировки.',
        );
        return true;
      }

      if (blockRegex.hasMatch(lower)) {
        final r = await _sendCommandPreferTcpThenMaybeSms(cmdBlock);
        if (!mounted) return true;
        _addCommandDelivery(
          transportOk: r.ok,
          reachedDevice: r.reachedDevice,
          viaSms: r.viaSms,
          commandId: r.commandId,
          action: 'Блокирую запуск двигателя.',
          fail: 'Не удалось отправить команду блокировки.',
        );
        return true;
      }
    }

    return false;
  }

  static DateTime? _parseDdMmYyyyToLocal(String s) {
    final raw = s.trim();
    if (raw.isEmpty) return null;
    final m = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(raw);
    if (m != null) {
      final d = int.tryParse(m.group(1) ?? '');
      final mo = int.tryParse(m.group(2) ?? '');
      final y = int.tryParse(m.group(3) ?? '');
      if (d == null || mo == null || y == null) return null;
      return DateTime(y, mo, d);
    }
    final iso = DateTime.tryParse(raw);
    if (iso == null) return null;
    final local = iso.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static bool? _telemetryIgnitionToBool(dynamic v) {
    if (v == null) return null;
    if (v is bool) return v;
    if (v is num) return v.toInt() != 0;
    final s = v.toString().trim().toLowerCase();
    if (s == '1' || s == 'true' || s == 'on' || s == 'вкл') return true;
    if (s == '0' || s == 'false' || s == 'off' || s == 'выкл') return false;
    return null;
  }

  static ({DateTime fromUtc, DateTime toUtc, String label}) _reportPeriodUtc(String lower) {
    final nowLocal = DateTime.now();
    final nowUtc = nowLocal.toUtc();
    final todayLocal = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    if (RegExp(r'(за\s+)?1\s*час|за\s+час|последн\w*\s+час').hasMatch(lower)) {
      return (
        fromUtc: nowUtc.subtract(const Duration(hours: 1)),
        toUtc: nowUtc,
        label: 'за час',
      );
    }
    // Календарные окна — как в «Экономике», иначе день/неделя режут заправки
    // по UTC-полуночи и выглядят пустыми при живых записях за месяц/год.
    if (lower.contains('за неделю') || lower.contains('недел')) {
      final start = todayLocal.subtract(const Duration(days: 6));
      return (fromUtc: start.toUtc(), toUtc: nowUtc, label: 'за 7 дней');
    }
    if (lower.contains('за сутки') || lower.contains('сутк') || lower.contains('24 час')) {
      return (fromUtc: nowUtc.subtract(const Duration(hours: 24)), toUtc: nowUtc, label: 'за сутки');
    }
    if (RegExp(r'за\s+день|\bдень\b|\bсегодня\b').hasMatch(lower)) {
      return (fromUtc: todayLocal.toUtc(), toUtc: nowUtc, label: 'за день');
    }
    if (lower.contains('за год') || RegExp(r'\bгод\b').hasMatch(lower)) {
      final start = todayLocal.subtract(const Duration(days: 364));
      return (fromUtc: start.toUtc(), toUtc: nowUtc, label: 'за год');
    }
    if (lower.contains('за месяц') || lower.contains('месяц')) {
      final start = todayLocal.subtract(const Duration(days: 29));
      return (fromUtc: start.toUtc(), toUtc: nowUtc, label: 'за 30 дней');
    }
    // По умолчанию: месяц (30 дней) — проще и предсказуемо.
    final start = todayLocal.subtract(const Duration(days: 29));
    return (fromUtc: start.toUtc(), toUtc: nowUtc, label: 'за 30 дней');
  }

  static String _fmtRub(int v) => '${v.toString()} ₽';

  Future<double?> _distanceKmFromTrack(DateTime fromUtc, DateTime toUtc) async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    try {
      final items = await TelemetryTrackLoader.fetchPoints(
        api: api,
        carId: _car.id,
        fromUtc: fromUtc,
        toUtc: toUtc,
        pageLimit: 5000,
        maxPages: 8,
      );
      if (items.length < 2) return null;

      // 1) Пытаемся взять mileage из трека (если есть).
      int? minMileage;
      int? maxMileage;
      for (final it in items) {
        final v = it['mileage'];
        int? km;
        if (v is int) km = v;
        if (v is double) km = v.round();
        if (v is String) km = int.tryParse(v.trim());
        if (km == null) continue;
        minMileage = (minMileage == null) ? km : (km < minMileage ? km : minMileage);
        maxMileage = (maxMileage == null) ? km : (km > maxMileage ? km : maxMileage);
      }
      if (minMileage != null && maxMileage != null && maxMileage >= minMileage) {
        return (maxMileage - minMileage).toDouble();
      }

      // 2) Фоллбек: считаем геодистанцию по точкам lat/lon.
      double sumMeters = 0;
      double? prevLat;
      double? prevLon;
      for (final it in items) {
        final lat = (it['latitude'] is num) ? (it['latitude'] as num).toDouble() : double.tryParse('${it['latitude']}');
        final lon = (it['longitude'] is num) ? (it['longitude'] as num).toDouble() : double.tryParse('${it['longitude']}');
        if (lat == null || lon == null) continue;
        if (prevLat != null && prevLon != null) {
          final d = Geolocator.distanceBetween(prevLat, prevLon, lat, lon);
          if (d.isFinite && d > 0) sumMeters += d;
        }
        prevLat = lat;
        prevLon = lon;
      }
      if (sumMeters <= 0) return null;
      return sumMeters / 1000.0;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _replyPastHistory(String text) async {
    if (!ChatIntent.isPastHistoryQuery(text)) return false;
    final lower = text.toLowerCase().replaceAll('ё', 'е');
    final ctx = await AppContextService.loadContext(_car);
    final refuels = (ctx['refuels'] as List?) ?? const <dynamic>[];
    final repairs = (ctx['repairs'] as List?) ?? const <dynamic>[];
    final expenses = ctx['expenses_by_category'] is Map
        ? Map<String, dynamic>.from(ctx['expenses_by_category'] as Map)
        : <String, dynamic>{};

    String takeDate(dynamic row) =>
        row is Map ? (row['date']?.toString() ?? '') : '';

    if (lower.contains('заправ')) {
      final rows = refuels.whereType<Map>().toList().reversed.take(3).toList();
      if (rows.isEmpty) {
        await _sayEntryReply(
          'Заправок пока нет. Скажи литры или сумму — запишу.',
          actionLabel: 'Открыть экономику',
          actionType: 'open_economy',
        );
        return true;
      }
      final lines = rows.map((row) {
        final date = takeDate(row);
        final liters = row['volumeLiters'];
        final cost = row['costRub'];
        final mileage = row['mileageKm'];
        final bits = <String>[
          if (date.isNotEmpty) date,
          if (liters is num && liters > 0) '$liters л',
          if (cost is num && cost > 0) '$cost ₽',
          if (mileage is num && mileage > 0) 'пробег $mileage км',
        ];
        return bits.join(', ');
      }).where((s) => s.isNotEmpty);
      await _sayEntryReply(
        'Последние заправки:\n${lines.join('\n')}',
        actionLabel: 'Открыть экономику',
        actionType: 'open_economy',
      );
      return true;
    }

    if (lower.contains('расход') && !lower.contains('ремонт')) {
      final flat = <Map>[];
      for (final entry in expenses.entries) {
        final list = entry.value is List ? entry.value as List : const [];
        for (final row in list.whereType<Map>()) {
          flat.add(row);
        }
      }
      final rows = flat.reversed.take(3);
      if (rows.isEmpty) {
        await _sayEntryReply(
          'Расходов пока нет.',
          actionLabel: 'Открыть экономику',
          actionType: 'open_economy',
        );
        return true;
      }
      final lines = rows.map((row) {
        final date = takeDate(row);
        final cost = row['amountRub'];
        final note = row['note']?.toString() ?? '';
        return [
          if (date.isNotEmpty) date,
          if (cost is num) '$cost ₽',
          if (note.isNotEmpty) note,
        ].join(', ');
      });
      await _sayEntryReply(
        'Последние расходы:\n${lines.join('\n')}',
        actionLabel: 'Открыть экономику',
        actionType: 'open_economy',
      );
      return true;
    }

    if (lower.contains('поезд')) {
      await _sayEntryReply(
        'Готовые поездки смотрю по треку на карте. '
        'Отдельный журнал поездок из чата я не веду.',
      );
      return true;
    }

    final rows = repairs.whereType<Map>().toList().reversed.take(3).toList();
    if (rows.isEmpty) {
      await _sayEntryReply(
        'В истории обслуживания записей пока нет.',
        actionLabel: 'Открыть историю',
        actionType: 'open_history',
      );
      return true;
    }
    final lines = rows.map((row) {
      final date = takeDate(row);
      final mileage = row['mileage'];
      final cost = row['cost'];
      final services = row['services'] is List ? row['services'] as List : const [];
      final names = services
          .whereType<Map>()
          .map((s) => s['name']?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .join(', ');
      return [
        if (date.isNotEmpty) date,
        if (names.isNotEmpty) names,
        if (mileage is num && mileage > 0) 'пробег $mileage км',
        if (cost is num && cost > 0) '$cost ₽',
      ].join(', ');
    });
    await _sayEntryReply(
      'Последние работы:\n${lines.join('\n')}',
      actionLabel: 'Открыть историю',
      actionType: 'open_history',
    );
    return true;
  }

  Future<bool> _maybeHandleLocalReports(String text) async {
    final lower = text.toLowerCase().replaceAll('\u00A0', ' ').trim();
    if (lower.isEmpty) return false;
    if (await _replyPastHistory(text)) return true;

    final isMoneyTop = lower.contains('на что') && (lower.contains('больше') || lower.contains('больше всего')) &&
        (lower.contains('денег') || lower.contains('трат') || lower.contains('расход'));
    final isMileage = lower.contains('сколько') && (lower.contains('проехал') || lower.contains('проехали') || lower.contains('пробег'));
    final isFuelSpent = lower.contains('сколько') && (lower.contains('потрати') || lower.contains('трат')) &&
        (lower.contains('бензин') || lower.contains('топлив'));
    final isFuelCost = (lower.contains('на бензин') || lower.contains('на топливо')) ||
        (lower.contains('сколько') && lower.contains('потрати') && (lower.contains('бензин') || lower.contains('топлив')));
    final isWorks = (lower.contains('какие') || lower.contains('что')) && (lower.contains('делал') || lower.contains('делали') || lower.contains('работ')) &&
        (lower.contains('месяц') || lower.contains('недел') || lower.contains('год') || lower.contains('за '));
    final isAvgFuel = (lower.contains('средн') && lower.contains('расход')) ||
        (lower.contains('расход') &&
            lower.contains('топлив') &&
            (lower.contains('недел') ||
                lower.contains('месяц') ||
                lower.contains('год') ||
                lower.contains('день') ||
                lower.contains('сутк') ||
                lower.contains('за ')));

    final wantsReport = isMoneyTop || isMileage || isFuelSpent || isWorks || isFuelCost || isAvgFuel;
    if (!wantsReport) return false;

    final period0 = _reportPeriodUtc(lower);
    final ctx = await AppContextService.loadContext(_car);

    final expensesByCategory = (ctx['expenses_by_category'] is Map)
        ? Map<String, dynamic>.from(ctx['expenses_by_category'] as Map)
        : <String, dynamic>{};
    final repairs = (ctx['repairs'] as List?) ?? const <dynamic>[];
    final refuels = (ctx['refuels'] as List?) ?? const <dynamic>[];

    // Если учёт короче выбранного окна (часто «за год») — считаем с первой записи.
    DateTime? firstEvidenceUtc;
    void considerEvidenceDate(String dateDdMmYyyy) {
      final d = _parseDdMmYyyyToLocal(dateDdMmYyyy);
      if (d == null) return;
      final utc = DateTime(d.year, d.month, d.day).toUtc();
      if (firstEvidenceUtc == null || utc.isBefore(firstEvidenceUtc!)) {
        firstEvidenceUtc = utc;
      }
    }
    for (final entry in expensesByCategory.entries) {
      final list = entry.value is List ? (entry.value as List) : const <dynamic>[];
      for (final it in list) {
        if (it is! Map) continue;
        considerEvidenceDate(it['date']?.toString() ?? '');
      }
    }
    for (final it in refuels) {
      if (it is! Map) continue;
      considerEvidenceDate(it['date']?.toString() ?? '');
    }

    var period = period0;
    if (firstEvidenceUtc != null &&
        firstEvidenceUtc!.isAfter(period0.fromUtc) &&
        firstEvidenceUtc!.isBefore(period0.toUtc)) {
      final days = period0.toUtc.difference(firstEvidenceUtc!).inDays.clamp(1, 100000);
      period = (
        fromUtc: firstEvidenceUtc!,
        toUtc: period0.toUtc,
        label: '${period0.label} (с начала учёта, $days дн.)',
      );
    }

    bool inPeriodLocal(String dateDdMmYyyy) {
      final d = _parseDdMmYyyyToLocal(dateDdMmYyyy);
      if (d == null) return false;
      // Сравниваем календарные дни в локальной зоне: иначе заправка «сегодня»
      // после полуночи UTC выпадает из окна «день/неделя».
      final day = DateTime(d.year, d.month, d.day);
      final fromLocal = period.fromUtc.toLocal();
      final toLocal = period.toUtc.toLocal();
      final fromDay = DateTime(fromLocal.year, fromLocal.month, fromLocal.day);
      final toDay = DateTime(toLocal.year, toLocal.month, toLocal.day);
      return !day.isBefore(fromDay) && !day.isAfter(toDay);
    }

    // Сводные суммы расходов
    final totals = <String, int>{};
    for (final entry in expensesByCategory.entries) {
      final categoryId = entry.key;
      final list = entry.value is List ? (entry.value as List) : const <dynamic>[];
      int sum = 0;
      for (final it in list) {
        if (it is! Map) continue;
        final date = it['date']?.toString() ?? '';
        if (!inPeriodLocal(date)) continue;
        final v = it['amountRub'];
        final amount = (v is int) ? v : int.tryParse(v?.toString() ?? '') ?? 0;
        if (amount > 0) sum += amount;
      }
      if (sum > 0) totals[categoryId] = sum;
    }

    // Топливо (литры) по refuels
    double fuelLiters = 0.0;
    int fuelCostRubFromRefuels = 0;
    for (final it in refuels) {
      if (it is! Map) continue;
      final date = it['date']?.toString() ?? '';
      if (!inPeriodLocal(date)) continue;
      final vol = it['volumeLiters'];
      final cost = it['costRub'];
      final v = (vol is num) ? vol.toDouble() : double.tryParse(vol?.toString() ?? '') ?? 0.0;
      final c = (cost is int) ? cost : int.tryParse(cost?.toString() ?? '') ?? 0;
      if (v > 0) fuelLiters += v;
      if (c > 0) fuelCostRubFromRefuels += c;
    }

    // Пробег
    final distKm = await _distanceKmFromTrack(period.fromUtc, period.toUtc);

    // Работы
    final works = <String>[];
    int repairsCost = 0;
    for (final it in repairs) {
      if (it is! Map) continue;
      final date = it['date']?.toString() ?? '';
      if (!inPeriodLocal(date)) continue;
      final station = it['station']?.toString() ?? 'СТО';
      final cost = (it['cost'] is int) ? (it['cost'] as int) : int.tryParse('${it['cost']}') ?? 0;
      repairsCost += cost;
      final services = it['services'] is List ? (it['services'] as List) : const <dynamic>[];
      final names = services
          .whereType<Map>()
          .map((s) => s['name']?.toString() ?? '')
          .where((s) => s.trim().isNotEmpty)
          .toList();
      if (names.isNotEmpty) {
        works.add('$date — ${names.join(', ')} ($station)');
      } else {
        works.add('$date — визит в сервис ($station)');
      }
    }

    // Ответ
    final buf = StringBuffer();
    if (isMoneyTop) {
      if (totals.isEmpty) {
        buf.writeln('За период ${period.label} у меня нет сохранённых расходов.');
      } else {
        final sorted = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        final top = sorted.take(5).toList();
        buf.writeln('Больше всего денег уходит ${period.label}:');
        for (final e in top) {
          buf.writeln('- ${e.key}: ${_fmtRub(e.value)}');
        }
        final totalAll = totals.values.fold<int>(0, (s, v) => s + v);
        buf.writeln('Итого расходов: ${_fmtRub(totalAll)}');
      }
    } else if (isMileage) {
      if (distKm == null) {
        buf.writeln('Не могу посчитать пробег ${period.label} — нет трека за период.');
      } else {
        buf.writeln('Пробег ${period.label}: ${distKm.toStringAsFixed(1)} км');
      }
    } else if (isFuelSpent || isFuelCost) {
      final fuelCostFromExpenses = totals['fuel'] ?? 0;
      if (fuelLiters <= 0 && fuelCostFromExpenses <= 0 && fuelCostRubFromRefuels <= 0) {
        buf.writeln('За период ${period.label} у меня нет записей по топливу.');
      } else {
        buf.writeln('Топливо ${period.label}:');
        if (fuelLiters > 0) buf.writeln('- объём: ${fuelLiters.toStringAsFixed(1)} л');
        if (fuelCostRubFromRefuels > 0) buf.writeln('- стоимость по заправкам: ${_fmtRub(fuelCostRubFromRefuels)}');
        if (fuelCostFromExpenses > 0) buf.writeln('- стоимость по расходам (fuel): ${_fmtRub(fuelCostFromExpenses)}');
      }
    } else if (isAvgFuel) {
      if (fuelLiters <= 0) {
        buf.writeln('За период ${period.label} нет записей по заправкам — добавь их во вкладке «Экономика».');
      } else if (distKm == null || distKm <= 0) {
        buf.writeln(
          'Заправлено ${period.label}: ${fuelLiters.toStringAsFixed(1)} л, '
          'но нет пробега за период — не могу посчитать л/100 км.',
        );
      } else {
        final avg = fuelLiters / distKm * 100.0;
        if (distKm < 30 || avg < 2.0 || avg > 40.0) {
          buf.writeln(
            'Заправлено ${period.label}: ${fuelLiters.toStringAsFixed(1)} л '
            'на ${distKm.toStringAsFixed(0)} км — данных мало для надёжного л/100 км.',
          );
        } else {
          buf.writeln(
            'Средний расход ${period.label}: ${avg.toStringAsFixed(1)} л/100 км '
            '(${fuelLiters.toStringAsFixed(1)} л на ${distKm.toStringAsFixed(0)} км).',
          );
        }
      }
    } else if (isWorks) {
      if (works.isEmpty) {
        buf.writeln('За период ${period.label} нет записей по работам/сервису.');
      } else {
        buf.writeln('Работы ${period.label} (первые ${works.length > 10 ? 10 : works.length}):');
        for (final line in works.take(10)) {
          buf.writeln('- $line');
        }
        if (repairsCost > 0) buf.writeln('Итого по работам: ${_fmtRub(repairsCost)}');
      }
    } else {
      return false;
    }

    if (!mounted) return true;
    setState(() {
      _messages.add(ChatMessage.ai(buf.toString().trim(), emotion: ChatMessageEmotion.care));
    });
    _schedulePersistChat();
    await _speakResponse(buf.toString().trim());
    return true;
  }

  void _emitExpenseRecordedChatReply(
    String text, {
    String? actionLabel,
    String? actionType,
  }) {
    if (!mounted) return;
    setState(() {
      _messages.add(
        ChatMessage.ai(
          text,
          emotion: ChatMessageEmotion.joy,
          actionLabel: actionLabel,
          actionType: actionType,
        ),
      );
    });
    _scrollToBottom();
    _schedulePersistChat();
  }

  static ChatMessageEmotion? _emotionForExpenseActions(
    ChatMessageEmotion? emotion,
    List<Map<String, dynamic>> actions,
  ) {
    if (emotion != ChatMessageEmotion.alert &&
        emotion != ChatMessageEmotion.warning) {
      return emotion;
    }
    final recordsExpense = actions.any((a) {
      final type = a['type'] as String? ?? '';
      return type == 'add_expense' || type == 'add_repair';
    });
    return recordsExpense ? ChatMessageEmotion.joy : emotion;
  }

  void _clearPendingEntry() {
    _pendingEntryKind = null;
    _pendingCategoryId = null;
    _pendingComponentId = null;
    _pendingServiceName = null;
    _pendingCarId = null;
    _draftOp = '';
    _rememberDraft();
  }

  void _clearParkedEntry() {
    _parkedEntryKind = null;
    _parkedCategoryId = null;
    _parkedComponentId = null;
    _parkedServiceName = null;
    _parkedCarId = null;
    _parkedOp = '';
    _rememberDraft();
  }

  void _parkPendingEntry() {
    if (_pendingEntryKind == null) return;
    _parkedEntryKind = _pendingEntryKind;
    _parkedCategoryId = _pendingCategoryId;
    _parkedComponentId = _pendingComponentId;
    _parkedServiceName = _pendingServiceName;
    _parkedCarId = _pendingCarId;
    _parkedOp = _draftOp;
    _clearPendingEntry();
  }

  void _restoreParkedEntry() {
    _pendingEntryKind = _parkedEntryKind;
    _pendingCategoryId = _parkedCategoryId;
    _pendingComponentId = _parkedComponentId;
    _pendingServiceName = _parkedServiceName;
    _pendingCarId = _parkedCarId;
    _draftOp = _parkedOp;
    _clearParkedEntry();
  }

  String _ensureDraftOp() {
    if (_draftOp.isEmpty) {
      _draftOp = 'op${_car.id}${DateTime.now().microsecondsSinceEpoch}';
    }
    return _draftOp;
  }

  ActionDraft? _draftOf({
    required String? kind,
    required String op,
    String? categoryId,
    String? componentId,
    String? serviceName,
  }) {
    if (kind == null || kind.isEmpty || op.isEmpty) return null;
    return ActionDraft(
      kind: kind,
      op: op,
      categoryId: categoryId,
      componentId: componentId,
      serviceName: serviceName,
    );
  }

  Future<void> _persistActionDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await ActionDraftStore.write(
      prefs,
      ActionDraftSnapshot(
        carId: _car.id,
        pending: _draftOf(
          kind: _pendingEntryKind,
          op: _draftOp,
          categoryId: _pendingCategoryId,
          componentId: _pendingComponentId,
          serviceName: _pendingServiceName,
        ),
        parked: _draftOf(
          kind: _parkedEntryKind,
          op: _parkedOp,
          categoryId: _parkedCategoryId,
          componentId: _parkedComponentId,
          serviceName: _parkedServiceName,
        ),
      ),
    );
  }

  Future<void> _loadActionDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final snap = await ActionDraftStore.load(prefs, _car.id);
    if (!mounted || snap == null) return;
    final pending = snap.pending;
    final parked = snap.parked;
    setState(() {
      if (pending != null) {
        _pendingEntryKind = pending.kind;
        _pendingCategoryId = pending.categoryId;
        _pendingComponentId = pending.componentId;
        _pendingServiceName = pending.serviceName;
        _pendingCarId = _car.id;
        _draftOp = pending.op;
      }
      if (parked != null) {
        _parkedEntryKind = parked.kind;
        _parkedCategoryId = parked.categoryId;
        _parkedComponentId = parked.componentId;
        _parkedServiceName = parked.serviceName;
        _parkedCarId = _car.id;
        _parkedOp = parked.op;
      }
    });
  }

  void _rememberDraft() {
    unawaited(_persistActionDraft());
  }

  bool _claimWrite(String fingerprint) {
    final now = DateTime.now();
    if (_writeOnce.isDuplicate(fingerprint, now)) return false;
    _writeOnce.remember(fingerprint, now);
    return true;
  }

  String _resumeAsk(String? kind) {
    if (kind == 'fuel') {
      return 'Возвращаюсь к заправке. Сколько литров или на какую сумму?';
    }
    if (kind == 'expense') {
      return 'Возвращаюсь к расходу. На какую сумму записать?';
    }
    return 'Возвращаюсь к записи. На какую сумму?';
  }

  void _armPendingEntry({
    required String kind,
    String? categoryId,
    String? componentId,
    String? serviceName,
  }) {
    _pendingEntryKind = kind;
    _pendingCategoryId = categoryId;
    _pendingComponentId = componentId;
    _pendingServiceName = serviceName;
    _pendingCarId = _car.id;
    _ensureDraftOp();
    _rememberDraft();
  }

  String _wroteVerb() => _bondCarFemale ? 'Записала' : 'Записал';

  Future<void> _sayEntryReply(
    String reply, {
    String? actionLabel,
    String? actionType,
  }) async {
    _emitExpenseRecordedChatReply(
      reply,
      actionLabel: actionLabel,
      actionType: actionType,
    );
    await _speakResponse(reply);
  }

  String _todayDdMmYyyy() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
  }

  Future<bool> _saveFuelRecord({
    required int amountRub,
    required double liters,
    required String note,
  }) async {
    final op = _ensureDraftOp();
    if (await AppContextService.hasExpenseId(_car.id, 'fuel', op)) return false;
    final fingerprint = 'fuel|${_car.id}|$amountRub|$liters|${_todayDdMmYyyy()}';
    if (!_claimWrite(fingerprint)) return false;
    try {
      await _applyActions([
      {
        'type': 'add_expense',
        'data': {
          'categoryId': 'fuel',
          'date': _todayDdMmYyyy(),
          'amountRub': amountRub,
          'note': note.isEmpty ? 'Заправка' : note,
          'op': op,
          if (liters > 0) 'volumeLiters': liters,
        },
      },
    ]);
      return true;
    } catch (e) {
      _writeOnce.forget(fingerprint);
      rethrow;
    }
  }

  Future<bool> _saveCategoryExpense({
    required String categoryId,
    required int amountRub,
    required String note,
  }) async {
    final op = _ensureDraftOp();
    if (await AppContextService.hasExpenseId(_car.id, categoryId, op)) return false;
    final fingerprint = 'expense|${_car.id}|$categoryId|$amountRub|${_todayDdMmYyyy()}';
    if (!_claimWrite(fingerprint)) return false;
    try {
      await _applyActions([
      {
        'type': 'add_expense',
        'data': {
          'categoryId': categoryId,
          'date': _todayDdMmYyyy(),
          'amountRub': amountRub,
          'note': note,
          'op': op,
        },
      },
    ]);
      return true;
    } catch (e) {
      _writeOnce.forget(fingerprint);
      rethrow;
    }
  }

  Future<bool> _saveRepairRecord({
    required String serviceName,
    required int amountRub,
    String? componentId,
  }) async {
    final op = _ensureDraftOp();
    if (await AppContextService.hasRepairId(_car.id, op)) return false;
    final fingerprint =
        'repair|${_car.id}|$serviceName|$amountRub|${_todayDdMmYyyy()}';
    if (!_claimWrite(fingerprint)) return false;
    try {
    final note = '$serviceName (локальная запись)';
    final actions = <Map<String, dynamic>>[
      {
        'type': 'add_repair',
        'data': {
          'op': op,
          'date': _todayDdMmYyyy(),
          'mileage': _car.currentMileage,
          'station': 'СТО',
          'services': [
            {'name': serviceName, 'cost': amountRub},
          ],
          'cost': amountRub,
          'note': note,
        },
      },
      {
        'type': 'add_expense',
        'data': {
          'categoryId': 'maintenance',
          'date': _todayDdMmYyyy(),
          'amountRub': amountRub,
          'note': note,
        },
      },
    ];
    if (componentId != null &&
        AppConstants.serviceComponentIds.contains(componentId)) {
      actions.add({
        'type': 'update_service',
        'data': {
          'component': componentId,
          'mileage': _car.currentMileage,
        },
      });
    }
    await _applyActions(actions, userMessage: serviceName);
      return true;
    } catch (e) {
      _writeOnce.forget(fingerprint);
      rethrow;
    }
  }

  Future<bool> _continuePendingEntry(String text) async {
    if (_pendingEntryKind == null || _pendingCarId != _car.id) {
      if (_pendingCarId != null && _pendingCarId != _car.id) {
        _clearPendingEntry();
      }
      if (_parkedEntryKind != null && _parkedCarId == _car.id) {
        if (ConversationIntelligence.isDecline(text) ||
            ConversationIntelligence.isUnsure(text)) {
          _clearParkedEntry();
          await _sayEntryReply('Хорошо, ничего не записываю.');
          return true;
        }
        if (ChatIntent.wantsDraftResume(text)) {
          final kind = _parkedEntryKind;
          _restoreParkedEntry();
          await _sayEntryReply(_resumeAsk(kind));
          return true;
        }
      }
      return false;
    }
    if (ChatIntent.wantsDraftResume(text)) {
      await _sayEntryReply(_resumeAsk(_pendingEntryKind));
      return true;
    }
    if (ChatIntent.isNewTopic(text)) {
      if (ChatIntent.hasExpenseWriteVerb(text) ||
          ChatIntent.isPlanOrReminder(text)) {
        _clearPendingEntry();
        _clearParkedEntry();
      } else {
        _parkPendingEntry();
      }
      return false;
    }
    if (ConversationIntelligence.isDecline(text)) {
      _clearPendingEntry();
      await _sayEntryReply('Хорошо, ничего не записываю.');
      return true;
    }
    if (ConversationIntelligence.isUnsure(text)) {
      _clearPendingEntry();
      await _sayEntryReply(
        'Тогда оставим это на потом. В журнал ничего не добавляю.',
      );
      return true;
    }
    if (ConversationIntelligence.isBareAgreement(text)) {
      await _sayEntryReply(
        'Скажи литры или сумму. Одного согласия мало, запись я не создаю.',
      );
      return true;
    }
    if (ConversationIntelligence.isConversationalFollowUp(text)) {
      return false;
    }
    final quantity = ChatIntent.parseQuantity(text);
    if (quantity.isEmpty && !ChatIntent.looksLikeQuantityAttempt(text)) {
      _parkPendingEntry();
      return false;
    }
    final kind = _pendingEntryKind!;
    if (kind == 'fuel') {
      final liters = quantity.liters ??
          ((quantity.bare != null && quantity.bare! <= 150)
              ? quantity.bare!.toDouble()
              : 0);
      final rubles = quantity.rubles ??
          ((quantity.bare != null && quantity.bare! > 150)
              ? quantity.bare
              : null);
      if (liters <= 0 && (rubles == null || rubles <= 0)) {
        await _sayEntryReply(
          'Сколько литров или на какую сумму? Пока ничего не записываю.',
        );
        return true;
      }
      final saved = await _saveFuelRecord(
        amountRub: rubles ?? 0,
        liters: liters.toDouble(),
        note: 'Заправка',
      );
      _clearPendingEntry();
      if (!saved) {
        await _sayEntryReply(
          'Такую заправку я уже ${_bondCarFemale ? "записала" : "записал"}. Вторую такую же не создаю.',
        );
        return true;
      }
      if (!mounted) return true;
      final litersPart = liters > 0
          ? '${liters.toStringAsFixed(liters.truncateToDouble() == liters ? 0 : 1)} л'
          : '';
      final moneyPart = (rubles != null && rubles > 0) ? '$rubles ₽' : '';
      final detail = [
        if (litersPart.isNotEmpty) litersPart,
        if (moneyPart.isNotEmpty) moneyPart,
      ].join(', ');
      final missing = (rubles == null || rubles <= 0)
          ? ' Сумму пока не ${_bondCarFemale ? "указала" : "указал"}.'
          : '';
      await _sayEntryReply(
        '${_wroteVerb()} заправку: $detail.$missing Смотри в «Экономика → Топливо».',
        actionLabel: 'Открыть экономику',
        actionType: 'open_economy',
      );
      return true;
    }
    final rubles = quantity.rubles ?? quantity.bare;
    if (rubles == null || rubles <= 0) {
      await _sayEntryReply(
        'На какую сумму записать? Пока ничего не сохраняю.',
      );
      return true;
    }
    if (kind == 'expense') {
      final categoryId = _pendingCategoryId ?? 'other';
      final saved = await _saveCategoryExpense(
        categoryId: categoryId,
        amountRub: rubles,
        note: text.trim(),
      );
      _clearPendingEntry();
      if (!saved) {
        await _sayEntryReply(
          'Такой расход я уже ${_bondCarFemale ? "записала" : "записал"}. Второй такой же не создаю.',
        );
        return true;
      }
      if (!mounted) return true;
      await _sayEntryReply(
        '${_wroteVerb()} расход: $rubles ₽. Смотри в «Экономика».',
        actionLabel: 'Открыть экономику',
        actionType: 'open_economy',
      );
      return true;
    }
    final serviceName = _pendingServiceName ?? 'Обслуживание';
    final saved = await _saveRepairRecord(
      serviceName: serviceName,
      amountRub: rubles,
      componentId: _pendingComponentId,
    );
    _clearPendingEntry();
    if (!saved) {
      await _sayEntryReply(
        'Такую запись я уже ${_bondCarFemale ? "сохранила" : "сохранил"}. Вторую такую же не создаю.',
      );
      return true;
    }
    if (!mounted) return true;
    await _sayEntryReply(
      '${_wroteVerb()}: $serviceName на $rubles ₽. Смотри «Историю» и «Обслуживание».',
      actionLabel: 'Открыть историю',
      actionType: 'open_history',
    );
    return true;
  }

  Future<bool> _maybeHandleLocalServiceAndExpenseEntry(String text) async {
    final lower = text.toLowerCase().replaceAll('\u00A0', ' ').trim();
    if (lower.isEmpty) return false;

    if (!ChatIntent.isEconomyEntryRequest(text) &&
        !ChatIntent.needsFullAiCommand(text)) {
      return false;
    }

    int? parseAmountRub() => extractExpenseAmountRubFromText(lower);

    double? parseLiters() {
      final m = RegExp(
        r'(\d{1,3}(?:[.,]\d{1,2})?)\s*(л|l|литр)',
        caseSensitive: false,
      ).firstMatch(lower);
      if (m == null) return null;
      return double.tryParse((m.group(1) ?? '').replaceAll(',', '.'));
    }

    // Заправка → топливо + запись в refuels. Без суммы не уходим в обслуживание.
    if (ChatIntent.isFuelEntryContext(text)) {
      final quantity = ChatIntent.parseQuantity(text);
      var amountRub = parseAmountRub() ?? quantity.rubles;
      final parsedLiters = parseLiters() ?? quantity.liters ?? 0;
      final bare = quantity.bare;
      if ((amountRub == null || amountRub <= 0) &&
          bare != null &&
          bare > 150) {
        amountRub = bare;
      }
      final liters = parsedLiters > 0
          ? parsedLiters
          : (bare != null && bare <= 150 && (amountRub == null || amountRub <= 0)
              ? bare.toDouble()
              : 0.0);
      if ((amountRub == null || amountRub <= 0) && liters <= 0) {
        _armPendingEntry(kind: 'fuel');
        await _sayEntryReply(
          'Конечно. Сколько литров залил или на какую сумму? Пока ничего не записываю.',
        );
        return true;
      }
      var note = text.trim();
      note = note.replaceAll(
        RegExp(
          r'\b(запиши|внеси|отметь|добавь|заправк|расходы)\b',
          caseSensitive: false,
        ),
        ' ',
      );
      note = note.replaceAll(RegExp(r'[\-—:,]+'), ' ');
      note = note.replaceAll(RegExp(r'\s+'), ' ').trim();
      final saved = await _saveFuelRecord(
        amountRub: amountRub ?? 0,
        liters: liters,
        note: note,
      );
      _clearPendingEntry();
      if (!saved) {
        await _sayEntryReply(
          'Такую заправку я уже ${_bondCarFemale ? "записала" : "записал"}. Вторую такую же не создаю.',
        );
        return true;
      }
      if (!mounted) return true;
      final bits = <String>[
        if (liters > 0)
          '${liters.toStringAsFixed(liters.truncateToDouble() == liters ? 0 : 1)} л',
        if (amountRub != null && amountRub > 0) '$amountRub ₽',
      ];
      final sumNote = (amountRub == null || amountRub <= 0)
          ? ' Сумму пока не ${_bondCarFemale ? "указала" : "указал"}.'
          : '';
      await _sayEntryReply(
        '${_wroteVerb()} заправку: ${bits.join(', ')}.$sumNote Смотри в «Экономика → Топливо».',
        actionLabel: 'Открыть экономику',
        actionType: 'open_economy',
      );
      return true;
    }

    // Штрафы, ОСАГО, парковка и т.д. без визита в сервис.
    final econCategory = ChatIntent.economyCategoryFromText(text);
    if (econCategory != null &&
        econCategory != 'fuel' &&
        !ChatIntent.isServiceMaintenanceEntry(text)) {
      var amountRub = parseAmountRub() ?? ChatIntent.parseQuantity(text).rubles;
      if (amountRub == null || amountRub <= 0) {
        _armPendingEntry(kind: 'expense', categoryId: econCategory);
        await _sayEntryReply(
          'Конечно. На какую сумму записать? Пока ничего не сохраняю.',
        );
        return true;
      }

      final now = DateTime.now();
      final todayStr =
          '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
      await _applyActions([
        {
          'type': 'add_expense',
          'data': {
            'categoryId': econCategory,
            'date': todayStr,
            'amountRub': amountRub,
            'note': text.trim(),
          },
        },
      ]);
      if (!mounted) return true;
      final catLabel = {
        'insurance': 'Страховка',
        'parking': 'Парковка',
        'toll_roads': 'Платные дороги',
        'taxes': 'Налоги',
        'fines': 'Штрафы',
        'wash': 'Мойка',
      }[econCategory] ?? 'Расход';
      final reply = 'Записал $catLabel: $amountRub ₽. Смотри в «Экономика».';
      _emitExpenseRecordedChatReply(
        reply,
        actionLabel: 'Открыть экономику',
        actionType: 'open_economy',
      );
      await _speakResponse(reply);
      return true;
    }

    // «Запиши расходы / внеси трату» без категории — уточняем, не GPT.
    final bareExpenseAsk = ChatIntent.hasExpenseWriteVerb(text) &&
        !ChatIntent.isServiceMaintenanceEntry(text) &&
        (lower.contains('расход') ||
            lower.contains('трату') ||
            lower.contains('траты') ||
            lower.contains('трата') ||
            lower.contains('затрат')) &&
        !lower.contains('ремонт') &&
        !lower.contains('замен');
    if (bareExpenseAsk) {
      var amountRub = parseAmountRub() ?? ChatIntent.parseQuantity(text).rubles;
      if (amountRub == null || amountRub <= 0) {
        _armPendingEntry(kind: 'expense', categoryId: 'other');
        await _sayEntryReply(
          'Конечно. Что записать — мойка, штраф, парковка, страховка — '
          'и на какую сумму? Пока ничего не сохраняю.',
          actionLabel: 'Открыть экономику',
          actionType: 'open_economy',
        );
        return true;
      }
      await _applyActions([
        {
          'type': 'add_expense',
          'data': {
            'categoryId': 'other',
            'date': _todayDdMmYyyy(),
            'amountRub': amountRub,
            'note': text.trim(),
          },
        },
      ]);
      if (!mounted) return true;
      await _sayEntryReply(
        '${_wroteVerb()} расход: $amountRub ₽. Смотри в «Экономика».',
        actionLabel: 'Открыть экономику',
        actionType: 'open_economy',
      );
      return true;
    }

    // Замена / факт замены / просьба записать в журнал сервиса.
    final hasChangeVerb = ChatIntent.hasExpenseWriteVerb(text) ||
        lower.contains('замен') ||
        lower.contains('поменял') ||
        lower.contains('сменил');
    if (!hasChangeVerb) {
      // localServiceExpense без распознанной категории — не отдаём GPT.
      if (ChatIntent.isEconomyEntryRequest(text) ||
          ChatIntent.needsFullAiCommand(text)) {
        _armPendingEntry(kind: 'expense', categoryId: 'other');
        await _sayEntryReply(
          'Уточни, что записать и на какую сумму — например '
          '«мойка 500» или «замена масла 3000». Пока ничего не сохраняю.',
          actionLabel: 'Открыть экономику',
          actionType: 'open_economy',
        );
        return true;
      }
      return false;
    }

    // Определяем компонент по ключевым словам
    String? componentId;
    String serviceName = 'Обслуживание';

    void hit(String id, String name, List<String> keys) {
      if (componentId != null) return;
      for (final k in keys) {
        if (lower.contains(k)) {
          componentId = id;
          serviceName = name;
          return;
        }
      }
    }

    // Порядок важен: узкие фразы раньше широких (АКПП vs «масло», тормозная жидкость vs колодки).
    hit('brake_fluid', 'Замена тормозной жидкости', [
      'тормозн жид',
      'тормозной жид',
      'тормозную жид',
      'тормозная жид',
      'жидкост тормоз',
      'тормозн жидкост',
      'brake fluid',
    ]);
    hit('brakes', 'Замена тормозных колодок', ['колодк', 'тормозн колод', 'pads', 'колодок', 'колодки']);
    hit('timing_belt', 'Замена ремней/цепей и роликов', ['грм', 'ремень грм', 'цепь грм', 'timing belt', 'цепь']);
    hit('accessory_belt', 'Замена ремня навесного оборудования', [
      'ремень навес',
      'ремень генератора',
      'поликлиновый',
      'приводной ремень',
      'accessory belt',
    ]);
    hit('atf', 'Замена масла коробки передач', [
      'акпп',
      'atf',
      'вариат',
      'cvt',
      'робот',
      'коробк',
      'кпп',
      'трансмис',
      'dsg',
      'масло коробки',
    ]);
    hit('power_steering', 'Замена жидкости ГУР', [
      'гур',
      'эур',
      'рулевой усилит',
      'power steering',
    ]);
    hit('coolant', 'Замена антифриза', ['антифриз', 'охлаждающ', 'coolant', 'тосол']);
    hit('oil', 'Замена масла двигателя', ['масл', 'oil']);
    hit('air_filter', 'Замена воздушного фильтра', ['воздушн фильтр', 'воздушный фильтр', 'air filter']);
    hit('cabin_filter', 'Замена салонного фильтра', ['салонн фильтр', 'салонный фильтр', 'кабин', 'cabin filter']);
    hit('fuel_filter', 'Замена топливного фильтра', ['топливн фильтр', 'топливный фильтр', 'fuel filter']);
    hit('tires', 'Замена шин', ['шин', 'резин', 'покрышек']);
    hit('wipers', 'Замена дворников', ['дворник', 'щетк', 'щётк', 'стеклоочист', 'wiper']);
    hit('spark_plugs', 'Замена свечей', ['свеч', 'spark plug', 'накал']);
    hit('battery', 'Замена аккумулятора', ['аккумулятор', 'акб', 'battery', 'батаре']);
    hit('brake_discs', 'Замена тормозных дисков', ['тормозн диск', 'диск тормоз', 'brake disc']);
    hit('thermostat', 'Замена термостата', ['термостат', 'thermostat']);
    hit('water_pump', 'Замена помпы', ['помп', 'водяной насос', 'насос охлажд', 'water pump']);
    hit('radiator', 'Замена радиатора', ['радиатор', 'radiator']);

    // Если не нашли по хардкоду — пробуем словарь (в т.ч. разговорные названия).
    if (componentId == null) {
      final m = PartsVocab.match(lower);
      if (m != null) {
        componentId = m.$1;
        serviceName = 'Замена: ${m.$2}';
      }
    }

    if (lower.contains('поезд')) {
      await _sayEntryReply(
        'Поездку в журнал обслуживания не записываю. '
        'Если трек уже есть, он в истории на карте. '
        'Новую запись я не ${_bondCarFemale ? "сохранила" : "сохранил"}.',
      );
      return true;
    }
    if (componentId == null && lower.contains('ремонт')) {
      serviceName = 'Ремонт';
    }

    var amountRub = parseAmountRub() ?? ChatIntent.parseQuantity(text).rubles;
    if (amountRub == null || amountRub <= 0) {
      _armPendingEntry(
        kind: 'service',
        componentId: componentId,
        serviceName: serviceName,
      );
      final gen = componentId == null
          ? serviceName.toLowerCase()
          : ServiceComponentMatcher.genitive(componentId!);
      await _sayEntryReply(
        'На какую сумму записать $gen? Пока в журнал ничего не добавляю.',
      );
      return true;
    }

    final now = DateTime.now();
    final todayStr = '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';

    // Неизвестный текст без ремонта — расход на обслуживание, не заправка.
    // «Запиши ремонт» остаётся визитом в историю, а не обычным расходом.
    if ((componentId == null ||
            !AppConstants.serviceComponentIds.contains(componentId)) &&
        serviceName != 'Ремонт') {
      // Вытаскиваем заметку: всё кроме суммы/служебных слов.
      var note = text.trim();
      note = note.replaceAll(
        RegExp(r'\b(запиши|внеси|отметь|в\s*расходы|расходы|цена)\b', caseSensitive: false),
        ' ',
      );
      note = note.replaceAll(RegExp(r'[\-—:,]+'), ' ');
      note = note.replaceAll(RegExp(r'\s+'), ' ').trim();
      await _applyActions([
        {
          'type': 'add_expense',
          'data': {
            'categoryId': 'maintenance',
            'date': todayStr,
            'amountRub': amountRub,
            'note': note.isEmpty ? 'Обслуживание (локальная запись)' : note,
          },
        },
      ]);
      if (!mounted) return true;
      final reply = 'Записал расход на обслуживание: $amountRub ₽.';
      _emitExpenseRecordedChatReply(reply);
      await _speakResponse(reply);
      return true;
    }

    await _applyActions([
      {
        'type': 'add_repair',
        'data': {
          'date': todayStr,
          'mileage': _car.currentMileage,
          'station': 'СТО',
          'services': [
            {'name': serviceName, 'cost': amountRub},
          ],
          'cost': amountRub,
          'note': '$serviceName (локальная запись)',
        }
      },
      {
        'type': 'add_expense',
        'data': {
          'categoryId': 'maintenance',
          'date': todayStr,
          'amountRub': amountRub,
          'note': '$serviceName (локальная запись)',
        }
      },
      if (componentId != null &&
          AppConstants.serviceComponentIds.contains(componentId))
        {
          'type': 'update_service',
          'data': {
            'component': componentId,
            'date': todayStr,
            'mileage': _car.currentMileage,
            'amountRub': amountRub,
            'station': 'СТО',
            'note': '$serviceName (локальная запись)',
          }
        },
    ]);

    if (!mounted) return true;
    final reply =
        'Записал: $serviceName на $amountRub ₽. Смотри «История», «Экономика» и «Обслуживание».';
    _emitExpenseRecordedChatReply(
      reply,
      actionLabel: 'Открыть экономику',
      actionType: 'open_economy',
    );
    await _speakResponse(reply);
    return true;
  }

  ChatMessage _deliveryChat({
    required bool transportOk,
    required bool reachedDevice,
    required String action,
    required String fail,
    bool viaSms = false,
  }) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isDemoAccount && transportOk) {
      return ChatMessage.ai(
        '$action\n\nВ демо команда принята локально, без сервера и трекера.',
        emotion: ChatMessageEmotion.joy,
      );
    }
    if (transportOk && viaSms && !reachedDevice) {
      return ChatMessage.ai(
        '$action\n\nSMS открыто. Пока блок не ответит, команда не считается доставленной.',
        emotion: ChatMessageEmotion.warning,
        topic: FeedTopic.control,
        feedType: FeedType.event,
        source: 'command',
        expiresAt: DateTime.now().add(const Duration(minutes: 8)),
      );
    }
    final delivery = CommandDelivery.feedback(
      transportOk: transportOk,
      reachedDevice: reachedDevice,
      action: action,
      fail: fail,
    );
    final emotion = delivery.tone == 'joy'
        ? ChatMessageEmotion.joy
        : delivery.tone == 'warning'
            ? ChatMessageEmotion.warning
            : ChatMessageEmotion.alert;
    return ChatMessage.ai(
      delivery.text,
      emotion: emotion,
      topic: FeedTopic.control,
      feedType: FeedType.event,
      source: 'command',
      expiresAt: DateTime.now().add(const Duration(minutes: 8)),
    );
  }

  void _addCommandDelivery({
    required bool transportOk,
    required bool reachedDevice,
    required bool viaSms,
    required String action,
    required String fail,
    int? commandId,
    String? remoteCommand,
  }) {
    if (!transportOk && _remoteCommandUserNotified) {
      _remoteCommandUserNotified = false;
      unawaited(_refreshDriveSheet());
      return;
    }
    _remoteCommandUserNotified = false;
    final message = _deliveryChat(
      transportOk: transportOk,
      reachedDevice: reachedDevice,
      viaSms: viaSms,
      action: action,
      fail: fail,
    );
    setState(() => _messages.add(message));
    _scrollToBottom();
    _schedulePersistChat();
    unawaited(_refreshDriveSheet());
    unawaited(_speakResponse(message.text));
    // Демо без телематики: запуск считается состоявшимся сразу.
    if (Provider.of<AuthProvider>(context, listen: false).isDemoAccount &&
        CommandDelivery.isEngineStartAction(action)) {
      _expireStaleControlFeedPosts(includeFailures: true);
    }
    if (transportOk && !viaSms && !reachedDevice && commandId != null && commandId > 0) {
      unawaited(_watchCommandAck(
        messageId: message.id,
        commandId: commandId,
        action: action,
        fail: fail,
        remoteCommand: remoteCommand,
      ));
    }
  }

  void _replaceCommandDelivery(String messageId, String text, ChatMessageEmotion emotion) {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index < 0 || !mounted) return;
    final old = _messages[index];
    if (old.text == text && old.emotion == emotion) return;
    // Уже снятый статус запуска не воскрешаем ответом блока.
    if (old.expiresAt != null && !DateTime.now().isBefore(old.expiresAt!)) {
      return;
    }
    setState(() {
      _messages[index] = old.copyWith(text: text, emotion: emotion);
    });
    _schedulePersistChat();
    unawaited(_refreshDriveSheet());
  }

  bool _isEngineStartRemoteCommand(String? command) {
    final c = (command ?? '').trim().toLowerCase();
    if (c.isEmpty) return CommandDelivery.isEngineStartAction('');
    return c == 'start' || c.startsWith('hot');
  }

  bool _isUrgentRemoteCommand(String? command) =>
      CommandDelivery.isUrgentRemoteCommand(command);

  /// Пока экран открыт, ждём ответ прибора и обновляем тот же пузырь.
  /// Запуск ждёт [CommandDelivery.engineAckWait], затем SMS сам.
  Future<void> _watchCommandAck({
    required String messageId,
    required int commandId,
    required String action,
    required String fail,
    String? remoteCommand,
  }) async {
    if (!_watchedCommandIds.add(commandId)) return;
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    var announcedSent = false;
    final startedAt = DateTime.now();
    final limit = _isEngineStartRemoteCommand(remoteCommand)
        ? CommandDelivery.engineAckWait
        : CommandDelivery.onlineWait;
    try {
      for (var i = 0; i < 120; i++) {
        if (DateTime.now().difference(startedAt) >= limit) {
          break;
        }
        // Первые ~1 мин — чаще (live TCP), дальше реже до лимита 5 мин.
        final delaySec = i < 30 ? 2 : 5;
        await Future.delayed(Duration(seconds: delaySec));
        if (!mounted) return;
        Map<String, dynamic> status;
        try {
          status = await api.getTelemetryCommandStatus(_car.id, commandId);
        } catch (_) {
          continue;
        }
        if (!mounted) return;
        final name = (status['status'] ?? '').toString();
        if (name == 'responded' || status['reached_device'] == true) {
          final delivery = CommandDelivery.feedback(
            transportOk: true,
            reachedDevice: true,
            action: action,
            fail: fail,
          );
          _replaceCommandDelivery(messageId, delivery.text, ChatMessageEmotion.joy);
          _scrollToBottom();
          return;
        }
        if (name == 'failed') {
          final delivery = CommandDelivery.feedback(
            transportOk: false,
            reachedDevice: false,
            action: action,
            fail: fail,
          );
          _replaceCommandDelivery(messageId, delivery.text, ChatMessageEmotion.alert);
          return;
        }
        if (name == 'sent' && !announcedSent) {
          announcedSent = true;
          final delivery = CommandDelivery.awaitingDevice(action: action);
          _replaceCommandDelivery(
            messageId,
            delivery.text,
            ChatMessageEmotion.warning,
          );
        }
      }
      if (!mounted) return;
      final phone = _car.phoneNumber.trim();
      final cmd = (remoteCommand ?? '').trim();
      final offerSms = phone.isNotEmpty &&
          cmd.isNotEmpty &&
          _isUrgentRemoteCommand(cmd);
      if (offerSms && _isEngineStartRemoteCommand(cmd)) {
        await _sendUrgentCommandViaSms(
          cmd,
          commandId: commandId,
          prompt: CommandDelivery.engineSmsAfterSilentTcp(),
        );
      } else if (offerSms) {
        final offer = CommandDelivery.smsOfferAfterWait(action: action);
        setState(() {
          _messages.add(ChatMessage.ai(
            offer,
            emotion: ChatMessageEmotion.warning,
            actionLabel: 'Отправить SMS',
            actionType: 'send_sms_command',
            actionUrl: cmd,
          ));
        });
        _scrollToBottom();
        _schedulePersistChat();
        unawaited(_speakResponse(offer));
      }
    } finally {
      _watchedCommandIds.remove(commandId);
    }
  }

  int? _commandIdOf(Map<String, dynamic> res) {
    final rawId = res['command_id'];
    if (rawId is int) return rawId;
    if (rawId is num) return rawId.toInt();
    return int.tryParse('${rawId ?? ''}');
  }

  /// Сначала пытаемся отправить команду по TCP на наш сервер.
  /// Если не получилось (нет связи) — предлагаем отправить SMS и открываем SMS-приложение только после согласия.
  /// [reachedDevice] становится true только при явном подтверждении блока.
  Future<({bool ok, bool queued, bool reachedDevice, bool viaSms, int? commandId})>
      _sendCommandPreferTcpThenMaybeSms(String command) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    _remoteCommandUserNotified = false;
    if (auth.isDemoAccount) {
      unawaited(_noteEngineCommandSent(command));
      return (
        ok: true,
        queued: false,
        reachedDevice: true,
        viaSms: false,
        commandId: null,
      );
    }
    if (auth.isFreeTier || !FeatureFlags.carHasTracker(_car)) {
      if (mounted) {
        setState(() {
          _messages.add(ChatMessage.ai(
            'Дистанционные команды доступны после подключения телематического трекера. '
            'В режиме Free приложение работает как ежедневник автомобиля.',
            emotion: ChatMessageEmotion.care,
            actionLabel: 'Возможности трекера',
            actionType: 'open_tracker_benefits',
          ));
        });
        _scrollToBottom();
        _schedulePersistChat();
        _remoteCommandUserNotified = true;
      }
      return (ok: false, queued: false, reachedDevice: false, viaSms: false, commandId: null);
    }
    final api = auth.apiService;

    try {
      final res = await api.sendTelemetryCommand(_car.id, command);
      final sentViaGateway = res['sent_via_gateway'] == true;
      final queued = res['queued'] == true && !sentViaGateway;
      // «sent» — байты ушли в сокет, это ещё не ответ блока.
      // Иначе чат пишет «дошла», и запуск молча ждёт, если прошивка пакет не взяла.
      final reachedDevice = res['device_ack'] == true ||
          res['delivered'] == true ||
          res['status']?.toString() == 'responded';
      // «На связи» на главной — свежая точка, не факт, что сокет принял команду.
      // Если байты не ушли, SMS сразу, не ждём следующий пинг трекера.
      final preferSms = res['prefer_sms'] == true ||
          (_isUrgentRemoteCommand(command) && queued && !reachedDevice);
      unawaited(_noteEngineCommandSent(command));
      if (preferSms) {
        final sms = await _sendUrgentCommandViaSms(
          command,
          commandId: _commandIdOf(res),
        );
        if (sms != null) return sms;
      }
      return (
        ok: true,
        queued: queued,
        reachedDevice: reachedDevice,
        viaSms: false,
        commandId: _commandIdOf(res),
      );
    } catch (_) {
      // TCP не удалось — для экстренных сразу SMS, иначе спрашиваем.
    }

    if (_isUrgentRemoteCommand(command)) {
      final sms = await _sendUrgentCommandViaSms(command);
      if (sms != null) return sms;
      return (ok: false, queued: false, reachedDevice: false, viaSms: false, commandId: null);
    }

    final phone = _car.phoneNumber.trim();
    if (phone.isEmpty) {
      return (ok: false, queued: false, reachedDevice: false, viaSms: false, commandId: null);
    }

    // Снимаем «печатает…», иначе диалог SMS не виден под индикатором загрузки.
    if (mounted && _isLoading) {
      setState(() => _isLoading = false);
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Нет связи по TCP'),
        content: const Text('Попробовать отправить команду по SMS?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Отправить SMS'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return (ok: false, queued: false, reachedDevice: false, viaSms: false, commandId: null);
    }
    await _sendSmsCommand(command);
    unawaited(_noteEngineCommandSent(command));
    return (ok: true, queued: false, reachedDevice: false, viaSms: true, commandId: null);
  }

  double? _telemetryDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v == null) return null;
    return double.tryParse(v.toString().trim().replaceAll(',', '.'));
  }

  Future<void> _rememberWarmupTargetForCommand(String command) async {
    if (command.startsWith('dtm:')) return;
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${_car.id}_warmup_target_c';
    if (command == 'stop' || command == 'stopkeep') {
      await prefs.remove(key);
      if (mounted) {
        setState(() {
          _insightTargetReachedAnnounced = false;
          _insightWarmingAnnounced = false;
          _insightEngineUpAnnounced = false;
        });
      }
      return;
    }
    if (command == 'start') {
      await prefs.remove(key);
      if (mounted) {
        setState(() {
          _insightTargetReachedAnnounced = false;
          _insightWarmingAnnounced = false;
        });
      }
      return;
    }
    int? target;
    if (command == 'hotkeep15') {
      target = 15;
    } else {
      final hot = RegExp(r'^hot(\d+)$').firstMatch(command);
      target = hot == null ? null : int.tryParse(hot.group(1)!);
    }
    if (target == null) return;
    await prefs.setInt(key, target);
    if (mounted) {
      setState(() {
        _insightTargetReachedAnnounced = false;
        _insightWarmingAnnounced = false;
      });
    }
  }

  Duration _telemetryAlertRepeatInterval(ChatMessageEmotion emo) {
    return emo == ChatMessageEmotion.alert
        ? _kTelemetryAlertRepeat
        : _kTelemetryWarningRepeat;
  }

  ChatMessage _buildTelemetryAlertMessage(
    String msg,
    ChatMessageEmotion emo, {
    String? alertKey,
  }) {
    if (alertKey != null &&
        (emo == ChatMessageEmotion.alert ||
            emo == ChatMessageEmotion.warning)) {
      return ChatMessage.ai(
        msg,
        emotion: emo,
        actionLabel: 'Понятно, не напоминать',
        actionType: _kDismissTelemetryAlertAction,
        actionUrl: alertKey,
        topic: FeedTopic.state,
        feedType: emo == ChatMessageEmotion.alert
            ? FeedType.criticalWarning
            : FeedType.warning,
        source: 'telemetry',
        eventKey: 'alert:$alertKey',
      );
    }
    return ChatMessage.ai(msg, emotion: emo);
  }

  /// Пороги как в бэкенде (yandex_gpt_service / АКБ и генератор).
  static (String key, String message, ChatMessageEmotion)? _voltageCriticalTriple({
    required double v,
    required int supplyV,
    required bool running,
  }) {
    if (supplyV <= 12) {
      if (!running) {
        if (v < 10.5) {
          return (
            '12_park_a',
            'Критично: при стоянке напряжение ${v.toStringAsFixed(1)} В — АКБ сильно разряжен, нужна зарядка или проверка утечки.',
            ChatMessageEmotion.alert,
          );
        }
        if (v < 11.0) {
          return (
            '12_park_w',
            'Предупреждение: при стоянке ${v.toStringAsFixed(1)} В — аккумулятор разряжен, лучше зарядить или проверить утечку.',
            ChatMessageEmotion.warning,
          );
        }
      } else {
        if (v < 12.0) {
          return (
            '12_run_a',
            'Критично: при работающем двигателе низкое напряжение ${v.toStringAsFixed(1)} В — вероятна проблема зарядки (генератор, ремень, регулятор, клеммы).',
            ChatMessageEmotion.alert,
          );
        }
        if (v < 12.6) {
          return (
            '12_run_w',
            'Предупреждение: при работе ${v.toStringAsFixed(1)} В — возможен слабый заряд от генератора, проверь ремень и генератор.',
            ChatMessageEmotion.warning,
          );
        }
        if (v > 15.2) {
          return (
            '12_hi_a',
            'Критично: очень высокое напряжение ${v.toStringAsFixed(1)} В — риск для АКБ и электроники, проверь регулятор.',
            ChatMessageEmotion.alert,
          );
        }
        if (v > 14.8) {
          return (
            '12_hi_w',
            'Предупреждение: повышенное напряжение ${v.toStringAsFixed(1)} В при работе — возможен перезаряд, проверь регулятор.',
            ChatMessageEmotion.warning,
          );
        }
      }
    } else {
      if (!running) {
        if (v < 21.0) {
          return (
            '24_park_a',
            'Критично: для бортсети 24 В при стоянке ${v.toStringAsFixed(1)} В — сильный разряд, нужна зарядка и диагностика.',
            ChatMessageEmotion.alert,
          );
        }
        if (v < 22.2) {
          return (
            '24_park_w',
            'Предупреждение: для 24 В при стоянке ${v.toStringAsFixed(1)} В — зарядить или проверить систему.',
            ChatMessageEmotion.warning,
          );
        }
      } else {
        if (v < 24.0) {
          return (
            '24_run_a',
            'Критично: при работе для 24 В низкое напряжение ${v.toStringAsFixed(1)} В — вероятна проблема зарядки.',
            ChatMessageEmotion.alert,
          );
        }
        if (v < 25.2) {
          return (
            '24_run_w',
            'Предупреждение: при работе ${v.toStringAsFixed(1)} В для 24 В — проверь генератор и цепи заряда.',
            ChatMessageEmotion.warning,
          );
        }
        if (v > 30.5) {
          return (
            '24_hi_a',
            'Критично: очень высокое напряжение ${v.toStringAsFixed(1)} В (24 В бортсеть) — риск для системы, проверь регулятор.',
            ChatMessageEmotion.alert,
          );
        }
        if (v > 29.6) {
          return (
            '24_hi_w',
            'Предупреждение: повышенное напряжение ${v.toStringAsFixed(1)} В для 24 В — возможен перезаряд.',
            ChatMessageEmotion.warning,
          );
        }
      }
    }
    return null;
  }

  Future<void> _tickChatTelemetryInsights() async {
    if (!mounted || _currentIndex != 0) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isFreeTier) return;
    unawaited(_mergeChatFromStorage());
    final api = auth.apiService;
    if (api.token == null || api.token == 'demo_token' || api.token == 'test2_token') return;
    if (_car.id <= 0) return;

    Map<String, dynamic> sensors;
    try {
      sensors = await TelemetrySnapshotService.fetchMerged(
        api: api,
        carId: _car.id,
      );
    } catch (_) {
      return;
    }

    final inputs = sensors['inputs'] is Map ? Map<String, dynamic>.from(sensors['inputs'] as Map) : <String, dynamic>{};
    final mergedForVoltage = Map<String, dynamic>.from(sensors);
    if (inputs.isNotEmpty) mergedForVoltage['inputs'] = inputs;
    final voltage = CarTelemetryCache.resolveAlertVoltage(mergedForVoltage);
    final cabin = _telemetryDouble(
      inputs['one_wire_temp_1_c'] ??
          inputs['temperature_1wire_1'] ??
          sensors['one_wire_temp_1_c'] ??
          sensors['temperature_1wire_1'],
    );
    final merged = Map<String, dynamic>.from(sensors);
    if (inputs.isNotEmpty) merged['inputs'] = inputs;
    final speed = CarTelemetryCache.resolveSpeed(merged);
    final ignition = CarTelemetryCache.resolveIgnition(merged);
    final (lat, lon) = CarTelemetryCache.resolveCoordinates(merged);

    if (!mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final pointAt = TelemetryTimeUtils.parseUtc(merged['timestamp']);
    final motionSpeed = await CarTelemetryCache.writeMotion(
      carId: _car.id,
      speedKmh: speed,
      ignitionOn: ignition,
      latitude: lat,
      longitude: lon,
      voltage: voltage,
      supplyVoltageV: _car.supplyVoltageV >= 24 ? 24 : 12,
      observedAt: pointAt,
    );
    final speedForAlert = (motionSpeed != null &&
            motionSpeed >= CarTelemetryCache.kTowSpeedKmh)
        ? motionSpeed
        : speed;
    await CarTelemetryCache.persistLastVoltage(
      prefs: prefs,
      carId: _car.id,
      voltage: voltage,
    );

    if (!mounted) return;
    final movement = (prefs.getString('car_${_car.id}_movement_status') ?? '')
        .replaceFirst('Статус:', '')
        .trim();
    final heardAt = TelemetryTimeUtils.parseUtc(
      prefs.getString('car_${_car.id}_last_telemetry_ts'),
    );
    setState(() {
      _hubSpeedKmh = (speedForAlert != null &&
              (speed == null || speedForAlert > speed))
          ? speedForAlert
          : speed;
      _hubMovementLabel = movement;
      _hubIgnitionOn =
          prefs.getBool('car_${_car.id}_last_ignition_on') ?? ignition;
      if (voltage != null) _hubVoltageV = voltage;
      _chatStatusText = TelemetryLink.homeStatus(
        movement: movement,
        kind: TelemetryLink.classify(heardAt, now: DateTime.now()),
        pointAt: heardAt,
        now: DateTime.now(),
      );
    });

    unawaited(_engineRunTick());
    _worldOnMovementLabel(movement);

    await CarBackgroundAlertService.evaluateAndNotify(
      carId: _car.id,
      prefs: prefs,
      sensors: merged,
    );
    if (mounted) {
      setState(() {
        _hubChargeOrTow =
            prefs.getBool('car_${_car.id}_charge_or_tow_live') ?? false;
      });
      await _refreshBondScore();
    }

    // На Home Hub без открытого чата — только телеметрия в полоске, без тяжёлых инсайтов.
    if (!_chatOpen) return;

    final effectiveSpeed = speedForAlert ?? speed;

    final targetC = prefs.getInt('car_${_car.id}_warmup_target_c');

    final toAdd = <(String, ChatMessageEmotion, String?)>[];
    final now = DateTime.now();
    final supplyV = _car.supplyVoltageV >= 24 ? 24 : 12;
    final running = CarTelemetryCache.isRunningConfirmed(
      ignitionOn: ignition,
      prefs: prefs,
      carId: _car.id,
      fallbackSpeedKmh: effectiveSpeed,
      voltage: voltage,
      supplyVoltageV: supplyV,
    );

    await _maybeMorningGreetOnMotion(prefs: prefs, runningNow: running);
    if (running) {
      await CarRoutineEngagementService.markDrivenToday(prefs, _car.id);
    }

    final allowCasual =
        CarRoutineEngagementService.shouldAllowCasualProactive(prefs, _car.id);

    // Движение без явного зажигания + низкое V: без IN1 легко перепутать с «выкл».
    // Движение = признак, что машина «жива»; дальше разделяем зарядку vs эвакуацию.
    final towV = supplyV >= 24 ? 24.5 : 12.5;
    final rawTow = speedForAlert != null &&
        speedForAlert >= CarTelemetryCache.kTowSpeedKmh &&
        !ignition &&
        voltage != null &&
        voltage < towV;
    final towActive = await CarTelemetryCache.updateTowCandidate(
      carId: _car.id,
      rawTowConditions: rawTow,
    );

    if (!towActive) {
      _insightTowWarningAt = null;
      _expireResolvedTowAlerts();
    } else {
      if (_insightTowWarningAt == null ||
          now.difference(_insightTowWarningAt!) > _kTowAlertRepeat) {
        _insightTowWarningAt = now;
        final ownerNear = await CarTelemetryCache.isOwnerNearCar(
          carLat: lat,
          carLon: lon,
        );
        final alertKey = ownerNear == true
            ? 'generator_not_charging'
            : 'tow_evacuation';
        toAdd.add((
          CarTelemetryCache.ambiguousMotionLowVoltageMessage(
            voltage: voltage!,
            ownerNear: ownerNear,
          ),
          ChatMessageEmotion.alert,
          alertKey,
        ));
      }
    }

    // Не дублируем «генератор» через пороги АКБ, если уже есть сообщение про движение+V.
    final skipVoltageTriple = towActive;

    if (voltage != null && !skipVoltageTriple) {
      final triple = _voltageCriticalTriple(v: voltage, supplyV: supplyV, running: running);
      if (triple == null) {
        final prevKey = _insightVoltageInsightKey;
        _insightVoltageInsightAt = null;
        _insightVoltageInsightKey = null;
        await CarTelemetryCache.confirmRunningLowVoltage(
          carId: _car.id,
          rawActive: false,
        );
        if (prevKey != null) {
          await TelemetryAlertPrefs.clearDismiss(_car.id, prevKey);
        }
        _expireResolvedVoltageAlerts();
        unawaited(WidgetDataService.clearVoltageCriticalBanner(_car.id));
      } else {
        final (vKey, vMsg, vEmo) = triple;
        var allowVoltageAlert = true;
        if (CarTelemetryCache.isRunningLowVoltageAlertKey(vKey)) {
          final rawLow = CarTelemetryCache.isRunningLowVoltageRaw(
            v: voltage,
            supplyV: supplyV,
            running: running,
          );
          allowVoltageAlert = await CarTelemetryCache.confirmRunningLowVoltage(
            carId: _car.id,
            rawActive: rawLow,
          );
        }
        if (allowVoltageAlert) {
          final repeat = _telemetryAlertRepeatInterval(vEmo);
          if (_insightVoltageInsightKey != vKey ||
              _insightVoltageInsightAt == null ||
              now.difference(_insightVoltageInsightAt!) > repeat) {
            _insightVoltageInsightAt = now;
            _insightVoltageInsightKey = vKey;
            toAdd.add((vMsg, vEmo, vKey));
          }
        }
      }
    } else {
      _insightVoltageInsightAt = null;
      _insightVoltageInsightKey = null;
    }

    final hasSerious = toAdd.any(
      (e) => e.$2 == ChatMessageEmotion.alert || e.$2 == ChatMessageEmotion.warning,
    );

    if (!hasSerious && voltage != null && _insightPrevVoltage != null && allowCasual) {
      final prev = _insightPrevVoltage!;
      final jump = voltage - prev;
      if (!_insightEngineUpAnnounced && prev < 12.85 && (voltage >= 13.05 || jump >= 0.35)) {
        _insightEngineUpAnnounced = true;
        toAdd.add((
          'По росту бортового напряжения похоже, что двигатель завёлся — пошла зарядка с генератора.',
          ChatMessageEmotion.joy,
          null,
        ));
      }
      if (voltage < 12.55 && _insightEngineUpAnnounced) {
        _insightEngineUpAnnounced = false;
      }
    }

    if (!hasSerious && cabin != null && _insightPrevCabinTemp != null && targetC != null && targetC > 0 && allowCasual) {
      final rise = cabin - _insightPrevCabinTemp!;
      if (!_insightWarmingAnnounced && rise >= 0.4 && cabin < targetC - 0.25) {
        _insightWarmingAnnounced = true;
        toAdd.add((
          'Салон прогревается: по датчику температура растёт к целевым $targetC °C.',
          ChatMessageEmotion.joy,
          null,
        ));
      }
      if (!_insightTargetReachedAnnounced && cabin >= targetC - 0.35) {
        _insightTargetReachedAnnounced = true;
        toAdd.add((
          'По датчику в салоне приблизились к ~$targetC °C — цель прогрева достигнута.',
          ChatMessageEmotion.joy,
          null,
        ));
      }
    }

    _insightPrevVoltage = voltage;
    _insightPrevCabinTemp = cabin;

    if (toAdd.isEmpty || !mounted) return;
    for (final item in toAdd) {
      if (!allowCasual && !ProactiveChatDelivery.isUrgent(item.$2)) continue;
      if (item.$3 != null &&
          await TelemetryAlertPrefs.isDismissed(_car.id, item.$3!)) {
        continue;
      }
      if (item.$3 != null) {
        await CarBondService.markAlertFired(prefs, _car.id, alertKey: item.$3!);
      }
      _proactiveDelivery.enqueueMessage(
        _buildTelemetryAlertMessage(item.$1, item.$2, alertKey: item.$3),
      );
    }
    if (toAdd.any((e) => ProactiveChatDelivery.isUrgent(e.$2))) {
      unawaited(WidgetDataService.updateWidgetData(_car));
      unawaited(_refreshBondScore());
    }
  }

  static bool _looksLikeCasualChat(String message) {
    final lower = message.toLowerCase().trim();
    if (lower.isEmpty) return true;
    final casual = RegExp(
      r'^(привет|здравств|как дела|не спиш|спишь|ты спиш|'
      r'машин[аеу]?\s+спит|спокойной ночи|ещё раз|спасибо|пока)',
    );
    if (casual.hasMatch(lower)) return true;
    if ((lower.contains('спиш') || lower.contains('сонн')) &&
        !lower.contains('заправ') &&
        !lower.contains('литр') &&
        !RegExp(r'\d+\s*₽').hasMatch(lower)) {
      return true;
    }
    return false;
  }

  static bool _looksLikeAddRequest(String message) {
    if (_looksLikeCasualChat(message)) return false;
    final lower = message.toLowerCase();
    if (lower.contains('добавь') ||
        lower.contains('запиши') ||
        lower.contains('потратил') ||
        lower.contains('заправк') ||
        lower.contains('литр') ||
        RegExp(r'\d+\s*л\b').hasMatch(lower)) {
      return true;
    }
    if ((lower.contains('расход') || lower.contains('визит') || lower.contains('платн')) &&
        RegExp(r'\d').hasMatch(lower)) {
      return true;
    }
    if (lower.contains('обслуживание') &&
        (lower.contains('замен') || lower.contains('поменял') || RegExp(r'\d').hasMatch(lower))) {
      return true;
    }
    if (lower.contains('сервис') &&
        (lower.contains('замен') || lower.contains('были') || RegExp(r'\d').hasMatch(lower))) {
      return true;
    }
    return false;
  }

  static bool _looksLikeRemoteCommandRequest(String message) {
    if (_looksLikeCasualChat(message)) return false;
    return ChatIntent.isRemoteCommand(message);
  }

  static List<Map<String, dynamic>> _filterActionsForUserMessage(
    String userMessage,
    List<Map<String, dynamic>> actions,
  ) {
    if (actions.isEmpty) return actions;
    if (ChatIntent.isPlanOrReminder(userMessage)) {
      return actions.where((a) {
        final type = a['type']?.toString() ?? '';
        return type != 'add_expense' &&
            type != 'add_repair' &&
            type != 'update_service';
      }).toList();
    }
    var filtered = actions;
    if (GalileoRemoteCommandLocal.isInformationalVehicleQuestion(userMessage)) {
      filtered = filtered
          .where((a) => (a['type'] as String? ?? '') != 'remote_command')
          .toList();
    } else if (!_looksLikeRemoteCommandRequest(userMessage)) {
      filtered = filtered
          .where((a) => (a['type'] as String? ?? '') != 'remote_command')
          .toList();
    }
    return filtered
        .map((a) => _reclassifyFuelExpenseAction(userMessage, a))
        .toList();
  }

  /// Заправка не должна попадать в «Обслуживание», если модель ошиблась с categoryId.
  static Map<String, dynamic> _reclassifyFuelExpenseAction(
    String userMessage,
    Map<String, dynamic> action,
  ) {
    if ((action['type'] as String? ?? '') != 'add_expense') return action;
    final dataRaw = action['data'];
    if (dataRaw is! Map) return action;
    final data = Map<String, dynamic>.from(dataRaw);
    if (!_textIndicatesFuelExpense(data, userMessage)) return action;
    data['categoryId'] = 'fuel';
    return {...action, 'data': data};
  }

  static bool _textIndicatesFuelExpense(
    Map<String, dynamic> data,
    String userMessage,
  ) {
    final note = (data['note'] ?? '').toString().toLowerCase().replaceAll('ё', 'е');
    final u = userMessage.toLowerCase().replaceAll('ё', 'е');
    final s = '$note $u';
    if ((s.contains('топливн') && s.contains('фильтр')) || s.contains('fuel_filter')) {
      return false;
    }
    if (s.contains('заправ') ||
        s.contains(' азс') ||
        s.startsWith('азс') ||
        s.contains('бензин') ||
        s.contains('топлив') ||
        s.contains('лукойл') ||
        s.contains('газпром') ||
        s.contains('роснефть') ||
        s.contains('shell') ||
        s.contains(' bp ')) {
      return true;
    }
    if (RegExp(r'\d+\s*л\b').hasMatch(s) || RegExp(r'\d+\s*литр').hasMatch(s)) {
      return true;
    }
    final hasFuelWord = s.contains('fuel') || s.contains('gas station');
    final isServiceContext = (s.contains('сервис') ||
            s.contains(' сто') ||
            s.startsWith('сто') ||
            s.contains('ремонт') ||
            s.contains('колодк') ||
            s.contains('замен') ||
            s.contains('поменял')) &&
        !s.contains('заправ');
    if (hasFuelWord && !isServiceContext) return true;
    return false;
  }

  static String _normalizeExpenseCategoryId(String raw) {
    final s = raw.trim().toLowerCase().replaceAll('ё', 'е');
    if (AppConstants.expenseCategoryIds.contains(s)) return s;
    if (s == 'gas' || s == 'gasoline' || s == 'petrol' || s == 'refuel') {
      return 'fuel';
    }
    if (s.contains('заправ') ||
        s.contains('азс') ||
        s.contains('бензин') ||
        s.contains('топлив') ||
        s.contains('лукойл') ||
        s.contains('газпром')) {
      return 'fuel';
    }
    if (s.contains('страх')) return 'insurance';
    if (s.contains('парков')) return 'parking';
    if (s.contains('платн') || s.contains('toll')) return 'toll_roads';
    if (s.contains('налог')) return 'taxes';
    if (s.contains('штраф')) return 'fines';
    if (s.contains('мойк') || s.contains('химчист') || s.contains('детейл')) {
      return 'wash';
    }
    if (s.contains('обслуж') || s.contains('ремонт')) return 'maintenance';
    return s;
  }

  static String _resolveExpenseCategoryId(
    Map<String, dynamic> data, {
    String? userMessage,
    bool hasAddRepairInBatch = false,
  }) {
    final raw = (data['categoryId'] as String?)?.toString() ?? '';
    final note = (data['note'] ?? '').toString();
    if (_normalizeExpenseCategoryId('$raw $note ${userMessage ?? ''}') == 'wash') {
      return 'wash';
    }
    var cat = _normalizeExpenseCategoryId(raw);
    if (cat.isNotEmpty && AppConstants.expenseCategoryIds.contains(cat)) {
      if (cat == 'maintenance' &&
          !hasAddRepairInBatch &&
          _textIndicatesFuelExpense(data, userMessage ?? '')) {
        return 'fuel';
      }
      return cat;
    }
    if (_textIndicatesFuelExpense(data, userMessage ?? '')) return 'fuel';
    if (hasAddRepairInBatch) return 'maintenance';
    return 'maintenance';
  }

  /// Подтверждение записи — только если пользователь реально просил добавить данные/команду.
  static bool _shouldConfirmActions(
    String userMessage,
    List<Map<String, dynamic>> actions,
  ) {
    if (actions.isEmpty) return false;
    if (_looksLikeAddRequest(userMessage) || _looksLikeRemoteCommandRequest(userMessage)) {
      return true;
    }
    return false;
  }

  /// Извлечь из ответа AI:
  /// - текст для показа
  /// - список actions (если есть JSON-блок)
  /// - эмоцию сообщения (если есть тег [emotion:...])
  static (String displayText, List<Map<String, dynamic>> actions, ChatMessageEmotion? emotion)
      _parseResponseAndActions(String response) {
    List<Map<String, dynamic>> actions = [];
    String displayText = response.trim();
    ChatMessageEmotion? emotion;

    // 1) Тег эмоции вида [emotion:joy]/[emotion:warning] и т.п.
    // Удаляем тег из текста (чтобы не отображался как "[emotion:joy]"),
    // и по возможности подставляем соответствующий emoji.
    final emotionRegex = RegExp(r'\[emotion:([a-zA-Z0-9_]+)\]', caseSensitive: false);
    final emotionMatch = emotionRegex.firstMatch(displayText);
    if (emotionMatch != null) {
      final code = (emotionMatch.group(1) ?? '').toLowerCase();
      String emoji = '';
      switch (code) {
        case 'joy':
          emotion = ChatMessageEmotion.joy;
          emoji = '😊';
          break;
        case 'care':
          emotion = ChatMessageEmotion.care;
          emoji = '🤝';
          break;
        case 'warning':
          emotion = ChatMessageEmotion.warning;
          emoji = '⚠️';
          break;
        case 'alert':
          emotion = ChatMessageEmotion.alert;
          emoji = '🚨';
          break;
        case 'neutral':
        default:
          emotion = ChatMessageEmotion.neutral;
          emoji = '';
      }
      displayText = displayText.replaceFirst(emotionRegex, emoji).trim();
    }
    // Убираем оставшиеся теги эмоций (модель иногда дублирует или ставит их вне json).
    displayText = displayText.replaceAll(emotionRegex, '').trim();

    // Все блоки ```json ... ``` с "actions" — объединяем (фолбэк бэкенда может дописать второй блок).
    const fence = '```';
    var textForFences = displayText;
    final removeRanges = <List<int>>[];
    int i = 0;
    while (true) {
      final startIdx = textForFences.indexOf(fence, i);
      if (startIdx == -1) break;
      final afterFence = startIdx + fence.length;
      final lineEnd = textForFences.indexOf('\n', afterFence);
      final restStart = lineEnd != -1 ? lineEnd + 1 : afterFence;
      final endIdx = textForFences.indexOf(fence, restStart);
      if (endIdx == -1) {
        i = afterFence;
        continue;
      }
      String block = textForFences.substring(restStart, endIdx).trim();
      if (block.toLowerCase().startsWith('json')) {
        block = block.substring(4).trim();
        if (block.startsWith('\n')) block = block.substring(1).trim();
      }
      if (block.contains('"actions"') || block.contains("'actions'")) {
        try {
          final map = jsonDecode(block) as Map<String, dynamic>;
          final list = map['actions'];
          if (list is List) {
            actions.addAll(list.map((e) => Map<String, dynamic>.from(e as Map)));
            removeRanges.add([startIdx, endIdx + fence.length]);
          }
        } catch (_) {}
      }
      i = endIdx + fence.length;
    }
    removeRanges.sort((a, b) => b[0].compareTo(a[0]));
    for (final r in removeRanges) {
      textForFences =
          (textForFences.substring(0, r[0]).trim() + '\n' + textForFences.substring(r[1]).trim()).trim();
    }
    displayText = textForFences;
    // Фолбэк: модель обрезала закрывающие ``` или не поставила язык json — ищем JSON с "actions".
    if (actions.isEmpty) {
      final loose = _tryParseLooseActionsJson(response);
      if (loose != null && loose.isNotEmpty) {
        actions = loose;
        displayText = _stripRawJsonFromDisplay(response);
      }
    }
    displayText = _stripRawJsonFromDisplay(displayText);
    // После склейки текста из исходного ответа теги эмоций могли снова попасть в строку.
    displayText =
        displayText.replaceAll(RegExp(r'\[emotion:[^\]]+\]', caseSensitive: false), '').trim();
    return (displayText, actions, emotion);
  }

  /// Достаёт actions из любого блока ``` ... ``` или из целого JSON в конце ответа.
  static List<Map<String, dynamic>>? _tryParseLooseActionsJson(String response) {
    final fenceRe = RegExp(r'```(?:json)?\s*([\s\S]*?)```', multiLine: true);
    for (final m in fenceRe.allMatches(response)) {
      var block = (m.group(1) ?? '').trim();
      if (block.toLowerCase().startsWith('json')) {
        block = block.substring(4).trim();
      }
      final parsed = _decodeActionsMap(block);
      if (parsed != null) return parsed;
    }
    final t = response.trim();
    final parsedTail = _decodeActionsMap(t);
    if (parsedTail != null) return parsedTail;
    // Последняя попытка: объект с "actions" с последней открывающей «{» до баланса скобок.
    final idx = t.lastIndexOf('"actions"');
    if (idx == -1) return null;
    final start = t.lastIndexOf('{', idx);
    if (start == -1) return null;
    var depth = 0;
    for (var i = start; i < t.length; i++) {
      final c = t[i];
      if (c == '{') {
        depth++;
      } else if (c == '}') {
        depth--;
        if (depth == 0) {
          final slice = t.substring(start, i + 1);
          return _decodeActionsMap(slice);
        }
      }
    }
    return null;
  }

  static List<Map<String, dynamic>>? _decodeActionsMap(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final list = map['actions'];
      if (list is! List || list.isEmpty) return null;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return null;
    }
  }

  /// Убрать из текста сырой JSON/словарь, чтобы пользователь не видел {'actions': []} и похожие блоки.
  static String _stripRawJsonFromDisplay(String text) {
    String trimmed = text.trim();

    // Если весь ответ выглядит как JSON-объект, пробуем вытащить из него человекочитаемое поле.
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final obj = jsonDecode(trimmed);
        if (obj is Map<String, dynamic>) {
          final candidates = [
            obj['displayText'],
            obj['text'],
            obj['message'],
            obj['reply'],
            obj['response'],
          ].whereType<String>().toList();
          if (candidates.isNotEmpty) {
            trimmed = candidates.first.trim();
          }
        }
      } catch (_) {
        // игнорируем, оставляем как есть
      }
    }

    String result = trimmed
        // Простейшие варианты пустых actions
        .replaceAll(RegExp(r"\s*\{'actions':\s*\[\]\}\s*"), ' ')
        .replaceAll(RegExp(r'\s*\{\"actions\":\s*\[\]\}\s*'), ' ')
        // Убираем одиночные строки вида {"type": "...", ...}
        .replaceAll(RegExp(r'^\s*\{[^}]*"type"\s*:\s*".*?"[^}]*\}\s*$', multiLine: true), '')
        .trim();

    // Обрезаем «хвост» из поломанного JSON / служебных тегов, если модель вывела его в текст.
    result = _truncateLeakedStructuredTail(result);

    // Сжимаем лишние пустые строки
    return result.replaceAll(RegExp(r'\n\s*\n\s*\n'), '\n\n');
  }

  /// Удаляет хвост ответа начиная с утечки JSON/actions или повторных [emotion:...].
  static String _truncateLeakedStructuredTail(String text) {
    var t = text.trim();
    if (t.isEmpty) return t;
    final candidates = <int>[];
    void addCut(String needle) {
      final i = t.indexOf(needle);
      if (i >= 0) candidates.add(i);
    }

    addCut('], "cost"');
    addCut('],"cost"');
    addCut('}, "type"');
    addCut('},"type"');
    addCut('\n```');
    for (final m in RegExp(r'\[emotion:[^\]]+\]', caseSensitive: false).allMatches(t)) {
      if (m.start > 2) candidates.add(m.start);
    }
    if (candidates.isEmpty) return t;
    final cut = candidates.reduce((a, b) => a < b ? a : b);
    if (cut <= 0) return t;
    return t.substring(0, cut).trim();
  }

  static String _normalizeAssistantText(String text) {
    var result = text.trim();
    if (result.isEmpty) return result;

    // Decode literal unicode escapes like "\uD83D\uDE0A", if present.
    if (result.contains(r'\u')) {
      try {
        final wrapped = '"${result.replaceAll('"', r'\"')}"';
        final decoded = jsonDecode(wrapped);
        if (decoded is String && decoded.isNotEmpty) {
          result = decoded;
        }
      } catch (_) {}
    }

    const aliases = <String, String>{
      ':smile:': '😊',
      ':grin:': '😁',
      ':wink:': '😉',
      ':car:': '🚗',
      ':warning:': '⚠️',
      ':rocket:': '🚀',
      ':fire:': '🔥',
      ':heart:': '❤️',
      ':thumbsup:': '👍',
    };
    aliases.forEach((k, v) {
      result = result.replaceAll(k, v);
    });

    result = result.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '');
      if (code == null) return m.group(0) ?? '';
      return String.fromCharCode(code);
    });

    // Сохраняем переносы строк (важно для диагностики); схлопываем только пробелы в строке.
    final lines = result.split('\n');
    final cleaned = lines
        .map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trimRight())
        .join('\n');
    result = cleaned.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    result = _stripEchoedDialogueFromAssistantText(result);
    return result;
  }

  /// Убирает «Пользователь: … Ассистент: …» если модель вставила пересказ истории.
  static String _stripEchoedDialogueFromAssistantText(String text) {
    final marker = RegExp(
      r'(?:^|[\n\r]|\s)(?:Пользователь|User|Human|Ассистент|Assistant)\s*:',
      caseSensitive: false,
    );
    final match = marker.firstMatch(text);
    if (match == null) return text;
    return text.substring(0, match.start).trim();
  }

  static bool _looksMeaninglessAssistantText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return true;
    // Only punctuation/separators, typical case: ",,,,", "..."
    return RegExp(r'^[\s,.;:!?_\-()]+$').hasMatch(trimmed);
  }

  static String _fallbackAssistantText(String personalityType) {
    switch (personalityType) {
      case 'humor':
        return 'Поймал помехи на линии, но я с тобой. Повтори, пожалуйста, и я отвечу нормально 😊';
      case 'energetic':
        return 'Я на связи! Давай ещё раз вопрос — отвечу чётко и быстро.';
      case 'calm':
        return 'Я на связи. Похоже, ответ не сформировался корректно. Повтори, пожалуйста, запрос.';
      case 'attentive':
        return 'Ответ пришёл в некорректном формате. Повтори запрос, и я дам корректные детали.';
      case 'careful':
      default:
        return 'Я рядом. Похоже, ответ не сформировался. Повтори, пожалуйста, вопрос — помогу.';
    }
  }

  Future<bool> _showActionsConfirmationDialog(List<Map<String, dynamic>> actions) async {
    final lines = <String>[];
    for (final a in actions) {
      final type = a['type'] as String? ?? '';
      final data = a['data'] is Map ? Map<String, dynamic>.from(a['data'] as Map) : <String, dynamic>{};
      if (type == 'add_repair') {
        final station = data['station'] ?? '—';
        final cost = data['cost'] ?? 0;
        final services = data['services'] as List?;
        final servicesStr = services != null ? services.map((s) => s is Map ? (s['name'] ?? '') : '').join(', ') : '';
        lines.add('• Визит в сервис: $station — $cost ₽ ($servicesStr)');
      } else if (type == 'add_expense') {
        final categoryId = data['categoryId'] ?? '';
        final amountRub = data['amountRub'] ?? 0;
        final note = data['note'] ?? '';
        final catLabel = {
          'fuel': 'Топливо',
          'insurance': 'Страховка',
          'parking': 'Парковка',
          'toll_roads': 'Платные дороги',
          'taxes': 'Налоги',
          'fines': 'Штрафы',
          'wash': 'Мойка',
          'maintenance': 'Обслуживание',
        }[categoryId] ?? categoryId;
        lines.add('• Расход ($catLabel): $amountRub ₽${note.isNotEmpty ? ' — $note' : ''}');
      } else if (type == 'update_service') {
        final component = data['component'] ?? '';
        lines.add('• Обслуживание: обновить счётчик — $component');
      } else if (type == 'remote_command') {
        final cmd = (data['command'] ?? '').toString();
        final title = cmd.isNotEmpty ? GalileoRemoteCommandLocal.titleRu(cmd) : 'команда';
        lines.add('• $title');
      }
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Подтвердите добавление данных'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Будет добавлено:', style: TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 8),
              ...lines.map((l) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(l, style: const TextStyle(fontSize: 14)),
              )),
              const SizedBox(height: 12),
              const Text('Всё верно?', style: TextStyle(fontSize: 13, color: Colors.grey)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Подтвердить'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  /// Экстренный канал: блок в deep sleep без live TCP — SMS сразу, без ожидания 30 мин.
  Future<({bool ok, bool queued, bool reachedDevice, bool viaSms, int? commandId})?>
      _sendUrgentCommandViaSms(
    String command, {
    int? commandId,
    String? prompt,
  }) async {
    final phone = _car.phoneNumber.trim();
    if (phone.isEmpty) {
      if (mounted) {
        setState(() {
          _messages.add(ChatMessage.ai(
            CommandDelivery.needSimPhonePrompt(),
            emotion: ChatMessageEmotion.alert,
          ));
        });
        _scrollToBottom();
        _schedulePersistChat();
        _remoteCommandUserNotified = true;
      }
      return (ok: false, queued: false, reachedDevice: false, viaSms: false, commandId: commandId);
    }
    if (mounted && _isLoading) {
      setState(() => _isLoading = false);
    }
    final action = GalileoRemoteCommandLocal.describeForUser(command);
    if (mounted) {
      setState(() {
        _messages.add(ChatMessage.ai(
          prompt ?? CommandDelivery.urgentSmsPrompt(action: action),
          emotion: ChatMessageEmotion.warning,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
    }
    await _sendSmsCommand(command);
    unawaited(_noteEngineCommandSent(command));
    return (
      ok: true,
      queued: false,
      reachedDevice: false,
      viaSms: true,
      commandId: commandId,
    );
  }

  Future<void> _sendSmsCommand(String command) async {
    final phone = _car.phoneNumber.trim();
    if (phone.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите номер SIM автомобиля в настройках машины')),
      );
      return;
    }
    final uri = Uri(scheme: 'sms', path: phone, queryParameters: {'body': command});
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ok ? 'Команда отправлена по SMS' : 'Не удалось открыть приложение сообщений')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка отправки: $e')),
      );
    }
  }

  Future<List<String>> _applyActions(
    List<Map<String, dynamic>> actions, {
    String? userMessage,
  }) async {
    final now = DateTime.now();
    final todayStr = '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
    final updatedComponents = <String>{};
    bool addedMaintenanceExpense = false;
    bool addedRepairHistory = false;
    bool addedAnyExpense = false;
    bool addedFuel = false;
    bool sentAnyCommandOk = false;

    int toIntFlexible(dynamic v, {required int fallback}) {
      if (v == null) return fallback;
      if (v is int) return v;
      if (v is double) return v.round();
      if (v is num) return v.toDouble().round();
      if (v is String) {
        final s = v.trim().replaceAll(',', '.');
        final i = int.tryParse(s);
        if (i != null) return i;
        final d = double.tryParse(s);
        if (d != null) return d.round();
      }
      return fallback;
    }

    String normalizeComponentId(String raw) {
      final s = raw.trim().toLowerCase();
      if (AppConstants.serviceComponentIds.contains(s)) return s;
      if (s.contains('тормоз') && (s.contains('жидк') || s.contains('liquid') || s.contains('fluid'))) {
        return 'brake_fluid';
      }
      if (s.contains('колодк') ||
          s.contains('тормозн колод') ||
          (s.contains('тормозн') && s.contains('колод')) ||
          s.contains('brake pad')) {
        return 'brakes';
      }
      if (s.contains('грм') || s.contains('timing belt') || (s.contains('ремень') && s.contains('грм'))) {
        return 'timing_belt';
      }
      if (s.contains('ремень') &&
          (s.contains('навес') || s.contains('генератор') || s.contains('поликлин') || s.contains('приводн'))) {
        return 'accessory_belt';
      }
      if (s.contains('акпп') ||
          s.contains('атф') ||
          s.contains('коробк') ||
          s.contains('кпп') ||
          s.contains('вариат') ||
          s.contains('cvt') ||
          s.contains('dsg')) {
        return 'atf';
      }
      if (s.contains('гур') || s.contains('эур') || s.contains('рулевой усилит') || s.contains('power steering')) {
        return 'power_steering';
      }
      if (s.contains('антифриз') || s.contains('охлаждающ') || s.contains('coolant') || s.contains('тосол')) {
        return 'coolant';
      }
      if (s.contains('масл') || s.contains('oil')) return 'oil';
      if (s.contains('шин') || s.contains('резин') || s.contains('покрыш')) return 'tires';
      if ((s.contains('воздушн') && s.contains('фильтр')) ||
          (s.contains('air') && s.contains('filter'))) {
        return 'air_filter';
      }
      if ((s.contains('салон') && s.contains('фильтр')) ||
          s.contains('кабин') ||
          s.contains('cabin filter')) {
        return 'cabin_filter';
      }
      if ((s.contains('топливн') && s.contains('фильтр')) ||
          (s.contains('fuel') && s.contains('filter'))) {
        return 'fuel_filter';
      }
      if (s.contains('свеч') || s.contains('spark plug') || s.contains('накал')) return 'spark_plugs';
      if (s.contains('дворник') || s.contains('щетк') || s.contains('wiper') || s.contains('стеклоочист')) {
        return 'wipers';
      }
      if (s.contains('аккумулятор') || s.contains('акб') || s.contains('battery') || s.contains('батаре')) {
        return 'battery';
      }
      return s;
    }

    final hasAddRepairInBatch = actions.any(
      (a) => (a['type'] as String? ?? '') == 'add_repair',
    );

    var explicitMaintenanceExpenseIncoming = false;
    for (final a in actions) {
      if ((a['type'] as String? ?? '') != 'add_expense') continue;
      final d = a['data'] is Map ? Map<String, dynamic>.from(a['data'] as Map) : <String, dynamic>{};
      if (_resolveExpenseCategoryId(
            d,
            userMessage: userMessage,
            hasAddRepairInBatch: hasAddRepairInBatch,
          ) ==
          'maintenance') {
        explicitMaintenanceExpenseIncoming = true;
        break;
      }
    }

    for (final a in actions) {
      final type = a['type'] as String? ?? '';
      final data = a['data'] is Map ? Map<String, dynamic>.from(a['data'] as Map) : <String, dynamic>{};
      if (type == 'add_repair') {
        final date = data['date'] as String? ?? todayStr;
        final mileage = toIntFlexible(data['mileage'], fallback: _car.currentMileage);
        final station = data['station'] as String? ?? 'СТО';
        final servicesList = data['services'] as List? ?? [];
        final services = servicesList.map((s) {
          final m = s is Map ? Map<String, dynamic>.from(s) : <String, dynamic>{};
          return RepairServiceItem(
            name: m['name'] as String? ?? 'Работа',
            cost: toIntFlexible(m['cost'], fallback: 0),
          );
        }).toList();
        final costFromAi = toIntFlexible(data['cost'], fallback: -1);
        final cost = costFromAi >= 0 ? costFromAi : (services.fold<int>(0, (s, e) => s + e.cost));
        final entry = RepairEntry(
          id: (data['op'] as String?)?.trim().isNotEmpty == true
              ? data['op'] as String
              : DateTime.now().millisecondsSinceEpoch.toString(),
          date: date,
          mileage: mileage,
          station: station,
          services: services,
          cost: cost,
          isManual: true,
        );
        await AppContextService.addRepair(_car.id, entry);
        addedRepairHistory = true;

        // Защита от неполных ответов AI:
        // если визит в сервис (add_repair) пришёл, но отдельного add_expense maintenance нет,
        // добавляем расход автоматически.
        // Если в том же ответе уже есть add_expense maintenance — не дублируем (см. промпт Yandex).
        if (!addedMaintenanceExpense && !explicitMaintenanceExpenseIncoming && entry.cost > 0) {
          final expense = ExpenseEntry(
            id: 'rep_${entry.id}',
            categoryId: 'maintenance',
            date: entry.date,
            amountRub: entry.cost,
            note: 'Ремонт: ${entry.station}',
          );
          await AppContextService.addExpense(_car.id, 'maintenance', expense);
          addedMaintenanceExpense = true;
        }

        // Даже если AI не прислал update_service, пытаемся обновить компоненты
        // по названиям работ из add_repair (например, "замена колодок").
        final inferred = _inferServiceComponentsFromRepairData(
          services: services,
          station: station,
          note: data['note'] as String?,
        );
        for (final componentId in inferred) {
          if (AppConstants.serviceComponentIds.contains(componentId) &&
              !updatedComponents.contains(componentId)) {
            await AppContextService.markComponentReplaced(
              _car.id,
              componentId,
              mileage,
            );
            updatedComponents.add(componentId);
          }
        }
      } else if (type == 'add_expense') {
        final categoryId = _resolveExpenseCategoryId(
          data,
          userMessage: userMessage,
          hasAddRepairInBatch: hasAddRepairInBatch,
        );
        final date = data['date'] as String? ?? todayStr;
        final amountRub = toIntFlexible(data['amountRub'], fallback: 0);
        final note = data['note'] as String?;
        final entry = ExpenseEntry(
          id: (data['op'] as String?)?.trim().isNotEmpty == true
              ? data['op'] as String
              : DateTime.now().millisecondsSinceEpoch.toString(),
          categoryId: categoryId,
          date: date,
          amountRub: amountRub,
          note: note,
        );
        await AppContextService.addExpense(_car.id, categoryId, entry);
        if (amountRub > 0) addedAnyExpense = true;
        // Топливо: параллельно ведём список заправок (RefuelEntry),
        // иначе блок "Данные по топливу" в Экономике остаётся пустым.
        double liters = 0.0;
        final litersAny = data['volumeLiters'] ?? data['liters'] ?? data['volume_liters'];
        if (litersAny is num) {
          liters = litersAny.toDouble();
        } else if (litersAny != null) {
          liters = double.tryParse(litersAny.toString().replaceAll(',', '.')) ?? 0.0;
        }
        if (liters <= 0 && note != null) {
          final m = RegExp(r'(\d{1,3}(?:[.,]\d{1,2})?)\s*(л|l|литр)', caseSensitive: false).firstMatch(note);
          if (m != null) {
            liters = double.tryParse((m.group(1) ?? '').replaceAll(',', '.')) ?? 0.0;
          }
        }
        if (categoryId == 'fuel' && (amountRub > 0 || liters > 0)) {
          addedFuel = true;
          if (amountRub > 0) addedAnyExpense = true;
          final placeFromAi = data['place']?.toString().trim();
          final place = (placeFromAi != null && placeFromAi.isNotEmpty)
              ? RefuelEntry.normalizePlace(placeFromAi)
              : RefuelEntry.defaultPlaceLabel;

          final refuel = RefuelEntry(
            id: 'fuel_${entry.id}',
            date: date,
            place: place,
            volumeLiters: liters > 0 ? liters : 0.0,
            costRub: amountRub,
            mileageKm: _car.currentMileage > 0 ? _car.currentMileage : null,
          );
          await AppContextService.addRefuel(_car.id, refuel);
        }
        if (categoryId == 'maintenance') {
          addedMaintenanceExpense = true;
        }
      } else if (type == 'remote_command') {
        final command = data['command'] as String? ?? '';
        if (command.isNotEmpty) {
          await _rememberWarmupTargetForCommand(command);
          // TCP по умолчанию; SMS только после согласия пользователя.
          final r = await _sendCommandPreferTcpThenMaybeSms(command);
          if (r.reachedDevice) sentAnyCommandOk = true;
          if (mounted) {
            _addCommandDelivery(
              transportOk: r.ok,
              reachedDevice: r.reachedDevice,
              viaSms: r.viaSms,
              commandId: r.commandId,
              action: GalileoRemoteCommandLocal.describeForUser(command),
              fail: 'Не удалось отправить команду на блок.',
              remoteCommand: command,
            );
          }
        }
      } else if (type == 'update_service') {
        final componentId = normalizeComponentId(data['component'] as String? ?? '');
        if (componentId.isNotEmpty && AppConstants.serviceComponentIds.contains(componentId)) {
          // Доп. поля: Название/Артикул + дата замены.
          final partName = (data['name'] ?? data['partName'] ?? data['part_name'])?.toString();
          final partArticle = (data['article'] ?? data['partArticle'] ?? data['part_article'] ?? data['sku'] ?? data['partNumber'] ?? data['part_number'])?.toString();
          if ((partName != null && partName.trim().isNotEmpty) ||
              (partArticle != null && partArticle.trim().isNotEmpty)) {
            await AppContextService.setComponentMeta(
              _car.id,
              componentId,
              name: partName,
              article: partArticle,
            );
          }

          if (!updatedComponents.contains(componentId)) {
            final mileageForService = toIntFlexible(data['mileage'], fallback: _car.currentMileage);
            await AppContextService.markComponentReplaced(_car.id, componentId, mileageForService);
            updatedComponents.add(componentId);
          }

          final dateStr = data['date']?.toString();
          if (dateStr != null && dateStr.trim().isNotEmpty) {
            final parsed = _parseDdMmYyyyToLocal(dateStr.trim());
            if (parsed != null) {
              final fmt =
                  '${parsed.day.toString().padLeft(2, '0')}.${parsed.month.toString().padLeft(2, '0')}.${parsed.year}';
              await AppContextService.setComponentReplacementDateDdMmYyyy(_car.id, componentId, fmt);
            }
          }

          // Защита от неполных ответов AI:
          // если в actions нет add_repair, но есть update_service + стоимость —
          // добавляем запись в историю ремонтов как «замена/обслуживание компонента».
          int? amountRub;
          if (data['amountRub'] != null) {
            amountRub = toIntFlexible(data['amountRub'], fallback: 0);
            if (amountRub != null && amountRub <= 0) amountRub = null;
          }

          if (!addedRepairHistory && amountRub != null && amountRub > 0) {
            final date = data['date'] as String? ?? todayStr;
            final mileage = toIntFlexible(data['mileage'], fallback: _car.currentMileage);
            const titles = <String, String>{
              'oil': 'Замена масла',
              'brakes': 'Замена тормозных колодок',
              'brake_fluid': 'Замена тормозной жидкости',
              'tires': 'Замена шин',
              'air_filter': 'Замена воздушного фильтра',
              'cabin_filter': 'Замена салонного фильтра',
              'fuel_filter': 'Замена топливного фильтра',
              'spark_plugs': 'Замена свечей',
              'atf': 'Замена масла коробки передач',
              'timing_belt': 'Замена ремней/цепей и роликов',
              'accessory_belt': 'Замена ремня навесного оборудования',
              'coolant': 'Замена антифриза',
              'power_steering': 'Замена жидкости ГУР',
              'wipers': 'Замена щёток стеклоочистителя',
              'battery': 'Замена аккумулятора',
            };
            final serviceName = titles[componentId] ?? 'Обслуживание компонента';
            final repair = RepairEntry(
              id: 'srv_${componentId}_${DateTime.now().millisecondsSinceEpoch}',
              date: date,
              mileage: mileage,
              station: data['station'] as String? ?? 'СТО',
              services: [RepairServiceItem(name: serviceName, cost: amountRub)],
              cost: amountRub,
              isManual: true,
            );
            await AppContextService.addRepair(_car.id, repair);
            addedRepairHistory = true;
          }

          // При обновлении сервиса предлагаем учесть расход, если сумма не указана.
          if (amountRub == null) {
            if (data['amountRub'] != null) {
              final v = toIntFlexible(data['amountRub'], fallback: 0);
              amountRub = v > 0 ? v : null;
            }
          }

          if (amountRub == null || amountRub <= 0) {
            final controller = TextEditingController();
            final entered = await showDialog<int>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Стоимость обслуживания'),
                content: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Сколько стоила эта работа? (₽)',
                    border: OutlineInputBorder(),
                  ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Пропустить')),
                  FilledButton(
                    onPressed: () {
                      final v = int.tryParse(controller.text.trim());
                      if (v != null && v > 0) {
                        Navigator.of(ctx).pop(v);
                      } else {
                        Navigator.of(ctx).pop();
                      }
                    },
                    child: const Text('Сохранить'),
                  ),
                ],
              ),
            );
            if (entered != null && entered > 0) {
              amountRub = entered;
            }
          }

          if (!addedMaintenanceExpense && amountRub != null && amountRub > 0) {
            final now = DateTime.now();
            final todayStr =
                '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
            final note = data['note'] as String? ?? 'Обслуживание: $componentId';
            final entry = ExpenseEntry(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              categoryId: 'maintenance',
              date: data['date'] as String? ?? todayStr,
              amountRub: amountRub,
              note: note,
            );
            await AppContextService.addExpense(_car.id, 'maintenance', entry);
            addedMaintenanceExpense = true;
            addedAnyExpense = true;
          }
        }
      }
    }
    // Мягкий «первый успех» — один раз на тип действия.
    if (addedRepairHistory) {
      await _maybeShowFirstWowMoment(kind: 'repair', actionLabel: 'Открыть историю', actionType: 'open_history');
    } else if (addedFuel) {
      await _maybeShowFirstWowMoment(kind: 'fuel', actionLabel: 'Открыть экономику', actionType: 'open_economy');
    } else if (addedAnyExpense || addedMaintenanceExpense) {
      await _maybeShowFirstWowMoment(kind: 'expense', actionLabel: 'Открыть экономику', actionType: 'open_economy');
    } else if (sentAnyCommandOk) {
      await _maybeShowFirstWowMoment(kind: 'command');
    }
    if (addedAnyExpense || addedMaintenanceExpense || addedFuel) {
      unawaited(_refreshBondScore());
    }
    return updatedComponents.toList();
  }

  static String _componentNamesForUi(List<String> ids) {
    return ids.map(ServiceComponentMatcher.genitive).join(', ');
  }

  static Set<String> _inferServiceComponentsFromRepairData({
    required List<RepairServiceItem> services,
    String? station,
    String? note,
  }) {
    final buf = StringBuffer();
    for (final s in services) {
      buf.write(' ');
      buf.write(s.name);
    }
    if (station != null) {
      buf.write(' ');
      buf.write(station);
    }
    if (note != null) {
      buf.write(' ');
      buf.write(note);
    }
    final text = buf.toString().toLowerCase();
    final out = <String>{};

    void hit(String component, List<String> keys) {
      for (final k in keys) {
        if (text.contains(k)) {
          out.add(component);
          return;
        }
      }
    }

    hit('brake_fluid', [
      'тормозн жидкост',
      'тормозной жидкост',
      'тормозную жидк',
      'тормозная жидк',
      'жидкост тормоз',
      'brake fluid',
    ]);
    hit('brakes', ['колодк', 'тормозн колод', 'pads', 'колодок', 'колодки']);
    hit('timing_belt', ['грм', 'ремень грм', 'цепь грм', 'timing belt']);
    hit('accessory_belt', [
      'ремень навес',
      'ремень генератора',
      'поликлиновый',
      'приводной ремень',
      'accessory belt',
    ]);
    hit('atf', ['акпп', 'atf', 'вариат', 'cvt', 'робот', 'коробк', 'кпп', 'трансмис', 'dsg']);
    hit('power_steering', ['гур', 'эур', 'рулевой усилит', 'power steering']);
    hit('coolant', ['антифриз', 'охлаждающ', 'coolant', 'тосол']);
    hit('oil', ['масл', 'oil']);
    hit('air_filter', ['воздушн фильтр', 'воздушный фильтр', 'air filter']);
    hit('cabin_filter', ['салонн фильтр', 'салонный фильтр', 'кабин', 'cabin filter']);
    hit('fuel_filter', ['топливн фильтр', 'топливный фильтр', 'fuel filter']);
    hit('spark_plugs', ['свеч', 'spark plug', 'накал']);
    hit('wipers', ['дворник', 'щетк', 'стеклоочист', 'wiper']);
    hit('battery', ['аккумулятор', 'акб', 'battery', 'батаре']);
    hit('tires', ['шин', 'резин', 'покрышек']);
    hit('water_pump', ['помп', 'насос охлажд', 'водяной насос', 'water pump']);
    hit('alternator', ['генератор', 'alternator']);
    hit('starter', ['стартер', 'starter']);
    hit('brake_discs', ['тормозн диск', 'диск тормоз', 'brake disc']);
    hit('shock_absorber', ['амортизатор', 'стойк', 'shock']);
    hit('wheel_bearing', ['ступич', 'подшипник ступ', 'wheel bearing']);
    hit('clutch', ['сцеплен', 'clutch']);
    hit('radiator', ['радиатор', 'radiator']);
    hit('thermostat', ['термостат', 'thermostat']);
    hit('oxygen_sensor', ['датчик кислород', 'лямбда', 'o2 sensor']);
    hit('gasket', ['прокладк', 'gasket']);
    hit('suspension_arm', ['рычаг', 'сайлент', 'шаров', 'suspension']);

    return out;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// После загрузки истории ListView.builder сначала даёт maxScrollExtent=0 — прокручиваем несколько раз.
  void _scheduleScrollChatToEnd() {
    void jump() {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      jump();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        jump();
        Future<void>.delayed(const Duration(milliseconds: 80), () {
          if (mounted) jump();
        });
        Future<void>.delayed(const Duration(milliseconds: 280), () {
          if (mounted) jump();
        });
      });
    });
  }

  void _resetMapSlot() {
    _mapStateKey = null;
    _mapSlotCarId = null;
  }

  /// Карта создаётся при первом открытии и остаётся в дереве.
  /// Возврат на главный её не уничтожает и запись поездки не трогает.
  void _onMapSwipeTick() {
    final ctrl = _mapSwipeSettle;
    if (ctrl == null || !mounted) return;
    final t = Curves.easeOutCubic.transform(ctrl.value);
    setState(() => _mapDragPx = _mapDragFrom + (_mapDragTo - _mapDragFrom) * t);
  }

  void _clearEdgeSwipePointerRoute() {
    final id = _edgeSwipePointer;
    if (id == null) return;
    GestureBinding.instance.pointerRouter.removeRoute(id, _onEdgeSwipePointer);
    _edgeSwipePointer = null;
  }

  void _onEdgeSwipePointer(PointerEvent e) {
    if (_edgeSwipePointer != null && e.pointer != _edgeSwipePointer) return;
    if (e is PointerMoveEvent) {
      _handleEdgeSwipeMove(e.delta.dx, e.delta.dy);
      return;
    }
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      _clearEdgeSwipePointerRoute();
      _releaseMapSwipe();
    }
  }

  void _handleEdgeSwipeMove(double dx, double dy) {
    if (!_edgeSwipeArmed && !_mapSwipeLive) return;
    if (!mounted) return;
    if (!_edgeSwipeArmed) return;
    _edgeSwipeDx += dx;
    _edgeSwipeDy += dy;
    // Вертикальный / диагональный жест — отдаём карте (pan/zoom), не свайпу вкладки.
    if (_edgeSwipeDy.abs() > 14 &&
        _edgeSwipeDy.abs() >= _edgeSwipeDx.abs() * 0.85) {
      _edgeSwipeArmed = false;
      _clearEdgeSwipePointerRoute();
      if (_mapSwipeLive) {
        setState(() {
          _mapSwipeLive = false;
          _mapDragPx = 0;
        });
      }
      return;
    }
    // Жёстче порог: случайный pan у края не уводит во вкладку.
    if (!_mapSwipeLive && _edgeSwipeDx.abs() < 36) return;
    if (!_mapSwipeLive && _edgeSwipeDx.abs() < _edgeSwipeDy.abs() * 1.6) {
      return;
    }
    final width = MediaQuery.sizeOf(context).width;
    final onHomeHub = _currentIndex == 0;
    final next = onHomeHub
        ? _edgeSwipeDx.clamp(-width, 0.0)
        : _edgeSwipeDx.clamp(0.0, width);
    setState(() {
      _mapSwipeLive = true;
      _mapDragPx = next;
    });
  }

  void _releaseMapSwipe() {
    if (!mounted) return;
    _clearEdgeSwipePointerRoute();
    if (!_edgeSwipeArmed && !_mapSwipeLive) {
      _edgeSwipeDx = 0;
      _edgeSwipeDy = 0;
      return;
    }
    _edgeSwipeArmed = false;
    final width = MediaQuery.sizeOf(context).width;
    final onHub = _currentIndex == 0;
    final pulled = onHub ? -_mapDragPx : _mapDragPx;
    _mapSwipeCommit = pulled >= width * 0.18;
    _mapDragFrom = _mapDragPx;
    _mapDragTo = _mapSwipeCommit ? (onHub ? -width : width) : 0;
    _edgeSwipeDx = 0;
    _edgeSwipeDy = 0;
    final ctrl = _mapSwipeSettle;
    if (ctrl == null) {
      // Не оставляем full-screen swipe-режим навсегда.
      setState(() {
        _mapDragPx = 0;
        _mapSwipeLive = false;
      });
      return;
    }
    final epoch = ++_mapSwipeEpoch;
    ctrl.removeListener(_onMapSwipeTick);
    ctrl.addListener(_onMapSwipeTick);
    ctrl.forward(from: 0).whenComplete(() {
      ctrl.removeListener(_onMapSwipeTick);
      if (!mounted || epoch != _mapSwipeEpoch) return;
      final commit = _mapSwipeCommit;
      final wasHub = _currentIndex == 0;
      setState(() {
        _mapDragPx = 0;
        _mapSwipeLive = false;
      });
      if (commit) {
        if (wasHub) {
          _goToMainSection(1);
        } else {
          _goHomeHub();
        }
      }
    });
  }

  Widget _buildMapSwipeStrip() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final onHub = _currentIndex == 0;
        final dx = _mapDragPx;
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Transform.translate(
                offset: Offset(onHub ? width + dx : dx, 0),
                child: _mapStackChild(),
              ),
              Transform.translate(
                offset: Offset(onHub ? dx : dx - width, 0),
                child: TickerMode(
                  enabled: onHub,
                  child: _chatOpen ? _buildChatScreen() : _buildHomeHub(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _mapStackChild() {
    if (_mapSlotCarId != null && _mapSlotCarId != _car.id) {
      _mapStateKey = null;
    }
    if (_mapStateKey == null && _currentIndex != 1 && !_mapSwipeLive) {
      return ColoredBox(color: HubTheme.pageOf(context));
    }
    final created = _mapStateKey == null;
    _mapStateKey ??= GlobalKey();
    _mapSlotCarId = _car.id;
    final park = created && _mapFocusParkCase;
    final sto = created && _mapScreenInitialSearchSto;
    final nearbyQ = created ? _mapPendingNearbyQuery : null;
    final routeQ = created ? _mapPendingRouteQuery : null;
    if (created) _mapFocusParkCase = false;
    return MapScreen(
      key: _mapStateKey,
      active: _currentIndex == 1 || _mapSwipeLive,
      car: _car,
      initialSearchSto: sto,
      initialNearbyQuery: nearbyQ,
      initialRouteQuery: routeQ,
      focusParkCase: park,
      onSearchStoDone: () {
        if (mounted) {
          setState(() {
            _mapScreenInitialSearchSto = false;
            _mapPendingNearbyQuery = null;
            _mapPendingRouteQuery = null;
          });
        }
      },
      onVoiceOpenCommand: (raw) async {
        if (!mounted) return null;
        return _handleVoiceOpenScreen(raw);
      },
    );
  }

  void _openMapNearbySearch(String query) {
    setState(() {
      _currentIndex = 1;
      _chatOpen = false;
      _mapPendingNearbyQuery = query.trim().isEmpty ? 'СТО' : query.trim();
      _mapScreenInitialSearchSto =
          _mapPendingNearbyQuery!.toUpperCase() == 'СТО';
      _resetMapSlot();
    });
    unawaited(() async {
      final p = await SharedPreferences.getInstance();
      await p.setInt(AppConstants.lastMainNavIndexKey, 1);
    }());
  }

  Widget _buildMainTabStack() {
    return IndexedStack(
      index: _currentIndex,
      sizing: StackFit.expand,
      children: [
        // IndexedStack не гасит тикеры у offstage — волна хаба иначе жрёт CPU на карте.
        TickerMode(
          enabled: _currentIndex == 0,
          child: _chatOpen ? _buildChatScreen() : _buildHomeHub(),
        ),
        _mapStackChild(),
        _currentIndex == 2
            ? ServiceScreen(
                key: ValueKey('service_${_car.id}'),
                car: _car,
                onShowStoOnMap: () => setState(() {
                  _currentIndex = 1;
                  _mapScreenInitialSearchSto = true;
                  _resetMapSlot();
                }),
              )
            : ColoredBox(color: HubTheme.pageOf(context)),
        _currentIndex == 3
            ? HistoryScreen(
                key: ValueKey('history_${_car.id}'),
                car: _car,
                onShowStoOnMap: () => setState(() {
                  _currentIndex = 1;
                  _mapScreenInitialSearchSto = true;
                  _resetMapSlot();
                }),
                onServiceComponentsChanged: () =>
                    setState(() => _dataVersion++),
              )
            : ColoredBox(color: HubTheme.pageOf(context)),
        _currentIndex == 4
            ? EconomyScreen(
                key: ValueKey('economy_${_car.id}_$_dataVersion'),
                car: _car,
                dataVersion: _dataVersion,
                showDocumentsEntry: false,
              )
            : ColoredBox(color: HubTheme.pageOf(context)),
      ],
    );
  }

  Widget _buildHomeHub() {
    final liveVoltage = _liveVoltageHubAlert();
    var moodKey = (_bondMoodKey ?? 'calm').trim();
    var moodLabel = (_bondMoodLabel ?? 'Мне спокойно').trim();
    if (liveVoltage != null && liveVoltage.active) {
      moodKey = liveVoltage.critical ? 'alert' : 'tired';
      moodLabel =
          liveVoltage.critical ? 'Я переживаю за АКБ' : 'Я переживаю';
    }
    // Пояснение настроения из достижений («Сейчас поможет» / почему такое настроение).
    final moodTip = (_bondMoodTip ?? '').trim();
    final batteryAlert =
        _bondBatteryAlert || (liveVoltage?.active ?? false);
    final presence = CarSoulPresence.hubMessage(
      carName: _car.getDisplayName(),
      moodKey: moodKey.isEmpty ? 'calm' : moodKey,
      female: _bondCarFemale,
      neglectedDays: _bondNeglectedDays,
      drivenToday: _bondDrivenToday,
      overdueCount: _bondOverdueCount,
      daysTogether: _bondDaysTogether,
      towAlert: _bondTowAlert,
      batteryAlert: batteryAlert,
      voltageV: _hubVoltageV,
      ignitionOn: _hubIgnitionOn,
      statusLine: _chatStatusText,
    );
    final feeling = liveVoltage != null && liveVoltage.active
        ? liveVoltage.cardText
        : (moodTip.isNotEmpty ? moodTip : presence);
    final alert = _hubAlertText();
    // Без трекера: в строке телематики вместо скорости — пробег; тап → ввод в чате.
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final noTracker = auth.isFreeTier || !FeatureFlags.carHasTracker(_car);
    String? odoLabel;
    if (noTracker) {
      final km = _car.currentMileage;
      odoLabel = km > 0
          ? DistanceFormat(useMiles: _car.useMiles).mileage(km)
          : 'пробег?';
    }
    return HomeHubView(
      carId: _car.id,
      carName: _car.getDisplayName(),
      moodKey: moodKey.isEmpty ? 'calm' : moodKey,
      moodLabel: moodLabel.isEmpty ? 'Мне спокойно' : moodLabel,
      // Лента: посты — сообщения общего чата и живые строки состояния.
      feedPosts: _buildHubFeed(alert: alert, feeling: feeling),
      onFeedPostTap: _onFeedPostTap,
      onFeedPostShown: _onFeedPostShown,
      onOpenMemory: _worldEnabled ? () => unawaited(_openCarMemory()) : null,
      alertText: alert,
      alertTintsScene: !_alertIsWeather(alert),
      onAlertTap: _onHubAlertTap,
      showCloseDay: _hubInsights.showCloseDay,
      onCloseDay: _onHubCloseDayTap,
      odometerLabel: odoLabel,
      onOdometerTap: noTracker ? _onHubOdometerTap : null,
      speedKmh: _hubSpeedKmh,
      voltageV: _hubVoltageV,
      ignitionOn: _hubIgnitionOn,
      statusLine: _chatStatusText,
      chatOpen: false,
      onOpenChat: _openChatFromHub,
      onVoiceReply: _onChatVoiceCallTap,
      onVoiceDialogueTap: _onChatVoiceCallTap,
      voiceDialogueActive: _hubVoiceLoop,
      onSendText: _onHomeTextSend,
      musicSnapshot: _hubNowPlaying,
      onMusicPlayPause: () =>
          unawaited(NowPlayingMediaService.instance.playPause()),
      onMusicNext: () => unawaited(NowPlayingMediaService.instance.skipNext()),
      onMusicPrev: () =>
          unawaited(NowPlayingMediaService.instance.skipPrevious()),
      onMusicSeek: (ms) =>
          unawaited(NowPlayingMediaService.instance.seekTo(ms)),
      onMusicClose: () => unawaited(MusicPlayerUi.instance.close(pause: true)),
      onStartStop: _showDriveControls,
      onOpenAchievements: _openAchievementsFromHub,
      onOpenMap: () => _goToMainSection(1),
      onOpenService: () => _goToMainSection(2),
      onOpenHistory: () => _goToMainSection(3),
      onOpenTripHistory: _openTripHistory,
      onOpenRoutes: _openRoutesFromHub,
      onOpenEconomy: () => _goToMainSection(4),
      onEconomySave: () => unawaited(_showEconomySaveFromHub()),
      onDocuments: () => unawaited(_showDocumentsFromHub()),
      onGarage: () => unawaited(_openGarageFromHub()),
      tourChatKey: _tourKeyHubChat,
      tourCarKey: _tourKeyHubCar,
      tourWaveKey: _tourKeyHubWave,
      tourComposerKey: _tourKeyHubComposer,
      tourPlusKey: _tourKeyHubPlus,
      tourDockKey: _tourKeyHubDock,
      tourMapKey: _tourKeyHubMap,
      tourServiceKey: _tourKeyHubService,
      tourHistoryKey: _tourKeyHubHistory,
      tourEconomyKey: _tourKeyHubEconomy,
    );
  }

  /// Тап по аларму: буксировка → карта, остальное → чат.
  void _onHubAlertTap() {
    if (_bondTowAlert) {
      _goToMainSection(1);
      return;
    }
    _openChatFromHub();
  }

  /// «Закрыть день» с главной: открыть чат и запустить вечерний сценарий.
  void _onHubCloseDayTap() {
    _openChatFromHub();
    unawaited(_onEveningConfirmHomeTap());
    // Кнопка исчезнет после отметки дня; обновим вечером/при следующем refresh.
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _hubInsights = HubInsights(
          summaryText: _hubInsights.summaryText,
          docsHint: _hubInsights.docsHint,
          eventText: _hubInsights.eventText,
          progressText: _hubInsights.progressText,
          forecastText: _hubInsights.forecastText,
          weeklyText: _hubInsights.weeklyText,
          morningText: _hubInsights.morningText,
          careText: _hubInsights.careText,
          sceneLine: _hubInsights.sceneLine,
          daySketch: _hubInsights.daySketch,
          askTodayKm: _hubInsights.askTodayKm,
          showCloseDay: false,
        );
      });
    });
  }

  /// Без трекера: тап по пробегу в строке телематики → ввод пробега в чате.
  Future<void> _onHubOdometerTap() async {
    _openChatFromHub();
    final prefs = await _ensurePrefs();
    await FreeTierMileageEngagementService.selectEntryMode(
      prefs: prefs,
      carId: _car.id,
      delta: false,
    );
    final prompt = FreeTierMileageEngagementService.promptForMode('full');
    if (!mounted || prompt == null) return;
    setState(() {
      _messages.add(ChatMessage.ai(prompt, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();
  }

  /// Только реальные алармы телематики / фона — не статусы настроения.
  String? _hubAlertText() {
    if (_hubChargeOrTow) {
      final v = _hubVoltageV;
      if (v != null && v > 0) {
        return 'В движении ${v.toStringAsFixed(1)} В — нет зарядки или эвакуатор';
      }
      return 'В движении нет зарядки — или меня везут';
    }
    final liveVoltage = _liveVoltageHubAlert();
    if (liveVoltage != null && liveVoltage.active) {
      return liveVoltage.stripText;
    }
    if (_chatMoodKindOverride == CarMoodKind.alert &&
        (_chatMoodTextOverride ?? '').trim().isNotEmpty) {
      return _chatMoodTextOverride!.trim();
    }
    if (_bondTowAlert && (_hubChargeOrTow || _hubVoltageV == null)) {
      return 'Не было зарядки в движении — или эвакуатор';
    }
    final liveNow = _liveVoltageHubAlert();
    final voltageKnown = _hubVoltageV != null && _hubVoltageV! > 0;
    final voltageOk = voltageKnown && (liveNow == null || !liveNow.active);
    if (_bondBatteryAlert && !voltageOk) {
      if (_hubVoltageV != null && _hubVoltageV! > 0) {
        return 'Низкое напряжение АКБ ${_hubVoltageV!.toStringAsFixed(1)} V';
      }
      return 'Низкое напряжение АКБ';
    }
    final service = (_serviceAlertLine ?? '').trim();
    if (service.isNotEmpty) return service;
    final cached = (_hubCachedAlarmLine ?? '').trim();
    if (cached.isNotEmpty) {
      final low = cached.toLowerCase();
      final voltageCached = low.contains('акб') ||
          low.contains('напряжен') ||
          low.contains('разряж') ||
          low.contains('зарядк');
      if (!(voltageOk && voltageCached)) return cached;
    }
    return null;
  }

  void _openChatFromHub() {
    setState(() {
      _currentIndex = 0;
      _chatOpen = true;
      _hubUsedChatInSession = true;
      TelemetryPollGate.mapTabActive = false;
    });
    unawaited(_restartChatTelemetryTimer());
    _scheduleScrollChatToEnd();
    unawaited(AppIconBadgeService.clearChatUnread());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatHeaderKey.currentState?.restoreDefaultSheet();
    });
  }

  Future<void> _onWaveHoldStart() async {
    if (_waveHoldActive || _isLoading) return;
    _waveHoldActive = true;
    _voiceGate.stop();
    _hubVoiceLoop = false;
    _hubVoiceContinueToken = _voiceGate.generation;
    final token = _hubVoiceContinueToken;
    _waveHoldText = '';
    await _carSpeech.stop();
    _hubTtsActive = false;
    _hubTurnScheduledSpeech = false;
    if (!_waveHoldActive || token != _hubVoiceContinueToken) return;
    final status = await Permission.microphone.request();
    if (!_waveHoldActive || token != _hubVoiceContinueToken || !mounted) return;
    if (!status.isGranted && !status.isLimited) {
      _waveHoldActive = false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Для голосового ввода нужен доступ к микрофону.'),
          action: SnackBarAction(label: 'Настройки', onPressed: openAppSettings),
        ),
      );
      return;
    }
    final available = await _ensureSpeechEngine();
    if (!_waveHoldActive || token != _hubVoiceContinueToken || !available || !mounted) {
      return;
    }
    _voiceResponseEnabled = true;
    setState(() => _isListening = true);
    CarVoiceWave.instance.listening();
    try {
      if (_speech.isListening) await _speech.stop();
    } catch (_) {}
    if (!_waveHoldActive || token != _hubVoiceContinueToken) return;
    await _speech.listen(
      onSoundLevelChange: CarVoiceWave.instance.listeningLevel,
      onResult: (result) {
        if (!_waveHoldActive) return;
        final text = result.recognizedWords.trim();
        if (text.isNotEmpty) _waveHoldText = text;
      },
      localeId: 'ru_RU',
      listenFor: const Duration(minutes: 2),
      pauseFor: const Duration(seconds: 30),
      listenOptions: _hubListenOptions,
    );
  }

  Future<void> _onWaveHoldEnd() async {
    if (!_waveHoldActive && _waveHoldText.isEmpty) return;
    _waveHoldActive = false;
    final text = _waveHoldText.trim();
    _waveHoldText = '';
    try {
      if (_speech.isListening) await _speech.stop();
    } catch (_) {}
    if (mounted) setState(() => _isListening = false);
    if (text.isEmpty || _isLoading) {
      CarVoiceWave.instance.idle();
      return;
    }
    CarVoiceWave.instance.thinking();
    _messageController.text = text;
    unawaited(_sendMessage());
  }

  /// Кнопка микрофона в чате: одна фраза в поле ввода, без кругового перезапуска.
  Future<void> _onComposerMicTap() async {
    if (_hubVoiceLoop) {
      await _stopHubVoice();
      return;
    }
    if (_composerDictation || _isListening) {
      _composerDictation = false;
      await _stopVoiceInput();
      return;
    }
    final status = await Permission.microphone.request();
    if (!status.isGranted && !status.isLimited) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Для голосового ввода нужен доступ к микрофону.'),
            action: SnackBarAction(label: 'Настройки', onPressed: openAppSettings),
          ),
        );
      }
      return;
    }
    final available = await _ensureSpeechEngine();
    if (!available || !mounted) return;
    _composerDictation = true;
    setState(() => _isListening = true);
    await _speech.listen(
      onResult: (result) {
        if (!_composerDictation || !mounted) return;
        final text = result.recognizedWords.trim();
        if (text.isNotEmpty) {
          _messageController.text = text;
          _messageController.selection =
              TextSelection.collapsed(offset: text.length);
          setState(() {});
        }
        if (result.finalResult) {
          _composerDictation = false;
          unawaited(_stopVoiceInput());
        }
      },
      localeId: 'ru_RU',
      listenFor: const Duration(seconds: 40),
      // Как на карте: иначе диктовка обрывается на полуслове.
      pauseFor: const Duration(seconds: 12),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  void _startHubVoiceDialogue() {
    if (_hubVoiceLoop) return;
    final epoch = _voiceGate.start();
    _hubVoiceContinueToken = epoch;
    VoiceTrace.session = epoch;
    _carSpeech.releaseEngineLock();
    VoiceTrace.event('voice_session_started', reason: 'user');
    setState(() {
      _hubVoiceLoop = true;
      _voiceResponseEnabled = true;
    });
    _proactiveDelivery.pause(const Duration(minutes: 25));
    unawaited(_startVoiceInput());
  }

  void _onHubVoiceWaveLongPress() {
    if (_hubVoiceLoop ||
        _hubTtsActive ||
        CarVoiceWave.instance.phase == CarVoiceWavePhase.speaking) {
      unawaited(_stopHubVoice());
      return;
    }
    _startHubVoiceDialogue();
  }

  /// Кнопка голосового вызова в чате: вкл/выкл устойчивый диалог.
  void _onChatVoiceCallTap() {
    if (_hubVoiceLoop) {
      HapticFeedback.mediumImpact();
      unawaited(_stopHubVoice());
      return;
    }
    _startHubVoiceDialogue();
  }

  /// Микрофон в композере: в активном диалоге только слушает/пауза, не выключает весь цикл.
  void _onHubMicTap() {
    if (_hubVoiceLoop) {
      if (_isListening) {
        unawaited(_stopVoiceInput());
        return;
      }
      if (_hubTtsActive || _isLoading) return;
      unawaited(_startVoiceInput());
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Удерживайте звуковую волну, говорите и отпустите — сообщение отправится.',
        ),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _scheduleHubListenResume({
    Duration delay = const Duration(milliseconds: 1400),
  }) {
    final epoch = _voiceGate.generation;
    if (!_voiceGate.mayTouchMic(
      epoch: epoch,
      screenAlive: mounted && _hubVoiceLoop,
    )) {
      return;
    }
    if (VoiceListenPolicy.scheduleBlocked(
      loading: _isLoading,
      hardMute: _sttHardMute,
      ttsActive: _hubTtsActive,
      turnScheduled: _hubTurnScheduledSpeech,
    )) {
      return;
    }
    final token = ++_hubVoiceContinueToken;
    VoiceTrace.event('mic_resume_scheduled', reason: 'after_reply');
    Future<void>.delayed(delay, () {
      if (token != _hubVoiceContinueToken || epoch != _voiceGate.generation) {
        VoiceTrace.event('mic_resume_cancelled', reason: 'stale');
        return;
      }
      if (!_hubVoiceLoop || !mounted) {
        VoiceTrace.event('mic_resume_rejected', reason: 'stopped');
        return;
      }
      if (_isLoading) return;
      if (_sttMutedNow()) {
        final until = _sttMutedUntil;
        final left = until == null
            ? const Duration(milliseconds: 400)
            : until.difference(DateTime.now()) + const Duration(milliseconds: 80);
        if (token == _hubVoiceContinueToken) {
          _scheduleHubListenResume(
            delay: left.isNegative ? const Duration(milliseconds: 200) : left,
          );
        }
        return;
      }
      _hubSttHandoff = false;
      _hubVoiceGotWords = false;
      unawaited(_resumeHubListening(epoch: epoch));
    });
  }

  void _continueHubVoiceAfterReply() => _scheduleHubListenResume();

  /// Если озвучка оборвалась, микрофон не остаётся выключенным до ручного перезапуска.
  void _releaseVoiceAfterPlayback({required bool resume}) {
    _voiceWatch.cancel();
    _voiceGate.endPlayback();
    _hubTtsActive = false;
    _hubTurnScheduledSpeech = false;
    _sttHardMute = false;
    _sttMutedUntil = DateTime.now().add(const Duration(milliseconds: 400));
    if (resume && _hubVoiceLoop && mounted) {
      _scheduleHubListenResume(delay: const Duration(milliseconds: 400));
    } else {
      CarVoiceWave.instance.idle();
    }
  }

  void _armVoicePlaybackWatchdog() {
    if (!_hubVoiceLoop || !mounted) return;
    _voiceWatch.arm(() {
      if (!mounted || !_hubVoiceLoop) return;
      if (!_sttHardMute && !_hubTtsActive) return;
      unawaited(_carSpeech.stop());
      _releaseVoiceAfterPlayback(resume: true);
    });
  }

  Future<void> _stopHubVoice({bool silent = false}) async {
    final wasHub = _hubVoiceLoop;
    _voiceGate.stop();
    _hubVoiceContinueToken = _voiceGate.generation;
    VoiceTrace.session = _voiceGate.generation;
    if (wasHub) {
      VoiceTrace.event(
        'voice_session_stopped',
        reason: silent ? 'map_nav' : 'user',
      );
      VoiceTrace.event(
        'mic_stop_requested',
        reason: silent ? 'map_nav' : 'user',
      );
    }
    _carSpeech.releaseEngineLock();
    _hubVoiceLoop = false;
    _voiceResponseEnabled = false;
    _composerDictation = false;
    _hubVoiceGotWords = false;
    _hubTtsActive = false;
    _hubTurnScheduledSpeech = false;
    _sttHardMute = false;
    _sttMutedUntil = null;
    _voiceWatch.cancel();
    _hubRelistenTimer?.cancel();
    _hubUtteranceTimer?.cancel();
    if (mounted) setState(() => _isListening = false);
    await _stopTts();
    await Future.wait([
      ContinuousCallEar.instance.stop(),
      _cancelAllSpeechListening(),
    ]).timeout(const Duration(seconds: 4), onTimeout: () => const []);
    if (wasHub) {
      VoiceTrace.event(
        'mic_stopped',
        reason: silent ? 'map_nav' : 'user',
        result: 'ok',
      );
    }
    CarVoiceWave.instance.idle();
    _proactiveDelivery.resume();
    if (mounted) {
      setState(() {});
      if (wasHub && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Голосовой диалог выключен'),
            duration: Duration(seconds: 1),
          ),
        );
      }
    }
  }

  void _onHubNowPlayingChanged() {
    if (!mounted) return;
    setState(() {
      _hubNowPlaying = NowPlayingMediaService.instance.snapshot;
    });
  }

  void _onHubMusicUiChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _openHubMusicPicker() async {
    if (!mounted) return;
    // Не звать _speakResponse здесь: он сразу возобновляет микрофон хаба.
    final ok = await showMusicSourceSheet(
      context,
      speakHint: '${_car.getDisplayName()}: что включить?',
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _hubNowPlaying = NowPlayingMediaService.instance.snapshot;
      });
    }
  }

  /// Подмена текста в чат после «расскажи» в musicOrInfo (этап 2).
  String? _voiceConversationRewrite;

  /// Уточнения / отмена / продолжение pending (этап 2) до музыки и чата.
  Future<bool> _tryHandleHubVoiceDialog(String text) async {
    final name = _car.getDisplayName();
    final intent = VoiceIntentResolver.resolve(text, carName: name);
    if (intent.kind == VoiceIntentKind.needsClarification) {
      final prompt = intent.clarificationPrompt?.trim().isNotEmpty == true
          ? intent.clarificationPrompt!.trim()
          : 'Уточни, пожалуйста, $name.';
      // Всегда показать подсказку (не только в voice loop) — иначе typed
      // «включи что-нибудь» оставляет silent pending.
      if (mounted) {
        if (_hubVoiceLoop) {
          unawaited(_speakResponse(prompt));
        }
        if (!_chatOpen) _openChatFromHub();
        setState(() {
          _messages.add(
            ChatMessage.ai(prompt, emotion: ChatMessageEmotion.care),
          );
        });
        _scrollToBottom();
        _schedulePersistChat();
      }
      return true;
    }
    if (intent.kind == VoiceIntentKind.cancelledClarification) {
      final reply = 'Хорошо, $name.';
      if (mounted) {
        if (_hubVoiceLoop) {
          unawaited(_speakResponse(reply));
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(reply)),
        );
      }
      return true;
    }
    if (intent.conversationRewrite != null &&
        intent.conversationRewrite!.trim().isNotEmpty) {
      _voiceConversationRewrite = intent.conversationRewrite!.trim();
      return false;
    }
    // Только продолжение уточнения («Rammstein» / «музыку»), не весь music router.
    if (intent.kind == VoiceIntentKind.action &&
        intent.isMusicAction &&
        intent.action != null &&
        (intent.reason.startsWith('pending_music') ||
            intent.reason == 'pending_music_vague_filled' ||
            intent.reason == 'pending_music_or_info_music')) {
      return _executeHubMusicAction(intent.action!);
    }
    return false;
  }

  Future<bool> _tryHandleHubMusicCommand(String text) async {
    // Составная фраза («музыка и заправка») — в ChatMessageRouter.plan, не сюда.
    if (VoiceText.isMixed(text, carName: _car.getDisplayName())) {
      return false;
    }
    // Сначала диалоговые уточнения (не уводить «что-нибудь» в musicOpen).
    if (await _tryHandleHubVoiceDialog(text)) return true;

    final mediaProbe = NowPlayingMediaService.instance;
    // Не считать «есть трек в MediaSession» музыкальным контекстом:
    // иначе любая фраза («дом Бутова») уходит в поиск артиста при выключенной музыке.
    final inMusicCtx = mediaProbe.lastVoiceQuery != null ||
        MusicPlayerUi.instance.visible ||
        mediaProbe.snapshot.playing;

    // Место / адрес / маршрут — никогда не музыка.
    if (MusicVoiceParse.looksLikePlaceNotMusic(text) ||
        NavigationVoice.looksLikeRouteRequest(text) ||
        NavigationVoice.cancels(text)) {
      mediaProbe.clearVoiceQuery();
      VoiceDialogContext.instance.clear();
      return false;
    }
    // Погода / «сможем включить?» — не в Я.Музыку.
    // Но чистая команда «включи X» при уже играющей музыке — смена трека.
    if (ChatIntent.isWeatherQuery(text)) {
      mediaProbe.clearVoiceQuery();
      VoiceDialogContext.instance.clear();
      return false;
    }
    if (MusicVoiceParse.looksLikeChatNotMusic(text) &&
        !MusicVoiceParse.hasPlayImperativePublic(text)) {
      mediaProbe.clearVoiceQuery();
      VoiceDialogContext.instance.clear();
      return false;
    }
    // Разговор / приветствие важнее follow-up — кроме явного «включи …».
    if (MusicVoiceParse.looksLikeGeneralConversation(text) &&
        !MusicVoiceParse.hasPlayImperativePublic(text)) {
      mediaProbe.clearVoiceQuery();
      return false;
    }
    // Навигация / разделы важнее музыкального follow-up.
    if (NavigationVoice.looksLikeRouteRequest(text) ||
        NavigationVoice.cancels(text) ||
        NavigationVoice.dismissesSearchResults(text)) {
      return false;
    }
    if (CarsoulCommandRegistry.matchOpenOrAction(text) != null) {
      return false;
    }
    // Follow-up: «а теперь Metallica» / смена группы во время игры.
    VoiceAction? action = VoiceActionRouter.resolve(text);
    if (!action.isMusic) {
      final follow = inMusicCtx
          ? VoiceActionRouter.resolveMusicFollowUp(text)
          : null;
      if (follow != null && follow.isMusic) {
        action = follow;
      } else if (inMusicCtx &&
          (ChatIntent.norm(text) == 'выключи' ||
              ChatIntent.norm(text) == 'останови')) {
        action = VoiceAction(VoiceActionKind.musicPause, raw: text);
      } else if (MusicVoiceParse.hasPlayImperativePublic(text) ||
          MusicVoiceParse.isMusicSwitchWithoutQuery(text)) {
        // Смена трека/группы — никогда в GPT («я машина, не умею музыку»).
        final forced = MusicVoiceParse.parsePlayQuery(text) ??
            MusicVoiceParse.parseFollowUp(text);
        if (forced != null) {
          action = VoiceAction(
            VoiceActionKind.musicPlayQuery,
            raw: text,
            musicQuery: forced,
          );
        } else if (MusicVoiceParse.isMusicSwitchWithoutQuery(text)) {
          action = VoiceAction(VoiceActionKind.musicOpen, raw: text);
        } else {
          return false;
        }
      } else if (inMusicCtx) {
        // Не музыка — сбросить sticky, чтобы следующие фразы шли в чат.
        mediaProbe.clearVoiceQuery();
        return false;
      } else {
        return false;
      }
    }
    return _executeHubMusicAction(action);
  }

  Future<bool> _executeHubMusicAction(VoiceAction action) async {
    final media = NowPlayingMediaService.instance;
    await media.start();
    await media.refresh();
    final name = _car.getDisplayName();
    switch (action.kind) {
      case VoiceActionKind.musicPreferSource:
        final hint = action.preferredHint ?? MusicPreferredHint.ask;
        if (!mounted) return true;
        final reply = await MusicVoiceActions.applyPreferredHint(
          carName: name,
          hint: hint,
          context: context,
        );
        if (mounted && _hubVoiceLoop) {
          unawaited(_speakResponse(reply));
        }
        return true;
      case VoiceActionKind.musicPlayQuery:
        final q = action.musicQuery;
        if (q == null || !mounted) return true;
        final reply = await MusicVoiceActions.playQuery(
          carName: name,
          query: q,
          context: context,
        );
        if (mounted && _hubVoiceLoop) {
          unawaited(_speakResponse(reply));
        }
        return true;
      case VoiceActionKind.musicOpen:
        if (!mounted) return true;
        final reply = await MusicVoiceActions.openMusic(
          carName: name,
          context: context,
        );
        if (mounted && _hubVoiceLoop) {
          unawaited(_speakResponse(reply));
        }
        return true;
      case VoiceActionKind.musicPlay:
        final snap = media.snapshot;
        if (snap.playing || snap.hasTrack) {
          if (!snap.playing) await media.play();
          MusicPlayerUi.instance.open();
          return true;
        }
        if (!mounted) return true;
        await MusicVoiceActions.openMusic(carName: name, context: context);
        return true;
      case VoiceActionKind.musicPause:
        await media.pause();
        MusicPlayerUi.instance.open();
        return true;
      case VoiceActionKind.musicPlayPause:
        await media.playPause();
        MusicPlayerUi.instance.open();
        return true;
      case VoiceActionKind.musicNext:
        await media.skipNext();
        MusicPlayerUi.instance.open();
        return true;
      case VoiceActionKind.musicPrevious:
        await media.skipPrevious();
        MusicPlayerUi.instance.open();
        return true;
      case VoiceActionKind.musicLouder:
        await media.volumeUp();
        MusicPlayerUi.instance.open();
        return true;
      case VoiceActionKind.musicQuieter:
        await media.volumeDown();
        MusicPlayerUi.instance.open();
        return true;
      default:
        return false;
    }
  }

  void _onHomeTextSend(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isLoading) return;
    unawaited(() async {
      if (await _tryHandleHubMusicCommand(trimmed)) return;
      if (!mounted) return;
      if (!_chatOpen) _openChatFromHub();
      _messageController.text = trimmed;
      await _sendMessage();
    }());
  }

  void _sendTextFromHub(String text) {
    if (!_hubVoiceLoop) return;
    final trimmed = text.trim();
    if (VoiceListenPolicy.discardUtterance(
      empty: trimmed.isEmpty,
      loading: _isLoading,
      echo: _isSpeakerEcho(trimmed),
    )) {
      _hubVoiceGotWords = false;
      _hubSttHandoff = false;
      _continueHubVoiceAfterReply();
      return;
    }
    unawaited(() async {
      if (await _tryHandleHubMusicCommand(trimmed)) {
        _hubVoiceGotWords = false;
        _hubSttHandoff = false;
        _continueHubVoiceAfterReply();
        return;
      }
      if (!mounted) return;
      if (_hubVoiceLoop) CarVoiceWave.instance.thinking();
      _messageController.text = trimmed;
      await _sendMessage();
    }());
  }

  Future<void> _showEconomySaveFromHub() async {
    if (!mounted) return;
    await showEconomySaveSheet(
      context: context,
      onFuelDeals: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EconomyFuelDealsScreen(car: _car),
          ),
        );
      },
      onInsuranceDeals: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EconomyInsuranceDealsScreen(car: _car),
          ),
        );
      },
      onSavingsAnalytics: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EconomySavingsScreen(car: _car),
          ),
        );
      },
    );
  }

  void _navigateBackToHub() {
    if (_chatOpen) {
      _closeChatToHub();
      return;
    }
    if (_currentIndex != 0) {
      _goHomeHub();
    }
  }

  void _closeChatToHub() {
    setState(() {
      _chatOpen = false;
      _currentIndex = 0;
    });
    unawaited(_restartChatTelemetryTimer());
    _chatHeaderKey.currentState?.closeSheet();
    _continueHubVoiceAfterReply();
  }

  String get _engineLockPrefKey => 'engine_start_lock_v1_${_car.id}';
  String get _hotkeepPrefKey => 'car_${_car.id}_hotkeep_target_c';

  int _savedScaleCelsius(int? raw) {
    if (raw == null) return 0;
    if (raw >= 5 && raw <= 30 && raw % 5 == 0) return raw;
    return 0;
  }

  String _latestAssistantText() {
    for (var i = _messages.length - 1; i >= 0; i--) {
      if (_messages[i].isUserMessage) continue;
      final raw = _messages[i].text.trim();
      if (raw.isEmpty) continue;
      final plain = ChatEmotionTags.parse(raw).text.trim();
      return plain.isEmpty ? raw : plain;
    }
    return '';
  }

  List<DriveControlCommand> _driveCommandRows({
    required bool locked,
    required EngineRunDisplay engine,
    required int warm,
    required int keep,
  }) {
    final enabled = _driveMenuKeys ?? const <String>{};
    final busy = _driveCmdBusy;
    final stops = engine.tapStops;
    return <DriveControlCommand>[
      if (enabled.contains('engine_start'))
        DriveControlCommand(
          title: engine.title,
          status: busy ? 'Отправка…' : engine.status,
          explanation:
              'Нажатие отправляет команду запуска. Пока машина не подтвердила запуск ростом '
              'напряжения, статус — «Завожу двигатель». После подтверждения — «Двигатель запущен», '
              'а строка меняется на «Заглушить двигатель». Если мотор заглох или вы уехали, '
              'строка снова становится «Запуск двигателя».',
          icon: stops ? Icons.stop_circle_outlined : Icons.key_rounded,
          imageAsset: 'assets/controls/drive_start.jpg',
          forAllKits: false,
          onTap: busy ? null : () => unawaited(_toggleEngineRun(start: !stops)),
        ),
      if (enabled.contains('warmup'))
        DriveControlCommand(
          title: 'Прогрев до температуры',
          status: busy
              ? 'Отправка…'
              : (warm >= 5
                  ? 'Цель: $warm °C — нажмите строку для отправки'
                  : 'Выберите температуру на шкале, затем нажмите строку'),
          explanation:
              'Сначала ползунком выберите цель от +5 до +30 °C (шаг 5). «выкл» (0) сбрасывает выбор. '
              'Команда на прибор уходит только после нажатия на название «Прогрев до температуры».',
          icon: Icons.device_thermostat,
          imageAsset: 'assets/controls/drive_warm.jpg',
          forAllKits: false,
          onTap: busy ? null : () => unawaited(_applyWarmupFromScale()),
          temperature: DriveTemperatureScale(
            value: warm,
            onSelected: busy ? (_) {} : (c) => unawaited(_persistWarmupTarget(c)),
          ),
        ),
      if (enabled.contains('hotkeep'))
        DriveControlCommand(
          title: 'Поддержание температуры',
          status: busy
              ? 'Отправка…'
              : (keep >= 5
                  ? 'Цель: $keep °C — нажмите строку для отправки'
                  : 'Выберите температуру на шкале, затем нажмите строку'),
          explanation:
              'Сначала выберите температуру на шкале (5–30 °C). Затем нажмите «Поддержание температуры» — '
              'автомобиль прогреет салон, заглушит мотор и будет поддерживать тепло.',
          icon: Icons.thermostat_auto,
          imageAsset: 'assets/controls/drive_keep.jpg',
          forAllKits: false,
          onTap: busy ? null : () => unawaited(_applyHotKeepFromScale()),
          temperature: DriveTemperatureScale(
            value: keep,
            onSelected: busy ? (_) {} : (c) => unawaited(_persistHotkeepTarget(c)),
          ),
        ),
      if (enabled.contains('engine_lock'))
        DriveControlCommand(
          title: locked
              ? 'Снять блокировку запуска'
              : 'Заблокировать запуск',
          status: busy
              ? 'Отправка…'
              : (locked ? 'Запуск запрещён' : 'Запуск разрешён'),
          explanation: locked
              ? 'Запуск сейчас запрещён. Нажатие снимает блокировку — двигатель снова можно завести.'
              : 'Нажатие запрещает удалённый запуск двигателя. Пока запрет действует, строка меняется на «Снять блокировку запуска».',
          icon: locked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
          imageAsset: 'assets/controls/drive_lock.jpg',
          forAllKits: false,
          onTap: busy ? null : () => unawaited(_toggleEngineLock(lock: !locked)),
        ),
    ];
  }

  String _formatRecorderElapsed(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = d.inHours;
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  DriveRouteRecorderUi _recorderUi() {
    final r = PhoneRouteRecorder.instance;
    return DriveRouteRecorderUi(
      recording: r.recording,
      distanceLabel: '${r.distanceKm.toStringAsFixed(2)} км',
      timeLabel: _formatRecorderElapsed(r.elapsed),
    );
  }

  Future<void> _togglePhoneRouteRecording() async {
    final r = PhoneRouteRecorder.instance;
    if (r.recording) {
      final data = await r.stop();
      await _commitPhoneTrip(data);
      await _refreshDriveSheet();
      return;
    }
    final ok = await r.start(forCarId: _car.id);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Нужен доступ к геолокации для записи')),
      );
    }
    if (ok) unawaited(_worldOnTripStarted(source: 'phone'));
    await _refreshDriveSheet();
    unawaited(WidgetDataService.updateWidgetData(_car));
  }

  Future<void> _savePhoneRouteRecording() async {
    final data = await PhoneRouteRecorder.instance.stop();
    await _commitPhoneTrip(data);
    await _refreshDriveSheet();
  }

  /// Сохраняет маршрут, начало и конец на карте. Пробег телефона добавляется
  /// только если у машины нет трекера — иначе километры уже идут из телематики.
  Future<void> _commitPhoneTrip(
    ({
      List<GeoPoint> track,
      List<int> times,
      double km,
      int? carId,
      DateTime? startedAt,
    })? data,
  ) async {
    if (data == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Мало точек для маршрута')),
        );
      }
      return;
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final tripId = data.startedAt?.millisecondsSinceEpoch ??
        DateTime.now().millisecondsSinceEpoch;
    final prefs = await SharedPreferences.getInstance();
    final appliedKey = 'car_${_car.id}_phone_trip_applied';
    final applied = prefs.getStringList(appliedKey) ?? <String>[];
    final idText = '$tripId';
    final hasTracker = FeatureFlags.carHasTracker(_car);
    if (!applied.contains(idText) && !hasTracker && data.track.length >= 2) {
      final items = <Map<String, dynamic>>[];
      for (var i = 0; i < data.track.length; i++) {
        final ts = i < data.times.length
            ? DateTime.fromMillisecondsSinceEpoch(data.times[i], isUtc: true)
            : DateTime.now().toUtc();
        items.add({
          'latitude': data.track[i].lat,
          'longitude': data.track[i].lon,
          'timestamp': ts.toIso8601String(),
        });
      }
      final mileage = await VirtualOdometerService.updateFromTrackItems(
        carId: _car.id,
        fallbackBaseMileage: _car.currentMileage,
        items: items,
      );
      applied.add(idText);
      if (applied.length > 40) {
        applied.removeRange(0, applied.length - 40);
      }
      await prefs.setStringList(appliedKey, applied);
      if (!auth.isOfflineStyleAccount) {
        try {
          await auth.apiService.updateCarProfile(
            _car.id,
            currentMileage: mileage,
          );
        } catch (_) {}
      }
    }
    // Только в историю поездок — не в библиотеку «Маршруты» / GPX.
    await SavedRoutesStore.insert(
      userId: auth.userId,
      draft: SavedRoute(
        id: 0,
        title: 'Поездка ${_car.getDisplayName()}',
        distanceKm: data.km,
        notes: 'phone:$tripId',
        track: data.track,
        trackTimesMs: data.times,
        createdMs: tripId,
        isLibraryRoute: false,
      ),
    );
    final start = data.track.first;
    final end = data.track.last;
    final logKey = 'car_${_car.id}_phone_trip_log_v1';
    final raw = prefs.getString(logKey);
    final log = <Map<String, dynamic>>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final e in decoded) {
            if (e is Map) log.add(Map<String, dynamic>.from(e));
          }
        }
      } catch (_) {}
    }
    log.insert(0, {
      'id': tripId,
      'km': data.km,
      'startedAt': data.startedAt?.toIso8601String(),
      // Время прибытия нужно, чтобы замечать привычки (дом, работа, выезды).
      'endedAt': DateTime.now().toIso8601String(),
      'startLat': start.lat,
      'startLon': start.lon,
      'endLat': end.lat,
      'endLon': end.lon,
    });
    // 120 поездок — около двух месяцев: хватает, чтобы увидеть привычки.
    if (log.length > 120) log.removeRange(120, log.length);
    await prefs.setString(logKey, jsonEncode(log));
    unawaited(
      _worldOnTripFinished(
        source: 'phone',
        km: data.km,
        tripId: '$tripId',
        startedAt: data.startedAt,
      ),
    );
    CarCloudSyncService.schedulePush(auth.apiService, _car.id);
    unawaited(WidgetDataService.updateWidgetData(_car));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          hasTracker
              ? 'Поездка сохранена. Пробег считает трекер, телефон его не дублирует.'
              : 'Поездка сохранена: ${data.km.toStringAsFixed(1)} км. На карте отмечены старт и финиш.',
        ),
      ),
    );
  }

  Future<void> _sendMapSosFromDrive(String? message) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    double? lat;
    double? lon;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      lat = pos.latitude;
      lon = pos.longitude;
    } catch (_) {}
    if (lat == null || lon == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось определить координаты для SOS')),
      );
      return;
    }
    try {
      await SosClient.create(
        api: auth.apiService,
        latitude: lat,
        longitude: lon,
        message: message,
        carId: _car.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('SOS отправлен друзьям на карте')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('SOS: $e')),
      );
    }
  }

  Future<void> _showDriveSosSheet() async {
    if (_driveSosSheetOpen) return;
    _driveSosSheetOpen = true;
    try {
      await showSosHelpSheet(
        context: context,
        vehicleLabel: _car.getDisplayName(),
        onMapSos: _sendMapSosFromDrive,
      );
    } finally {
      _driveSosSheetOpen = false;
    }
  }

  Future<void> _refreshDriveSheet() async {
    if (_driveMenuKeys == null || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final mood = (_bondMoodKey ?? 'calm').trim();
    _driveSheet.value = DriveSheetSnapshot(
      carName: _car.getDisplayName(),
      moodKey: mood.isEmpty ? 'calm' : mood,
      carId: _car.id,
      chatText: _latestAssistantText(),
      commands: _driveCommandRows(
        locked: prefs.getString(_engineLockPrefKey) == 'locked',
        engine: EngineRunLogic.display(
          EngineRunStore.load(prefs, _car.id),
          _engineEvidence(prefs),
          DateTime.now(),
        ),
        warm: _savedScaleCelsius(prefs.getInt('car_${_car.id}_warmup_target_c')),
        keep: _savedScaleCelsius(prefs.getInt(_hotkeepPrefKey)),
      ),
      onVoiceTap: _startHubVoiceDialogue,
      recorder: _recorderUi(),
      onRecorderToggle: () => unawaited(_togglePhoneRouteRecording()),
      onRecorderSave: () => unawaited(_savePhoneRouteRecording()),
      onSosTap: () => unawaited(_showDriveSosSheet()),
    );
  }

  static const Set<String> _kDefaultDriveMenuKeys = {
    'engine_start',
    'warmup',
    'hotkeep',
    'engine_lock',
  };

  Future<void> _reloadDriveMenuKeys() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isDemoAccount) {
      _driveMenuKeys = _kDefaultDriveMenuKeys;
    } else if (_car.id > 0) {
      try {
        final keys =
            (await auth.apiService.getDriveMenuCommands(_car.id)).toSet();
        _driveMenuKeys = keys.isEmpty ? _kDefaultDriveMenuKeys : keys;
      } catch (_) {
        _driveMenuKeys ??= _kDefaultDriveMenuKeys;
      }
    } else {
      _driveMenuKeys = _kDefaultDriveMenuKeys;
    }
    if (mounted) await _refreshDriveSheet();
  }

  Future<void> _showDriveControls() async {
    // Повторные тапы по «Старт», пока меню тормозит / уже открыто — игнор.
    if (_driveSheetOpen) return;
    _driveSheetOpen = true;
    try {
      // Сразу показываем меню с кэшем/дефолтом — сеть не блокирует UI.
      _driveMenuKeys ??= _kDefaultDriveMenuKeys;
      if (!mounted) return;
      await _refreshDriveSheet();
      if (!mounted) return;
      unawaited(_reloadDriveMenuKeys());
      void onRecorderTick() {
        if (mounted) unawaited(_refreshDriveSheet());
      }
      PhoneRouteRecorder.instance.addListener(onRecorderTick);
      try {
        await showDriveControlsSheet(context: context, snapshot: _driveSheet);
      } finally {
        PhoneRouteRecorder.instance.removeListener(onRecorderTick);
      }
    } finally {
      _driveSheetOpen = false;
    }
  }

  Future<T?> _runDriveCommand<T>(Future<T> Function() action) async {
    if (_driveCmdBusy) return null;
    _driveCmdBusy = true;
    await _refreshDriveSheet();
    try {
      return await action();
    } finally {
      _driveCmdBusy = false;
      if (mounted) await _refreshDriveSheet();
    }
  }

  Future<void> _toggleEngineRun({required bool start}) async {
    await _runDriveCommand(() async {
      final command = start ? 'start' : 'stop';
      final r = await _sendCommandPreferTcpThenMaybeSms(command);
      if (!mounted) return;
      if (r.ok) {
        await _rememberWarmupTargetForCommand(command);
      }
      if (!mounted) return;
      _addCommandDelivery(
        transportOk: r.ok,
        reachedDevice: r.reachedDevice,
        viaSms: r.viaSms,
        commandId: r.commandId,
        action: start ? 'Запускаю двигатель.' : 'Глушу двигатель.',
        fail: start
            ? 'Не удалось отправить команду запуска.'
            : 'Не удалось отправить команду остановки.',
        remoteCommand: command,
      );
    });
  }

  String get _warmupTargetPrefKey => 'car_${_car.id}_warmup_target_c';

  Future<void> _persistWarmupTarget(int celsius) async {
    final prefs = await SharedPreferences.getInstance();
    if (celsius < 5) {
      await prefs.remove(_warmupTargetPrefKey);
    } else {
      await prefs.setInt(_warmupTargetPrefKey, celsius);
    }
    await _refreshDriveSheet();
  }

  Future<void> _persistHotkeepTarget(int celsius) async {
    final prefs = await SharedPreferences.getInstance();
    if (celsius < 5) {
      await prefs.remove(_hotkeepPrefKey);
    } else {
      await prefs.setInt(_hotkeepPrefKey, celsius);
    }
    await _refreshDriveSheet();
  }

  Future<void> _applyWarmupFromScale() async {
    final prefs = await SharedPreferences.getInstance();
    final c = _savedScaleCelsius(prefs.getInt(_warmupTargetPrefKey));
    if (c < 5) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Сначала выберите температуру на шкале (5–30 °C)'),
        ),
      );
      return;
    }
    await _sendWarmTo(c);
  }

  Future<void> _applyHotKeepFromScale() async {
    final prefs = await SharedPreferences.getInstance();
    final c = _savedScaleCelsius(prefs.getInt(_hotkeepPrefKey));
    if (c < 5) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Сначала выберите температуру на шкале (5–30 °C)'),
        ),
      );
      return;
    }
    await _sendHotKeep(c);
  }

  Future<void> _sendWarmTo(int celsius) async {
    if (celsius < 5 || celsius > 30 || celsius % 5 != 0) return;
    await _runDriveCommand(() async {
      final command = 'hot$celsius';
      final r = await _sendCommandPreferTcpThenMaybeSms(command);
      if (!mounted) return;
      if (r.ok) {
        await _rememberWarmupTargetForCommand(command);
      }
      if (!mounted) return;
      _addCommandDelivery(
        transportOk: r.ok,
        reachedDevice: r.reachedDevice,
        viaSms: r.viaSms,
        commandId: r.commandId,
        action: 'Прогреваю до $celsius °C.',
        fail: 'Не удалось отправить команду прогрева до $celsius °C.',
        remoteCommand: command,
      );
    });
  }

  Future<void> _sendHotKeep(int celsius) async {
    if (celsius < 5 || celsius > 30 || celsius % 5 != 0) return;
    await _runDriveCommand(() async {
      final command = 'hotkeep$celsius';
      final r = await _sendCommandPreferTcpThenMaybeSms(command);
      if (!mounted) return;
      if (r.ok) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_hotkeepPrefKey, celsius);
      }
      if (!mounted) return;
      _addCommandDelivery(
        transportOk: r.ok,
        reachedDevice: r.reachedDevice,
        viaSms: r.viaSms,
        commandId: r.commandId,
        action: 'Поддерживаю температуру $celsius °C.',
        fail: 'Не удалось отправить команду поддержания $celsius °C.',
      );
    });
  }

  Future<void> _toggleEngineLock({required bool lock}) async {
    await _runDriveCommand(() async {
      final r = await _sendCommandPreferTcpThenMaybeSms(
        lock ? 'dtm:out0=1' : 'dtm:out0=0',
      );
      if (!mounted) return;
      if (r.ok) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _engineLockPrefKey,
          lock ? 'locked' : 'unlocked',
        );
      }
      if (!mounted) return;
      _addCommandDelivery(
        transportOk: r.ok,
        reachedDevice: r.reachedDevice,
        viaSms: r.viaSms,
        commandId: r.commandId,
        action: lock
            ? 'Блокирую запуск двигателя.'
            : 'Разблокирую запуск двигателя.',
        fail: lock
            ? 'Не удалось отправить команду блокировки.'
            : 'Не удалось отправить команду разблокировки.',
      );
    });
  }

  void _openTripHistory() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => HubTabHostScreen(
          title: 'Истории',
          tabs: const ['Поездки', 'Ремонты'],
          pages: [
            TripHistoryScreen(
              userId: auth.userId,
              car: _car,
              embedInParent: true,
              onOpenOnMap: (route) {
                SavedRouteMapPreview.instance.show(route);
                Navigator.of(context).pop();
                _goToMainSection(1);
              },
            ),
            HistoryScreen(
              key: ValueKey('history_tab_${_car.id}'),
              car: _car,
              embedInParent: true,
              onShowStoOnMap: () {
                Navigator.of(context).pop();
                setState(() {
                  _currentIndex = 1;
                  _mapScreenInitialSearchSto = true;
                  _resetMapSlot();
                });
              },
              onServiceComponentsChanged: () =>
                  setState(() => _dataVersion++),
            ),
          ],
        ),
      ),
    );
  }

  void _openRoutesFromHub() {
    unawaited(
      showRoutesMenuSheet(
        context,
        useRootNavigator: true,
        onShowRouteOnMap: (route) async {
          SavedRouteMapPreview.instance.show(route);
          _goToMainSection(1);
        },
      ),
    );
  }

  void _goToMainSection(int index) {
    // На карте мик хаба блокирует STT композера и музыку по голосу.
    if (index == 1 && _hubVoiceLoop) {
      unawaited(_stopHubVoice(silent: true));
    }
    setState(() {
      _currentIndex = index;
      _chatOpen = false;
      TelemetryPollGate.mapTabActive = index == 1;
    });
    unawaited(() async {
      final p = await SharedPreferences.getInstance();
      await p.setInt(AppConstants.lastMainNavIndexKey, index);
    }());
    unawaited(_restartChatTelemetryTimer());
  }

  void _goHomeHub() {
    setState(() {
      _currentIndex = 0;
      _chatOpen = false;
      TelemetryPollGate.mapTabActive = false;
    });
    unawaited(() async {
      final p = await SharedPreferences.getInstance();
      await p.setInt(AppConstants.lastMainNavIndexKey, 0);
    }());
    unawaited(_restartChatTelemetryTimer());
  }

  void _openAchievementsFromHub() {
    unawaited(_openCarSoulProfile());
  }

  Future<void> _openCarSoulProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HubTabHostScreen(
          title: 'Достижения',
          tabs: const ['Достижения', 'Информация'],
          pages: [
            CarSoulProfileScreen(
              car: _car,
              bondScore: _bondScore,
              bondLabel: _bondLabel,
              daysTogether: _bondDaysTogether,
              kmTogether: _bondKmTogether,
              drivenToday: _bondDrivenToday,
              badges: _bondBadges,
              neglectedDays: _bondNeglectedDays,
              overdueCount: _bondOverdueCount,
              rank: _bondRank,
              moodTip: _bondMoodTip,
              bondMoodKey: _bondMoodKey,
              bondMoodLabel: _bondMoodLabel,
              realAgeYears: _feltRealAgeYears,
              feltAgeYears: _feltAgeYears,
              feltAgeLabel: _feltAgeLabel,
              feltAgeTip: _feltAgeTip,
              statusText: _chatStatusText,
              embedInParent: true,
            ),
            CarMemoryScreen(
              car: _car,
              female: _bondCarFemale,
              embedInParent: true,
              onTellStory: () {
                Navigator.of(context).maybePop();
                unawaited(_worldStartStory());
              },
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    _worldSyncMemory();
    setState(() {});
  }

  Future<void> _openGarageFromHub() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MyGarageScreen()),
    );
    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final uid = auth.userId ?? 0;
    await MyGarageActivityService.refresh(
      auth.apiService,
      currentUserId: uid,
      carId: _car.id,
    );
    if (mounted) setState(() {});
  }

  Future<void> _showDocumentsFromHub() async {
    final docs = await CarDocumentsStore.load(_car.id);
    if (!mounted) return;
    final subtitles = <CarDocumentKind, String>{};
    for (final k in CarDocumentKind.values) {
      final d = docs[k];
      final n = d?.fields['number']?.trim() ?? '';
      subtitles[k] = n.isEmpty ? 'Не заполнено' : n;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'Всё под рукой',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                ),
              ),
              ...buildDocumentKindTiles(
                context: ctx,
                subtitles: subtitles,
                onOpen: (kind) async {
                  Navigator.of(ctx).pop();
                  await _openCarDocumentFromHub(kind);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openCarDocumentFromHub(CarDocumentKind kind) async {
    final docs = await CarDocumentsStore.load(_car.id);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CarDocumentEditorScreen(
          carId: _car.id,
          kind: kind,
          initial: docs[kind],
        ),
      ),
    );
  }

  Widget _buildChatDock() {
    return HubBottomDock(
      chatOpen: true,
      onDocuments: () => unawaited(_showDocumentsFromHub()),
      onStartStop: _closeChatToHub,
      onGarage: () => unawaited(_openGarageFromHub()),
    );
  }

  Widget _buildChatScreen() {
    final items = _buildChatListItems();
    return LayoutBuilder(
      builder: (context, constraints) {
        const compactHeader = 128.0;
        const inputH = 72.0;
        final extra = (_debugOverlayEnabled ? 52.0 : 0.0) +
            (_replyToMessage != null ? 56.0 : 0.0);
        final sheetMax = (constraints.maxHeight - compactHeader - inputH - extra)
            .clamp(280.0, 4000.0);
        return Column(
      children: [
        // Динамический заголовок: аватар + статус
        ChatHeader(
          key: _chatHeaderKey,
          car: _car,
          statusKind: _chatStatusKind,
          statusText: _chatStatusText,
          moodKindOverride: _chatMoodKindOverride,
          moodTextOverride: _chatMoodTextOverride,
          bondScore: _bondScore,
          bondLabel: _bondLabel,
          daysTogether: _bondDaysTogether,
          kmTogether: _bondKmTogether,
          drivenToday: _bondDrivenToday,
          badges: _bondBadges,
          neglectedDays: _bondNeglectedDays,
          overdueCount: _bondOverdueCount,
          rank: _bondRank,
          moodTip: _bondMoodTip,
          bondMoodKey: _bondMoodKey,
          bondMoodLabel: _bondMoodLabel,
          realAgeYears: _feltRealAgeYears,
          feltAgeYears: _feltAgeYears,
          feltAgeLabel: _feltAgeLabel,
          feltAgeTip: _feltAgeTip,
          onClearChat: _clearChatHistory,
          sheetMaxHeight: sheetMax,
          onOpenSoulProfile: () => unawaited(_openCarSoulProfile()),
        ),
        // Чат с анимацией появления сообщений
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: items.length + (_isLoading ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == items.length) {
                return _buildTypingIndicator();
              }
              final item = items[index];
              if (item is _ChatDaySeparator) {
                return _buildDaySeparator(item.dayLocal);
              }
              final message = item as ChatMessage;
              return TweenAnimationBuilder<double>(
                key: ValueKey('msg_${message.id}'),
                duration: const Duration(milliseconds: 280),
                tween: Tween<double>(begin: 0, end: 1),
                curve: Curves.easeOut,
                builder: (context, value, _) {
                  return Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, 10 * (1 - value)),
                      child: _buildChatBubble(message),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (_debugOverlayEnabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                _debugLastParse.isEmpty ? 'Debug: —' : _debugLastParse,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        if (_replyToMessage != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
              border: Border(
                left: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.reply_outlined,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ChatThreadContext.previewForReply(_replyToMessage!),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_outlined, size: 20),
                  tooltip: 'Отменить ответ',
                  onPressed: () => setState(() => _replyToMessage = null),
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                ),
              ],
            ),
          ),
        // Поле ввода: голос (удерживать) + текст + отправить
        Container(
          key: _tourKeyChatInput,
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
          decoration: BoxDecoration(
            color: HubTheme.panelOf(context),
            border: Border(
              top: BorderSide(color: HubTheme.hairlineOf(context)),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                icon: Icon(
                  _voiceResponseEnabled ? Icons.volume_up_outlined : Icons.volume_off_outlined,
                  color: _voiceResponseEnabled
                      ? Theme.of(context).colorScheme.primary
                      : HubTheme.mutedTextOf(context),
                  size: 21,
                ),
                onPressed: () {
                  if (_voiceResponseEnabled) _stopTts();
                  setState(() => _voiceResponseEnabled = !_voiceResponseEnabled);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(_voiceResponseEnabled
                          ? 'Озвучка ответов включена'
                          : 'Озвучка ответов выключена'),
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
                tooltip: _voiceResponseEnabled ? 'Выключить озвучку ответов' : 'Включить озвучку ответов',
              ),
              const SizedBox(width: 4),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 40,
                    maxHeight: 100,
                  ),
                  child: Scrollbar(
                    child: TextField(
                      controller: _messageController,
                      onTap: () => _chatHeaderKey.currentState?.closeSheet(),
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hint: ValueListenableBuilder<int>(
                          valueListenable: _placeholderIndex,
                          builder: (context, ix, _) =>
                              _MarqueeHint(_inputPlaceholders[ix]),
                        ),
                        filled: true,
                        fillColor: HubTheme.subtleFillOf(context),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(color: HubTheme.hairlineOf(context)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(
                            color: HubTheme.primary.withValues(alpha: 0.35),
                            width: 1.2,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              OutlineVoiceButton(
                size: MediaQuery.sizeOf(context).width < 340 ? 40 : 46,
                active: _hubVoiceLoop,
                tooltip: _hubVoiceLoop
                    ? 'Выключить голосовой разговор'
                    : 'Голосовой разговор',
                onTap: _onChatVoiceCallTap,
                onLongPress: _onChatVoiceCallTap,
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onLongPress: FeatureFlags.showIncompleteFeatures(context)
                    ? () {
                        setState(() {
                          _debugOverlayEnabled = !_debugOverlayEnabled;
                          if (!_debugOverlayEnabled) _debugLastParse = '';
                        });
                        HapticFeedback.mediumImpact();
                      }
                    : null,
                child: IconButton(
                  icon: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_outlined),
                  onPressed: _isLoading ? null : _sendMessage,
                  color: Theme.of(context).colorScheme.primary,
                  tooltip: _debugOverlayEnabled ? 'Отправить (debug)' : 'Отправить',
                ),
              ),
            ],
          ),
        ),
      ],
        );
      },
    );
  }

  List<Object> _buildChatListItems() {
    if (_messages.isEmpty) return const [];
    final out = <Object>[];
    DateTime? prevDay;
    for (final m in _messages) {
      final d = DateTime(m.timestamp.year, m.timestamp.month, m.timestamp.day);
      if (prevDay == null || d != prevDay) {
        out.add(_ChatDaySeparator(d));
        prevDay = d;
      }
      out.add(m);
    }
    return out;
  }

  Widget _buildDaySeparator(DateTime dayLocal) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final label = (dayLocal == today)
        ? 'Сегодня'
        : (dayLocal == yesterday)
            ? 'Вчера'
            : '${dayLocal.day.toString().padLeft(2, '0')}.${dayLocal.month.toString().padLeft(2, '0')}.${dayLocal.year}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75),
                ),
          ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _TypingDots(displayName: _car.getDisplayName()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final onHomeHub = _currentIndex == 0 && !_chatOpen;
    final showSectionBack = !onHomeHub;
    return PopScope(
      canPop: onHomeHub,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _navigateBackToHub();
      },
      child: Stack(
      fit: StackFit.expand,
      children: [
        Scaffold(
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        foregroundColor: cs.onSurface,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: cs.onSurface, size: 22),
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.15,
        ),
        leading: showSectionBack
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'На главную',
                onPressed: _navigateBackToHub,
              )
            : Padding(
                padding: const EdgeInsets.only(left: 8.0),
                child: GestureDetector(
                  onTap: _goHomeHub,
                  child: Image.asset(
                    'assets/logo_carsoul.png',
                    height: 32,
                    width: 32,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
        title: GestureDetector(
          onTap: _goHomeHub,
          child: Text(
            (_currentIndex == 0 || _chatOpen)
                ? _car.getDisplayName()
                : _getAppBarTitle(),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.badge_outlined),
            tooltip: 'Данные автомобиля',
            onPressed: () async {
              final updated = await Navigator.of(context).push<Car>(
                MaterialPageRoute(
                  builder: (context) => CarDetailsScreen(car: _car),
                ),
              );
              if (!mounted) return;
              if (updated != null) {
                setState(() {
                  _car = updated;
                  _chatHeaderEpoch++;
                  _resetMapSlot();
                });
                await _loadLocalCarProfile();
                await _refreshBondCarFemaleFromPrefs();
                if (mounted) setState(() {});
                unawaited(_refreshBondScore());
              } else {
                setState(() => _chatHeaderEpoch++);
                await _loadLocalCarProfile();
                await _refreshBondCarFemaleFromPrefs();
                if (mounted) setState(() {});
                unawaited(_refreshBondScore());
              }
              _chatHeaderKey.currentState?.reloadAvatars();
            },
          ),
          IconButton(
            icon: const Icon(Icons.directions_car_outlined),
            tooltip: 'Сменить автомобиль',
            onPressed: () async {
              final picked = await Navigator.of(context).push<Car>(
                MaterialPageRoute(
                  builder: (context) => const CarSelectionScreen(),
                ),
              );
              if (!mounted || picked == null) return;
              await _switchToCarById(picked.id, known: picked);
            },
          ),
          IconButton(
            key: _tourKeySettings,
            tooltip: _appUpdateAvailable
                ? 'Настройки · доступно обновление'
                : 'Настройки приложения',
            onPressed: () async {
              final restartTour = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (context) => const AppSettingsScreen(),
                ),
              );
              if (mounted) {
                unawaited(_restartChatTelemetryTimer());
                unawaited(_refreshAppUpdateBadge(force: true));
              }
              if (restartTour == true && mounted) {
                _startFeatureTour();
              }
            },
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.settings_outlined),
                if (_appUpdateAvailable)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: HubTheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: HubTheme.pageOf(context),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout_outlined),
            tooltip: 'Выход',
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Выход'),
                  content: const Text('Выйти из аккаунта?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Отмена'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Выйти'),
                    ),
                  ],
                ),
              );
              if (confirmed != true || !mounted) return;
              await Provider.of<AuthProvider>(context, listen: false).logout();
              if (!context.mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const LoginScreen()),
                (route) => false,
              );
            },
          ),
        ],
      ),
      // Свайп хаб↔карта только с узкой кромки. Listener на весь body
      // (HitTestBehavior.translucent) убивал pan у Yandex PlatformView в 2D.
      body: Stack(
        key: _edgeSwipeKey,
        fit: StackFit.expand,
        children: [
          _mapSwipeLive ? _buildMapSwipeStrip() : _buildMainTabStack(),
          if (!_chatOpen &&
              (_currentIndex == 0 || _currentIndex == 1))
            Positioned(
              left: onHomeHub ? null : 0,
              right: onHomeHub ? 0 : null,
              top: 0,
              bottom: 0,
              // Узкая кромка всегда: палец трекаем через pointerRouter,
              // без растягивания на весь экран (оно убивало pan карты).
              width: 28,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) {
                  if (_chatOpen ||
                      (_currentIndex != 0 && _currentIndex != 1)) {
                    _edgeSwipeArmed = false;
                    return;
                  }
                  _mapSwipeEpoch++;
                  _mapSwipeSettle?.stop();
                  _mapSwipeSettle?.removeListener(_onMapSwipeTick);
                  _clearEdgeSwipePointerRoute();
                  _edgeSwipeDx = 0;
                  _edgeSwipeDy = 0;
                  _edgeSwipeArmed = true;
                  _edgeSwipePointer = e.pointer;
                  GestureBinding.instance.pointerRouter.addRoute(
                    e.pointer,
                    _onEdgeSwipePointer,
                  );
                },
              ),
            ),
        ],
      ),
      bottomNavigationBar: (_currentIndex == 0 && _chatOpen)
          ? _buildChatDock()
          : null,
        ),
        if (_featureTourVisible)
          FeatureTourOverlay(
            step: _featureTourSteps[_featureTourStepIndex],
            stepIndex: _featureTourStepIndex,
            totalSteps: _featureTourSteps.length,
            targetRect: _currentFeatureTourTargetRect(),
            onNext: _nextFeatureTourStep,
            onSkip: _skipFeatureTour,
          ),
      ],
    ),
    );
  }

  String _getAppBarTitle() {
    switch (_currentIndex) {
      case 1:
        return 'Карта';
      case 2:
        return 'Обслуживание';
      case 3:
        return 'История ремонтов';
      case 4:
        return 'Экономика';
      default:
        return _car.getDisplayName();
    }
  }

  void _copyChatMessage(ChatMessage message) {
    Clipboard.setData(ClipboardData(text: message.text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Текст скопирован'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _startReplyToMessage(ChatMessage message) {
    setState(() => _replyToMessage = message);
  }

  void _showChatMessageActions(ChatMessage message) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Копировать'),
              onTap: () {
                Navigator.pop(ctx);
                _copyChatMessage(message);
              },
            ),
            ListTile(
              leading: const Icon(Icons.reply_outlined),
              title: const Text('Ответить'),
              onTap: () {
                Navigator.pop(ctx);
                _startReplyToMessage(message);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage message) {
    final isUser = message.isUserMessage;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emotion = message.emotion ?? ChatMessageEmotion.neutral;
    final dangerColor = Theme.of(context).colorScheme.primary;
    final bgColor = isUser
        ? dangerColor
        : _emotionColor(emotion, dangerColor, isDark: isDark);
    final useLightText = isUser || emotion == ChatMessageEmotion.alert;
    final bodyColor = useLightText
        ? Colors.white
        : (isDark && emotion != ChatMessageEmotion.warning
            ? const Color(0xFFF2F2F2)
            : HubTheme.primaryText);
    final timeColor = useLightText
        ? Colors.white70
        : (isDark && emotion != ChatMessageEmotion.warning
            ? Colors.white60
            : HubTheme.secondaryText);
    final ts = message.timestamp.toLocal();
    final hh = ts.hour.toString().padLeft(2, '0');
    final mm = ts.minute.toString().padLeft(2, '0');
    final timeText = '$hh:$mm';

    final isDiagnostic = !isUser && isDiagnosticChatText(message.text);
    final quoteColor = useLightText ? Colors.white70 : timeColor;
    final bubbleRadius = isDiagnostic
        ? BorderRadius.circular(18)
        : BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(isUser ? 20 : 6),
            bottomRight: Radius.circular(isUser ? 6 : 20),
          );

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: () => _chatHeaderKey.currentState?.closeSheet(),
        onLongPress: () => _showChatMessageActions(message),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: EdgeInsets.symmetric(
            horizontal: isDiagnostic ? 14 : 15,
            vertical: isDiagnostic ? 13 : 11,
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: bubbleRadius,
            border: isUser
                ? null
                : Border.all(
                    color: emotion == ChatMessageEmotion.warning
                        ? HubTheme.statusWarn.withValues(alpha: 0.35)
                        : HubTheme.hairlineOf(context),
                  ),
            boxShadow: isUser ? null : HubTheme.softShadowOf(context),
          ),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width *
                (isDiagnostic ? 0.92 : 0.78),
          ),
          child: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (message.replyPreviewText != null &&
                    message.replyPreviewText!.trim().isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (useLightText ? Colors.white : Colors.black)
                          .withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(10),
                      border: Border(
                        left: BorderSide(
                          color: useLightText ? Colors.white70 : dangerColor,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Text(
                      message.replyPreviewText!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: quoteColor,
                      ),
                    ),
                  ),
                ],
                if (isDiagnostic)
                  DiagnosticMessageBody(
                    text: message.text,
                    onDarkBubble: useLightText,
                  )
                else
                  SelectableText(
                    message.text,
                    style: TextStyle(
                      color: bodyColor,
                      fontSize: 15.5,
                      height: 1.38,
                    ),
                  ),
                const SizedBox(height: 5),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    timeText,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1,
                      color: timeColor,
                    ),
                  ),
                ),
                if (!isUser &&
                    ((message.actionType != null &&
                            (message.actionLabel ?? '').trim().isNotEmpty) ||
                        (message.actionType2 != null &&
                            (message.actionLabel2 ?? '').trim().isNotEmpty) ||
                        (message.actionType3 != null &&
                            (message.actionLabel3 ?? '').trim().isNotEmpty))) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (message.actionType != null &&
                          (message.actionLabel ?? '').trim().isNotEmpty)
                        FilledButton(
                          onPressed: () => unawaited(
                            _handleChatAction(message, actionSlot: 0),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: useLightText
                                ? Colors.white
                                : Theme.of(context).colorScheme.primary,
                            foregroundColor: useLightText
                                ? Theme.of(context).colorScheme.primary
                                : Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: Text(message.actionLabel!.trim()),
                        ),
                      if (message.actionType2 != null &&
                          (message.actionLabel2 ?? '').trim().isNotEmpty)
                        FilledButton.tonal(
                          onPressed: () => unawaited(
                            _handleChatAction(message, actionSlot: 1),
                          ),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: Text(message.actionLabel2!.trim()),
                        ),
                      if (message.actionType3 != null &&
                          (message.actionLabel3 ?? '').trim().isNotEmpty)
                        OutlinedButton(
                          onPressed: () => unawaited(
                            _handleChatAction(message, actionSlot: 2),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                useLightText ? Colors.white : null,
                            side: useLightText
                                ? const BorderSide(color: Colors.white70)
                                : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: Text(message.actionLabel3!.trim()),
                        ),
                    ],
                  ),
                ],
                if (message.geoContext != null &&
                    message.geoContext!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        '📍 ',
                        style: TextStyle(
                          fontSize: 14,
                          color: quoteColor,
                        ),
                      ),
                      Expanded(
                        child: SelectableText(
                          message.geoContext!,
                          style: TextStyle(
                            fontSize: 13,
                            color: quoteColor,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Color _emotionColor(
    ChatMessageEmotion emotion,
    Color dangerColor, {
    bool isDark = false,
  }) {
    if (isDark) {
      switch (emotion) {
        case ChatMessageEmotion.neutral:
        case ChatMessageEmotion.joy:
        case ChatMessageEmotion.care:
          return const Color(0xFF2E2E32);
        case ChatMessageEmotion.warning:
          return const Color(0xFFFFF3E0);
        case ChatMessageEmotion.alert:
          return const Color(0xFFB71C1C);
      }
    }
    switch (emotion) {
      case ChatMessageEmotion.neutral:
      case ChatMessageEmotion.joy:
      case ChatMessageEmotion.care:
        return Colors.white;
      case ChatMessageEmotion.warning:
        return const Color(0xFFFFF7ED);
      case ChatMessageEmotion.alert:
        return const Color(0xFFB71C1C);
    }
  }
}

/// Индикатор «печатает» с анимированным многоточием
class _TypingDots extends StatefulWidget {
  final String displayName;

  const _TypingDots({required this.displayName});

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bubble = dark ? cs.surfaceContainerHighest : Colors.grey[200]!;
    final ink = dark ? cs.onSurface.withValues(alpha: 0.75) : Colors.black54;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bubble,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${widget.displayName} печатает',
            style: TextStyle(color: ink, fontSize: 14),
          ),
          const SizedBox(width: 6),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value * 3; // 0..3
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (i) {
                  final v = (t - i).clamp(0.0, 1.0);
                  final opacity = 0.3 + 0.7 * v;
                  return Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: Text(
                      '.',
                      style: TextStyle(
                        color: ink.withValues(alpha: opacity),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                }),
              );
            },
          ),
        ],
      ),
    );
  }
}