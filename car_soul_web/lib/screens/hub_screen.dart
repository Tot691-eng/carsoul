import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/car_bond_service.dart';
import '../services/car_telemetry_motion.dart';
import '../services/chat_persistence_service.dart';
import '../services/feature_tour_service.dart';
import '../services/hub_daily_insights_service.dart';
import '../services/service_due_notices.dart';
import '../services/tow_charge_alerts.dart';
import '../services/virtual_odometer_service.dart';
import '../utils/hub_wear_chat_reply.dart';
import '../utils/telemetry_chat_reply.dart';
import '../utils/telemetry_fields.dart';
import '../services/web_speech_listen.dart';
import '../session.dart';
import '../ui/car_name_hint.dart';
import '../ui/hub_theme.dart';
import '../local_store.dart';
import '../models/saved_place.dart';
import '../services/car_documents_expiry.dart';
import '../services/car_documents_hint_service.dart';
import '../services/car_place_geofence_web.dart';
import '../services/car_speech_web.dart';
import '../services/proactive_chat_web.dart';
import '../services/web_push_service.dart';
import '../utils/chat_safety.dart';
import '../utils/hub_chat_tier_errors.dart';
import '../utils/hub_chat_intent.dart';
import '../utils/hub_expense_chat_intent.dart';
import '../utils/parts_chat_intent.dart';
import '../utils/time_aware_greeting.dart';
import 'car_soul_profile_screen.dart';
import '../widgets/drive_controls_sheet.dart';
import '../widgets/feature_tour_overlay.dart';
import '../widgets/hub_voice_wave.dart';
import '../widgets/diagnostic_message_body.dart';
import '../widgets/free_tier_ui.dart';
import '../widgets/telematics_strip.dart';
import 'achievements_screen.dart';
import 'app_settings_screen.dart';
import 'cars_screen.dart';
import 'economy_save_sheet.dart';
import 'economy_screen.dart';
import 'hub_tab_host_screen.dart';
import 'car_memory_screen.dart';
import 'map_screen.dart';
import 'my_garage_screen.dart';
import 'nearest_parking_screen.dart';
import 'nearest_service_stations_screen.dart';
import 'parts_search_screen.dart';
import 'repairs_screen.dart';
import 'routes_screen.dart';
import '../widgets/car_documents_sheet.dart';
import 'scan_screen.dart';
import 'service_screen.dart';
import 'trip_history_screen.dart';

