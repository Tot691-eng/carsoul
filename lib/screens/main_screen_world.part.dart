part of 'main_screen.dart';

/// «Мир автомобиля» и «забота»: память, события, лента и состояние двигателя
/// по фактам. Всё идёт через существующий чат и [ProactiveChatDelivery] —
/// второй системы сообщений здесь нет.
extension _MainScreenWorld on _MainScreenState {
  // ---------------------------------------------------------------------------
  // Двигатель: статус по данным машины, а не по факту отправки команды.
  // ---------------------------------------------------------------------------

  static final RegExp _engineStartCmd = RegExp(r'^(start|hot(keep)?\d+)$');

  EngineEvidence _engineEvidence(SharedPreferences prefs) {
    return EngineEvidence.fromPrefs(
      prefs,
      _car.id,
      supplyVoltageV: _car.supplyVoltageV,
    );
  }

  /// Команда запуска/остановки ушла: начинаем ждать подтверждения от машины.
  Future<void> _noteEngineCommandSent(String command) async {
    final c = command.trim().toLowerCase();
    final isStart = _engineStartCmd.hasMatch(c);
    final isStop = c == 'stop';
    if (!isStart && !isStop) return;
    if (_car.id <= 0) return;
    // Новая команда — старые статусы «заводится / всё ещё работает» из ленты.
    _expireStaleControlFeedPosts(includeFailures: true);
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    EngineRunSession next;
    if (auth.isDemoAccount) {
      // В демо телематики нет: команда принимается локально.
      next = isStart
          ? EngineRunSession(
              phase: EngineRunPhase.running,
              commandAtMs: now.millisecondsSinceEpoch,
              confirmedAtMs: now.millisecondsSinceEpoch,
            )
          : EngineRunSession.idle;
    } else {
      next = isStart
          ? EngineRunLogic.startCommand(_engineEvidence(prefs), now)
          : EngineRunLogic.stopCommand(now);
    }
    await EngineRunStore.save(prefs, _car.id, next);
    if (!mounted) return;
    _insightEngineUpAnnounced = false;
    unawaited(_refreshDriveSheet());
    if (!auth.isDemoAccount) _armEngineWatch();
  }

