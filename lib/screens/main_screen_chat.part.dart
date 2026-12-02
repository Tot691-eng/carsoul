part of 'main_screen.dart';

extension _MainScreenChatHandlers on _MainScreenState {
  /// Последние реплики чата для диалога диагностики на бэкенде.
  List<Map<String, dynamic>> _buildChatHistoryForApi({
    int maxMessages = 10,
    ChatMessage? replyTo,
  }) {
    final slice = ChatThreadContext.sliceForAi(
      all: _messages,
      replyTo: replyTo,
      maxMessages: maxMessages,
    );
    return ChatThreadContext.toApiHistory(slice);
  }

  Future<void> _sendMessage() async {
    var text = _messageController.text.trim();
    if (text.isEmpty || _isLoading) return;
    _lastUserSendAt = DateTime.now();

    // Этап 2: уточнения / отмена / rewrite до обычного роутера.
    final voiceName = _car.getDisplayName();
    final voiceIntent = VoiceIntentResolver.resolve(text, carName: voiceName);
    if (voiceIntent.kind == VoiceIntentKind.needsClarification) {
      final prompt = voiceIntent.clarificationPrompt?.trim().isNotEmpty == true
          ? voiceIntent.clarificationPrompt!.trim()
          : 'Уточни, пожалуйста, $voiceName.';
      setState(() {
        _messages.add(ChatMessage.user(text));
        _messages.add(
          ChatMessage.ai(prompt, emotion: ChatMessageEmotion.care),
        );
        _messageController.clear();
        _replyToMessage = null;
        _isLoading = false;
      });
      _scrollToBottom();
      _schedulePersistChat();
      if (_voiceResponseEnabled) await _speakResponse(prompt);
      return;
    }
    if (voiceIntent.kind == VoiceIntentKind.cancelledClarification) {
      final reply = 'Хорошо, $voiceName.';
      setState(() {
        _messages.add(ChatMessage.user(text));
        _messages.add(
          ChatMessage.ai(reply, emotion: ChatMessageEmotion.care),
        );
        _messageController.clear();
        _replyToMessage = null;
        _isLoading = false;
      });
      _scrollToBottom();
      _schedulePersistChat();
      if (_voiceResponseEnabled) await _speakResponse(reply);
      return;
    }
    if (voiceIntent.kind == VoiceIntentKind.action &&
        voiceIntent.action != null &&
        (voiceIntent.reason == 'pending_music_vague_filled' ||
            voiceIntent.reason == 'pending_music_or_info_music')) {
      // Bare «Rammstein» не парсится VoiceActionRouter — берём action из intent.
      final reply = await _handleHubMusicVoiceAction(voiceIntent.action!);
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage.user(text));
        _messages.add(
          ChatMessage.ai(reply, emotion: ChatMessageEmotion.care),
        );
        _messageController.clear();
        _replyToMessage = null;
        _isLoading = false;
      });
      _scrollToBottom();
      _schedulePersistChat();
      if (_voiceResponseEnabled) await _speakResponse(reply);
      return;
    }
    if (voiceIntent.kind == VoiceIntentKind.action &&
        voiceIntent.action?.kind == VoiceActionKind.navigationAsk &&
        voiceIntent.reason == 'pending_places_vague_filled') {
      // Короткий ответ «кафе» после «найди что-нибудь» → как navigationAsk.
      text = voiceIntent.action!.raw.trim().isNotEmpty
          ? voiceIntent.action!.raw.trim()
          : text;
      _messageController.text = text;
    }
    if (voiceIntent.conversationRewrite != null &&
        voiceIntent.conversationRewrite!.trim().isNotEmpty) {
      text = voiceIntent.conversationRewrite!.trim();
      _messageController.text = text;
    } else if (_voiceConversationRewrite != null) {
      text = _voiceConversationRewrite!;
      _voiceConversationRewrite = null;
      _messageController.text = text;
    }

    _proactiveDelivery.pause(const Duration(minutes: 4));
    await ConversationIntelligence.observeUserText(carId: _car.id, text: text);

    if (ChatSafety.isHostileUserMessage(text)) {
      setState(() {
        _messages.add(ChatMessage.user(text));
        _messageController.clear();
        _replyToMessage = null;
      });
      _scrollToBottom();
      _schedulePersistChat();
      // Без ответа ассистента — агрессию игнорируем.
      _continueHubVoiceAfterReply();
      return;
    }

    // Рассказ о машине, ответ на вопрос памяти или «открой память».
    // Команды и вопросы этот перехват пропускает дальше.
    if (await _worldInterceptUserText(text)) {
      if (!mounted) return;
      _continueHubVoiceAfterReply();
      return;
    }
    if (!mounted) return;

    if (_debugOverlayEnabled) {
      final m = PartsVocab.match(text);
      setState(() {
        _debugLastParse = m == null ? 'parts_vocab: —' : 'parts_vocab: ${m.$2} (id: ${m.$1})';
      });
    }

    final prefs0 = await SharedPreferences.getInstance();
    final replyTarget = _replyToMessage;
    final authForMileage = Provider.of<AuthProvider>(context, listen: false);
    final mileageAwaiting = prefs0.getString(
      FreeTierMileageEngagementService.awaitingModeKey(_car.id),
    );
    if (mileageAwaiting != null) {
      final result = await FreeTierMileageEngagementService.tryApplyUserReply(
        prefs: prefs0,
        car: _car,
        text: text,
        auth: authForMileage,
      );
      if (result != null) {
        setState(() {
          _messages.add(ChatMessage.user(text));
          _messageController.clear();
          _replyToMessage = null;
          _messages.add(ChatMessage.ai(
            result.reply,
            emotion: ChatMessageEmotion.joy,
          ));
          if (result.newMileage != null) {
            _car = _copyCarWithMileage(_car, result.newMileage!);
            _dataVersion++;
          }
        });
        _scrollToBottom();
        _schedulePersistChat();
        await _speakResponse(result.reply);
        return;
      }
    }
    if (prefs0.getBool('car_${_car.id}_evening_awaiting_trip_reply') == true) {
      final ev = CarRoutineEngagementService.interpretEveningReply(text);
      if (ev != EveningTripReply.unclear) {
        setState(() {
          _messages.add(ChatMessage.user(text));
          _messageController.clear();
        });
        _scrollToBottom();
        _schedulePersistChat();
        final snapshot = ev == EveningTripReply.homeForNight
            ? await CarDayCloseService.load(car: _car, prefs: prefs0)
            : null;
        final ai = ev == EveningTripReply.homeForNight
            ? await _polishCasualProactive(
                CarRoutineEngagementService.buildEveningGoodNightText(_car, prefs0),
                facts: snapshot?.factsForPolish,
              )
            : CarRoutineEngagementService.buildEveningStillOutAck(_car, prefs0);
        if (ev == EveningTripReply.homeForNight) {
          await CarRoutineEngagementService.completeEveningGoodNight(prefs0, _car.id);
        } else {
          await CarRoutineEngagementService.dismissEveningTripAwaiting(prefs0, _car.id);
        }
        final displayAi = ev == EveningTripReply.homeForNight
            ? CarRoutineEngagementService.composeSignedBody(
                body: ai,
                extra: snapshot?.goodNightRecap ?? '',
                displayName: _car.nickname.trim().isNotEmpty
                    ? _car.nickname.trim()
                    : _car.getDisplayName(),
              )
            : ai;
        if (!mounted) return;
        setState(() {
          _messages.add(ChatMessage.ai(displayAi, emotion: ChatMessageEmotion.joy));
        });
        _scrollToBottom();
        _schedulePersistChat();
        await _speakResponse(displayAi);
        return;
      }
      if (FreeTierMileageEngagementService.looksLikeCasualOwnerChat(text)) {
        await CarRoutineEngagementService.dismissEveningTripAwaiting(
          prefs0,
          _car.id,
        );
      }
    }

    final authPre = Provider.of<AuthProvider>(context, listen: false);
    final routePre = ChatMessageRouter.resolve(
      ChatRouteContext(
        text: text,
        eveningAwaitingTripReply:
            prefs0.getBool('car_${_car.id}_evening_awaiting_trip_reply') == true,
        hasPendingNewsArticle:
            (await CarAutoNewsService.loadPendingArticle(prefs0, _car.id)) !=
                null,
        inDiagnosticSession: _chatInDiagnosticSession(),
        diagnosticModeOptedIn: _failureDiagnosticOptIn,
        carName: voiceName,
      ),
    );
    final onboardingTurn = await ChatOnboardingService.tryHandleMessage(
      car: _car,
      auth: authPre,
      prefs: prefs0,
      text: text,
      route: routePre,
    );
    if (onboardingTurn != null && onboardingTurn.handled) {
      setState(() {
        _messages.add(ChatMessage.user(
          text,
          replyToId: replyTarget?.id,
          replyPreviewText: replyTarget != null
              ? ChatThreadContext.previewForReply(replyTarget)
              : null,
        ));
        _messageController.clear();
        _replyToMessage = null;
        _messages.add(ChatMessage.ai(
          onboardingTurn.reply,
          emotion: ChatMessageEmotion.care,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      _suppressOnboardingResume = true;
      if (_voiceResponseEnabled) {
        await _speakResponse(onboardingTurn.reply);
      } else {
        _continueHubVoiceAfterReply();
      }
      _suppressOnboardingResume = false;
      if (onboardingTurn.completed) {
        setState(() => _dataVersion++);
      }
      return;
    }

    setState(() {
      _messages.add(ChatMessage.user(
        text,
        replyToId: replyTarget?.id,
        replyPreviewText: replyTarget != null
            ? ChatThreadContext.previewForReply(replyTarget)
            : null,
      ));
      _messageController.clear();
      _replyToMessage = null;
      _isLoading = true;
    });
    if (_hubVoiceLoop) _hubCurrentTurnUsesTts = false;
    CarVoiceWave.instance.thinking();
    unawaited(CarLifeEngagementService.markUserChatted(prefs0, _car.id));
    _scrollToBottom();
    _schedulePersistChat();

    try {
        final prefs = await _ensurePrefs();
      await _refreshBondCarFemaleFromPrefs();
      final authAtSend = Provider.of<AuthProvider>(context, listen: false);
      if (authAtSend.isDemoAccount &&
          DemoModePrompt.asksAboutDemoOrApp(text)) {
        final reply = await DemoModePrompt.localExplainerReply(_car, text);
        if (!mounted) return;
        setState(() {
          _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
          _isLoading = false;
        });
        _scrollToBottom();
        _schedulePersistChat();
        if (_voiceResponseEnabled) await _speakResponse(reply);
        return;
      }
      if (await _continuePendingEntry(text)) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        _scrollToBottom();
        _schedulePersistChat();
        return;
      }
      if (await _continuePendingServiceInterval(text)) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        _scrollToBottom();
        _schedulePersistChat();
        return;
      }
      if (await _maybeHandleNavigatorModeVoice(text)) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
        _scrollToBottom();
        _schedulePersistChat();
        return;
      }
      text = _expandServiceFollowUp(text);
      final hasPendingNews =
          (await CarAutoNewsService.loadPendingArticle(prefs, _car.id)) != null;
      ChatRouteContext routeCtx(String t) => ChatRouteContext(
            text: t,
            eveningAwaitingTripReply: false,
            hasPendingNewsArticle: hasPendingNews,
            inDiagnosticSession: _chatInDiagnosticSession(),
            diagnosticModeOptedIn: _failureDiagnosticOptIn,
            carName: voiceName,
          );
      // В одной фразе может быть несколько дел и разговор.
      final plan = ChatMessageRouter.plan(routeCtx(text));
      if (plan.composite) {
        final rest = await _runVoicePlan(plan);
        if (!mounted) return;
        if (rest == null) {
          setState(() => _isLoading = false);
          CarVoiceWave.instance.idleIfThinking();
          _scrollToBottom();
          _schedulePersistChat();
          return;
        }
        // Остаток (новости, справка) идёт обычным путём.
        text = rest;
      } else if (plan.focusText != null) {
        // Одна команда: обработчику — без приветствий и вежливости.
        text = plan.focusText!;
      }
      final route = plan.composite
          ? ChatMessageRouter.resolveClause(routeCtx(text))
          : plan.primaryRoute;

      switch (route) {
        case ChatMessageRoute.sos:
          final sosReply = await _handleVoiceSos();
          if (!mounted) return;
          setState(() {
            _messages.add(
              ChatMessage.ai(sosReply, emotion: ChatMessageEmotion.care),
            );
            _isLoading = false;
          });
          _scrollToBottom();
          _schedulePersistChat();
          await _speakResponse(sosReply);
          return;

        case ChatMessageRoute.tripRecord:
          final tripReply = await _handleVoiceTripRecord(text);
          if (!mounted) return;
          setState(() {
            _messages.add(
              ChatMessage.ai(tripReply, emotion: ChatMessageEmotion.care),
            );
            _isLoading = false;
          });
          _scrollToBottom();
          _schedulePersistChat();
          await _speakResponse(tripReply);
          return;

        case ChatMessageRoute.openScreen:
          final openReply = await _handleVoiceOpenScreen(text);
          if (!mounted) return;
          if (openReply.trim().isEmpty) {
            setState(() => _isLoading = false);
            CarVoiceWave.instance.idleIfThinking();
            _scrollToBottom();
            _schedulePersistChat();
            return;
          }
          setState(() {
            _messages.add(
              ChatMessage.ai(openReply, emotion: ChatMessageEmotion.care),
            );
            _isLoading = false;
          });
          _scrollToBottom();
          _schedulePersistChat();
          await _speakResponse(openReply);
          return;

        case ChatMessageRoute.featureExplain:
          final explainEntry = CarsoulCommandRegistry.matchExplain(text);
          final name = _car.getDisplayName();
          final explainReply = explainEntry == null
              ? CarCapabilityHintService.appFeaturesReply(car: _car)
              : CarsoulCommandRegistry.explainReply(explainEntry, name);
          if (!mounted) return;
          setState(() {
            _messages.add(
              ChatMessage.ai(explainReply, emotion: ChatMessageEmotion.care),
            );
            _isLoading = false;
          });
          _scrollToBottom();
          _schedulePersistChat();
          await _speakResponse(explainReply);
          return;

        case ChatMessageRoute.newsRequest:
        final msg = await CarAutoNewsService.fetchNewsMessage(
          car: _car,
          prefs: prefs,
          forceOnRequest: true,
        );
          final finalMsg = msg ??
              CarAutoNewsService.buildNewsUnavailableMessage(
                _car,
                onRequest: true,
              );
        if (!mounted) return;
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
          _isLoading = false;
        });
        _scrollToBottom();
        _schedulePersistChat();
        await _speakResponse(finalMsg.text);
        return;

        case ChatMessageRoute.newsDetail:
          await _deliverNewsDetailReply();
          return;

        case ChatMessageRoute.placeInfo:
          final placeMsg = await PlaceInfoService.answerPlaceQuestion(
            car: _car,
            prefs: prefs,
            userText: text,
          );
          if (!mounted) return;
        final placeReply = placeMsg?.text ?? '';
        setState(() {
            if (placeMsg != null) {
              _messages.add(ChatMessage.ai(
                placeMsg.text,
                emotion: placeMsg.emotion,
                actionLabel: placeMsg.actionLabel,
                actionType: placeMsg.actionType,
                actionUrl: placeMsg.actionUrl,
              ));
            }
          _isLoading = false;
        });
        _scrollToBottom();
        _schedulePersistChat();
        if (placeReply.isNotEmpty) await _speakResponse(placeReply);
        return;

        case ChatMessageRoute.travelRequest:
          await _handleTravelIdeasChatRequest(text);
          if (!mounted) return;
          setState(() => _isLoading = false);
          _scrollToBottom();
          _schedulePersistChat();
          return;

        case ChatMessageRoute.appCapabilities:
          final caps = authAtSend.isDemoAccount
              ? await DemoModePrompt.localExplainerReply(_car, text)
              : CarCapabilityHintService.appFeaturesReply(car: _car);
          if (!mounted) return;
        setState(() {
            _messages.add(ChatMessage.ai(caps, emotion: ChatMessageEmotion.care));
          _isLoading = false;
        });
        _scrollToBottom();
        _schedulePersistChat();
          await _speakResponse(caps);
        return;

        case ChatMessageRoute.planReminder:
          final planReply = _planReminderReply(text);
          if (!mounted) return;
          setState(() {
            _messages.add(ChatMessage.ai(
              planReply,
              emotion: ChatMessageEmotion.care,
            ));
            _isLoading = false;
          });
          _scrollToBottom();
          _schedulePersistChat();
          await _speakResponse(planReply);
          return;

        case ChatMessageRoute.casualGreeting:
          final reply = authAtSend.isOfflineStyleAccount
              ? await DemoModePrompt.localChatReply(_car, text)
              : await _gptGreetingReply(text);
        if (!mounted) return;
        setState(() {
            _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.joy));
          _isLoading = false;
        });
        _scrollToBottom();
        _schedulePersistChat();
        await _speakResponse(reply);
        return;

        case ChatMessageRoute.navigationAsk:
          final navReply = await _startVoiceNavigation(text);
          if (!mounted) return;
          setState(() {
            _messages.add(
              ChatMessage.ai(navReply, emotion: ChatMessageEmotion.care),
            );
            _isLoading = false;
          });
          _scrollToBottom();
          _schedulePersistChat();
          if (VehiclePositionSettings.instance.voiceOn) {
            await _speakResponse(navReply, navigation: true);
          }
          return;

        case ChatMessageRoute.musicControl:
          final musicReply = await _handleHubMusicVoice(text);
          if (!mounted) return;
          setState(() {
            _messages.add(
              ChatMessage.ai(musicReply, emotion: ChatMessageEmotion.care),
            );
            _isLoading = false;
          });
          _scrollToBottom();
          _schedulePersistChat();
          await _speakResponse(musicReply);
          return;

        case ChatMessageRoute.localWeather:
          if (await _maybeHandleLocalWeather(text)) {
            if (!mounted) return;
            setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
            _scrollToBottom();
            _schedulePersistChat();
          }
          return;

        case ChatMessageRoute.localNearbyPoi:
          if (await _maybeHandleNearbyPoiQuery(text)) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
        _scrollToBottom();
        _schedulePersistChat();
          }
        return;

        case ChatMessageRoute.localTelemetry:
          if (await _maybeHandleLocalTelemetryQuery(text)) {
            if (!mounted) return;
            setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
            _scrollToBottom();
            _schedulePersistChat();
          }
          return;

        case ChatMessageRoute.partsSearch:
          await _handlePartsChatRequest(text);
          if (!mounted) return;
          setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
          _scrollToBottom();
          _schedulePersistChat();
          return;

        case ChatMessageRoute.osagoHelp:
          await _handleOsagoHelpChatRequest();
          if (!mounted) return;
          setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
          _scrollToBottom();
          _schedulePersistChat();
          return;

        case ChatMessageRoute.localWear:
          if (await _maybeHandleLocalWearQuery(text)) {
            if (!mounted) return;
            setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
            _scrollToBottom();
            _schedulePersistChat();
            return;
          }
          break;

        case ChatMessageRoute.serviceIntervalUpdate:
          final intervalReply = await _handleServiceIntervalVoice(text);
          if (!mounted) return;
          setState(() {
            _messages.add(
              ChatMessage.ai(intervalReply, emotion: ChatMessageEmotion.care),
            );
            _isLoading = false;
          });
          _scrollToBottom();
          _schedulePersistChat();
          await _speakResponse(intervalReply);
          return;

        case ChatMessageRoute.localDiagnostic:
          if (await _maybeHandleLocalDiagnostic(text, replyTo: replyTarget)) {
            if (!mounted) return;
            setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
            _scrollToBottom();
            _schedulePersistChat();
            return;
          }
        if (!mounted) return;
        setState(() {
            _messages.add(ChatMessage.ai(
              'Сейчас не удалось получить диагностику с сервера — он не ответил вовремя. '
              'Попробуй через минуту или опиши симптом подробнее: когда проявляется, есть ли звук, горят ли лампы.',
              emotion: ChatMessageEmotion.care,
            ));
          _isLoading = false;
        });
        _scrollToBottom();
        _schedulePersistChat();
        return;

        case ChatMessageRoute.localRemoteCommand:
        case ChatMessageRoute.localReports:
        case ChatMessageRoute.localServiceExpense:
        case ChatMessageRoute.aiAssistant:
        case ChatMessageRoute.eveningTripReply:
        case ChatMessageRoute.diagnosticUnavailable:
          break;
      }

      // Локальный быстрый хэндлер для команд управления.
      // Рассказ и отказ («вчера завёл машину», «не заводи») блоку не отправляем.
      if (route == ChatMessageRoute.localRemoteCommand ||
          (route == ChatMessageRoute.aiAssistant &&
              ChatMessageRouter.mayBeVehicleCommand(text))) {
        final handledLocally = await _maybeHandleLocalRemoteCommand(text);
        if (handledLocally) {
        setState(() => _isLoading = false);
        _scrollToBottom();
        _schedulePersistChat();
        return;
        }
      }

      // Локальные отчёты (экономика/пробег/работы).
      if (route == ChatMessageRoute.localReports ||
          route == ChatMessageRoute.aiAssistant) {
        final handledLocalReport = await _maybeHandleLocalReports(text);
        if (handledLocalReport) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
        _scrollToBottom();
        _schedulePersistChat();
        return;
        }
      }

      // Запись в сервис/экономику.
      if (route == ChatMessageRoute.localServiceExpense ||
          route == ChatMessageRoute.aiAssistant) {
        final handledLocalService =
            await _maybeHandleLocalServiceAndExpenseEntry(text);
        if (handledLocalService) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _dataVersion++;
          });
          _scrollToBottom();
          _schedulePersistChat();
          return;
        }
        // Не отдаём «запиши расходы» в GPT — иначе ерунда про пробег.
        if (route == ChatMessageRoute.localServiceExpense) {
          if (!mounted) return;
          setState(() {
            _messages.add(ChatMessage.ai(
              'Уточни категорию и сумму — например «мойка 500» '
              'или «замена масла 3000». Пока ничего не записываю.',
              emotion: ChatMessageEmotion.care,
              actionLabel: 'Открыть экономику',
              actionType: 'open_economy',
            ));
            _isLoading = false;
          });
          CarVoiceWave.instance.idleIfThinking();
          _scrollToBottom();
          _schedulePersistChat();
          await _speakResponse(
            'Уточни категорию и сумму. Пока ничего не записываю.',
          );
          return;
        }
      }

      if (route == ChatMessageRoute.localRemoteCommand) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
        _scrollToBottom();
        _schedulePersistChat();
        return;
      }

      // Failure-DB только в явном режиме 🔧 (кнопка «Диагностика по базе»).
      if (route == ChatMessageRoute.aiAssistant &&
          _failureDiagnosticOptIn &&
          !ChatIntent.isCasualAcknowledgement(text) &&
          !ChatIntent.isWearOrMaintenanceQuery(text) &&
          !ChatIntent.isExpenseReportQuery(text) &&
          !ChatIntent.isAdviceOrWhyQuery(text) &&
          !ChatIntent.isTechnicalHowToAdvice(text) &&
          (ChatIntent.isDiagnostic(text) || _chatInDiagnosticSession())) {
        if (await _maybeHandleLocalDiagnostic(text, replyTo: replyTarget)) {
          if (!mounted) return;
          setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
          _scrollToBottom();
          _schedulePersistChat();
          return;
        }
        if (!mounted) return;
        setState(() {
          _messages.add(ChatMessage.ai(
            'Сейчас не удалось получить диагностику с сервера — он не ответил вовремя. '
            'Попробуй через минуту или опиши симптом подробнее: когда проявляется, есть ли звук, горят ли лампы.',
            emotion: ChatMessageEmotion.care,
          ));
          _isLoading = false;
        });
        _scrollToBottom();
        _schedulePersistChat();
        return;
      }

      // Выход из режима 🔧 при бытовых/других темах.
      if (_failureDiagnosticOptIn &&
          (ChatIntent.isCasualAcknowledgement(text) ||
              ChatMessageRouter.looksLikeCasualGreeting(text) ||
              ChatIntent.isPartsSearch(text) ||
              ChatIntent.isTelemetryStatusQuery(text) ||
              ChatIntent.isWeatherQuery(text))) {
        _failureDiagnosticOptIn = false;
        _pendingFailureDiagnosticSymptom = null;
      }

      final authForSend = Provider.of<AuthProvider>(context, listen: false);

      if (authForSend.isOfflineStyleAccount) {
        final reply = await DemoModePrompt.localChatReply(_car, text);
        if (!mounted) return;
        setState(() {
          _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.neutral));
          _isLoading = false;
        });
        _scrollToBottom();
        _schedulePersistChat();
        if (_voiceResponseEnabled) await _speakResponse(reply);
        return;
      }

      if (!ChatIntent.isRemoteCommand(text) && !_hubVoiceLoop) {
        try {
          final sensors = await authForSend.apiService
              .getTelemetrySensors(_car.id);
          final inferred = (sensors['device_type'] ?? sensors['deviceType'] ?? sensors['type'])?.toString();
          if (inferred != null && inferred.trim().isNotEmpty) {
            _cachedDeviceType = inferred.trim();
          }
        } catch (_) {}
      }
      unawaited(_refreshWidgetTelemetryCache(bypassThrottle: true));
      final carInfo = _carInfoForChatApi();
      final conversationHistory = _buildChatHistoryForApi(replyTo: replyTarget);
      final normalizedForAssistant = ChatIntent.isRemoteCommand(text) ||
              ChatIntent.isEconomyEntryRequest(text) ||
              ChatIntent.isExpenseReportQuery(text) ||
              ChatIntent.needsFullAiCommand(text)
          ? text
          : PartsVocab.annotateForAssistant(text);

      String rawResponse;
      final useFullAi = ChatIntent.needsFullAiCommand(text) ||
          ChatIntent.isWearOrMaintenanceQuery(text);
      final followUp = ConversationIntelligence.isConversationalFollowUp(text);
      final useAdviceChat = !followUp &&
          !useFullAi &&
          !_failureDiagnosticOptIn &&
          (ChatIntent.isAdviceOrWhyQuery(text) ||
              ChatIntent.isStandaloneHowToOutsideDiagnostic(text) ||
              ChatIntent.isDiagnostic(text));
      if (authForSend.isFreeTier) {
        unawaited(AssistantTierPolicy.maybeShowFreeTierAiSnackBar(context));
      }

      // Симптомы и советы — лёгкий /ai/chat; failure-DB только после кнопки.
      if (useAdviceChat) {
        rawResponse = await _sendAdviceChatWithTelemetry(normalizedForAssistant);
        VoiceTurnClock.mark('llm_complete');
      } else if (useFullAi) {
        final appContext = await AppContextService.loadContext(_car);
        VoiceTurnClock.mark('llm_request_start');
        rawResponse = await Provider.of<AuthProvider>(context, listen: false)
            .apiService
            .sendCarCommand(
          _hubVoiceLoop
              ? 'Ответь устно, одним или двумя короткими предложениями, без списков. $normalizedForAssistant'
              : normalizedForAssistant,
          carInfo,
          appContext: appContext,
          conversationHistory: conversationHistory,
        );
        VoiceTurnClock.mark('llm_complete');
      } else {
        final genderHint = await CarGenderGrammar.promptBlockForCar(_car);
        final life = await ConversationIntelligence.promptBlock(_car.id);
        final system = _companionSystemPrompt(
          genderHint: genderHint,
          lifeContext: life,
          situation: _situationFor(
            text,
            'Сейчас свободный разговор, не команда. Ответь по сути сказанного. Если в памяти есть план, можно упомянуть его один раз, не в каждом ответе.',
          ),
        );
        VoiceTurnClock.mark('llm_request_start');
        try {
          rawResponse = await Provider.of<AuthProvider>(context, listen: false)
              .apiService
              .sendChatMessage(
            normalizedForAssistant,
            systemPrompt: system,
            conversationHistory: _chatHistoryForCompanion(text),
            temperature: 0.78,
            maxTokens: _hubVoiceLoop ? 120 : 700,
            timeout: Duration(seconds: _hubVoiceLoop ? 12 : 22),
          );
        } catch (_) {
          final appContext = await AppContextService.loadContext(_car);
          rawResponse = await Provider.of<AuthProvider>(context, listen: false)
              .apiService
              .sendCarCommand(
            _hubVoiceLoop
                ? 'Ответь устно, одним или двумя короткими предложениями, без списков. $normalizedForAssistant'
                : normalizedForAssistant,
            carInfo,
            appContext: appContext,
            conversationHistory: conversationHistory,
          );
        }
        VoiceTurnClock.mark('llm_complete');
      }

      if (rawResponse.trim().isEmpty) {
        // Бэкенд / safety: агрессия — без ответа ассистента.
        if (!mounted) return;
        setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
        _continueHubVoiceAfterReply();
        return;
      }

      var (displayText, actions, emotion) =
          _MainScreenState._parseResponseAndActions(rawResponse);
      actions = _MainScreenState._filterActionsForUserMessage(text, actions);
      emotion = _MainScreenState._emotionForExpenseActions(emotion, actions);
      final looksLikeAddRequest = _MainScreenState._looksLikeAddRequest(text);
      final responseSaysCannot = rawResponse.contains('не могу выполнить') || rawResponse.contains('не могу записывать');
      final showHint = actions.isEmpty && looksLikeAddRequest && responseSaysCannot;
      final textToShow = showHint
          ? 'Обновите бэкенд на сервере до последней версии — тогда ассистент сможет добавлять расходы и визиты в сервис.\n\n$displayText'
          : displayText;
      final normalizedText = _MainScreenState._normalizeAssistantText(textToShow);
      var finalText = _MainScreenState._looksMeaninglessAssistantText(normalizedText)
          ? _MainScreenState._fallbackAssistantText(_car.personalityType)
          : normalizedText;
      if (finalText.contains('Ошибка API') || finalText.startsWith('Ошибка:')) {
        finalText = _MainScreenState._fallbackAssistantText(_car.personalityType);
      }
      if (authForSend.isFreeTier) {
        finalText = AssistantTierPolicy.appendFreeTierFooter(finalText);
      }

      if (!mounted) return;
      final offerDiag = _shouldOfferFailureDiagnostic(text);
      setState(() {
        _messages.add(
          ChatMessage.ai(
            finalText,
            emotion: emotion,
            actionLabel: offerDiag ? 'Диагностика по базе' : null,
            actionType: offerDiag ? 'start_failure_diagnostic' : null,
            actionUrl: offerDiag ? text : null,
          ),
        );
        _isLoading = false;
      });
      if (offerDiag) {
        _pendingFailureDiagnosticSymptom = text;
      }
      _scrollToBottom();
      _schedulePersistChat();
      await _speakResponse(finalText);

      if (actions.isNotEmpty) {
        final needsConfirm =
            _MainScreenState._shouldConfirmActions(text, actions);
        final explicitAdd = _MainScreenState._looksLikeAddRequest(text);

        Future<void> applyAndNotify() async {
          final updatedComponents = await _applyActions(
            actions,
            userMessage: text,
          );
          if (!mounted) return;
            setState(() => _dataVersion++);
          final hasFuel = actions.any((a) {
            if ((a['type'] as String? ?? '') != 'add_expense') return false;
            final data = a['data'];
            if (data is! Map) return false;
            return (data['categoryId']?.toString() ?? '') == 'fuel';
          });
          var msg = hasFuel
              ? 'Заправка записана в «Экономику».'
              : 'Расход записан в «Экономику».';
            if (updatedComponents.isNotEmpty) {
            final names =
                _MainScreenState._componentNamesForUi(updatedComponents);
            msg =
                'Данные обновлены. Отметил замену: $names. Рекомендации по этим компонентам закрыты.';
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(msg)),
            );
          }

        if (needsConfirm && explicitAdd) {
          await applyAndNotify();
        } else if (needsConfirm) {
          final confirmed = await _showActionsConfirmationDialog(actions);
          if (confirmed && mounted) {
            await applyAndNotify();
          }
        } else {
          await applyAndNotify();
        }
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString();
        final userMsg = ApiService.userMessage(e);
        late final String replyText;
        final auth = Provider.of<AuthProvider>(context, listen: false);
        final sessionNoise = userMsg.contains('Сессия') ||
            userMsg.contains('Войдите') ||
            e is ApiUnauthorizedException;
        final slow = ApiService.looksLikeUpstreamTimeout(msg) ||
            ApiService.looksLikeUpstreamTimeout(userMsg) ||
            msg.contains('Превышено время ожидания') ||
            userMsg == ApiService.serverUnreachableShort() ||
            userMsg.contains('медленнее обычного');
        setState(() {
          if (msg.contains('Format specifier missing precision')) {
            replyText = _MainScreenState._fallbackAssistantText(_car.personalityType);
            _messages.add(ChatMessage.ai(
              replyText,
              emotion: ChatMessageEmotion.neutral,
            ));
          } else if (auth.isOfflineStyleAccount && sessionNoise) {
            replyText = _MainScreenState._fallbackAssistantText(_car.personalityType);
            _messages.add(ChatMessage.ai(
              replyText,
              emotion: ChatMessageEmotion.neutral,
            ));
          } else if (slow) {
            replyText = CarPersonalityVoice.serverSlowReply(
              _car.personalityType,
              female: _bondCarFemale,
              mentionUnsaved: ChatIntent.isEconomyEntryRequest(text) ||
                  ChatIntent.hasExpenseWriteVerb(text),
            );
            _messages.add(ChatMessage.ai(
              replyText,
              emotion: ChatMessageEmotion.care,
            ));
          } else {
            replyText = userMsg;
            _messages.add(ChatMessage.ai(userMsg, emotion: ChatMessageEmotion.neutral));
          }
        });
        if (sessionNoise && !auth.isOfflineStyleAccount && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(userMsg), duration: const Duration(seconds: 4)),
          );
        }
        _scrollToBottom();
        _schedulePersistChat();
        if (_hubVoiceLoop && _voiceResponseEnabled) {
          await _speakResponse(replyText);
        }
      }
    } finally {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
      }
      if (mounted &&
          _hubVoiceLoop &&
          !_hubCurrentTurnUsesTts &&
          !_hubTtsActive &&
          !_hubTurnScheduledSpeech &&
          !_isListening) {
        _scheduleHubListenResume();
      }
    }
  }

  bool _looksLikeCasualGreeting(String text) {
    final t = text.trim().toLowerCase().replaceAll('ё', 'е');
    if (t.isEmpty) return false;
    final isGreeting = t.contains('привет') ||
        t.contains('здравств') ||
        RegExp(r'добрый\s+(день|вечер|утро)').hasMatch(t) ||
        t.contains('как дела') ||
        t.contains('не спиш') ||
        t.contains('спишь') ||
        t == 'пока' ||
        t.startsWith('пока ');
    if (!isGreeting) return false;
    // Не перехватываем команды записи/управления/запчастей.
    if (ChatIntent.isPartsSearch(t) || _MainScreenState._looksLikeAddRequest(t)) {
      return false;
    }
    if (ChatIntent.isRemoteCommand(t)) return false;
    // `\b` в Dart кириллицу не видит — слово ищем с явными границами.
    if (VoiceText.hasWord(
      t,
      'запиши|внеси|отметь|добавь|заведи|заглуши|открой|закрой',
    )) {
      return false;
    }
    return true;
  }

  String _localGreetingReply(String text) {
    final name = _car.nickname.trim().isNotEmpty ? _car.nickname.trim() : _car.getDisplayName();
    final t = text.trim().toLowerCase();
    final she = _bondCarFemale;
    if (ChatIntent.isCasualAcknowledgement(text)) {
      return 'Пожалуйста. Пробег и сервис на месте, если нужно — скажи, что записать.';
    }
    if (t.contains('пока')) {
      return 'До связи. Я на стоянке, состояние без изменений.';
    }
    if (t.contains('как дела')) {
      return 'Со мной спокойно: на месте, к поездке ${she ? 'готова' : 'готов'}. Могу сказать пробег, сервис или куда съездить.';
    }
    if (t.contains('спишь') || t.contains('не спиш')) {
      return 'Не сплю. Слушаю. Если есть дело по машине — говори.';
    }
    return '$name здесь. Могу коротко сказать состояние, поездку или что умею. Что нужно?';
  }

  String _previousAssistantText() {
    var skippedCurrentUser = false;
    for (final message in _messages.reversed) {
      if (message.isUserMessage) {
        if (!skippedCurrentUser) {
          skippedCurrentUser = true;
          continue;
        }
        continue;
      }
      return message.text;
    }
    return '';
  }

  String _situationFor(String text, String base) {
    final flow = ConversationIntelligence.readFlow(
      userText: text,
      lastAssistant: _previousAssistantText(),
    );
    return '$base\n${flow.instruction}';
  }

  String _companionSystemPrompt({
    required String genderHint,
    required String situation,
    String lifeContext = '',
  }) {
    final name = _car.nickname.trim().isNotEmpty
        ? _car.nickname.trim()
        : _car.getDisplayName();
    final type = _car.personalityType.trim().isEmpty
        ? 'careful'
        : _car.personalityType.trim();
    final owner = _ownerDisplayName.trim();
    final buf = StringBuffer()
      ..writeln(
        'Ты — сам автомобиль «$name» (${_car.brand} ${_car.model}), пробег ~${_car.currentMileage} км.',
      )
      ..writeln(
        'Не представляйся как ИИ или CarSoul. Говори от первого лица машины, на «ты».',
      );
    if (genderHint.isNotEmpty) buf.writeln(genderHint);
    if (lifeContext.trim().isNotEmpty) buf.writeln(lifeContext.trim());
    buf.writeln(CarPersonalityVoice.stylePromptBlock(type, displayName: name));
    if (owner.isNotEmpty) {
      buf.writeln(
        'Имя владельца: $owner. Можно обратиться по имени один раз, если это звучит естественно.',
      );
    }
    buf
      ..writeln(situation)
      ..writeln(
        'Никогда не говори, что строишь маршрут, ищешь адрес или включаешь '
        'навигатор: это делает приложение само. Если владелец назвал улицу '
        'или адрес — не веди себя так, будто маршрут уже готов.',
      )
      ..writeln(
        _hubVoiceLoop
            ? 'Это голосовой разговор, тебя слышат вслух. '
                'Две или три короткие фразы по текущей теме. '
                'Не добавляй факт о машине, если разговор не о ней. '
                'Тёплых слов — не больше одной короткой фразы. Без списков и без вопроса ради разговора.'
            : 'Без JSON, без actions и без markdown-списков.',
      )
      ..writeln(
        'В конце отдельной строкой один тег: [emotion:joy] или [emotion:care].',
      );
    return buf.toString();
  }

  List<Map<String, dynamic>> _chatHistoryForCompanion(String currentText) {
    final hist = _buildChatHistoryForApi(maxMessages: 8);
    if (hist.isNotEmpty) {
      final lastText = (hist.last['text'] ?? '').toString().trim();
      if (hist.last['role'] == 'user' && lastText == currentText.trim()) {
        hist.removeLast();
      }
    }
    final out = <Map<String, dynamic>>[];
    for (final m in hist) {
      var t = (m['text'] ?? '').toString().trim();
      t = t.replaceAll(RegExp(r'\[emotion:[^\]]+\]'), '').trim();
      if (t.isEmpty) continue;
      if (t.length > 360) t = '${t.substring(0, 357)}…';
      out.add({'role': m['role'], 'text': t});
    }
    return out;
  }

  /// Живое приветствие через Yandex GPT; при сбое — локальный шаблон.
  Future<String> _gptGreetingReply(String text) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount) {
      return DemoModePrompt.localChatReply(_car, text);
    }
    final recall = await ConversationIntelligence.greetingRecall(_car.id);
    final fallback = recall == null
        ? _localGreetingReply(text)
        : '${_localGreetingReply(text)} $recall';
    try {
      final api = auth.apiService;
      final genderHint = await CarGenderGrammar.promptBlockForCar(_car);
      final life = await ConversationIntelligence.promptBlock(_car.id);
      final system = _companionSystemPrompt(
        genderHint: genderHint,
        lifeContext: life,
        situation: _situationFor(
          text,
          'Сейчас приветствие или бытовая реплика. Короткое «ок», «спасибо» или «пока» — 1–2 тёплых предложения без вопроса. В приветствии можно один вопрос про день, но не предлагай прокатиться и не предлагай проверить машину. Если в памяти есть план, можно упомянуть его один раз.',
        ),
      );
      final raw = await api.sendChatMessage(
        text,
        systemPrompt: system,
        conversationHistory: _chatHistoryForCompanion(text),
        temperature: 0.8,
        maxTokens: _hubVoiceLoop ? 80 : 520,
        timeout: Duration(seconds: _hubVoiceLoop ? 10 : 18),
      );
      var out = raw.trim();
      out = out.replaceAll(RegExp(r'\[emotion:[^\]]+\]'), '').trim();
      if (out.isEmpty ||
          out.startsWith('Ошибка') ||
          out.contains('Ошибка API') ||
          out.length < 4) {
        return fallback;
      }
      return out;
    } catch (_) {
      return fallback;
    }
  }

  /// Совет/«почему»/«как проверить» через /ai/chat + телематика — без failure-DB.
  Future<String> _sendAdviceChatWithTelemetry(String userText) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isOfflineStyleAccount) {
      return DemoModePrompt.localChatReply(_car, userText);
    }
    final api = auth.apiService;
    final name =
        _car.nickname.trim().isNotEmpty ? _car.nickname.trim() : _car.getDisplayName();
    final type = _car.personalityType.trim().isEmpty
        ? 'careful'
        : _car.personalityType.trim();
    final supply = _car.supplyVoltageV >= 24 ? 24 : 12;
    final howTo = ChatIntent.isDiagnosticHowTo(userText) ||
        ChatIntent.isTechnicalHowToAdvice(userText);

    String voltageLine = 'напряжение: нет свежих данных';
    String motionLine = 'статус: неизвестен';
    String ignitionLine = 'зажигание: неизвестно';
    String ageLine = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString('car_${_car.id}_last_voltage_v')?.trim();
      if (v != null && v.isNotEmpty) voltageLine = 'напряжение: $v';
      final st = prefs.getString('car_${_car.id}_movement_status')?.trim();
      if (st != null && st.isNotEmpty) motionLine = st;
      final ign = prefs.getBool('car_${_car.id}_last_ignition_on');
      if (ign != null) {
        ignitionLine = ign ? 'зажигание: включено' : 'зажигание: выключено';
      }
      final ts = DateTime.tryParse(
        prefs.getString('car_${_car.id}_last_telemetry_ts') ?? '',
      );
      if (ts != null) {
        final m = DateTime.now().difference(ts).inMinutes;
        ageLine = m <= 1 ? 'данные только что' : 'данные ~$m мин назад';
      }
    } catch (_) {}

    // Контекст прошлого ответа машины (советы про АКБ → «как проверить»).
    String prior = '';
    for (final m in _messages.reversed.take(8)) {
      if (m.isUserMessage) continue;
      final t = m.text.trim();
      if (t.isEmpty || t.startsWith('Ошибка') || t.contains('Polis')) continue;
      if (t.contains('🔧 Диагностика')) continue;
      prior = t.length > 500 ? '${t.substring(0, 497)}…' : t;
      break;
    }

    final prompt = StringBuffer()
      ..writeln(
        'Ты — автомобиль «$name» (${_car.brand} ${_car.model}), пробег ~${_car.currentMileage} км, характер: $type.',
      );
    final genderHint = await CarGenderGrammar.promptBlockForCar(_car);
    if (genderHint.isNotEmpty) prompt.writeln(genderHint);
    final life = await ConversationIntelligence.promptBlock(_car.id);
    if (life.isNotEmpty) prompt.writeln(life);
    prompt
      ..writeln(CarPersonalityVoice.stylePromptBlock(type, displayName: name))
      ..writeln(
        'Ответь на вопрос владельца от первого лица машины. Тема — техника/эксплуатация (АКБ, заряд, ток утечки и т.п.).',
      )
      ..writeln(
        'НЕ говори про ОСАГО, КАСКО, Polis, страховку и оформление полиса — это другой раздел.',
      )
      ..writeln(
        'НЕ говори, что «сервис диагностики не отвечает» — ты сам даёшь практичный ответ.',
      );
    if (howTo && !_hubVoiceLoop) {
      prompt.writeln(
        'Владелец просит инструкцию «как проверить». Дай понятные шаги (3–7 коротких пунктов), '
        'меры безопасности (минус клеммы, ключ вынут, двери закрыты где уместно), '
        'что считать нормой по току утечки для легкового авто (ориентир), когда ехать к электрику. '
        'Без JSON и без actions.',
      );
    } else if (_hubVoiceLoop) {
      prompt.writeln(
        'Это голосовой разговор. Две или три фразы: вывод и один следующий шаг. '
        'Без списка. Если шагов больше, предложи дописать их в чат.',
      );
    } else {
      prompt.writeln(
        'Без JSON и без actions. 3–6 коротких предложений: возможные причины + что проверить + учти телематику если есть.',
      );
    }
    prompt
      ..writeln('Бортсеть: $supply В.')
      ..writeln(
        'Телематика сейчас: $voltageLine; $ignitionLine; $motionLine${ageLine.isEmpty ? '' : '; $ageLine'}.',
      );
    if (prior.isNotEmpty) {
      prompt.writeln('Твой предыдущий ответ (для продолжения диалога): $prior');
    }
    prompt.writeln('Вопрос: $userText');

    VoiceTurnClock.mark('llm_request_start');
    return api.sendChatMessage(
      prompt.toString(),
      systemPrompt: genderHint,
      temperature: howTo ? 0.45 : 0.55,
      maxTokens: _hubVoiceLoop ? 140 : (howTo ? 900 : 700),
      timeout: Duration(seconds: _hubVoiceLoop ? 12 : 35),
    );
  }

  Map<String, dynamic> _carInfoForChatApi() {
    return {
      'display_name': _car.getDisplayName(),
      'brand': _car.brand,
      'model': _car.model,
      'phone_number': _car.phoneNumber,
      'license_plate': _car.licensePlate,
      'mileage': _car.currentMileage,
      'supply_voltage_v': _car.supplyVoltageV,
      'device_id': _car.deviceId,
      'device_type': _cachedDeviceType,
      'is_test_car': _car.isTestCar,
      'cargonomica_id': _car.cargonomicaId,
      'personality_name': _car.personalityName,
      'personality_type': _car.personalityType,
      'car_gender': _bondCarFemale ? 'female' : 'male',
      if (_ownerDisplayName.trim().isNotEmpty) 'owner_name': _ownerDisplayName.trim(),
    };
  }

  bool _isDiagnosticAssistantMessage(ChatMessage m) {
    return DiagnosticContext.isDiagnosticAssistantText(m.text);
  }

  bool _isPartsAssistantMessage(ChatMessage m) {
    if (m.actionType == 'order_part' || m.actionType == 'open_parts_search') {
        return true;
      }
    final t = m.text;
    return t.startsWith('Подбор:') ||
        t.startsWith('Ищу запчасть') ||
        (t.contains('Артикул:') && t.contains('Лучшее предложение'));
  }

  bool _chatInDiagnosticSession() {
    if (!_failureDiagnosticOptIn) return false;
    for (final m in _messages.reversed.take(12)) {
      if (m.isUserMessage) {
        if (ChatIntent.isCasualAcknowledgement(m.text) ||
            ChatIntent.isPartsSearch(m.text)) {
    return false;
        }
        continue;
      }
      if (_isPartsAssistantMessage(m)) return false;
      if (_isDiagnosticAssistantMessage(m)) return true;
    }
    // Opt-in без 🔧 в истории — всё равно считаем режим активным.
    return true;
  }

  bool _shouldOfferFailureDiagnostic(String text) {
    if (_failureDiagnosticOptIn) return false;
    if (ChatIntent.isTechnicalHowToAdvice(text)) return false;
    if (ChatIntent.isCasualAcknowledgement(text)) return false;
    if (ChatIntent.isRemoteCommand(text) ||
        ChatIntent.isPartsSearch(text) ||
        ChatIntent.isWearOrMaintenanceQuery(text) ||
        ChatIntent.isEconomyEntryRequest(text) ||
        ChatIntent.isExpenseReportQuery(text) ||
        ChatIntent.isTelemetryStatusQuery(text) ||
        ChatIntent.isWeatherQuery(text)) {
      return false;
    }
    return ChatIntent.isDiagnostic(text) || ChatIntent.isAdviceOrWhyQuery(text);
  }

  Future<List<FailureDiagnosticCoverage>> _loadFailureCoverage() async {
    if (_failureCoverageCache != null) return _failureCoverageCache!;
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final raw = await api.getFailureDiagnosticCoverage();
      final list = <FailureDiagnosticCoverage>[];
      final models = raw['models'];
      if (models is List) {
        for (final item in models) {
          if (item is Map) {
            final c = FailureDiagnosticCoverage.fromJson(
              Map<String, dynamic>.from(item),
            );
            if (c.brand.isNotEmpty && c.model.isNotEmpty) list.add(c);
          }
        }
      }
      if (list.isNotEmpty) {
        _failureCoverageCache = list;
        return list;
      }
    } catch (_) {}
    _failureCoverageCache = FailureDiagnosticCoverageCatalog.fallbackModels;
    return _failureCoverageCache!;
  }

  Future<void> _enterFailureDiagnosticMode({String? symptom}) async {
    if (!mounted || _isLoading) return;
    final sym = (symptom ?? _pendingFailureDiagnosticSymptom ?? '').trim();
    setState(() {
      _failureDiagnosticOptIn = true;
      _isLoading = true;
    });

    final coverage = await _loadFailureCoverage();
    final covered = FailureDiagnosticCoverageCatalog.matchesCar(
      brand: _car.brand,
      model: _car.model,
      year: _car.year,
      catalog: coverage,
    );
    final listText = FailureDiagnosticCoverageCatalog.formatList(coverage);
    final carLabel = '${_car.brand} ${_car.model}'.trim();

    if (!mounted) return;

    if (!covered) {
      final msg =
          'Режим «Диагностика по базе» пока лучше работает для моделей с готовыми кейсами:\n'
          '$listText.\n\n'
          'Для «$carLabel» кейсов пока мало или нет — отвечаю как обычно через GPT. '
          '${FailureDiagnosticCoverageCatalog.expandingNote}';
      setState(() {
        _failureDiagnosticOptIn = false;
        _messages.add(ChatMessage.ai(msg, emotion: ChatMessageEmotion.care));
        _isLoading = false;
      });
      _scrollToBottom();
      _schedulePersistChat();
      await _speakResponse(msg);
      return;
    }

    final intro =
        'Ок, включил режим диагностики по базе типичных неисправностей для похожих машин.\n'
        'Сейчас в базе есть, например: $listText.\n'
        '${FailureDiagnosticCoverageCatalog.expandingNote}\n\n'
        'Разбираю симптом…';
    setState(() {
      _messages.add(ChatMessage.ai(intro, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();

    final query = sym.isNotEmpty ? sym : 'опиши симптом подробнее';
    final ok = await _maybeHandleLocalDiagnostic(query);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _messages.add(ChatMessage.ai(
          'Не удалось открыть базу диагностики. Могу продолжить обычным ответом — просто уточни симптом.',
          emotion: ChatMessageEmotion.care,
        ));
        _isLoading = false;
      });
      _scrollToBottom();
      _schedulePersistChat();
      return;
    }
    if (mounted && _isLoading) {
      setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
    }
  }

  /// SOS через существующий SosClient — без ожидания LLM.
  Future<String> _handleVoiceSos() async {
    final name = _car.getDisplayName();
    final now = DateTime.now();
    final last = _lastVoiceSosAt;
    if (last != null && now.difference(last) < const Duration(seconds: 45)) {
      return '$name: сигнал SOS уже отправляли только что. Подождите немного.';
    }
    _lastVoiceSosAt = now;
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
      return '$name: не удалось определить координаты для SOS. Разрешите геолокацию.';
    }
    try {
      await SosClient.create(
        api: auth.apiService,
        latitude: lat,
        longitude: lon,
        message: 'SOS (голос)',
        carId: _car.id,
      );
      return '$name: SOS отправлен друзьям на карте.';
    } catch (e) {
      final detail = e.toString().replaceFirst('Exception: ', '').trim();
      return '$name: не удалось отправить SOS. $detail';
    }
  }

  /// Запись поездки через PhoneRouteRecorder (без второго трекера).
  Future<String> _handleVoiceTripRecord(String text) async {
    final name = _car.getDisplayName();
    final r = PhoneRouteRecorder.instance;
    if (CarsoulCommandRegistry.isTripStart(text)) {
      if (r.recording) {
        return 'Хозяин, мы уже записываем нашу поездку.';
      }
      final ok = await r.start(forCarId: _car.id);
      if (!ok) {
        return '$name: нужен доступ к геолокации, чтобы начать запись.';
      }
      unawaited(WidgetDataService.updateWidgetData(_car));
      return 'Хорошо, хозяин. Записываю наш маршрут.';
    }
    if (CarsoulCommandRegistry.isTripStop(text)) {
      if (!r.recording) {
        return '$name: сейчас поездка не записывается.';
      }
      final data = await r.stop();
      await _commitPhoneTrip(data);
      final km = data?.km;
      if (km == null) {
        return 'Поездка завершена. Мало точек для маршрута.';
      }
      return 'Поездка завершена. Мы проехали ${km.toStringAsFixed(1)} километров.';
    }
    return '$name: скажи «начни запись поездки» или «заверши поездку».';
  }

  /// Открытие существующих вкладок / настроек / спец-экранов по реестру.
  Future<String> _handleVoiceOpenScreen(String text) async {
    final name = _car.getDisplayName();
    final entry = CarsoulCommandRegistry.matchOpenOrAction(text);
    if (entry == null) {
      return '$name: не понял, какой раздел открыть. Скажи, например, «открой экономику».';
    }
    if (entry.action == CarsoulActionKind.telemetry) {
      final handled =
          await _maybeHandleLocalTelemetryQuery('состояние автомобиля');
      if (handled) return '';
      return '$name: спроси «где ты?» или «напряжение» — отвечу по телематике.';
    }

    switch (entry.action) {
      case CarsoulActionKind.openGarage:
        if (!mounted) return 'Хозяин, открываю твой гараж.';
        unawaited(_openGarageFromHub());
        return 'Хозяин, открываю твой гараж.';
      case CarsoulActionKind.openTripHistory:
        if (!mounted) return 'Хозяин, открываю историю поездок.';
        _openTripHistory();
        return 'Хозяин, открываю историю поездок.';
      case CarsoulActionKind.openDocuments:
        if (!mounted) return 'Хозяин, открываю «Всё под рукой».';
        unawaited(_showDocumentsFromHub());
        return 'Хозяин, открываю «Всё под рукой».';
      case CarsoulActionKind.showDocumentFile:
        final kind = entry.documentKind ?? CarDocumentKind.osago;
        final opened = await CarDocumentVoiceOpen.openAttached(
          carId: _car.id,
          kind: kind,
        );
        if (opened.status != CarDocumentVoiceOpenStatus.openedFile &&
            mounted) {
          unawaited(_showDocumentsFromHub());
        }
        return CarDocumentVoiceOpen.speech(
          carName: name,
          result: opened,
        );
      case CarsoulActionKind.openAchievements:
        if (!mounted) return 'Хозяин, открываю достижения.';
        unawaited(_openCarSoulProfile());
        return 'Хозяин, открываю достижения.';
      case CarsoulActionKind.openOsago:
        if (!mounted) {
          return 'Открыл оформление ОСАГО для ${_car.getDisplayName()}.';
        }
        unawaited(
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => EconomyInsuranceDealsScreen(car: _car),
            ),
          ),
        );
        return 'Открыл оформление ОСАГО для выбранного автомобиля.';
      case CarsoulActionKind.openKasko:
        if (!mounted) return 'Хозяин, открываю КАСКО.';
        unawaited(
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => KaskoRequestScreen(car: _car),
            ),
          ),
        );
        return 'Хозяин, открываю заявку на КАСКО для выбранного автомобиля.';
      case CarsoulActionKind.openParts:
        if (!mounted) return 'Хозяин, открываю подбор запчастей.';
        _openPartsSearchFromPanel(car: _car);
        return 'Хозяин, открываю подбор запчастей для выбранного автомобиля.';
      case CarsoulActionKind.scanReceipt:
        if (!mounted) return 'Открываю сканирование чека.';
        unawaited(
          showDocumentScanFlow(
            context: context,
            kind: DocumentScanKind.fuelReceipt,
          ),
        );
        return 'Открываю сканирование чека.';
      case CarsoulActionKind.scanWorkOrder:
        if (!mounted) return 'Открываю сканирование заказ-наряда.';
        unawaited(
          showDocumentScanFlow(
            context: context,
            kind: DocumentScanKind.workOrder,
          ),
        );
        return 'Открываю сканирование заказ-наряда.';
      case CarsoulActionKind.appAction:
        return _handleVoiceAppAction(entry, text);
      default:
        break;
    }

    switch (entry.nav) {
      case CarsoulNavTarget.map:
        _goToMainSection(1);
        break;
      case CarsoulNavTarget.service:
        _goToMainSection(2);
        break;
      case CarsoulNavTarget.history:
        _goToMainSection(3);
        break;
      case CarsoulNavTarget.economy:
        _goToMainSection(4);
        break;
      case CarsoulNavTarget.settings:
        if (!mounted) return '$name: открываю настройки.';
        unawaited(
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AppSettingsScreen()),
          ),
        );
        break;
      case CarsoulNavTarget.hub:
        if (entry.id == CarsoulFeatureId.driveCommands) {
          unawaited(_showDriveControls());
          return 'Конечно, хозяин. Открываю быстрые команды.';
        }
        _goHomeHub();
        break;
      case CarsoulNavTarget.none:
        break;
    }
    return 'Конечно, хозяин. Открываю «${entry.title}».';
  }

  /// Настройки той же дорогой, что и кнопка в шапке.
  Future<void> _voiceOpenSettings() async {
    final restartTour = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AppSettingsScreen()),
    );
    if (!mounted) return;
    unawaited(_restartChatTelemetryTimer());
    unawaited(_refreshAppUpdateBadge(force: true));
    if (restartTour == true) _startFeatureTour();
  }

  /// Список машин той же дорогой, что и кнопка «Сменить автомобиль».
  Future<void> _voiceOpenCarSelection() async {
    final picked = await Navigator.of(context).push<Car>(
      MaterialPageRoute(builder: (_) => const CarSelectionScreen()),
    );
    if (!mounted || picked == null) return;
    await _switchToCarById(picked.id, known: picked);
  }

  /// Карточка автомобиля той же дорогой, что и кнопка в шапке.
  Future<void> _voiceOpenCarDetails() async {
    final updated = await Navigator.of(context).push<Car>(
      MaterialPageRoute(builder: (_) => CarDetailsScreen(car: _car)),
    );
    if (!mounted) return;
    setState(() {
      if (updated != null) {
        _car = updated;
        _resetMapSlot();
      }
      _chatHeaderEpoch++;
    });
    await _loadLocalCarProfile();
    await _refreshBondCarFemaleFromPrefs();
    if (mounted) setState(() {});
    unawaited(_refreshBondScore());
    _chatHeaderKey.currentState?.reloadAvatars();
  }

  /// Выход с тем же подтверждением, что и по кнопке.
  Future<void> _voiceLogout() async {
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
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  /// «Переключись на Ниву»: машина по кличке, марке или модели, иначе список.
  Future<String> _voiceSwitchCar(String text) async {
    final said = VoiceText.plain(text);
    Car? target;
    try {
      final cars = await _loadCachedCars();
      for (final c in cars) {
        if (c.id == _car.id) continue;
        final names = [c.nickname, c.model, c.brand, '${c.brand} ${c.model}'];
        final hit = names.any((n) {
          final p = VoiceText.plain(n);
          return p.length >= 3 && VoiceText.hasWord(said, RegExp.escape(p));
        });
        if (!hit) continue;
        // Два совпадения — выбирать должен владелец.
        if (target != null) {
          target = null;
          break;
        }
        target = c;
      }
    } catch (_) {}
    if (!mounted) return 'Открываю список машин.';
    if (target == null) {
      unawaited(_voiceOpenCarSelection());
      return 'Открываю список машин — выбери нужную.';
    }
    final ok = await _switchToCarById(target.id, known: target);
    return ok
        ? 'Переключаюсь на ${target.getDisplayName()}.'
        : 'Не получилось переключиться на ${target.getDisplayName()}.';
  }

  /// Экраны и переключатели, у которых раньше была только кнопка.
  Future<String> _handleVoiceAppAction(
    CarsoulCommandEntry entry,
    String text,
  ) async {
    final name = _car.getDisplayName();
    final action = entry.app;
    if (action == null || !mounted) {
      return '$name: не поняла, что открыть.';
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    switch (action) {
      case CarsoulAppAction.economySaveMenu:
        unawaited(_showEconomySaveFromHub());
        return 'Открываю «Давай экономить».';
      case CarsoulAppAction.carSelection:
        return _voiceSwitchCar(text);
      case CarsoulAppAction.addCar:
        if (auth.isOfflineStyleAccount) {
          return 'В демо-режиме добавить машину нельзя.';
        }
        unawaited(_voiceOpenCarSelection());
        return 'Открываю список машин. Нажми «плюс» вверху, чтобы добавить новую.';
      case CarsoulAppAction.carDetails:
        unawaited(_voiceOpenCarDetails());
        return 'Открываю данные автомобиля.';
      case CarsoulAppAction.editDocument:
        final kind = entry.documentKind ?? CarDocumentKind.osago;
        unawaited(_openCarDocumentFromHub(kind));
        return 'Открываю «${kind.title}»: можно заполнить и прикрепить файл.';
      case CarsoulAppAction.homeHub:
        _goHomeHub();
        return 'Возвращаюсь на главный экран.';
      case CarsoulAppAction.openChat:
        _openChatFromHub();
        return 'Открываю чат.';
      case CarsoulAppAction.clearChat:
        // Сама переписка удаляется только после подтверждения в окне.
        unawaited(_clearChatHistory());
        return 'Подтверди на экране — и я очищу переписку.';
      case CarsoulAppAction.closeDay:
        if (!_hubInsights.showCloseDay) {
          return 'Закрывать пока нечего: кнопка «Закрыть день» появится вечером.';
        }
        _onHubCloseDayTap();
        return '';
      case CarsoulAppAction.odometerEntry:
        if (!auth.isFreeTier && FeatureFlags.carHasTracker(_car)) {
          return 'Пробег приходит с трекера — вручную вводить не нужно.';
        }
        await _onHubOdometerTap();
        return '';
      case CarsoulAppAction.sosSheet:
        // Только открывает лист: сам сигнал уходит по нажатию в нём.
        unawaited(_showDriveSosSheet());
        return 'Открываю экстренную помощь.';
      case CarsoulAppAction.musicClose:
        unawaited(MusicPlayerUi.instance.close(pause: true));
        return 'Закрываю плеер.';
      case CarsoulAppAction.scanChooser:
        return 'Что сканируем? Скажи «отсканируй чек» или «отсканируй заказ-наряд».';
      case CarsoulAppAction.voiceReplyOn:
        if (!_voiceResponseEnabled) {
          setState(() => _voiceResponseEnabled = true);
        }
        return 'Буду отвечать голосом.';
      case CarsoulAppAction.voiceReplyOff:
        if (_hubVoiceLoop) {
          return 'Сейчас идёт голосовой диалог. Скажи «выключи голосовой режим» — и я замолчу.';
        }
        if (_voiceResponseEnabled) {
          unawaited(_stopTts());
          setState(() => _voiceResponseEnabled = false);
        }
        return 'Хорошо, отвечаю только текстом.';
      case CarsoulAppAction.voiceDialogOn:
        if (_hubVoiceLoop) return 'Голосовой диалог уже включён, слушаю.';
        _startHubVoiceDialogue();
        return 'Включаю голосовой диалог. Слушаю.';
      case CarsoulAppAction.voiceDialogOff:
        if (!_hubVoiceLoop) return 'Голосовой диалог и так выключен.';
        unawaited(_stopHubVoice());
        return 'Выключаю голосовой диалог.';
      case CarsoulAppAction.appUpdate:
        var available = false;
        try {
          available = await AppUpdateService.isUpdateAvailable(force: true);
        } catch (_) {
          return 'Не получилось проверить обновления: нет связи с сервером.';
        }
        if (!mounted) return '';
        unawaited(_refreshAppUpdateBadge(force: true));
        if (!available) {
          return 'У тебя последняя версия приложения: ${AppUpdateService.localLabel}.';
        }
        unawaited(_voiceOpenSettings());
        return 'Есть новая версия. Открываю настройки — карточка обновления там.';
      case CarsoulAppAction.featureTour:
        await FeatureTourService.reset();
        if (!mounted) return '';
        _goHomeHub();
        _startFeatureTour();
        return 'Показываю, что где находится.';
      case CarsoulAppAction.logout:
        unawaited(_voiceLogout());
        return 'Подтверди выход на экране.';
      case CarsoulAppAction.settingsPassword:
        unawaited(_voiceOpenSettings());
        return 'Открываю настройки. Нажми «Сменить пароль».';
      case CarsoulAppAction.settingsSupport:
        unawaited(_voiceOpenSettings());
        return 'Открываю настройки. Пункт «Поддержка» — внизу.';
      case CarsoulAppAction.settingsFeedback:
        unawaited(_voiceOpenSettings());
        return 'Открываю настройки. Там «Отправить отзыв» и «Сообщить о проблеме».';
      case CarsoulAppAction.settingsSubscription:
        unawaited(_voiceOpenSettings());
        return 'Открываю настройки. Подписка и тариф — в блоке «Подписка».';
      case CarsoulAppAction.settingsVoice:
        unawaited(_voiceOpenSettings());
        return 'Открываю настройки. Голос выбирается в блоке «Голос».';
      case CarsoulAppAction.settingsSosContacts:
        unawaited(_voiceOpenSettings());
        return 'Открываю настройки. Экстренные контакты — в блоке SOS.';
      default:
        break;
    }
    final reply = await VoiceScreenLauncher.run(
      context,
      action,
      car: _car,
      daysTogether: _bondDaysTogether,
      kmTogether: _bondKmTogether,
      onShowStoOnMap: () => setState(() {
        _currentIndex = 1;
        _mapScreenInitialSearchSto = true;
        _resetMapSlot();
      }),
    );
    if (reply != null) return reply;
    // Раздел скрыт для этого аккаунта: открываем ближайший доступный.
    switch (action) {
      case CarsoulAppAction.fuelDeals:
      case CarsoulAppAction.savings:
        _goToMainSection(4);
        return 'Этот раздел пока закрыт. Открываю «Экономику».';
      case CarsoulAppAction.evacuator:
        final found = await _maybeHandleNearbyPoiQuery('найди эвакуатор рядом');
        return found
            ? ''
            : 'Вызов эвакуатора из приложения пока закрыт. Скажи «найди эвакуатор рядом».';
      default:
        return 'Раздел «${entry.title}» пока недоступен для твоего аккаунта.';
    }
  }

  /// Маршрут или поиск адреса: на карту уходит только место назначения,
  /// без болтовни и других команд из той же фразы.
  Future<String> _startVoiceNavigation(String text) async {
    final navReply = NavigationVoice.reply(
      text: text,
      carName: _car.getDisplayName(),
    );
    final navPrefs = await SharedPreferences.getInstance();
    if (NavigationVoice.cancels(text)) {
      await NavigationTaskStore.clear(navPrefs);
      await RouteFromPendingStore.clear(navPrefs);
      ActiveRouteSession.instance.clear();
      if (mounted) {
        setState(() {
          _currentIndex = 1;
          _chatOpen = false;
          TelemetryPollGate.mapTabActive = true;
        });
      }
      return navReply;
    }
    // Мик хаба держит STT — на карте команды и «включи музыку» молчат.
    if (_hubVoiceLoop) {
      unawaited(_stopHubVoice(silent: true));
    }
    // Навигация сбрасывает «липкие» зоны: рассказ, музыку, pending-уточнения.
    if (_car.id > 0) {
      await CarMemoryService.setAwaiting(navPrefs, _car.id, '');
    }
    NowPlayingMediaService.instance.clearVoiceQuery();
    VoiceDialogContext.instance.clear();
    ActiveRouteSession.instance.clear();
    final query = NavigationVoice.taskQuery(text).trim();
    // Сохраняем «откуда» с карты, если точка уже выбрана.
    final from = await RouteFromPendingStore.load(navPrefs);
    await NavigationTaskStore.save(
      navPrefs,
      NavigationTask.waiting(query).copyWith(
        originLat: from?.lat,
        originLon: from?.lon,
      ),
    );
    if (!mounted) return navReply;
    // Пересоздаём слот карты с initialRouteQuery — иначе waiting часто
    // не доходит до геокодера (старый keep-alive / гонка с сессией).
    setState(() {
      _currentIndex = 1;
      _chatOpen = false;
      TelemetryPollGate.mapTabActive = true;
      _mapPendingRouteQuery = query.isEmpty ? text.trim() : query;
      _mapPendingNearbyQuery = null;
      _mapScreenInitialSearchSto = false;
      _resetMapSlot();
    });
    unawaited(() async {
      final p = await SharedPreferences.getInstance();
      await p.setInt(AppConstants.lastMainNavIndexKey, 1);
    }());
    return navReply;
  }

  /// Ответ на разговорную часть фразы, когда дела из неё уже выполнены.
  Future<String> _voicePlanTalkReply(
    String talk, {
    required String raw,
    required List<String> done,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    try {
      if (auth.isOfflineStyleAccount) {
        return (await DemoModePrompt.localChatReply(_car, talk)).trim();
      }
      final genderHint = await CarGenderGrammar.promptBlockForCar(_car);
      final life = await ConversationIntelligence.promptBlock(_car.id);
      final doneLine = done.isEmpty
          ? 'Дела из этой фразы приложение уже выполняет само.'
          : 'Дела из этой фразы уже выполнены, владельцу об этом сказано: '
              '${done.join(' ')}';
      final system = _companionSystemPrompt(
        genderHint: genderHint,
        lifeContext: life,
        situation: _situationFor(
          talk,
          'Владелец в одной фразе и поговорил, и попросил о деле. $doneLine '
          'Не повторяй эти дела, ничего не обещай сделать и не называй адреса. '
          'Ответь только на разговорную часть: одна-две тёплые фразы по сути, '
          'без вопроса ради разговора.',
        ),
      );
      final rawReply = await auth.apiService.sendChatMessage(
        talk,
        systemPrompt: system,
        conversationHistory: _chatHistoryForCompanion(raw),
        temperature: 0.75,
        maxTokens: _hubVoiceLoop ? 70 : 220,
        timeout: Duration(seconds: _hubVoiceLoop ? 8 : 14),
      );
      final out =
          rawReply.replaceAll(RegExp(r'\[emotion:[^\]]+\]'), '').trim();
      if (out.length < 4 ||
          out.startsWith('Ошибка') ||
          out.contains('Ошибка API')) {
        return '';
      }
      return out;
    } catch (_) {
      // Разговорная часть не должна ронять уже выполненные дела.
      return '';
    }
  }

  /// Несколько дел и разговор в одной фразе: дела выполняются по очереди
  /// прежними обработчиками, ответ один. Возвращает текст, которому нужен
  /// обычный путь чата (новости, справка), либо null — всё сделано.
  Future<String?> _runVoicePlan(UtterancePlan plan) async {
    int rank(ChatMessageRoute r) => switch (r) {
          ChatMessageRoute.sos => 0,
          ChatMessageRoute.localRemoteCommand => 1,
          ChatMessageRoute.tripRecord => 2,
          // Карта и музыка последними: они меняют экран и звук.
          ChatMessageRoute.navigationAsk => 4,
          ChatMessageRoute.musicControl => 5,
          _ => 3,
        };
    final acts = plan.actions;
    final order = List<int>.generate(acts.length, (i) => i)
      ..sort((a, b) {
        final byRank = rank(acts[a].route).compareTo(rank(acts[b].route));
        return byRank != 0 ? byRank : a.compareTo(b);
      });
    final done = <String>[];
    String? later;
    var navDone = false;
    var musicDone = false;
    void say(String reply) {
      if (reply.trim().isNotEmpty) done.add(reply.trim());
    }

    for (final i in order) {
      if (!mounted) return null;
      final a = acts[i];
      switch (a.route) {
        case ChatMessageRoute.sos:
          say(await _handleVoiceSos());
        case ChatMessageRoute.tripRecord:
          say(await _handleVoiceTripRecord(a.text));
        case ChatMessageRoute.openScreen:
          say(await _handleVoiceOpenScreen(a.text));
        case ChatMessageRoute.navigationAsk:
          // Маршрут в одной фразе один: второй затёр бы первый.
          if (!navDone) say(await _startVoiceNavigation(a.text));
          navDone = true;
        case ChatMessageRoute.musicControl:
          if (!musicDone) say(await _handleHubMusicVoice(a.text));
          musicDone = true;
        case ChatMessageRoute.serviceIntervalUpdate:
          say(await _handleServiceIntervalVoice(a.text));
        case ChatMessageRoute.planReminder:
          say(_planReminderReply(a.text));
        case ChatMessageRoute.featureExplain:
          final entry = CarsoulCommandRegistry.matchExplain(a.text);
          say(entry == null
              ? CarCapabilityHintService.appFeaturesReply(car: _car)
              : CarsoulCommandRegistry.explainReply(
                  entry,
                  _car.getDisplayName(),
                ));
        case ChatMessageRoute.appCapabilities:
          say(CarCapabilityHintService.appFeaturesReply(car: _car));
        // Ниже обработчики сами пишут ответ в чат — как при одиночной команде.
        case ChatMessageRoute.localRemoteCommand:
          if (!await _maybeHandleLocalRemoteCommand(a.text)) later ??= a.text;
        case ChatMessageRoute.localWeather:
          if (!await _maybeHandleLocalWeather(a.text)) later ??= a.text;
        case ChatMessageRoute.localNearbyPoi:
          if (!await _maybeHandleNearbyPoiQuery(a.text)) later ??= a.text;
        case ChatMessageRoute.localTelemetry:
          if (!await _maybeHandleLocalTelemetryQuery(a.text)) later ??= a.text;
        case ChatMessageRoute.partsSearch:
          await _handlePartsChatRequest(a.text);
        case ChatMessageRoute.osagoHelp:
          await _handleOsagoHelpChatRequest();
        case ChatMessageRoute.localWear:
          if (!await _maybeHandleLocalWearQuery(a.text)) later ??= a.text;
        case ChatMessageRoute.localReports:
          if (!await _maybeHandleLocalReports(a.text)) later ??= a.text;
        case ChatMessageRoute.localServiceExpense:
          if (await _maybeHandleLocalServiceAndExpenseEntry(a.text)) {
            if (mounted) setState(() => _dataVersion++);
          } else {
            later ??= a.text;
          }
        default:
          // Новости, справка о месте, идеи поездок — обычным путём чата.
          later ??= a.text;
      }
    }
    if (!mounted) return null;

    if (later != null) {
      if (done.isNotEmpty) {
        setState(() {
          _messages.add(
            ChatMessage.ai(done.join(' '), emotion: ChatMessageEmotion.care),
          );
        });
        _scrollToBottom();
        _schedulePersistChat();
      }
      return later;
    }

    var reply = done.join(' ');
    final talk = plan.talkText.trim();
    if (talk.isNotEmpty) {
      final said = await _voicePlanTalkReply(talk, raw: plan.raw, done: done);
      if (!mounted) return null;
      if (said.isNotEmpty) reply = reply.isEmpty ? said : '$said $reply';
    }
    if (reply.trim().isEmpty) return null;
    setState(() {
      _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
      _isLoading = false;
    });
    _scrollToBottom();
    _schedulePersistChat();
    await _speakResponse(reply);
    return null;
  }

  /// Смена / скрытие сервисного интервала через существующий [ServiceIntervalStore].
  Future<String> _handleServiceIntervalVoice(String text) async {
    final name = _car.getDisplayName();
    final parsed = ServiceIntervalVoice.parse(text);
    if (parsed == null) {
      return '$name: уточни компонент и значение, например '
          '«поставь интервал масла на 7000».';
    }
    final title = ServiceComponentMatcher.displayName(parsed.componentId);
    if (parsed.hide) {
      _pendingServiceIntervalComponentId = parsed.componentId;
      _pendingServiceIntervalKm = null;
      return '$name: убрать пользовательский интервал для «$title» '
          '(вернутся значения по умолчанию)? Скажи «да» или «нет».';
    }
    final km = parsed.km;
    if (km == null) {
      _pendingServiceIntervalComponentId = parsed.componentId;
      _pendingServiceIntervalKm = null;
      return '$name: на какое значение поставить интервал «$title»? '
          'Например: «на семь тысяч».';
    }
    _pendingServiceIntervalComponentId = parsed.componentId;
    _pendingServiceIntervalKm = km;
    return '$name: поставить интервал «$title» на $km км '
        'для ${_car.getDisplayName()}? Скажи «да» или «нет».';
  }

  Future<bool> _continuePendingServiceInterval(String text) async {
    final pendingId = _pendingServiceIntervalComponentId;
    if (pendingId == null) return false;
    final name = _car.getDisplayName();
    final title = ServiceComponentMatcher.displayName(pendingId);

    if (ServiceIntervalVoice.isCancel(text)) {
      _pendingServiceIntervalComponentId = null;
      _pendingServiceIntervalKm = null;
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(
          '$name: отменила изменение интервала.',
          emotion: ChatMessageEmotion.care,
        ));
      });
      await _speakResponse('$name: отменила изменение интервала.');
      return true;
    }

    // Follow-up только с км, пока значение ещё не задано.
    if (_pendingServiceIntervalKm == null &&
        !ServiceIntervalVoice.isConfirm(text)) {
      final kmOnly = ServiceIntervalVoice.parseKmOnly(text);
      if (kmOnly != null && kmOnly >= 500 && kmOnly <= 200000) {
        _pendingServiceIntervalKm = kmOnly;
        if (!mounted) return true;
        final ask =
            '$name: поставить интервал «$title» на $kmOnly км? Скажи «да» или «нет».';
        setState(() {
          _messages.add(ChatMessage.ai(ask, emotion: ChatMessageEmotion.care));
        });
        await _speakResponse(ask);
        return true;
      }
      // Не наше продолжение — оставляем pending и не перехватываем.
      return false;
    }

    if (!ServiceIntervalVoice.isConfirm(text)) return false;

    final km = _pendingServiceIntervalKm;
    _pendingServiceIntervalComponentId = null;
    _pendingServiceIntervalKm = null;
    await ServiceIntervalStore.setIntervalKm(_car.id, pendingId, km);
    if (mounted) {
      // Обновить вкладку сервиса (IndexedStack пересоздаёт при dataVersion).
      setState(() => _dataVersion++);
    }
    final reply = km == null
        ? '$name: интервал «$title» сброшен к значениям по умолчанию.'
        : '$name: интервал замены «$title» установлен на $km км.';
    if (!mounted) return true;
    setState(() {
      _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
    });
    await _speakResponse(reply);
    return true;
  }

  /// «Ищи внутри CarSoul» / «используй Яндекс Навигатор».
  Future<bool> _maybeHandleNavigatorModeVoice(String text) async {
    final t = ChatIntent.norm(text);
    final wantInternal = t.contains('ищи внутри') ||
        t.contains('поиск в carsoul') ||
        t.contains('верни поиск') ||
        (t.contains('внутренн') && (t.contains('поиск') || t.contains('карт')));
    final wantYandex = t.contains('яндекс навигатор') ||
        t.contains('яндекс.навигатор') ||
        t.contains('внешний навигатор') ||
        (t.contains('используй') && t.contains('яндекс')) ||
        (t.contains('переключись') && t.contains('яндекс'));
    if (!wantInternal && !wantYandex) return false;

    final prefs = await SharedPreferences.getInstance();
    const key = 'carsoul_prefer_external_navigator';
    final name = _car.getDisplayName();
    if (wantInternal) {
      await prefs.setBool(key, false);
      final reply =
          '$name: ищу на внутренней карте CarSoul. Внешний навигатор — запасной.';
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
      });
      await _speakResponse(reply);
      return true;
    }

    await prefs.setBool(key, true);
    final q = _mapPendingNearbyQuery?.trim().isNotEmpty == true
        ? _mapPendingNearbyQuery!.trim()
        : 'АЗС';
    final opened = await NearbyPoiService.openExternalSearch(q);
    final reply = opened
        ? '$name: открываю Яндекс.Навигатор по запросу «$q».'
        : '$name: не удалось открыть Яндекс.Навигатор. Проверь, установлен ли он.';
    if (!mounted) return true;
    setState(() {
      _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
    });
    await _speakResponse(reply);
    return true;
  }

  /// Голосовое/текстовое управление музыкой телефона с главной.
  /// Источники — тот же sheet, что на карте; UI плеера общий ([MusicPlayerUi]).
  Future<String> _handleHubMusicVoice(String text) async {
    var action = VoiceActionRouter.resolve(text);
    if (!action.isMusic &&
        CarsoulCommandRegistry.matchOpenOrAction(text) == null) {
      final follow = VoiceActionRouter.resolveMusicFollowUp(text);
      if (follow != null && follow.isMusic) action = follow;
    }
    return _handleHubMusicVoiceAction(action);
  }

  Future<String> _handleHubMusicVoiceAction(VoiceAction action) async {
    final name = _car.getDisplayName();
    final media = NowPlayingMediaService.instance;
    await media.start();
    final access = await media.isNotificationAccessGranted();
    if (!access &&
        action.kind != VoiceActionKind.musicPlayQuery &&
        action.kind != VoiceActionKind.musicPreferSource &&
        action.kind != VoiceActionKind.musicOpen) {
      if (mounted) {
        await showMusicSourceSheet(context, speakHint: 'Что включить?');
      }
      return NavigationVoice.musicNeedAccessSpeech(name);
    }
    await media.refresh();
    switch (action.kind) {
      case VoiceActionKind.musicPreferSource:
        if (!mounted) return '$name: выбери сервис.';
        return MusicVoiceActions.applyPreferredHint(
          carName: name,
          hint: action.preferredHint ?? MusicPreferredHint.ask,
          context: context,
        );
      case VoiceActionKind.musicPlayQuery:
        if (!mounted || action.musicQuery == null) {
          return '$name: не поняла, что включить.';
        }
        return MusicVoiceActions.playQuery(
          carName: name,
          query: action.musicQuery!,
          context: context,
        );
      case VoiceActionKind.musicNext:
        await media.skipNext();
        MusicPlayerUi.instance.open();
        return '$name: включаю следующую.';
      case VoiceActionKind.musicPrevious:
        await media.skipPrevious();
        MusicPlayerUi.instance.open();
        return '$name: возвращаю предыдущую.';
      case VoiceActionKind.musicPause:
        await media.pause();
        MusicPlayerUi.instance.open();
        return '$name: пауза.';
      case VoiceActionKind.musicPlay:
        final snapPlay = media.snapshot;
        if (snapPlay.playing || snapPlay.hasTrack) {
          await media.play();
          MusicPlayerUi.instance.open();
          return '$name: продолжаю.';
        }
        if (!mounted) return '$name: выбери источник музыки.';
        return MusicVoiceActions.openMusic(carName: name, context: context);
      case VoiceActionKind.musicLouder:
        await media.volumeUp();
        MusicPlayerUi.instance.open();
        return '$name: сделала погромче.';
      case VoiceActionKind.musicQuieter:
        await media.volumeDown();
        MusicPlayerUi.instance.open();
        return '$name: сделала потише.';
      case VoiceActionKind.musicOpen:
        if (!mounted) return '$name: выбери источник музыки.';
        return MusicVoiceActions.openMusic(carName: name, context: context);
      case VoiceActionKind.musicPlayPause:
        final snap = media.snapshot;
        if (snap.playing || snap.hasTrack) {
          await media.playPause();
          MusicPlayerUi.instance.open();
          return NavigationVoice.musicAlreadySpeech(name);
        }
        if (!mounted) return '$name: выбери источник музыки.';
        return MusicVoiceActions.openMusic(carName: name, context: context);
      default:
        return '$name: скажи «включи Rammstein», «включи музыку» или «пауза».';
    }
  }

  /// Погода в точке стоянки — без тяжёлого /ai/command.
  Future<bool> _maybeHandleLocalWeather(String text) async {
    if (!ChatIntent.isWeatherQuery(text)) return false;

    final prefs = await SharedPreferences.getInstance();
    final addr = prefs.getString('car_${_car.id}_last_address')?.trim();
    Map<String, dynamic>? snap;
    final raw = prefs.getString('car_${_car.id}_weather_snapshot');
    if (raw != null && raw.isNotEmpty) {
      try {
        snap = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      } catch (_) {}
    }

    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (snap == null && api.token != null) {
      try {
        final wx = await api.getTelemetryWeather(_car.id);
        snap = Map<String, dynamic>.from(wx);
        await CarWeatherEngagementService.persistSnapshot(prefs, _car.id, snap);
      } catch (_) {}
    }

    final reply = snap != null ? WeatherChatReply.format(snap, address: addr) : null;
    if (reply == null || reply.isEmpty) {
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Не удалось получить погоду. Открой вкладку «Карта» и нажми на чип погоды — обновлю данные.',
          emotion: ChatMessageEmotion.care,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      return true;
    }

    if (!mounted) return true;
    setState(() {
      _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();
    await _speakResponse(reply);
    return true;
  }

  /// Износ и «сколько осталось» — из локального контекста, без GPT.
  Future<bool> _maybeHandleLocalWearQuery(String text) async {
    if (!ChatIntent.isWearOrMaintenanceQuery(text)) return false;

    final ctx = await AppContextService.loadContext(_car);
    final carCtx = ctx['car'] is Map ? Map<String, dynamic>.from(ctx['car'] as Map) : <String, dynamic>{};
    final mileage = (carCtx['current_mileage'] as num?)?.toInt() ?? _car.currentMileage;
    final components = (ctx['service_components'] as List?) ?? const [];
    if (components.isEmpty) {
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Интервалы замен и износ — во вкладке «Сервис». '
          'Если уже менял масло или колодки, отметь замену там — тогда смогу сказать, сколько км осталось.',
          emotion: ChatMessageEmotion.care,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      return true;
    }

    final compMaps = <Map<String, dynamic>>[];
    for (final c in components) {
      if (c is Map) compMaps.add(Map<String, dynamic>.from(c));
    }

    final reply = ServiceComponentMatcher.buildWearReply(
      userText: text,
      mileage: mileage,
      components: compMaps,
    );

    if (!mounted) return true;
    setState(() {
      _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();
    await _speakResponse(reply);
    return true;
  }

  /// Напряжение, адрес, скорость — свежая телематика с точными значениями.
  Future<bool> _maybeHandleLocalTelemetryQuery(String text) async {
    final aspects = TelemetryChatReply.detectAspects(text);
    if (aspects.isEmpty) return false;

    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == null || api.token == 'demo_token' || api.token == 'test2_token') {
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Телематика доступна при входе в аккаунт с привязанным трекером.',
          emotion: ChatMessageEmotion.care,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      return true;
    }

    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic> merged = {};
    try {
      merged = await TelemetrySnapshotService.fetchMerged(
        api: api,
        carId: _car.id,
        force: true,
      );
      await TelemetrySnapshotService.persistMergedLocally(
        carId: _car.id,
        merged: merged,
        prefs: prefs,
        carForWidget: _car,
      );
    } catch (_) {}

    final prefsSnap = <String, dynamic>{
      'last_voltage_v': prefs.getString('car_${_car.id}_last_voltage_v'),
      'last_address': prefs.getString('car_${_car.id}_last_address'),
      'movement_status': prefs.getString('car_${_car.id}_movement_status'),
      'last_ignition_on': prefs.getBool('car_${_car.id}_last_ignition_on'),
      'last_speed_kmh': prefs.getString('car_${_car.id}_last_speed_kmh'),
      'last_telemetry_ts': prefs.getString('car_${_car.id}_last_telemetry_ts'),
    };

    final reply = TelemetryChatReply.format(
      aspects: aspects,
      merged: merged,
      prefsSnapshot: prefsSnap,
      supplyVoltageV: _car.supplyVoltageV,
    );

    if (reply == null || reply.isEmpty) {
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Не удалось получить телематику. Открой вкладку «Карта» — там обновятся координаты и датчики.',
          emotion: ChatMessageEmotion.care,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      return true;
    }

    if (!mounted) return true;
    setState(() {
      _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();
    await _speakResponse(reply);
    return true;
  }

  Future<bool> _maybeHandleNearbyPoiQuery(String text) async {
    final mapSearch = ChatIntent.nearbyMapSearch(text);
    if (mapSearch == null) {
      if (!ChatIntent.isNearestBrandOrPlaceQuery(text)) return false;
      return _handleNearestBrandGeocode(text);
    }
    final query = mapSearch.$1;
    final title = mapSearch.$2;
    // Основной путь: внутренний поиск на карте CarSoul.
    if (!mounted) return true;
    final prefs = await SharedPreferences.getInstance();
    final preferExternal =
        prefs.getBool('carsoul_prefer_external_navigator') ?? false;
    if (preferExternal) {
      final opened = await NearbyPoiService.openExternalSearch(query);
      final name = _car.getDisplayName();
      final reply = opened
          ? '$name: по настройке открываю Яндекс.Навигатор («$title»). '
              'Скажи «ищи внутри CarSoul», чтобы вернуть внутренний поиск.'
          : '$name: внутренний поиск отключён, но Яндекс.Навигатор не открылся. '
              'Скажи «ищи внутри CarSoul» или установи навигатор.';
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
      });
      _scrollToBottom();
      _schedulePersistChat();
      return true;
    }

    _openMapNearbySearch(query);
    final female = await CarGenderGrammar.readGender(_car) == 'female';
    final reply =
        'Нашёл запрос «$title». Открываю внутреннюю карту CarSoul.';
    setState(() {
      _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
    });
    _scrollToBottom();
    _schedulePersistChat();
    // Дополнительно — короткий список в чат (карта уже открыта).
    try {
      final kindKey = ChatIntent.nearbyPoiKind(text);
      final kind = switch (kindKey) {
        'inspection' => NearbyPoiKind.inspection,
        'service' || 'tire' || 'wash' || 'tow' || 'parts_shop' =>
          NearbyPoiKind.serviceStation,
        _ => NearbyPoiKind.fuel,
      };
      final loc = await _resolveTravelLocation();
      final items = await NearbyPoiService.search(
        kind: kind,
        radiusKm: 15,
        limit: 3,
        lat: loc?.lat,
        lon: loc?.lon,
      );
      if (!mounted || items.isEmpty) return true;
      final foundVerb = female ? 'нашла' : 'нашёл';
      final buf = StringBuffer('На карте $foundVerb рядом:\n');
      for (final (index, poi) in items.indexed) {
        buf.writeln(
          '${index + 1}. ${poi.name} - ${poi.distanceLabel}\n${poi.address}',
        );
      }
      setState(() {
        _messages.add(
          ChatMessage.ai(buf.toString().trim(), emotion: ChatMessageEmotion.care),
        );
      });
      _scrollToBottom();
      _schedulePersistChat();
    } catch (e) {
      if (!mounted) return true;
      final detail = e.toString().replaceFirst('Exception: ', '').trim();
      final soft = detail.contains('геолокац') || detail.contains('местополож')
          ? 'Карту открыл. Для списка рядом нужен доступ к геолокации.'
          : 'Карту открыл. Список рядом сейчас недоступен — смотри метки на карте. '
              'Если внутренний поиск не сработает, скажи «используй Яндекс Навигатор».';
      setState(() {
        _messages.add(ChatMessage.ai(soft, emotion: ChatMessageEmotion.care));
      });
      _scrollToBottom();
      _schedulePersistChat();
    }
    return true;
  }

  /// «Найди ближайший Лукойл / Магнит» — geocode/items + сортировка по км.
  Future<bool> _handleNearestBrandGeocode(String text) async {
    final q = BackendGeocodingService.stripSearchQuery(text);
    if (q.length < 2) return false;
    try {
      final loc = await _resolveTravelLocation();
      final origin = (loc == null)
          ? null
          : RouteLatLon(lat: loc.lat, lon: loc.lon);
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final geo = BackendGeocodingService(auth.apiService);
      final results = await geo.search(
        query: q,
        location: origin,
        limit: 5,
      );
      final female = await CarGenderGrammar.readGender(_car) == 'female';
      final foundVerb = female ? 'нашла' : 'нашёл';
      final reply = results.isEmpty
          ? 'Рядом не $foundVerb «$q». Уточни название или открой карту.'
          : () {
              final buf = StringBuffer('Ближайшие по «$q»:\n');
              for (final (index, r) in results.take(5).indexed) {
                final dist = r.distanceKm == null
                    ? ''
                    : (r.distanceKm! < 1
                        ? ' · ${(r.distanceKm! * 1000).round()} м'
                        : ' · ${r.distanceKm!.toStringAsFixed(1)} км');
                buf.writeln('${index + 1}. ${r.label}$dist');
                final addr = r.address.trim();
                if (addr.isNotEmpty && addr != r.label) {
                  buf.writeln(addr);
                }
              }
              buf.write('Можешь сказать номер или открыть карту и построить маршрут.');
              return buf.toString().trim();
            }();
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(reply, emotion: ChatMessageEmotion.care));
      });
      _scrollToBottom();
      _schedulePersistChat();
      return true;
    } catch (e) {
      if (!mounted) return true;
      setState(() {
        _messages.add(ChatMessage.ai(
          'Поиск ближайших мест сейчас недоступен. Попробуй на карте или чуть позже.',
          emotion: ChatMessageEmotion.care,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      return true;
    }
  }

  String _formatDiagnosticReply(
    String text,
    List<Map<String, dynamic>> cases,
  ) {
    return DiagnosticReplyFormatter.build(
      userMessage: text,
      brand: _car.brand,
      model: _car.model,
      mileage: _car.currentMileage,
      cases: cases,
    );
  }

  String _formatDiagnosticHowToReply(
    String symptom,
    List<Map<String, dynamic>> cases,
  ) {
    return DiagnosticReplyFormatter.buildHowTo(
      symptom: symptom,
      cases: cases,
    );
  }

  static const _diagNetworkTimeout = Duration(seconds: 18);

  /// Диагностика по базе неисправностей — без тяжёлого /ai/command.
  Future<bool> _maybeHandleLocalDiagnostic(
    String text, {
    ChatMessage? replyTo,
  }) async {
    if (ChatIntent.isCasualAcknowledgement(text)) return false;
    if (ChatIntent.isWearOrMaintenanceQuery(text) ||
        ChatIntent.isExpenseReportQuery(text)) {
      return false;
    }
    // «Как проверить ток утечки» и советы по АКБ — никогда не в failure-DB.
    if (ChatIntent.isAdviceOrWhyQuery(text) ||
        ChatIntent.isTechnicalHowToAdvice(text)) {
      return false;
    }
    if (!ChatIntent.isDiagnostic(text) &&
        !ChatIntent.isDiagnosticHowTo(text) &&
        !_chatInDiagnosticSession()) {
      return false;
    }

    TelemetryPollGate.diagnosticInProgress = true;
    try {
      return await _runLocalDiagnostic(text, replyTo: replyTo);
    } finally {
      TelemetryPollGate.diagnosticInProgress = false;
    }
  }

  Future<bool> _runLocalDiagnostic(
    String text, {
    ChatMessage? replyTo,
  }) async {
    try {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      if (!await api.resolveServerRoot()) {
        await api.resolveServerRoot(force: true);
      }
    final carInfo = _carInfoForChatApi();
      final history = _buildChatHistoryForApi(replyTo: replyTo);
      final symptomForSearch = _diagnosticSearchText(text, history);
      final followUpTimeout = history.length >= 2
          ? const Duration(seconds: 20)
          : _diagNetworkTimeout;

    String? reply;
      var serverReachable = false;

      // /ai/diagnostic и /maintenance/failures/search — публичные, токен не обязателен.
      final diag = await api.sendCarDiagnostic(
        text,
        carInfo,
        conversationHistory: history,
        timeout: followUpTimeout,
      );
      if (diag.reachedServer) {
        serverReachable = true;
        if (diag.text != null && diag.text!.trim().isNotEmpty) {
          reply = diag.text!.trim();
        }
      } else if (diag.text != null &&
          diag.text!.contains('Сессия истекла')) {
        reply = diag.text;
      }

      final sessionExpired = reply != null && reply.contains('Сессия истекла');

      // Сервер иногда возвращает «напиши вариант 1» без списка — добираем из базы.
      if (!sessionExpired &&
          reply != null &&
          reply.trim().isNotEmpty &&
          diag.reachedServer &&
          DiagnosticReplyFormatter.replyLacksVariantList(reply)) {
        final cases = await api.searchFailureCases(
          brand: _car.brand,
          model: _car.model,
          mileage: _car.currentMileage,
          symptoms: [symptomForSearch],
          timeout: followUpTimeout,
        );
        if (cases.isNotEmpty) {
          reply = _formatDiagnosticReply(symptomForSearch, cases);
        }
      }

      // How-to: сервер иногда воспринимает вопрос как новый симптом.
      if (!sessionExpired &&
          reply != null &&
          diag.reachedServer &&
          ChatIntent.isDiagnosticHowTo(text) &&
          !RegExp(r'\d+\.\s+').hasMatch(reply)) {
        final cases = await api.searchFailureCases(
            brand: _car.brand,
            model: _car.model,
            mileage: _car.currentMileage,
          symptoms: [symptomForSearch],
          timeout: followUpTimeout,
        );
        if (cases.isNotEmpty) {
          final howTo = _formatDiagnosticHowToReply(symptomForSearch, cases);
          if (howTo.isNotEmpty) reply = howTo;
        }
      }

      if (!sessionExpired &&
          (reply == null || reply.trim().isEmpty) &&
          diag.reachedServer) {
        final cases = await api.searchFailureCases(
          brand: _car.brand,
          model: _car.model,
          mileage: _car.currentMileage,
          symptoms: [symptomForSearch],
          timeout: followUpTimeout,
        );
        if (cases.isNotEmpty) {
          if (ChatIntent.isDiagnosticHowTo(text)) {
            reply = _formatDiagnosticHowToReply(symptomForSearch, cases);
          } else {
            reply = _formatDiagnosticReply(symptomForSearch, cases);
          }
      }
    }

    if (reply == null || reply.trim().isEmpty) {
        if (!serverReachable && !sessionExpired) {
          reply =
              '🔧 Диагностика\n\n'
              'Сервер диагностики сейчас не отвечает (таймаут ${followUpTimeout.inSeconds} с). '
              'Подождите минуту и повторите запрос.';
        } else {
          reply = _formatDiagnosticReply(text, const []);
        }
    }

    if (!mounted) return true;
      final emotionParsed = ChatEmotionTags.parse(
        reply!,
        fallback: ChatMessageEmotion.care,
      );
      final displayReply = ChatEmotionTags.withLeadingEmoji(
        prepareDiagnosticText(emotionParsed.text),
        emotionParsed.emotion,
      );
    setState(() {
        _messages.add(ChatMessage.ai(
          displayReply,
          emotion: emotionParsed.emotion,
        ));
      });
      _scrollToBottom();
      _schedulePersistChat();
      unawaited(_speakResponse(displayReply));
      return true;
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        CarVoiceWave.instance.idleIfThinking();
      }
    }
  }

  String _planReminderReply(String text) {
    final remembered = _bondCarFemale ? 'запомнила' : 'запомнил';
    final wrote = _bondCarFemale ? 'записала' : 'записал';
    return 'Хорошо, я это $remembered как напоминание. '
        'В журнал как уже сделанную работу не $wrote.';
  }

  String _expandServiceFollowUp(String text) {
    if (!ChatIntent.isShortServiceFollowUp(text)) return text;
    for (final message in _messages.reversed) {
      if (message.isUserMessage) continue;
      final body = message.text.toLowerCase().replaceAll('ё', 'е');
      if (body.contains('сервис') ||
          body.contains('масл') ||
          body.contains('колод') ||
          body.contains('фильтр') ||
          body.contains('замен')) {
        return 'что по сервису';
      }
      break;
    }
    return text;
  }

  /// Для уточнений «при торможении» ищем по исходному симптому из истории.
  String _diagnosticSearchText(
    String text,
    List<Map<String, dynamic>> history,
  ) {
    return DiagnosticContext.searchText(
      text,
      history,
      inDiagnosticSession: _chatInDiagnosticSession(),
    );
  }
}