class HubScreen extends StatefulWidget {
  const HubScreen({super.key});

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _ChatBubble {
  _ChatBubble({
    required this.text,
    required this.mine,
    DateTime? at,
  }) : at = at ?? DateTime.now();

  final String text;
  final bool mine;
  final DateTime at;
}

class _HubScreenState extends State<HubScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _history = <Map<String, dynamic>>[];
  final _bubbles = <_ChatBubble>[];
  bool _chatOpen = false;
  bool _sending = false;
  bool _micActive = false;
  bool _ttsMuted = false;
  String? _partialVoice;
  String _moodLabel = 'Мне спокойно';
  String _moodKey = 'calm';
  String? _docExpiryHint;
  CarDocumentExpirySeverity _docExpirySeverity =
      CarDocumentExpirySeverity.none;
  String? _serviceDueLine;
  String? _insightLine;
  int? _tourStep;
  int _loadedChatCarId = 0;
  Timer? _geofenceTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final session = context.read<Session>();
      final idRaw = session.selectedCar?['id'];
      final id = idRaw is int ? idRaw : int.tryParse('$idRaw') ?? 0;
      _loadedChatCarId = id;
      await _restoreChat(id);
      if (_bubbles.isEmpty) _ensureGreeting();
      await _refreshBondMood();
      await _maybeInjectProactiveTip(id);
      await _maybeStartTour();
      unawaited(
        WebPushService.instance.ensureRegisteredIfEnabled(session.api),
      );
      _geofenceTimer?.cancel();
      _geofenceTimer = Timer.periodic(
        const Duration(seconds: 45),
        (_) => unawaited(_tickPlaceGeofence()),
      );
      unawaited(_tickPlaceGeofence());
    });
  }

  @override
  void dispose() {
    _geofenceTimer?.cancel();
    WebSpeechListen.abort();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _tickPlaceGeofence() async {
    if (!mounted) return;
    final session = context.read<Session>();
    final car = session.selectedCar;
    final idRaw = car?['id'];
    final id = idRaw is int ? idRaw : int.tryParse('$idRaw') ?? 0;
    if (id <= 0) return;
    final loc = await session.api.carLocation(id);
    if (loc == null || !mounted) return;
    final latRaw = loc['latitude'] ?? loc['lat'];
    final lonRaw = loc['longitude'] ?? loc['lon'] ?? loc['lng'];
    final lat = latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');
    final lon = lonRaw is num ? lonRaw.toDouble() : double.tryParse('$lonRaw');
    if (lat == null || lon == null) return;
    final email = (session.me?['email'] ?? '').toString();
    final nick = (car?['nickname'] ?? '').toString().trim();
    final brand = (car?['brand'] ?? '').toString().trim();
    final model = (car?['model'] ?? '').toString().trim();
    final label = nick.isNotEmpty
        ? nick
        : ('$brand $model').trim().isEmpty
            ? 'Car Soul'
            : ('$brand $model').trim();
    final tip = await CarPlaceGeofenceWeb.maybeEnterMessage(
      carId: id,
      userEmail: email,
      carLabel: label,
      latitude: lat,
      longitude: lon,
    );
    if (tip == null || !mounted) return;
    if (_bubbles.any((b) => !b.mine && b.text == tip)) return;
    setState(() {
      if (_bubbles.isEmpty) _ensureGreeting();
      _bubbles.add(_ChatBubble(text: tip, mine: false));
    });
    await _persistChat(id);
    unawaited(_speakAssistant(tip));
  }

  Future<void> _refreshBondMood() async {
    if (!mounted) return;
    final session = context.read<Session>();
    final car = session.selectedCar;
    final idRaw = car?['id'];
    final id = idRaw is int ? idRaw : int.tryParse('$idRaw') ?? 0;
    if (id > 0) await CarBondService.touchOpened(id);
    final bond = await CarBondService.load(carId: id, car: car);
    String? docHint;
    String? serviceLine;
    String? insightLine;
    CarDocumentExpirySeverity docSev = CarDocumentExpirySeverity.none;
    if (id > 0) {
      try {
        final status = await CarDocumentsHintService.loadStatus(id);
        docHint = status?.hint;
        docSev = status?.severity ?? CarDocumentExpirySeverity.none;
      } catch (_) {}
      try {
        final dates = await LocalStore.loadComponentDates(id);
        final compKm = await LocalStore.loadComponentMileages(id);
        final mileageRaw =
            car?['mileage'] ?? car?['odometer_km'] ?? 0;
        final fallback = mileageRaw is num
            ? mileageRaw.round()
            : int.tryParse('$mileageRaw') ?? 0;
        final km = await VirtualOdometerService.getEffectiveMileage(
          carId: id,
          fallbackBaseMileage: fallback,
        );
        final oilRaw = car?['oil_change_interval'];
        final oilInterval =
            oilRaw is num ? oilRaw.round() : int.tryParse('$oilRaw');
        final notices = ServiceDueNotices.collect(
          carId: id,
          mileage: km,
          lastDates: dates,
          lastMileageById: compKm,
          baselineInstallKm: fallback > 0 ? fallback : null,
          oilIntervalKm: oilInterval,
        );
        serviceLine = ServiceDueNotices.stripLine(notices);
        await ServiceDueNotices.saveLine(id, serviceLine);
        final insights = await HubDailyInsightsService.load(
          carId: id,
          mileage: km,
          lastDates: dates,
          baselineInstallKm: fallback > 0 ? fallback : null,
          oilIntervalKm: oilInterval,
          existingDocHint: docHint,
        );
        final extras = insights.extraTexts;
        insightLine = extras.isEmpty ? null : extras.first;
        if (insights.askTodayKm && insightLine == null) {
          insightLine = 'Сколько сегодня проехали? Напишите число км.';
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _moodLabel = bond.moodLabel;
      _moodKey = bond.moodKey;
      _docExpiryHint = docHint;
      _docExpirySeverity = docSev;
      _serviceDueLine = serviceLine;
      _insightLine = insightLine;
    });
  }

  Future<void> _maybeStartTour() async {
    final session = context.read<Session>();
    final uidRaw = session.me?['id'];
    final uid = uidRaw is int ? uidRaw : int.tryParse('$uidRaw');
    if (!await FeatureTourService.shouldShow(userId: uid)) return;
    if (!mounted) return;
    setState(() => _tourStep = 0);
  }

  Future<void> _finishTour() async {
    final session = context.read<Session>();
    final uidRaw = session.me?['id'];
    final uid = uidRaw is int ? uidRaw : int.tryParse('$uidRaw');
    await FeatureTourService.markCompleted(userId: uid);
    if (!mounted) return;
    setState(() => _tourStep = null);
  }

  void _ensureGreeting() {
    if (_bubbles.isNotEmpty) return;
    final car = context.read<Session>().carTitle;
    _bubbles.add(
      _ChatBubble(
        text: TimeAwareGreeting.chatReply(car),
        mine: false,
      ),
    );
  }

  Future<void> _persistChat(int carId) async {
    if (carId <= 0) return;
    final msgs = [
      for (final b in _bubbles)
        {
          'role': b.mine ? 'user' : 'assistant',
          'content': b.text,
          'at': b.at.toIso8601String(),
        },
    ];
    await ChatPersistenceService.save(carId, msgs);
  }

  void _prefillHubChat(String text) {
    setState(() {
      _chatOpen = true;
      _input.text = text;
    });
    _ensureGreeting();
  }

  Future<void> _maybeInjectProactiveTip(int carId) async {
    if (carId <= 0 || !mounted) return;
    final session = context.read<Session>();
    final car = session.selectedCar;
    final mileageRaw = car?['mileage'] ?? car?['odometer_km'] ?? 0;
    final fallback = mileageRaw is num
        ? mileageRaw.round()
        : int.tryParse('$mileageRaw') ?? 0;
    final km = await VirtualOdometerService.getEffectiveMileage(
      carId: carId,
      fallbackBaseMileage: fallback,
    );
    final dates = await LocalStore.loadComponentDates(carId);
    final oilRaw = car?['oil_change_interval'];
    final oilInterval = oilRaw is num ? oilRaw.round() : int.tryParse('$oilRaw');
    var tip = await ProactiveChatWeb.maybeTip(
      carId: carId,
      mileage: km,
      lastDates: dates,
      baselineInstallKm: fallback > 0 ? fallback : null,
      oilIntervalKm: oilInterval,
      docHint: _docExpiryHint,
    );
    tip ??= await ProactiveChatWeb.maybeMoodTip(
      carId: carId,
      moodKey: _moodKey,
    );
    if (tip == null || !mounted) return;
    if (_bubbles.any((b) => !b.mine && b.text == tip)) return;
    setState(() {
      if (_bubbles.isEmpty) _ensureGreeting();
      _bubbles.add(_ChatBubble(text: tip!, mine: false));
    });
    await _persistChat(carId);
  }

  Future<void> _restoreChat(int carId) async {
    if (carId <= 0) return;
    final msgs = await ChatPersistenceService.load(carId);
    if (!mounted || msgs.isEmpty) return;
    setState(() {
      _bubbles
        ..clear()
        ..addAll([
          for (final m in msgs)
            _ChatBubble(
              text: '${m['content'] ?? ''}',
              mine: m['role'] == 'user',
              at: DateTime.tryParse('${m['at'] ?? ''}') ?? DateTime.now(),
            ),
        ]);
      _history
        ..clear()
        ..addAll([
          for (final m in msgs)
            {
              'role': m['role'] ?? 'assistant',
              'content': m['content'] ?? '',
            },
        ]);
    });
  }

  void _openPartsSearch({String? initialQuery}) {
    final car = context.read<Session>().selectedCar;
    _push(
      PartsSearchScreen(
        car: car == null ? null : Map<String, dynamic>.from(car),
        initialQuery: initialQuery,
      ),
    );
  }

  Future<String?> _localTelemetryReply(int carId, String text) async {
    final aspects = TelemetryChatReply.detectAspects(text);
    if (aspects.isEmpty) return null;
    final session = context.read<Session>();
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> merged = {};
    if (carId > 0) {
      try {
        final loc = await session.api.carLocation(carId);
        final sensors = await session.api.carSensors(carId);
        merged = TelemetryFields.merge(loc, sensors);
        await CarTelemetryMotion.ingest(
          carId: carId,
          location: loc,
          sensors: sensors,
        );
      } catch (_) {}
    }
    final snap = <String, String>{
      'last_voltage_v': prefs.getString(TowChargeAlerts.lastVoltageKey(carId)) ?? '',
      'last_telemetry_ts': prefs.getString('car_${carId}_last_telemetry_ts') ?? '',
      'motion_state': '',
      'last_speed_kmh': '',
      'last_ignition': '',
      'last_address': '',
    };
    return TelemetryChatReply.formatFromSnapshot(
      aspects: aspects,
      merged: merged,
      prefsLines: snap,
    );
  }

  Future<void> _speakAssistant(String reply) async {
    if (_ttsMuted || !mounted) return;
    final api = context.read<Session>().api;
    CarVoiceWave.instance.speaking();
    await CarSpeechWeb.instance.speak(
      api,
      reply,
      muted: _ttsMuted,
    );
    if (!mounted) return;
    CarVoiceWave.instance.idle();
  }

  Future<void> _replyLocalAndPersist({
    required int carId,
    required String userText,
    required String reply,
    VoidCallback? after,
  }) async {
    _history
      ..add({'role': 'user', 'content': userText})
      ..add({'role': 'assistant', 'content': reply});
    if (_history.length > 24) _history.removeRange(0, _history.length - 24);
    CarVoiceWave.instance.speaking();
    setState(() => _bubbles.add(_ChatBubble(text: reply, mine: false)));
    if (carId > 0) await _persistChat(carId);
    unawaited(_speakAssistant(reply));
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      if (!CarSpeechWeb.instance.isSpeaking) CarVoiceWave.instance.idle();
      after?.call();
    });
    await _refreshBondMood();
  }

  void _openHubIntent(HubChatIntent intent) {
    switch (intent) {
      case HubChatIntent.driveControl:
        _openDriveControls();
        return;
      case HubChatIntent.wearQuery:
      case HubChatIntent.telemetryQuery:
        return;
      case HubChatIntent.economy:
        _push(const EconomyScreen());
        return;
      case HubChatIntent.parking:
        _push(const NearestParkingScreen());
        return;
      case HubChatIntent.sto:
        _push(const NearestServiceStationsScreen());
        return;
      case HubChatIntent.service:
        _push(const ServiceScreen());
        return;
      case HubChatIntent.mapHome:
        _push(const MapScreen(initialPlaceIcon: SavedPlaceIcons.home));
        return;
      case HubChatIntent.mapWork:
        _push(const MapScreen(initialPlaceIcon: SavedPlaceIcons.work));
        return;
      case HubChatIntent.documents:
        showCarDocumentsSheet(context);
        return;
      case HubChatIntent.routes:
        _push(const RoutesScreen());
        return;
      case HubChatIntent.scan:
        _push(const ScanScreen());
        return;
      case HubChatIntent.repairs:
        _push(const RepairsScreen());
        return;
      case HubChatIntent.achievements:
        _push(const AchievementsScreen());
        return;
      case HubChatIntent.none:
        return;
    }
  }

  Future<void> _send([String? forced]) async {
    final text = (forced ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    final session = context.read<Session>();
    setState(() {
      _chatOpen = true;
      _sending = true;
      _bubbles.add(_ChatBubble(text: text, mine: true));
      _input.clear();
    });
    CarVoiceWave.instance.thinking();
    _jumpBottom();
    var carId = 0;
    try {
      final car = session.selectedCar;
      final idRaw = car?['id'];
      carId = idRaw is int ? idRaw : int.tryParse('$idRaw') ?? 0;
      if (carId > 0) {
        await CarBondService.recordUserChat(carId);
      }

      // Stage 3.92: chat safety.
      if (ChatSafety.isHostileUserMessage(text)) {
        final reply = ChatSafety.softReply();
        _history
          ..add({'role': 'user', 'content': text})
          ..add({'role': 'assistant', 'content': reply});
        CarVoiceWave.instance.speaking();
        setState(() => _bubbles.add(_ChatBubble(text: reply, mine: false)));
        Future<void>.delayed(const Duration(milliseconds: 600), () {
          if (mounted) CarVoiceWave.instance.idle();
        });
        await _persistChat(carId);
        return;
      }

      // Stage 3.64: engine verbs → Drive sheet.
      final lower = text.toLowerCase().replaceAll('ё', 'е');
      if (RegExp(r'\b(завед|запусти|старт|заглуш|заглуши|останов(и|ить)\s*мотор|выключ(и|ить)\s*мотор)\w*')
          .hasMatch(lower)) {
        final reply =
            'Открываю панель управления двигателем. Подтверждение — по напряжению/зажиганию.';
        _history
          ..add({'role': 'user', 'content': text})
          ..add({'role': 'assistant', 'content': reply});
        CarVoiceWave.instance.speaking();
        setState(() => _bubbles.add(_ChatBubble(text: reply, mine: false)));
        Future<void>.delayed(const Duration(milliseconds: 400), () {
          if (mounted) {
            CarVoiceWave.instance.idle();
            _openDriveControls();
          }
        });
        await _persistChat(carId);
        return;
      }

      // Stage 3.10: parts intent → реальный PartsSearchScreen (ZZap), без fake в чате.
      if (isPartsChatIntent(text)) {
        final q = extractPartsQueryFromChat(text);
        final label = q.isEmpty ? 'запчасть' : '«$q»';
        final reply =
            'Открываю подбор $label в каталоге ZZap. '
            'Результаты — только с сервера, без демо-офферов.';
        _history
          ..add({'role': 'user', 'content': text})
          ..add({'role': 'assistant', 'content': reply});
        if (_history.length > 24) _history.removeRange(0, _history.length - 24);
        CarVoiceWave.instance.speaking();
        setState(() => _bubbles.add(_ChatBubble(text: reply, mine: false)));
        Future<void>.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            CarVoiceWave.instance.idle();
            _openPartsSearch(initialQuery: q.isEmpty ? null : q);
          }
        });
        await _persistChat(carId);
        await _refreshBondMood();
        return;
      }

      // Stage 3.47: local expense / refuel write from chat.
      final expense = parseHubExpenseChat(text);
      if (expense != null && carId > 0) {
        final expenses = await LocalStore.loadExpenses(carId);
        final id = DateTime.now().millisecondsSinceEpoch.toString();
        expenses.insert(0, {
          'id': id,
          'category': expense.category,
          'amount': expense.amount,
          if (expense.liters != null) 'liters': expense.liters,
          'note': expense.note,
          'date': DateTime.now().toIso8601String(),
        });
        await LocalStore.saveExpenses(carId, expenses);
        if (expense.category == 'топливо') {
          final refuels = await LocalStore.loadRefuels(carId);
          refuels.insert(0, {
            'id': 'rf_$id',
            'amount': expense.amount,
            'liters': expense.liters ?? 0,
            'note': expense.note,
            'date': DateTime.now().toIso8601String(),
          });
          await LocalStore.saveRefuels(carId, refuels);
        }
        final reply =
            'Записал ${expense.amount} ₽ в «${expense.category}» локально.';
        _history
          ..add({'role': 'user', 'content': text})
          ..add({'role': 'assistant', 'content': reply});
        if (_history.length > 24) _history.removeRange(0, _history.length - 24);
        CarVoiceWave.instance.speaking();
        setState(() => _bubbles.add(_ChatBubble(text: reply, mine: false)));
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          if (mounted) CarVoiceWave.instance.idle();
        });
        await _persistChat(carId);
        await _refreshBondMood();
        return;
      }

      if (HubWearChatReply.isWearOrMaintenanceQuery(text) && carId > 0) {
        final reply = await HubWearChatReply.buildReply(
          carId: carId,
          userText: text,
          car: car == null ? null : Map<String, dynamic>.from(car),
        );
        await _replyLocalAndPersist(
          carId: carId,
          userText: text,
          reply: reply,
        );
        return;
      }

      final telemetryOnly =
          carId > 0 ? await _localTelemetryReply(carId, text) : null;
      if (telemetryOnly != null && telemetryOnly.isNotEmpty) {
        await _replyLocalAndPersist(
          carId: carId,
          userText: text,
          reply: telemetryOnly,
        );
        return;
      }

      // Stage 3.35: slim Hub intents → реальные экраны.
      final intent = detectHubChatIntent(text);
      if (intent != HubChatIntent.none) {
        var reply = hubChatIntentReply(intent);
        if (reply.isEmpty && intent == HubChatIntent.wearQuery && carId > 0) {
          reply = await HubWearChatReply.buildReply(
            carId: carId,
            userText: text,
            car: car == null ? null : Map<String, dynamic>.from(car),
          );
        }
        if (reply.isEmpty &&
            intent == HubChatIntent.telemetryQuery &&
            carId > 0) {
          reply = await _localTelemetryReply(carId, text) ??
              'Нет свежей телематики — открой карту или подожди обновления.';
        }
        await _replyLocalAndPersist(
          carId: carId,
          userText: text,
          reply: reply.isEmpty ? 'Открываю…' : reply,
          after: () => _openHubIntent(intent),
        );
        return;
      }

      final reply = await session.api.chat(
        text,
        history: List<Map<String, dynamic>>.from(_history),
        carInfo: car == null
            ? null
            : {
                'id': car['id'],
                'nickname': car['nickname'] ?? car['name'],
                'brand': car['brand'],
                'model': car['model'],
                'year': car['year'],
                'license_plate': car['license_plate'],
              },
      );
      _history
        ..add({'role': 'user', 'content': text})
        ..add({'role': 'assistant', 'content': reply});
      if (_history.length > 24) _history.removeRange(0, _history.length - 24);
      CarVoiceWave.instance.speaking();
      setState(() => _bubbles.add(_ChatBubble(text: reply, mine: false)));
      unawaited(_speakAssistant(reply));
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted && !CarSpeechWeb.instance.isSpeaking) {
          CarVoiceWave.instance.idle();
        }
      });
      await _persistChat(carId);
      await _refreshBondMood();
    } catch (e) {
      CarVoiceWave.instance.idle();
      setState(
        () => _bubbles.add(
          _ChatBubble(text: HubChatTierErrors.messageFor(e), mine: false),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
      if (carId > 0) await _persistChat(carId);
      _jumpBottom();
    }
  }

  void _jumpBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _setMicActive(bool active) {
    if (!mounted) return;
    setState(() {
      _micActive = active;
      if (!active) _partialVoice = null;
    });
    if (!active) CarVoiceWave.instance.idle();
  }

  Future<void> _toggleMic() async {
    if (_micActive) {
      WebSpeechListen.stop();
      _setMicActive(false);
      return;
    }
    if (!WebSpeechListen.isSupported) {
      CarVoiceWave.instance.idle();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(WebSpeechListen.limitHint),
          duration: Duration(seconds: 4),
        ),
      );
      return;
    }

    _setMicActive(true);
    CarVoiceWave.instance.listening(force: true);
    await WebSpeechListen.start(
      lang: 'ru-RU',
      onPartial: (t) {
        if (!mounted || !_micActive) return;
        setState(() => _partialVoice = t);
      },
      onFinal: (t) async {
        final text = t.trim();
        _setMicActive(false);
        WebSpeechListen.stop();
        if (text.isEmpty) return;
        await _send(text);
      },
      onError: (msg) {
        _setMicActive(false);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 4)),
        );
      },
      onEnd: () {
        if (_micActive) _setMicActive(false);
      },
    );
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  void _openAchievements({int tab = 0}) {
    _push(
      HubTabHostScreen(
        title: 'Достижения',
        tabs: const ['Достижения', 'Информация'],
        initialIndex: tab,
        pages: [
          const AchievementsScreen(embedInParent: true),
          CarMemoryScreen(
            embedInParent: true,
            onTellStory: () {
              Navigator.of(context).pop();
              _prefillHubChat(
                'Расскажи нашу историю — что ты помнишь обо мне и о машине?',
              );
            },
          ),
        ],
      ),
    );
  }

  void _openHistories({int tab = 0}) {
    _push(
      HubTabHostScreen(
        title: 'Истории',
        tabs: const ['Поездки', 'Ремонты'],
        initialIndex: tab,
        pages: const [
          TripHistoryScreen(embedInParent: true),
          RepairsScreen(embedInParent: true),
        ],
      ),
    );
  }

  void _openDriveControls() {
    final name = context.read<Session>().carTitle;
    final last = _bubbles.isEmpty
        ? ''
        : _bubbles.lastWhere((b) => !b.mine, orElse: () => _bubbles.last).text;
    showDriveControlsSheet(
      context,
      carName: name,
      chatText: last,
      onOpenChat: () => setState(() {
        _chatOpen = true;
        _ensureGreeting();
      }),
    );
  }

  void _openPlus() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        Future<void> go(VoidCallback action) async {
          Navigator.of(ctx).pop();
          action();
        }

        Widget row({
          required IconData icon,
          required String label,
          required VoidCallback onTap,
        }) {
          return ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            minVerticalPadding: 12,
            leading: Icon(icon, color: HubTheme.primary, size: 26),
            title: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: HubTheme.textOf(ctx),
              ),
            ),
            trailing:
                Icon(Icons.chevron_right, color: HubTheme.mutedTextOf(ctx)),
            onTap: () => go(onTap),
          );
        }

        final maxH = MediaQuery.sizeOf(ctx).height * 0.72;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                // Порядок как Android home_hub_view: сверху вниз
                // Маршруты → Достижения → История → Экономика →
                // Давай экономить → Сервис → Карта → Сканировать.
                children: [
                  row(
                    icon: Icons.signpost_outlined,
                    label: 'Маршруты',
                    onTap: () => _push(const RoutesScreen()),
                  ),
                  row(
                    icon: Icons.emoji_events_outlined,
                    label: 'Достижения',
                    onTap: () => _openAchievements(tab: 0),
                  ),
                  row(
                    icon: Icons.history_outlined,
                    label: 'История',
                    onTap: () => _openHistories(tab: 0),
                  ),
                  row(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Экономика',
                    onTap: () => _push(const EconomyScreen()),
                  ),
                  row(
                    icon: Icons.savings_outlined,
                    label: 'Давай экономить',
                    onTap: () => showEconomySaveSheet(context),
                  ),
                  row(
                    icon: Icons.build_outlined,
                    label: 'Сервис',
                    onTap: () => _push(const ServiceScreen()),
                  ),
                  row(
                    icon: Icons.build_circle_outlined,
                    label: 'Подобрать запчасть',
                    onTap: () => _openPartsSearch(),
                  ),
                  row(
                    icon: Icons.map_outlined,
                    label: 'Карта',
                    onTap: () => _push(const MapScreen()),
                  ),
                  row(
                    icon: Icons.document_scanner_outlined,
                    label: 'Сканировать',
                    onTap: () => _push(const ScanScreen()),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openDocuments() => showCarDocumentsSheet(context);

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AppSettingsScreen()),
    );
  }

  Color _sceneColor(BuildContext context) {
    final hour = DateTime.now().hour;
    final tint = hour < 10 ? const Color(0xFFE7D7B8) : const Color(0xFF8AA0B8);
    return Color.alphaBlend(
      tint.withValues(alpha: 0.10),
      HubTheme.pageOf(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final name = session.carTitle;
    final watchCarId = session.selectedCarId ?? 0;
    if (watchCarId > 0 && watchCarId != _loadedChatCarId) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || watchCarId == _loadedChatCarId) return;
        _loadedChatCarId = watchCarId;
        await _restoreChat(watchCarId);
        if (_bubbles.isEmpty) _ensureGreeting();
        await _refreshBondMood();
      });
    }
    final tourSteps = FeatureTourService.steps();
    final tourIndex = _tourStep;

    return Stack(
      children: [
        ColoredBox(
      color: _sceneColor(context),
      child: Column(
        children: [
          _HubAppBar(
            title: name,
            dark: false,
            showBack: _chatOpen,
            onBack: () => setState(() => _chatOpen = false),
            onProfile: () => _push(const CarSoulProfileScreen()),
            onCars: () => _push(const CarsScreen()),
            onSettings: _openSettings,
            onLogout: () => context.read<Session>().logout(),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: HubTheme.contentMaxWidth),
                child: _chatOpen ? _buildChat(name) : _buildHome(name),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: HubTheme.contentMaxWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!_chatOpen)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        HubTheme.sideInset,
                        4,
                        HubTheme.sideInset,
                        8,
                      ),
                      child: _FeedCard(
                        carName: name,
                        preview: () {
                          if (_bubbles.isEmpty) {
                            return 'Привет. Я $name. Чем помочь?';
                          }
                          final last = _bubbles.lastWhere(
                            (b) => !b.mine,
                            orElse: () => _bubbles.last,
                          );
                          return last.text;
                        }(),
                        onOpenChat: () => setState(() {
                          _chatOpen = true;
                          _ensureGreeting();
                        }),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      HubTheme.sideInset,
                      0,
                      HubTheme.sideInset,
                      8,
                    ),
                    child: _Composer(
                      carName: name,
                      controller: _input,
                      sending: _sending,
                      micActive: _micActive,
                      partialVoice: _partialVoice,
                      ttsMuted: _ttsMuted,
                      chatMode: _chatOpen,
                      onPlus: _openPlus,
                      onMic: _toggleMic,
                      onToggleTts: () {
                        setState(() => _ttsMuted = !_ttsMuted);
                        if (_ttsMuted) CarSpeechWeb.instance.stop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              _ttsMuted
                                  ? 'Озвучка выключена'
                                  : 'Озвучка: Silero через /ai/speech '
                                      '(если NEURAL_TTS включён на сервере)',
                            ),
                          ),
                        );
                      },
                      onSend: _send,
                    ),
                  ),
                  _BottomDock(
                    chatOpen: _chatOpen,
                    onGarage: () => _push(const MyGarageScreen()),
                    onStartStop: () {
                      if (_chatOpen) {
                        setState(() {
                          _chatOpen = false;
                          _micActive = false;
                        });
                        CarVoiceWave.instance.idle();
                      } else {
                        _openDriveControls();
                      }
                    },
                    onHand: () {
                      _openDocuments();
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
        ),
        if (tourIndex != null &&
            tourIndex >= 0 &&
            tourIndex < tourSteps.length)
          FeatureTourOverlay(
            step: tourSteps[tourIndex],
            index: tourIndex,
            total: tourSteps.length,
            onSkip: () {
              _finishTour();
            },
            onNext: () {
              if (tourSteps[tourIndex].isLast) {
                _finishTour();
              } else {
                setState(() => _tourStep = tourIndex + 1);
              }
            },
          ),
      ],
    );
  }

  Color _docExpiryAccent() {
    switch (_docExpirySeverity) {
      case CarDocumentExpirySeverity.expired:
        return HubTheme.primary;
      case CarDocumentExpirySeverity.urgent:
        return HubTheme.statusWarn;
      case CarDocumentExpirySeverity.soft:
        return HubTheme.primary;
      case CarDocumentExpirySeverity.none:
        return HubTheme.primary;
    }
  }

  Widget _buildHome(String name) {
    final session = context.watch<Session>();
  final showFree = FreeTierUi.isFreeMe(session.me);
    return LayoutBuilder(
      builder: (context, constraints) {
        final short = constraints.maxHeight < 420;
        final tallDesktop = constraints.maxHeight > 700 &&
            constraints.maxWidth >= HubTheme.contentMaxWidth * 0.7;
        // Не сжимаем по ширине: высота из доступного места, ширина — contain.
        // На высоком desktop-столбце чуть ниже — меньше пустоты (3.6.8 density).
        final carH = (constraints.maxHeight *
                (short ? 0.38 : (tallDesktop ? 0.40 : 0.46)))
            .clamp(150.0, tallDesktop ? 240.0 : 280.0);
        // Как Android HomeHub: без боковых FAB музыки/уведомлений/ночи.
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            HubTheme.sideInset,
            4,
            HubTheme.sideInset,
            8,
          ),
          child: Column(
            children: [
              const LiveTelematicsStrip(),
              if (showFree) ...[
                const SizedBox(height: 8),
                FreeTierUi.hubBanner(context),
              ],
              if (_docExpiryHint != null) ...[
                const SizedBox(height: 8),
                Material(
                  color: HubTheme.panelOf(context),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _openDocuments,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.event_note_outlined,
                              color: _docExpiryAccent(), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _docExpiryHint!,
                              style: const TextStyle(fontSize: 13, height: 1.3),
                            ),
                          ),
                          Icon(Icons.chevron_right,
                              color: HubTheme.mutedTextOf(context)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (_serviceDueLine != null) ...[
                const SizedBox(height: 8),
                Material(
                  color: HubTheme.panelOf(context),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _push(const ServiceScreen()),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.build_circle_outlined,
                              color: HubTheme.primary, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _serviceDueLine!,
                              style: const TextStyle(fontSize: 13, height: 1.3),
                            ),
                          ),
                          Icon(Icons.chevron_right,
                              color: HubTheme.mutedTextOf(context)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (_insightLine != null &&
                  _insightLine != _docExpiryHint &&
                  _insightLine != _serviceDueLine) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _insightLine!,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: HubTheme.mutedTextOf(context),
                    ),
                  ),
                ),
              ],
              SizedBox(height: short ? 4 : 10),
              SizedBox(
                height: carH,
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: Image.asset(
                    'assets/mood/mood_$_moodKey.png',
                    filterQuality: FilterQuality.high,
                    errorBuilder: (_, __, ___) => Image.asset(
                      'assets/mood/mood_calm.png',
                      filterQuality: FilterQuality.high,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.directions_car_filled_rounded,
                        size: carH * 0.7,
                        color: HubTheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: HubTheme.panelOf(context).withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: HubTheme.hairlineOf(context)),
                  boxShadow: HubTheme.softShadowOf(context),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.spa_outlined,
                      size: 16,
                      color: HubTheme.mutedTextOf(context),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _moodLabel,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: HubTheme.textOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              HubVoiceWave(
                moodKey: 'calm',
                voiceDialogueActive: _micActive,
                onTap: _toggleMic,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChat(String name) {
    final brand = context.watch<Session>().selectedCar?['brand']?.toString();
    final subtitle = (brand == null || brand.isEmpty) ? name : '$name • $brand';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
          child: Row(
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/swallow.png',
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => CircleAvatar(
                    radius: 22,
                    backgroundColor: HubTheme.primary.withValues(alpha: 0.12),
                    child: const Icon(Icons.pets, color: HubTheme.primary),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: HubTheme.textOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Text('🙂', style: TextStyle(fontSize: 12)),
                        const SizedBox(width: 4),
                        Text(
                          _moodLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: HubTheme.mutedTextOf(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _bubbles.clear();
                  _history.clear();
                }),
                child: Text(
                  'Очистить',
                  style: TextStyle(color: HubTheme.mutedTextOf(context)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            itemCount: _bubbles.length,
            itemBuilder: (context, i) {
              final b = _bubbles[i];
              final hh = b.at.hour.toString().padLeft(2, '0');
              final mm = b.at.minute.toString().padLeft(2, '0');
              return Align(
                alignment:
                    b.mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  constraints: BoxConstraints(
                    maxWidth: (MediaQuery.sizeOf(context).width * 0.78)
                        .clamp(0.0, 420.0),
                  ),
                  decoration: BoxDecoration(
                    color: b.mine
                        ? HubTheme.primary
                        : HubTheme.panelOf(context),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(b.mine ? 20 : 6),
                      bottomRight: Radius.circular(b.mine ? 6 : 20),
                    ),
                    border: b.mine
                        ? null
                        : Border.all(color: HubTheme.hairlineOf(context)),
                    boxShadow: b.mine ? null : HubTheme.softShadowOf(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (!b.mine && isDiagnosticChatText(b.text))
                        DiagnosticMessageBody(
                          text: b.text,
                          onDarkBubble: b.mine,
                        )
                      else
                        Text(
                          b.text,
                          style: TextStyle(
                            color: b.mine
                                ? Colors.white
                                : HubTheme.textOf(context),
                            fontSize: 15.5,
                            height: 1.38,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        '$hh:$mm',
                        style: TextStyle(
                          fontSize: 11,
                          color: b.mine
                              ? Colors.white.withValues(alpha: 0.75)
                              : HubTheme.mutedTextOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _HubAppBar extends StatelessWidget {
  const _HubAppBar({
    required this.title,
    required this.dark,
    required this.showBack,
    required this.onBack,
    required this.onProfile,
    required this.onCars,
    required this.onSettings,
    required this.onLogout,
  });

  final String title;
  final bool dark;
  final bool showBack;
  final VoidCallback onBack;
  final VoidCallback onProfile;
  final VoidCallback onCars;
  final VoidCallback onSettings;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : HubTheme.textOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 2),
      child: Row(
        children: [
          if (showBack)
            IconButton(
              onPressed: onBack,
              icon: Icon(Icons.arrow_back_rounded, color: fg),
            )
          else
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Image.asset(
                'assets/logo_carsoul.png',
                height: 30,
                width: 30,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Text(
                  'CarSoul',
                  style: TextStyle(
                    color: HubTheme.primary,
                    fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              showBack ? 'Птичка' : title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w700,
                fontSize: 18,
                letterSpacing: -0.2,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Профиль авто',
            onPressed: onProfile,
            icon: Icon(Icons.badge_outlined, color: fg, size: 22),
          ),
          IconButton(
            tooltip: 'Гараж',
            onPressed: onCars,
            icon: Icon(Icons.directions_car_outlined, color: fg, size: 22),
          ),
          IconButton(
            tooltip: 'Настройки',
            onPressed: onSettings,
            icon: Icon(Icons.settings_outlined, color: fg, size: 22),
          ),
          IconButton(
            tooltip: 'Выйти',
            onPressed: onLogout,
            icon: Icon(Icons.logout_rounded, color: fg, size: 22),
          ),
        ],
      ),
    );
  }
}

class _FeedCard extends StatelessWidget {
  const _FeedCard({
    required this.carName,
    required this.preview,
    required this.onOpenChat,
  });

  final String carName;
  final String preview;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: HubTheme.panelRadius,
      child: InkWell(
        borderRadius: HubTheme.panelRadius,
        onTap: onOpenChat,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            borderRadius: HubTheme.panelRadius,
            border: Border.all(color: HubTheme.hairlineOf(context)),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/mood/mood_calm.png',
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => CircleAvatar(
                    radius: 22,
                    backgroundColor: HubTheme.primary.withValues(alpha: 0.12),
                    child: const Icon(Icons.pets, color: HubTheme.primary),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      carName,
                      style: const TextStyle(
                        color: HubTheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      preview,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: HubTheme.textOf(context),
                        height: 1.35,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.carName,
    required this.controller,
    required this.sending,
    required this.micActive,
    this.partialVoice,
    required this.ttsMuted,
    required this.chatMode,
    required this.onPlus,
    required this.onMic,
    required this.onToggleTts,
    required this.onSend,
  });

  final String carName;
  final TextEditingController controller;
  final bool sending;
  final bool micActive;
  final String? partialVoice;
  final bool ttsMuted;
  final bool chatMode;
  final VoidCallback onPlus;
  final VoidCallback onMic;
  final VoidCallback onToggleTts;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (chatMode) ...[
          IconButton(
            tooltip: ttsMuted
                ? 'Включить озвучку (Silero)'
                : 'Выключить озвучку',
            onPressed: onToggleTts,
            icon: Icon(
              ttsMuted
                  ? Icons.volume_off_outlined
                  : Icons.volume_up_outlined,
              color: HubTheme.mutedTextOf(context),
            ),
          ),
        ],
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: HubTheme.panelOf(context),
              borderRadius: BorderRadius.circular(28),
              boxShadow: HubTheme.softShadowOf(context),
            ),
            padding: const EdgeInsets.fromLTRB(6, 2, 4, 2),
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final hasText = controller.text.trim().isNotEmpty;
                return Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => onSend(),
                        decoration: InputDecoration(
                          hintText: (micActive &&
                                  (partialVoice?.trim().isNotEmpty ?? false))
                              ? partialVoice!
                              : chatMode
                                  ? '«Заправка 500 ₽» — запиши'
                                  : carNameAccusativeHint(carName),
                          hintStyle: TextStyle(
                            color: HubTheme.secondaryText
                                .withValues(alpha: 0.55),
                            fontWeight: FontWeight.w400,
                            fontSize: 15,
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    if (chatMode) ...[
                      IconButton(
                        tooltip: micActive
                            ? 'Выключить голосовой разговор'
                            : 'Голосовой разговор',
                        onPressed: onMic,
                        icon: Icon(
                          micActive
                              ? Icons.graphic_eq_rounded
                              : Icons.mic_none_rounded,
                          color: HubTheme.primary,
                        ),
                      ),
                      IconButton(
                        onPressed: sending ? null : () => onSend(),
                        icon: sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.send_rounded),
                        color: HubTheme.primary,
                      ),
                    ] else ...[
                      if (hasText)
                        IconButton(
                          onPressed: sending ? null : () => onSend(),
                          icon: sending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                          color: HubTheme.primary,
                        )
                      else
                        IconButton(
                          tooltip: micActive
                              ? 'Выключить голосовой разговор'
                              : 'Голосовой разговор',
                          onPressed: onMic,
                          icon: Icon(
                            micActive
                                ? Icons.graphic_eq_rounded
                                : Icons.mic_none_rounded,
                            color: HubTheme.primary,
                          ),
                        ),
                      IconButton(
                        onPressed: onPlus,
                        icon: const Icon(Icons.add_rounded),
                        color: HubTheme.textOf(context),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _BottomDock extends StatelessWidget {
  const _BottomDock({
    required this.chatOpen,
    required this.onGarage,
    required this.onStartStop,
    required this.onHand,
  });

  final bool chatOpen;
  final VoidCallback onGarage;
  final VoidCallback onStartStop;
  final VoidCallback onHand;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            HubTheme.sideInset,
            4,
            HubTheme.sideInset,
            10,
          ),
          child: Row(
            children: [
              Expanded(
                child: _Capsule(
                  icon: Icons.garage_outlined,
                  label: 'Мой гараж',
                  onTap: onGarage,
                ),
              ),
              const SizedBox(width: 8),
              _StartStop(chatOpen: chatOpen, onTap: onStartStop),
              const SizedBox(width: 8),
              Expanded(
                child: _Capsule(
                  icon: Icons.folder_outlined,
                  label: 'Всё под рукой',
                  onTap: onHand,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Capsule extends StatelessWidget {
  const _Capsule({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          height: 52,
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: HubTheme.hairlineOf(context)),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: HubTheme.mutedTextOf(context)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 11.5,
                    color: HubTheme.textOf(context),
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartStop extends StatelessWidget {
  const _StartStop({required this.chatOpen, required this.onTap});

  final bool chatOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 700;
    final d = short ? 76.0 : 86.0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: d,
          height: d,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: HubTheme.panelOf(context),
            border: Border.all(color: HubTheme.primary, width: 2.5),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                chatOpen ? 'Стоп' : 'Старт',
                style: TextStyle(
                  color: HubTheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: short ? 17.5 : 19.5,
                  height: 1.05,
                ),
              ),
              if (chatOpen) ...[
                const SizedBox(height: 2),
                Text(
                  'на главную',
                  style: TextStyle(
                    color: HubTheme.mutedTextOf(context),
                    fontSize: short ? 10 : 11,
                    fontWeight: FontWeight.w500,
                    height: 1.05,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