  /// Статусы команд в ленте только пока актуальны: старые сразу снимаем.
  void _expireStaleControlFeedPosts({
    String? exceptId,
    bool includeFailures = false,
  }) {
    final now = DateTime.now();
    var changed = false;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.isUserMessage) continue;
      if (exceptId != null && m.id == exceptId) continue;
      if (m.expiresAt != null && !now.isBefore(m.expiresAt!)) continue;
      if (!HubFeedCleanup.isEngineControlStatus(m)) continue;
      if (!includeFailures && HubFeedCleanup.isEngineFailureStatus(m)) continue;
      _messages[i] = m.copyWith(
        expiresAt: HubFeedCleanup.goneNow(now),
        reaction: m.reaction ?? 'superseded',
      );
      changed = true;
    }
    if (changed && mounted) {
      setState(() {});
      _schedulePersistChat();
    }
  }

  /// Низкое напряжение снова в норме — снимаем эти предупреждения с главной.
  void _expireResolvedVoltageAlerts() {
    final now = DateTime.now();
    var changed = false;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.isUserMessage) continue;
      if (m.expiresAt != null && !now.isBefore(m.expiresAt!)) continue;
      if (!HubFeedCleanup.isVoltageAlert(m)) continue;
      _messages[i] = m.copyWith(
        expiresAt: HubFeedCleanup.goneNow(now),
        reaction: m.reaction ?? 'resolved',
      );
      changed = true;
    }
    if (HubFeedCleanup.isCachedVoltageAlarm(_hubCachedAlarmLine)) {
      _hubCachedAlarmLine = null;
      changed = true;
    }
    if (_bondBatteryAlert) {
      _bondBatteryAlert = false;
      changed = true;
    }
    if (changed && mounted) {
      setState(() {});
      _schedulePersistChat();
    }
  }

  /// Движение с низкой зарядкой больше не видно — снимаем тревогу с главной.
  void _expireResolvedTowAlerts() {
    final now = DateTime.now();
    var changed = false;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.isUserMessage) continue;
      if (m.expiresAt != null && !now.isBefore(m.expiresAt!)) continue;
      if (!HubFeedCleanup.isTowAlert(m)) continue;
      _messages[i] = m.copyWith(
        expiresAt: HubFeedCleanup.goneNow(now),
        reaction: m.reaction ?? 'resolved',
      );
      changed = true;
    }
    if (_bondTowAlert) {
      _bondTowAlert = false;
      changed = true;
    }
    if (changed && mounted) {
      setState(() {});
      _schedulePersistChat();
    }
  }

  /// Пока ждём подтверждения — чаще спрашиваем телематику.
  void _armEngineWatch() {
    _engineWatchTimer?.cancel();
    _engineWatchStep = 0;
    const steps = <int>[8, 12, 20, 20, 30, 30, 60, 60, 60];
    void schedule() {
      final sec =
          _engineWatchStep < steps.length ? steps[_engineWatchStep] : 60;
      _engineWatchTimer = Timer(Duration(seconds: sec), () async {
        if (!mounted) return;
        _engineWatchStep += 1;
        await _refreshMovementStatus();
        if (!mounted) return;
        final prefs = await SharedPreferences.getInstance();
        final s = EngineRunStore.load(prefs, _car.id);
        // Наблюдаем до конца сессии, но не дольше ~40 минут.
        if (s.phase == EngineRunPhase.idle || _engineWatchStep > 45) return;
        schedule();
      });
    }

    schedule();
  }

  /// Вызывается после каждого обновления телематики.
  Future<void> _engineRunTick() async {
    if (!mounted || _car.id <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    final session = EngineRunStore.load(prefs, _car.id);
    final evidence = _engineEvidence(prefs);
    if (session.phase == EngineRunPhase.idle) {
      // Команда уже отработала, а в ленте ещё «всё ещё работает» — снять.
      if (EngineRunLogic.resting(evidence) ||
          evidence.ignitionOn == false ||
          EngineRunLogic.charging(evidence) ||
          EngineRunLogic.moving(evidence)) {
        _expireStaleControlFeedPosts();
      }
      unawaited(_refreshDriveSheet());
      return;
    }
    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isDemoAccount) return;
    final (next, transition) =
        EngineRunLogic.advance(session, evidence, DateTime.now());
    if (transition == null) {
      unawaited(_refreshDriveSheet());
      return;
    }
    await EngineRunStore.save(prefs, _car.id, next);
    if (!mounted) return;
    if (next.phase == EngineRunPhase.idle) _engineWatchTimer?.cancel();
    final text = EngineRunLogic.transitionText(transition, evidence);
    final alreadySaid = transition == EngineRunTransition.confirmedRunning &&
        _insightEngineUpAnnounced;
    // Успешный запуск/остановка: статус сразу уходит с главной, без хвоста.
    final hideResolved = transition == EngineRunTransition.confirmedRunning ||
        transition == EngineRunTransition.stopped ||
        transition == EngineRunTransition.stalled;
    // Любой новый факт по команде вытесняет предыдущие статусы в ленте.
    _expireStaleControlFeedPosts(includeFailures: hideResolved);
    if (hideResolved) {
      if (transition == EngineRunTransition.confirmedRunning) {
        _insightEngineUpAnnounced = true;
      }
    } else if (text != null && !alreadySaid) {
      _proactiveDelivery.enqueueMessage(
        ChatMessage.ai(
          text,
          emotion: ChatMessageEmotion.care,
          topic: FeedTopic.control,
          feedType: FeedType.event,
          source: 'telemetry',
          eventKey: 'engine:${session.commandAtMs}:${transition.name}',
          expiresAt: DateTime.now().add(const Duration(minutes: 8)),
        ),
      );
    }
    unawaited(_refreshDriveSheet());
  }

  // ---------------------------------------------------------------------------
  // Лента на главном экране.
  // ---------------------------------------------------------------------------

  /// Предупреждение о погоде не красит фон сцены.
  bool _alertIsWeather(String? alert) {
    final line = (alert ?? '').trim();
    if (line.isEmpty) return false;
    return CarFeedService.inferTopic(ChatMessage.ai(line)) == FeedTopic.world;
  }

  List<HubFeedPost> _buildHubFeed({
    required String? alert,
    required String feeling,
  }) {
    return CarFeedService.build(
      messages: _messages,
      // Погодная строка уже есть в ленте как сообщение: дублировать не нужно.
      alertText: _alertIsWeather(alert) ? null : alert,
      feelingText: feeling,
      insights: _hubInsights,
      clean: (raw) => ChatEmotionTags.parse(raw).text,
    );
  }

  ChatMessage? _messageById(String? id) {
    if (id == null) return null;
    for (var i = _messages.length - 1; i >= 0; i--) {
      if (_messages[i].id == id) return _messages[i];
    }
    return null;
  }

  void _onFeedPostShown(HubFeedPost post) {
    final m = _messageById(post.messageId);
    if (m == null) return;
    m.shownCount += 1;
    m.lastShownAt = DateTime.now();
    // Счётчики показов сохраняем редко: лента листается каждые секунды.
    _feedPersistTimer ??= Timer(const Duration(seconds: 90), () {
      _feedPersistTimer = null;
      if (mounted) _schedulePersistChat();
    });
  }

  void _onFeedPostTap(HubFeedPost post) {
    if (post.id == 'alarm') {
      _onHubAlertTap();
      return;
    }
    var m = _messageById(post.messageId);
    if (m == null && post.transient) {
      // Живая строка состояния становится сообщением чата один раз.
      final day = DateTime.now().toIso8601String().substring(0, 10);
      final key = 'hub:${post.id}:$day:${post.text.hashCode.toUnsigned(32)}';
      for (final x in _messages) {
        if (x.eventKey == key) {
          m = x;
          break;
        }
      }
      if (m == null) {
        m = ChatMessage.ai(
          post.text,
          emotion: ChatMessageEmotion.care,
          topic: post.topic,
          feedType: post.feedType,
          priority: post.priority,
          source: 'hub',
          eventKey: key,
        );
        setState(() => _messages.add(m!));
      }
    }
    if (m != null) {
      m.readAt ??= DateTime.now();
      _schedulePersistChat();
    }
    final link = post.deepLink ?? m?.deepLink;
    if (link == 'memory') {
      unawaited(_openCarMemory());
      return;
    }
    _openChatFromHub();
  }

  // ---------------------------------------------------------------------------
  // Память, события, забота.
  // ---------------------------------------------------------------------------

  bool get _worldEnabled {
    if (_car.id <= 0) return false;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    return !auth.isDemoAccount;
  }

  /// Старт: достоверные факты в память и периодический разбор поездок.
  void _worldInit() {
    _worldTickTimer?.cancel();
    Future<void>.delayed(const Duration(seconds: 20), () async {
      if (!mounted || !_worldEnabled) return;
      final prefs = await SharedPreferences.getInstance();
      final changed =
          await CarMemoryService.seedSystemFacts(prefs: prefs, car: _car);
      if (!mounted) return;
      if (changed) _worldSyncMemory();
      unawaited(_worldAnalyze());
    });
    _worldTickTimer = Timer.periodic(const Duration(minutes: 4), (_) {
      if (!mounted || _featureTourVisible) return;
      if (!TelemetryPollGate.appInForeground) return;
      unawaited(_worldAnalyze());
    });
  }

  void _worldSyncMemory() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount) return;
    CarCloudSyncService.schedulePush(auth.apiService, _car.id);
  }

  Future<List<CarePlace>> _worldPlaces(SharedPreferences prefs) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final saved = await SavedPlacesStorage.load(
      prefs: prefs,
      userEmail: auth.email ?? '',
    );
    return [
      for (final p in saved)
        CarePlace(
          kind: p.iconId == SavedPlaceIcons.home
              ? 'home'
              : (p.iconId == SavedPlaceIcons.work ? 'work' : 'other'),
          name: p.name,
          lat: p.latitude,
          lon: p.longitude,
        ),
    ];
  }

  /// Дистанционный запуск предлагаем только если он настроен для машины.
  Future<bool> _worldCanRemoteStart() async {
    final known = _worldRemoteStartOk;
    if (known != null) return known;
    final keys = _driveMenuKeys;
    if (keys != null) return keys.contains('engine_start');
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount ||
        auth.isFreeTier ||
        !FeatureFlags.carHasTracker(_car)) {
      return _worldRemoteStartOk = false;
    }
    try {
      final list = await auth.apiService.getDriveMenuCommands(_car.id);
      return _worldRemoteStartOk = list.contains('engine_start');
    } catch (_) {
      // Не знаем — не предлагаем.
      return false;
    }
  }

  double? _worldFreshTempC(SharedPreferences prefs) {
    final raw = prefs.getString('car_${_car.id}_weather_snapshot');
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final at = DateTime.tryParse('${m['fetched_at'] ?? ''}');
      if (at == null ||
          DateTime.now().difference(at) > const Duration(hours: 3)) {
        return null;
      }
      return (m['temperature_c'] as num?)?.toDouble();
    } catch (_) {
      return null;
    }
  }

  Future<CareContext> _worldContext(
    SharedPreferences prefs, {
    HabitFindings? findings,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final hasTracker = !auth.isFreeTier && FeatureFlags.carHasTracker(_car);
    final places = await _worldPlaces(prefs);
    return CareContext(
      carId: _car.id,
      carName: _car.getDisplayName(),
      nickname: _car.nickname,
      female: _bondCarFemale,
      prefs: prefs,
      memory: CarMemoryService.load(prefs, _car.id),
      hasTracker: hasTracker,
      canRemoteStart: hasTracker && await _worldCanRemoteStart(),
      driving: _chatStatusKind == CarStatusKind.driving ||
          PhoneRouteRecorder.instance.recording,
      findings: findings,
      places: places,
      tempC: _worldFreshTempC(prefs),
    );
  }

  /// Событие → сценарий → одна реплика через общую очередь чата.
  Future<void> _worldEmit(CarEvent event, {HabitFindings? findings}) async {
    if (!mounted || !_worldEnabled || _featureTourVisible) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final ctx = await _worldContext(prefs, findings: findings);
    final msg = await CarCareEngine.handle(event, ctx);
    if (msg == null || !mounted) return;
    final key = msg.eventKey ?? '';
    if (key.isNotEmpty) {
      // Одно событие — один пост: повтор не добавляем.
      final dup = _messages.any((m) => m.eventKey == key && m.reaction == null);
      if (dup) return;
    }
    if (key == 'acquaintance') {
      final memory = CarMemoryService.load(prefs, _car.id);
      memory.acquaintance =
          memory.acquaintance.copyWith(offeredAt: DateTime.now());
      await CarMemoryService.save(prefs, _car.id, memory);
    } else if (key.startsWith('acq_q:')) {
      final q = key.substring('acq_q:'.length);
      final memory = CarMemoryService.load(prefs, _car.id);
      memory.acquaintance = memory.acquaintance.copyWith(
        asked: [...memory.acquaintance.asked, q],
        lastQuestionAt: DateTime.now(),
      );
      await CarMemoryService.save(prefs, _car.id, memory);
      await CarMemoryService.setAwaiting(prefs, _car.id, 'q:$q');
    }
    _proactiveDelivery.enqueueEngagement(msg);
  }

  /// Поездки трекера за последние недели (кэш на 6 часов).
  Future<List<TripFact>> _worldTrackerTrips(
    SharedPreferences prefs, {
    bool force = false,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isFreeTier ||
        auth.isOfflineStyleAccount ||
        !FeatureFlags.carHasTracker(_car)) {
      return const <TripFact>[];
    }
    final cacheKey = 'car_${_car.id}_tracker_trips_cache_v1';
    final atKey = 'car_${_car.id}_tracker_trips_cache_at';
    final at = DateTime.tryParse(prefs.getString(atKey) ?? '');
    final stale =
        at == null || DateTime.now().difference(at) > const Duration(hours: 6);
    if (force || stale) {
      try {
        final res = await auth.apiService.getTelemetryTrips(_car.id, days: 45);
        final items = res['items'];
        if (items is List) {
          await prefs.setString(cacheKey, jsonEncode(items));
          await prefs.setString(atKey, DateTime.now().toIso8601String());
        }
      } catch (_) {}
    }
    try {
      final raw = prefs.getString(cacheKey);
      if (raw == null || raw.isEmpty) return const <TripFact>[];
      return CarHabitAnalyzer.parseTrackerTrips(jsonDecode(raw));
    } catch (_) {
      return const <TripFact>[];
    }
  }

  /// Разбор поездок: привычки, места, знакомство. Без ИИ.
  Future<void> _worldAnalyze({bool forceTrips = false}) async {
    if (!mounted || !_worldEnabled || _worldAnalyzing) return;
    if (_chatOpen && _isLoading) return;
    _worldAnalyzing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final memory = CarMemoryService.load(prefs, _car.id);

      // Знакомство: машина не начинает жизнь с нуля.
      await _worldEmit(
        CarEvent(CarEventType.acquaintanceDue, carId: _car.id, source: 'memory'),
      );
      if (!mounted) return;
      await _worldEmit(
        CarEvent(
          CarEventType.departureApproaching,
          carId: _car.id,
          source: 'memory',
        ),
      );
      if (!mounted) return;

      if (!memory.settings.analyzeTrips && !memory.settings.learnPlaces) return;
      final last = _worldLastAnalysisAt;
      if (!forceTrips &&
          last != null &&
          DateTime.now().difference(last) < const Duration(minutes: 30)) {
        return;
      }
      _worldLastAnalysisAt = DateTime.now();

      final phone = CarHabitAnalyzer.parsePhoneLog(
        prefs.getString('car_${_car.id}_phone_trip_log_v1'),
      );
      final tracker = await _worldTrackerTrips(prefs, force: forceTrips);
      if (!mounted) return;
      final trips = CarHabitAnalyzer.merge(tracker, phone);
      if (trips.isEmpty) return;
      final findings = CarHabitAnalyzer.analyze(trips);

      final fresh = CarMemoryService.load(prefs, _car.id);
      if (CarCareEngine.observe(findings, fresh)) {
        await CarMemoryService.save(prefs, _car.id, fresh);
        _worldSyncMemory();
      }

      // Дальняя поездка трекера (у телефона событие приходит сразу при записи).
      final long = findings.lastLongTrip;
      if (long != null && long.source == 'telemetry') {
        await _worldEmit(
          CarEvent(
            CarEventType.longTripCompleted,
            carId: _car.id,
            source: 'telemetry',
            data: {
              'km': long.km,
              'trip_id': long.id,
              'started_at': long.start.toIso8601String(),
            },
          ),
          findings: findings,
        );
      }
      for (final e in CarCareEngine.eventsFromFindings(_car.id, findings)) {
        if (!mounted) return;
        await _worldEmit(e, findings: findings);
      }
    } catch (e) {
      debugPrint('carsoul.world analyze error=$e');
    } finally {
      _worldAnalyzing = false;
    }
  }

  /// Сколько дней машина стояла до этой поездки (по реальным поездкам).
  int? _worldIdleDays(SharedPreferences prefs) {
    final last = CarRoutineEngagementService.lastDriveAt(prefs, _car.id);
    if (last == null) return null;
    final d = DateTime.now().difference(last).inDays;
    return d < 0 ? null : d;
  }

  Future<void> _worldOnTripStarted({
    required String source,
    double? lat,
    double? lon,
  }) async {
    if (!mounted || !_worldEnabled) return;
    final prefs = await SharedPreferences.getInstance();
    final idle = _worldIdleDays(prefs);
    await _worldEmit(
      CarEvent(
        CarEventType.tripStarted,
        carId: _car.id,
        source: source,
        data: {
          if (idle != null) 'idle_days': idle,
          if (lat != null) 'lat': lat,
          if (lon != null) 'lon': lon,
        },
      ),
    );
  }

  Future<void> _worldOnTripFinished({
    required String source,
    required double km,
    required String tripId,
    DateTime? startedAt,
  }) async {
    if (!mounted || !_worldEnabled) return;
    if (km >= CarHabitAnalyzer.longTripKm) {
      await _worldEmit(
        CarEvent(
          CarEventType.longTripCompleted,
          carId: _car.id,
          source: source,
          data: {
            'km': km,
            'trip_id': tripId,
            'started_at': (startedAt ?? DateTime.now()).toIso8601String(),
          },
        ),
      );
    }
    // Свежая поездка меняет картину привычек.
    _worldLastAnalysisAt = null;
    Future<void>.delayed(const Duration(seconds: 40), () {
      if (mounted) unawaited(_worldAnalyze());
    });
  }

  /// Телематика: «Припаркован → Едет» — начало поездки для машин с трекером.
  void _worldOnMovementLabel(String label) {
    final now = label.trim();
    final was = _worldLastMovement;
    _worldLastMovement = now;
    if (now.isEmpty || was.isEmpty || now == was) return;
    if (PhoneRouteRecorder.instance.recording) return;
    // Только по свежей точке: старая запись «Едет» — не начало поездки.
    final at = TelemetryTimeUtils.parseUtc(
      _prefs?.getString('car_${_car.id}_last_telemetry_ts'),
    );
    if (at == null ||
        DateTime.now().toUtc().difference(at.toUtc()).abs() >
            const Duration(minutes: 5)) {
      return;
    }
    if (now == 'Едет') {
      final lat = _prefs?.getDouble('car_${_car.id}_move_lat');
      final lon = _prefs?.getDouble('car_${_car.id}_move_lon');
      unawaited(_worldOnTripStarted(source: 'telemetry', lat: lat, lon: lon));
    } else if (was == 'Едет' && now == 'Припаркован') {
      _worldLastAnalysisAt = null;
      Future<void>.delayed(const Duration(minutes: 3), () {
        if (mounted) unawaited(_worldAnalyze(forceTrips: true));
      });
    }
  }

  Future<void> _openCarMemory() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CarMemoryScreen(
          car: _car,
          female: _bondCarFemale,
          onTellStory: () {
            Navigator.of(context).maybePop();
            unawaited(_worldStartStory());
          },
        ),
      ),
    );
    if (!mounted) return;
    _worldSyncMemory();
    setState(() {});
  }

  void _worldReply(
    String text, {
    ChatMessageEmotion emotion = ChatMessageEmotion.care,
    String topic = FeedTopic.history,
    String? actionLabel,
    String? actionType,
    String? actionUrl,
    String? actionLabel2,
    String? actionType2,
    String? actionUrl2,
    String? eventKey,
    bool speak = true,
  }) {
    if (!mounted) return;
    setState(() {
      _messages.add(
        ChatMessage.ai(
          text,
          emotion: emotion,
          topic: topic,
          feedType: FeedType.interaction,
          source: 'memory',
          eventKey: eventKey,
          actionLabel: actionLabel,
          actionType: actionType,
          actionUrl: actionUrl,
          actionLabel2: actionLabel2,
          actionType2: actionType2,
          actionUrl2: actionUrl2,
        ),
      );
    });
    _scrollToBottom();
    _schedulePersistChat();
    if (speak && _voiceResponseEnabled) unawaited(_speakResponse(text));
  }

  Future<void> _worldStartStory() async {
    final prefs = await SharedPreferences.getInstance();
    await CarMemoryService.setAwaiting(prefs, _car.id, 'story');
    if (!mounted) return;
    if (!_chatOpen) _openChatFromHub();
    _worldReply(
      'Слушаю. Расскажи как получится: когда я у тебя, откуда, куда мы ездим, '
      'что для тебя важно. Можно одним сообщением или голосом.',
      topic: FeedTopic.acquaintance,
    );
  }

  String _g(String fem, String masc) => _bondCarFemale ? fem : masc;

  /// Кнопки в репликах памяти и заботы. true — действие обработано здесь.
  Future<bool> _worldHandleChatAction(
    ChatMessage message,
    String? type,
    String? url,
  ) async {
    if (!CareActions.handles(type)) return false;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return true;
    final arg = (url ?? '').trim();
    final memory = CarMemoryService.load(prefs, _car.id);

    Future<void> saveMemory() async {
      await CarMemoryService.save(prefs, _car.id, memory);
      _worldSyncMemory();
    }

    void react(String reaction, String scenario) {
      message.reaction = reaction;
      message.readAt ??= DateTime.now();
      _schedulePersistChat();
      unawaited(
        CarCareEngine.markReaction(prefs, _car.id, scenario, reaction),
      );
    }

    switch (type) {
      case CareActions.storyStart:
        react('confirmed', 'acquaintance_offer');
        await _worldStartStory();
        return true;
      case CareActions.gradual:
        react('gradual', 'acquaintance_offer');
        memory.acquaintance = memory.acquaintance.copyWith(mode: 'gradual');
        await saveMemory();
        _worldReply(
          'Хорошо, буду узнавать понемногу: иногда спрошу что-нибудь одно. '
          'А всё, что я уже знаю, всегда можно посмотреть и поправить.',
          topic: FeedTopic.acquaintance,
          actionLabel: 'Что я знаю о нас',
          actionType: CareActions.openMemory,
        );
        return true;
      case CareActions.later:
        react('later', 'acquaintance_offer');
        memory.acquaintance = memory.acquaintance.copyWith(
          mode: 'later',
          snoozeUntil: DateTime.now().add(const Duration(days: 7)),
        );
        await saveMemory();
        _worldReply(
          'Договорились, вернёмся к этому позже.',
          topic: FeedTopic.acquaintance,
        );
        return true;
      case CareActions.openMemory:
        await _openCarMemory();
        return true;
      case CareActions.storyConfirm:
        react('confirmed', 'story');
        final n = await CarMemoryService.commitDraft(
          prefs: prefs,
          carId: _car.id,
        );
        _worldSyncMemory();
        _worldReply(
          n > 0
              ? '${_g('Запомнила', 'Запомнил')}. Теперь это часть нашей истории — '
                  'буду учитывать в разговорах.'
              : 'Это я уже ${_g('знала', 'знал')} — ничего нового не добавилось.',
          emotion: ChatMessageEmotion.joy,
          actionLabel: 'Что я знаю о нас',
          actionType: CareActions.openMemory,
        );
        return true;
      case CareActions.storyRetry:
        react('dismissed', 'story');
        await CarMemoryService.saveDraft(prefs, _car.id, const []);
        await CarMemoryService.setAwaiting(prefs, _car.id, 'story');
        _worldReply(
          'Хорошо, ничего не запоминаю. Расскажи ещё раз — или поправь '
          'вручную в «Что я знаю о нас».',
          topic: FeedTopic.acquaintance,
          actionLabel: 'Открыть память',
          actionType: CareActions.openMemory,
        );
        return true;
      case CareActions.skipQuestion:
        react('dismissed', 'acquaintance_question');
        await CarMemoryService.setAwaiting(prefs, _car.id, '');
        _worldReply('Хорошо, не буду об этом спрашивать.', speak: false);
        return true;
      case CareActions.dismiss:
        react('dismissed', 'care');
        if (arg.isNotEmpty && !memory.rejected.contains(arg)) {
          memory.rejected.add(arg);
          await saveMemory();
        }
        return true;
      case CareActions.factConfirm:
        final f = memory.byKey(arg);
        react('confirmed', 'departure_habit');
        if (f != null) {
          memory.facts.removeWhere((x) => x.key == arg);
          memory.facts.add(CarMemoryFact(
            id: f.id,
            key: f.key,
            category: f.category,
            title: f.title,
            value: f.value,
            source: MemorySource.ownerAnswer,
            status: MemoryStatus.confirmed,
            createdAt: f.createdAt,
            data: f.data,
          ));
          await saveMemory();
          _worldReply(
            '${_g('Запомнила', 'Запомнил')}: ${f.title.toLowerCase()} — ${f.value}.',
            emotion: ChatMessageEmotion.joy,
            topic: FeedTopic.habits,
          );
        }
        return true;
      case CareActions.factReject:
        react('rejected', 'departure_habit');
        memory.facts.removeWhere((x) => x.key == arg);
        if (!memory.rejected.contains(arg)) memory.rejected.add(arg);
        await saveMemory();
        _worldReply(
          'Понятно, значит совпадение. Не буду это учитывать.',
          topic: FeedTopic.habits,
          speak: false,
        );
        return true;
      case CareActions.placeReject:
        react('rejected', 'place');
        final key = 'place:$arg';
        if (!memory.rejected.contains(key)) memory.rejected.add(key);
        await saveMemory();
        _worldReply(
          'Хорошо, это место не запоминаю.',
          topic: FeedTopic.habits,
          speak: false,
        );
        return true;
      case CareActions.placeConfirm:
        final parts = arg.split('|');
        if (parts.length < 4) return true;
        final kind = parts[0];
        final lat = double.tryParse(parts[1]);
        final lon = double.tryParse(parts[2]);
        if (lat == null || lon == null) return true;
        react('confirmed', 'place');
        final name = kind == 'home' ? 'Дом' : 'Работа';
        await _worldSavePlace(
          prefs: prefs,
          memory: memory,
          name: name,
          iconId: kind == 'home' ? SavedPlaceIcons.home : SavedPlaceIcons.work,
          lat: lat,
          lon: lon,
          key: parts[3],
        );
        await saveMemory();
        _worldReply(
          kind == 'home'
              ? '${_g('Запомнила', 'Запомнил')}: это наш дом. Место появилось на карте.'
              : '${_g('Запомнила', 'Запомнил')}: это твоя работа. Место появилось на карте.',
          emotion: ChatMessageEmotion.joy,
          topic: FeedTopic.habits,
        );
        return true;
      case CareActions.placeName:
        react('naming', 'place');
        await CarMemoryService.setAwaiting(prefs, _car.id, 'place:$arg');
        _worldReply(
          'Как назвать это место? Напиши или скажи одним-двумя словами.',
          topic: FeedTopic.habits,
        );
        return true;
      case CareActions.saveTrip:
        final parts = arg.split('|');
        if (parts.length < 3) return true;
        react('confirmed', 'trip_long');
        final at = DateTime.tryParse(parts[2]);
        final when = at == null ? '' : CarMemoryService.monthYear(at.toLocal());
        memory.upsert(CarMemoryFact(
          id: CarMemoryService.newId(),
          key: 'trip:${parts[0]}',
          category: MemoryCategory.trips,
          title: when.isEmpty ? 'Дальняя поездка' : 'Дальняя поездка, $when',
          value: '${parts[1]} км за одну поездку',
          source: MemorySource.trips,
          status: MemoryStatus.confirmed,
          data: {'km': int.tryParse(parts[1]) ?? 0, 'at': parts[2]},
        ));
        await saveMemory();
        _worldReply(
          '${_g('Сохранила', 'Сохранил')} в нашу историю. Такие дороги стоит помнить.',
          emotion: ChatMessageEmotion.joy,
          topic: FeedTopic.trips,
          actionLabel: 'Что я знаю о нас',
          actionType: CareActions.openMemory,
        );
        return true;
      case CareActions.remoteStart:
        react('confirmed', 'departure_prep');
        // Запуск только по нажатию владельца и только если он доступен.
        if (!await _worldCanRemoteStart()) {
          _worldReply(
            'Удалённый запуск для этой машины сейчас недоступен.',
            topic: FeedTopic.control,
          );
          return true;
        }
        await _toggleEngineRun(start: true);
        return true;
    }
    return true;
  }

  Future<void> _worldSavePlace({
    required SharedPreferences prefs,
    required CarMemory memory,
    required String name,
    required String iconId,
    required double lat,
    required double lon,
    required String key,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final email = auth.email ?? '';
    final storageKey = SavedPlacesStorage.storageKey(userEmail: email);
    final saved = await SavedPlacesStorage.load(prefs: prefs, userEmail: email);
    final near = saved.any(
      (p) =>
          CarHabitAnalyzer.distanceM(p.latitude, p.longitude, lat, lon) <= 200,
    );
    if (!near) {
      saved.add(SavedPlace(
        id: 'mem_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        latitude: lat,
        longitude: lon,
        iconId: iconId,
      ));
      await prefs.setStringList(
        storageKey,
        saved.map((p) => jsonEncode(p.toJson())).toList(),
      );
    }
    memory.upsert(CarMemoryFact(
      id: CarMemoryService.newId(),
      key: 'place:$key',
      category: MemoryCategory.places,
      title: name,
      value: 'часто бываем здесь',
      source: MemorySource.ownerAnswer,
      status: MemoryStatus.confirmed,
      data: {'lat': lat, 'lon': lon, 'icon': iconId},
    ));
  }

  /// Явная команда приложению (SOS, запуск, маршрут, музыка…) важнее
  /// ожидаемого ответа: память её не перехватывает.
  bool _worldIsCommand(String text) {
    if (NavigationVoice.looksLikeRouteRequest(text) ||
        NavigationVoice.cancels(text) ||
        ChatIntent.isWeatherQuery(text) ||
        VoiceActionRouter.resolve(text).isMusic ||
        CarsoulCommandRegistry.matchOpenOrAction(text) != null) {
      return true;
    }
    // «улица / проезд / адрес …» без глагола — тоже не рассказ.
    final n = ChatIntent.norm(text);
    if (RegExp(
      r'(?:^|\s)(?:улиц|проезд|проспект|переул|шоссе|набереж|адрес|бульвар)',
    ).hasMatch(n)) {
      return true;
    }
    final route = ChatMessageRouter.resolve(
      ChatRouteContext(
        text: text,
        eveningAwaitingTripReply: false,
        hasPendingNewsArticle: false,
        inDiagnosticSession: false,
      ),
    );
    switch (route) {
      case ChatMessageRoute.sos:
      case ChatMessageRoute.tripRecord:
      case ChatMessageRoute.openScreen:
      case ChatMessageRoute.localRemoteCommand:
      case ChatMessageRoute.navigationAsk:
      case ChatMessageRoute.musicControl:
      case ChatMessageRoute.partsSearch:
      case ChatMessageRoute.localServiceExpense:
        return true;
      default:
        return false;
    }
  }

  /// Похоже на продолжение рассказа о жизни с машиной, а не STT-мусор.
  bool _worldLooksLikeStoryContent(String text) {
    final n = ChatIntent.norm(text);
    if (n.length < 12) return false;
    if (_worldIsCommand(text)) return false;
    // Явные маркеры истории / знакомства.
    if (RegExp(
      r'знаком|купил|купила|взял|взяла|лет\s+назад|с\s+\d{4}|'
      r'пробег|салон|владел|вместе|ездим|езжу|история|помни',
    ).hasMatch(n)) {
      return true;
    }
    // Длинный связный текст без навигационных/командных маркеров.
    final words = n.split(' ').where((e) => e.isNotEmpty).length;
    return words >= 8;
  }

  static final RegExp _worldOpenMemoryAsk = RegExp(
    r'^(?:(?:открой|покажи)\s+(?:нашу\s+|мою\s+|свою\s+)?память|наша\s+память|'
    r'что\s+ты\s+(?:уже\s+)?(?:знаешь|помнишь)\s+(?:о\s+нас|про\s+нас|обо\s+мне|про\s+меня))[\s.!?]*$',
  );

  static final RegExp _worldStoryAsk = RegExp(
    r'^(?:давай\s+(?:по)?знакомиться|давай\s+познакомимся|'
    r'(?:хочу|давай\s+я)\s+(?:тебе\s+)?расска(?:зать|жу)\s+(?:тебе\s+)?(?:о\s+нас|про\s+нас|'
    r'(?:нашу|свою|твою)\s+историю)|запомни\s+нашу\s+историю)[\s.!?]*$',
  );

  static final RegExp _worldDecline = RegExp(
    r'^(нет|не\s|неа|потом|позже|не хочу|не знаю|не помню|отстань|пропусти|отмена)',
    caseSensitive: false,
  );

  /// Сообщение владельца, которого ждала память (рассказ, ответ на вопрос,
  /// название места). true — сообщение обработано и в общий роутер не идёт.
  Future<bool> _worldInterceptUserText(String text) async {
    if (_car.id <= 0 || _worldStoryBusy || !_worldEnabled) return false;
    final t = text.trim();
    if (t.isEmpty) return false;
    final low = t.toLowerCase().replaceAll('ё', 'е');
    // Голосом или текстом: открыть память и начать рассказ.
    if (_worldOpenMemoryAsk.hasMatch(low)) {
      setState(() => _messages.add(ChatMessage.user(t)));
      _messageController.clear();
      _schedulePersistChat();
      unawaited(_openCarMemory());
      return true;
    }
    if (_worldStoryAsk.hasMatch(low)) {
      setState(() => _messages.add(ChatMessage.user(t)));
      _messageController.clear();
      _schedulePersistChat();
      await _worldStartStory();
      return true;
    }
    final prefs = await SharedPreferences.getInstance();
    final awaiting = CarMemoryService.awaiting(prefs, _car.id);
    if (awaiting.isEmpty) return false;
    // Вопрос или команда — это не ответ: сбрасываем ожидание и пускаем дальше.
    if (t.endsWith('?') || _worldIsCommand(t)) {
      await CarMemoryService.setAwaiting(prefs, _car.id, '');
      return false;
    }

    void echoUser() {
      setState(() => _messages.add(ChatMessage.user(t)));
      _messageController.clear();
      _scrollToBottom();
      _schedulePersistChat();
    }

    if (_worldDecline.hasMatch(t.toLowerCase()) && t.length < 40) {
      await CarMemoryService.setAwaiting(prefs, _car.id, '');
      if (!mounted) return true;
      echoUser();
      _worldReply('Хорошо, не настаиваю.', topic: FeedTopic.acquaintance);
      return true;
    }

    if (awaiting.startsWith('place:')) {
      final parts = awaiting.substring('place:'.length).split('|');
      final lat = parts.isNotEmpty ? double.tryParse(parts[0]) : null;
      final lon = parts.length > 1 ? double.tryParse(parts[1]) : null;
      if (lat == null || lon == null || parts.length < 3 || t.length > 40) {
        return false;
      }
      await CarMemoryService.setAwaiting(prefs, _car.id, '');
      if (!mounted) return true;
      echoUser();
      final memory = CarMemoryService.load(prefs, _car.id);
      final name = t[0].toUpperCase() + t.substring(1);
      final low = name.toLowerCase();
      final icon = low.contains('дач')
          ? SavedPlaceIcons.cottage
          : (low.contains('дом')
              ? SavedPlaceIcons.home
              : (low.contains('работ') || low.contains('офис')
                  ? SavedPlaceIcons.work
                  : SavedPlaceIcons.star));
      await _worldSavePlace(
        prefs: prefs,
        memory: memory,
        name: name,
        iconId: icon,
        lat: lat,
        lon: lon,
        key: parts[2],
      );
      await CarMemoryService.save(prefs, _car.id, memory);
      _worldSyncMemory();
      _worldReply(
        '${_g('Запомнила', 'Запомнил')} это место как «$name». Оно появилось на карте.',
        emotion: ChatMessageEmotion.joy,
        topic: FeedTopic.habits,
      );
      return true;
    }

    if (awaiting.startsWith('q:')) {
      final key = awaiting.substring(2);
      if (t.length > 160) return false;
      await CarMemoryService.setAwaiting(prefs, _car.id, '');
      if (!mounted) return true;
      echoUser();
      final memory = CarMemoryService.load(prefs, _car.id);
      // Ответ на прямой вопрос — слова владельца, сохраняем как есть.
      memory.upsert(CarMemoryFact(
        id: CarMemoryService.newId(),
        key: key,
        category: MemoryKey.categoryOf(key),
        title: MemoryKey.title(key),
        value: t.length > 90 ? '${t.substring(0, 87)}…' : t,
        source: MemorySource.ownerAnswer,
        status: MemoryStatus.confirmed,
      ));
      await CarMemoryService.save(prefs, _car.id, memory);
      _worldSyncMemory();
      _worldReply(
        '${_g('Запомнила', 'Запомнил')}. Спасибо, мне это важно.',
        emotion: ChatMessageEmotion.joy,
        topic: FeedTopic.acquaintance,
        actionLabel: 'Что я знаю о нас',
        actionType: CareActions.openMemory,
      );
      return true;
    }

    if (awaiting != 'story') return false;
    // STT-обрывки и адреса не считаем рассказом — иначе «залипает» зона.
    if (!_worldLooksLikeStoryContent(t)) {
      await CarMemoryService.setAwaiting(prefs, _car.id, '');
      return false;
    }
    _worldStoryBusy = true;
    echoUser();
    setState(() => _isLoading = true);
    try {
      var draft = const <MemoryDraftFact>[];
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (!auth.isOfflineStyleAccount) {
        try {
          // ИИ только раскладывает слова владельца по полям.
          final raw = await auth.apiService.sendChatMessage(
            t,
            systemPrompt: CarMemoryService.storyExtractionPrompt(),
            temperature: 0.0,
            maxTokens: 700,
          );
          draft = CarMemoryService.parseStoryJson(raw);
        } catch (_) {}
      }
      if (draft.isEmpty) draft = CarMemoryService.parseStoryLocally(t);
      if (!mounted) return true;
      if (draft.isEmpty) {
        // Не обрываем режим рассказа: ждём продолжение или ручной ввод.
        _worldReply(
          'Слушаю дальше. В этом сообщении пока мало фактов — '
          'добавь, когда мы познакомились, откуда я, куда ездим, '
          'или нажми «Открыть память» и внеси вручную.',
          topic: FeedTopic.acquaintance,
          actionLabel: 'Открыть память',
          actionType: CareActions.openMemory,
        );
        return true;
      }
      await CarMemoryService.saveDraft(prefs, _car.id, draft);
      await CarMemoryService.setAwaiting(prefs, _car.id, '');
      _worldReply(
        CarMemoryService.draftSummary(draft, female: _bondCarFemale),
        topic: FeedTopic.acquaintance,
        actionLabel: 'Всё верно',
        actionType: CareActions.storyConfirm,
        actionLabel2: 'Не так',
        actionType2: CareActions.storyRetry,
        eventKey: 'story_draft',
      );
      return true;
    } finally {
      _worldStoryBusy = false;
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _worldDispose() {
    _engineWatchTimer?.cancel();
    _worldTickTimer?.cancel();
    _feedPersistTimer?.cancel();
  }
}
