import '../navigation/navigation_voice.dart';
import '../services/carsoul_command_registry.dart';
import '../services/music_voice_query.dart';
import '../services/service_interval_voice.dart';
import '../services/voice_action_router.dart';
import '../services/voice_dialog_context.dart';
import '../utils/chat_intent.dart';
import '../utils/parts_vocab.dart';
import '../utils/voice_text.dart';

/// Уровень уверенности маршрутизации (этап 2).
enum VoiceConfidence {
  high,
  medium,
  low,
}

/// Расширенный исход поверх [VoiceAction] — без второго голосового стека.
enum VoiceIntentKind {
  /// Обычная реплика → чат / LLM / ConversationIntelligence.
  conversation,

  /// Готовое действие (музыка, навигация, экран…).
  action,

  /// Нужно уточнение у пользователя; [clarificationPrompt] озвучить.
  needsClarification,

  /// Пользователь отменил pending-уточнение.
  cancelledClarification,

  none,
}

class VoiceIntentResult {
  const VoiceIntentResult({
    required this.kind,
    required this.confidence,
    this.action,
    this.clarificationPrompt,
    this.conversationRewrite,
    this.reason = '',
    this.consumeAsHandled = false,
  });

  final VoiceIntentKind kind;
  final VoiceConfidence confidence;
  final VoiceAction? action;
  final String? clarificationPrompt;

  /// Подмена текста для AI после «расскажи информацию» в pending musicOrInfo.
  final String? conversationRewrite;

  /// Короткая метка для логов / тестов.
  final String reason;

  /// Hub/чат уже «съел» реплику (уточнение / отмена) — не слать в AI.
  final bool consumeAsHandled;

  bool get isMusicAction => action?.isMusic == true;
}

/// Единый резолвер: confidence + pending-уточнения + существующие роутеры.
///
/// Порядок:
/// 1) отмена / продолжение активного уточнения;
/// 2) явные неоднозначности → уточнение;
/// 3) [VoiceActionRouter] / conversation-first как на этапе 1.
class VoiceIntentResolver {
  VoiceIntentResolver._();

  static final _ws = RegExp(r'\s+');

  static String _norm(String s) =>
      s.toLowerCase().replaceAll('ё', 'е').replaceAll(_ws, ' ').trim();

  static bool _has(String t, List<String> keys) {
    for (final k in keys) {
      if (t.contains(k)) return true;
    }
    return false;
  }

  /// Граница после кириллического токена (Dart `\b` = только ASCII `\w`).
  static final _tokEnd = RegExp(r'(?:\s|$|[.,!?…])');

  static bool _looksLikeCancel(String t) {
    if (t.isEmpty) return false;
    if (ServiceIntervalVoice.isCancel(t)) return true;
    return RegExp(
      '^(отмена|отмени|не надо|не нужно|передумал|забудь|хватит|стоп|отстань|'
      'ладно не надо|ничего|нет)${_tokEnd.pattern}',
    ).hasMatch(t);
  }

  /// Резкая смена темы поверх pending (приветствие / вопрос «как дела»).
  static bool _looksLikeTopicSwitch(String t) {
    if (MusicVoiceParse.looksLikeGeneralConversation(t)) return true;
    if (RegExp(
          '^(а\\s+)?(как|что|где|когда|почему|зачем)${_tokEnd.pattern}',
        ).hasMatch(t) &&
        !_has(t, ['музык', 'песн', 'трек', 'навигац', 'маршрут'])) {
      return true;
    }
    return false;
  }

  /// Открыть раздел / записать расход / маршрут — сбрасывает pending музыки.
  static bool _isHardCommandEscape(String raw, String t) {
    if (CarsoulCommandRegistry.matchOpenOrAction(raw) != null) return true;
    if (CarsoulCommandRegistry.isSos(raw) ||
        CarsoulCommandRegistry.isTripStart(raw) ||
        CarsoulCommandRegistry.isTripStop(raw)) {
      return true;
    }
    if (ServiceIntervalVoice.looksLike(raw) &&
        ServiceIntervalVoice.parse(raw) != null) {
      return true;
    }
    if (ChatIntent.isEconomyEntryRequest(raw) ||
        ChatIntent.needsFullAiCommand(raw) ||
        ChatIntent.isRemoteCommand(raw) ||
        ChatIntent.isExpenseReportQuery(raw) ||
        ChatIntent.isWeatherQuery(raw)) {
      return true;
    }
    if (NavigationVoice.looksLikeRouteRequest(raw) ||
        NavigationVoice.cancels(raw)) {
      return true;
    }
    if (MusicVoiceParse.looksLikeNonMusicCommand(raw)) return true;
    // «запиши / внеси / добавь …» даже без распознанной категории.
    if (ChatIntent.hasExpenseWriteVerb(raw) &&
        !_has(t, ['музык', 'песн', 'трек'])) {
      return true;
    }
    return false;
  }

  /// «Включи что-нибудь» / «включи другую группу» — уточняем.
  /// «Включи музыку» остаётся musicOpen (этап 1).
  static bool _isVagueMusicOn(String t) {
    if (MusicVoiceParse.isMusicSwitchWithoutQuery(t)) return true;
    if (!_has(t, [
      'включи',
      'поставь',
      'запусти',
      'играй',
      'послушаем',
      'вруби',
      'переключи',
      'смени',
      'поменяй',
    ])) {
      return false;
    }
    return _has(t, [
      'что-нибудь',
      'что нибудь',
      'что угодно',
      'какую-нибудь',
      'какую нибудь',
      'что-то',
      'что то',
      'любую',
      'что-либо',
      'что либо',
    ]);
  }

  static bool _isVaguePlaces(String t) {
    if (!_has(t, ['найди', 'покажи', 'ищи', 'поискать'])) return false;
    return _has(t, [
      'что-нибудь',
      'что нибудь',
      'что угодно',
      'куда-нибудь',
      'куда нибудь',
      'что-то',
      'что то',
    ]);
  }

  /// «Найди Рамштайн» без «музыку/песню» и без POI — неоднозначно.
  static bool _isAmbiguousFindEntity(String t) {
    if (!RegExp('^(найди|найти|поищи|покажи)${_tokEnd.pattern}').hasMatch(t)) {
      return false;
    }
    if (ChatIntent.isNearbyPoiQuery(t)) return false;
    if (NavigationVoice.looksLikeRouteRequest(t)) return false;
    // «Покажи штрафы», «найди колодки», «покажи погоду» — понятная просьба,
    // переспрашивать «музыку или информацию?» незачем.
    if (CarsoulCommandRegistry.matchOpenOrAction(t) != null ||
        PartsVocab.match(t) != null ||
        ChatIntent.isWeatherQuery(t) ||
        ChatIntent.isTelemetryStatusQuery(t) ||
        ChatIntent.isExpenseReportQuery(t) ||
        ChatIntent.isWearOrMaintenanceQuery(t) ||
        CarsoulCommandRegistry.isSos(t)) {
      return false;
    }
    if (_has(t, [
      'музык',
      'песн',
      'трек',
      'альбом',
      'исполнител',
      'артист',
      'клип',
      'видео',
      'информац',
      'вики',
      'статью',
      'про ',
    ])) {
      return false;
    }
    final rest = t
        .replaceFirst(RegExp(r'^(найди|найти|поищи|покажи)\s+'), '')
        .replaceFirst(RegExp(r'^(пожалуйста|мне|ка)\s+'), '')
        .trim();
    if (rest.isEmpty || rest.length > 48) return false;
    if (_has(rest, ['что-нибудь', 'что нибудь', 'кафе', 'азс', 'магазин'])) {
      return false;
    }
    final parts = rest.split(_ws);
    if (parts.isEmpty || parts.length > 4) return false;
    if (_has(rest, ['как ', 'где ', 'когда ', 'почему '])) return false;
    return true;
  }

  static String _entityAfterFind(String t) {
    return t
        .replaceFirst(RegExp(r'^(найди|найти|поищи|покажи)\s+'), '')
        .replaceFirst(RegExp(r'^(пожалуйста|мне|ка)\s+'), '')
        .trim();
  }

  static String _musicClarifyPrompt(String carName) {
    final who = carName.trim().isEmpty ? 'хозяин' : carName.trim();
    return 'Что включить, $who? Назови исполнителя, трек или жанр.';
  }

  static String _musicOrInfoPrompt(String entity, String carName) {
    final who = carName.trim().isEmpty ? 'хозяин' : carName.trim();
    final e = entity.trim().isEmpty ? 'это' : entity.trim();
    return '$who, «$e» — включить музыку или рассказать информацию?';
  }

  static String _placesClarifyPrompt(String carName) {
    final who = carName.trim().isEmpty ? 'хозяин' : carName.trim();
    return 'Что искать на карте, $who? Например кафе, АЗС или магазин.';
  }

  static bool _wantsMusicAfterAmbiguous(String t) {
    return _has(t, [
      'музык',
      'песн',
      'трек',
      'альбом',
      'послуша',
      'включи',
      'поставь',
      'играй',
      'янд',
      'вк',
      'spotify',
    ]);
  }

  static bool _wantsInfoAfterAmbiguous(String t) {
    return _has(t, [
      'информац',
      'расскаж',
      'скажи',
      'вики',
      'статью',
      'про них',
      'кто это',
      'что это',
      'факт',
    ]);
  }

  static MusicVoiceQuery _queryFromSeed(String seed) {
    final s = seed.trim();
    final fromParse = MusicVoiceParse.parsePlayQuery('включи $s') ??
        MusicVoiceParse.parseFollowUp(s);
    if (fromParse != null) return fromParse;
    return MusicVoiceQuery(kind: MusicQueryKind.artist, query: s, artist: s);
  }

  /// Главный вход: [carName] — обращение в уточнениях («хозяин» / кличка).
  static VoiceIntentResult resolve(
    String text, {
    String carName = 'хозяин',
    VoiceDialogContext? context,
  }) {
    final ctx = context ?? VoiceDialogContext.instance;
    final raw = text.trim();
    final t = _norm(raw);
    if (t.isEmpty) {
      return const VoiceIntentResult(
        kind: VoiceIntentKind.none,
        confidence: VoiceConfidence.low,
        reason: 'empty',
      );
    }

    // —— 1) Активное уточнение ——
    final pending = ctx.pending;
    if (pending != null) {
      if (_looksLikeCancel(t)) {
        ctx.clear();
        return const VoiceIntentResult(
          kind: VoiceIntentKind.cancelledClarification,
          confidence: VoiceConfidence.high,
          consumeAsHandled: true,
          reason: 'cancel_pending',
        );
      }
      // Жёсткие команды (открой раздел / запиши расход / маршрут) —
      // никогда не уходят в «артист» pending-музыки.
      if (_isHardCommandEscape(raw, t)) {
        ctx.clear();
        // Дальше обычный разбор без pending.
      } else if (_looksLikeTopicSwitch(t)) {
        ctx.clear();
        return const VoiceIntentResult(
          kind: VoiceIntentKind.conversation,
          confidence: VoiceConfidence.high,
          reason: 'topic_switch_clears_pending',
        );
      } else {
      switch (pending.kind) {
        case VoicePendingKind.musicVague:
          final chatNotMusic = MusicVoiceParse.looksLikeChatNotMusic(raw) ||
              ChatIntent.isWeatherQuery(raw);
          // Только явный разбор / follow-up — без artist-fallback на любое короткое.
          final q = chatNotMusic
              ? null
              : (MusicVoiceParse.parsePlayQuery(raw) ??
                  MusicVoiceParse.parseFollowUp(raw));
          if (q != null && q.query.trim().isNotEmpty) {
            ctx.clear();
            return VoiceIntentResult(
              kind: VoiceIntentKind.action,
              confidence: VoiceConfidence.high,
              action: VoiceAction(
                VoiceActionKind.musicPlayQuery,
                raw: raw,
                musicQuery: q,
              ),
              reason: 'pending_music_vague_filled',
            );
          }
          // Короткое имя артиста без глагола — ок; служебные слова — нет.
          if (!chatNotMusic &&
              t.length <= 48 &&
              !_isVagueMusicOn(t) &&
              !MusicVoiceParse.looksLikeGeneralConversation(raw) &&
              !_has(t, [
                'штраф',
                'кафе',
                'заправ',
                'масл',
                'сервис',
                'погод',
                'градус',
              ])) {
            final looksLikeName = RegExp(r'^[a-zа-я0-9][a-zа-я0-9\s.\-]{0,46}$')
                .hasMatch(t);
            if (looksLikeName && t.split(' ').length <= 4) {
              ctx.clear();
              return VoiceIntentResult(
                kind: VoiceIntentKind.action,
                confidence: VoiceConfidence.medium,
                action: VoiceAction(
                  VoiceActionKind.musicPlayQuery,
                  raw: raw,
                  musicQuery: MusicVoiceQuery(
                    kind: MusicQueryKind.artist,
                    query: t,
                    artist: t,
                  ),
                ),
                reason: 'pending_music_vague_filled',
              );
            }
          }
          if (_isVagueMusicOn(t)) {
            return VoiceIntentResult(
              kind: VoiceIntentKind.needsClarification,
              confidence: VoiceConfidence.medium,
              clarificationPrompt: pending.prompt,
              consumeAsHandled: true,
              reason: 'pending_music_vague_repeat',
            );
          }
          break;

        case VoicePendingKind.musicOrInfo:
          if (_wantsMusicAfterAmbiguous(t)) {
            final seed = pending.seed.isNotEmpty ? pending.seed : t;
            ctx.clear();
            return VoiceIntentResult(
              kind: VoiceIntentKind.action,
              confidence: VoiceConfidence.high,
              action: VoiceAction(
                VoiceActionKind.musicPlayQuery,
                raw: raw,
                musicQuery: _queryFromSeed(seed),
              ),
              reason: 'pending_music_or_info_music',
            );
          }
          if (_wantsInfoAfterAmbiguous(t)) {
            final seed = pending.seed.trim().isNotEmpty ? pending.seed.trim() : t;
            ctx.clear();
            return VoiceIntentResult(
              kind: VoiceIntentKind.conversation,
              confidence: VoiceConfidence.high,
              conversationRewrite: 'Расскажи кратко про $seed',
              reason: 'pending_music_or_info_info:$seed',
            );
          }
          // Повтор seed / короткое имя сущности → музыка (не бесконечный re-ask).
          final seedPlain = ChatIntent.norm(pending.seed);
          final seedEntity = seedPlain
              .replaceFirst(
                RegExp(r'^(найди|найти|поищи|покажи)\s+'),
                '',
              )
              .trim();
          if (t.length < 40 &&
              seedEntity.isNotEmpty &&
              (t == seedEntity ||
                  seedEntity.contains(t) ||
                  t.contains(seedEntity))) {
            ctx.clear();
            return VoiceIntentResult(
              kind: VoiceIntentKind.action,
              confidence: VoiceConfidence.medium,
              action: VoiceAction(
                VoiceActionKind.musicPlayQuery,
                raw: raw,
                musicQuery: _queryFromSeed(seedEntity),
              ),
              reason: 'pending_music_or_info_music',
            );
          }
          if (t.length < 40 && !_has(t, ['навигац', 'маршрут', 'построй'])) {
            return VoiceIntentResult(
              kind: VoiceIntentKind.needsClarification,
              confidence: VoiceConfidence.medium,
              clarificationPrompt: pending.prompt,
              consumeAsHandled: true,
              reason: 'pending_music_or_info_repeat',
            );
          }
          break;

        case VoicePendingKind.placesVague:
          // Музыка / play — не название места.
          if (MusicVoiceParse.hasPlayImperativePublic(raw) ||
              VoiceActionRouter.resolve(raw).isMusic) {
            ctx.clear();
            break;
          }
          if (ChatIntent.isNearbyPoiQuery(raw) ||
              NavigationVoice.looksLikeRouteRequest(raw)) {
            ctx.clear();
            break;
          }
          if (_isVaguePlaces(t)) {
            return VoiceIntentResult(
              kind: VoiceIntentKind.needsClarification,
              confidence: VoiceConfidence.medium,
              clarificationPrompt: pending.prompt,
              consumeAsHandled: true,
              reason: 'pending_places_vague_repeat',
            );
          }
          if (t.length <= 40 &&
              !MusicVoiceParse.looksLikeGeneralConversation(t) &&
              !_has(t, ['музык', 'песн', 'трек', 'альбом'])) {
            ctx.clear();
            return VoiceIntentResult(
              kind: VoiceIntentKind.action,
              confidence: VoiceConfidence.medium,
              action: VoiceAction(VoiceActionKind.navigationAsk, raw: raw),
              reason: 'pending_places_vague_filled',
            );
          }
          break;
      }
      } // else: pending switch
    }

    // —— 2) Новые неоднозначности ——
    // Команды экранов / записи расходов — не «что-нибудь» и не small-talk.
    if (_isHardCommandEscape(raw, t)) {
      // Ниже: openScreen через VoiceActionRouter или conversation→чат-роутер.
    } else {
    // Рассказ или фраза из нескольких частей — не «включи что-нибудь»:
    // её разбирает общий маршрутизатор.
    final plainAsk = !VoiceText.isStoryOrRefusal(raw) && !VoiceText.isMixed(raw);
    if (!plainAsk) {
      return const VoiceIntentResult(
        kind: VoiceIntentKind.conversation,
        confidence: VoiceConfidence.medium,
        reason: 'story_or_mixed',
      );
    }
    if (_isVagueMusicOn(t)) {
      final prompt = _musicClarifyPrompt(carName);
      ctx.setPending(
        kind: VoicePendingKind.musicVague,
        prompt: prompt,
        seed: raw,
      );
      return VoiceIntentResult(
        kind: VoiceIntentKind.needsClarification,
        confidence: VoiceConfidence.medium,
        clarificationPrompt: prompt,
        consumeAsHandled: true,
        reason: 'vague_music_on',
      );
    }

    if (_isVaguePlaces(t)) {
      final prompt = _placesClarifyPrompt(carName);
      ctx.setPending(
        kind: VoicePendingKind.placesVague,
        prompt: prompt,
        seed: raw,
      );
      return VoiceIntentResult(
        kind: VoiceIntentKind.needsClarification,
        confidence: VoiceConfidence.medium,
        clarificationPrompt: prompt,
        consumeAsHandled: true,
        reason: 'vague_places',
      );
    }

    if (_isAmbiguousFindEntity(t)) {
      final entity = _entityAfterFind(t);
      final prompt = _musicOrInfoPrompt(entity, carName);
      ctx.setPending(
        kind: VoicePendingKind.musicOrInfo,
        prompt: prompt,
        seed: entity,
      );
      return VoiceIntentResult(
        kind: VoiceIntentKind.needsClarification,
        confidence: VoiceConfidence.medium,
        clarificationPrompt: prompt,
        consumeAsHandled: true,
        reason: 'ambiguous_find_entity',
      );
    }

    // —— 3) Conversation-first (как этап 1) ——
    if (MusicVoiceParse.looksLikeGeneralConversation(raw)) {
      return const VoiceIntentResult(
        kind: VoiceIntentKind.conversation,
        confidence: VoiceConfidence.high,
        reason: 'general_conversation',
      );
    }
    } // else: not hard command — vague/conversation gates

    // —— 4) Существующий VoiceActionRouter ——
    final action = VoiceActionRouter.resolve(raw);
    if (action.kind == VoiceActionKind.none) {
      return const VoiceIntentResult(
        kind: VoiceIntentKind.conversation,
        confidence: VoiceConfidence.low,
        reason: 'fallback_conversation',
      );
    }

    final conf = _confidenceForAction(action);
    return VoiceIntentResult(
      kind: VoiceIntentKind.action,
      confidence: conf,
      action: action,
      reason: 'action_${action.kind.name}',
    );
  }

  static VoiceConfidence _confidenceForAction(VoiceAction a) {
    switch (a.kind) {
      case VoiceActionKind.sos:
      case VoiceActionKind.tripStart:
      case VoiceActionKind.tripStop:
      case VoiceActionKind.navigationCancel:
      case VoiceActionKind.searchResultsDismiss:
      case VoiceActionKind.musicPause:
      case VoiceActionKind.musicNext:
      case VoiceActionKind.musicPrevious:
      case VoiceActionKind.musicPreferSource:
        return VoiceConfidence.high;
      case VoiceActionKind.musicPlayQuery:
        final q = a.musicQuery;
        if (q == null) return VoiceConfidence.medium;
        if (q.query.trim().isNotEmpty) return VoiceConfidence.high;
        return VoiceConfidence.medium;
      case VoiceActionKind.navigationAsk:
        if (NavigationVoice.looksLikeRouteRequest(a.raw) ||
            ChatIntent.isNearbyPoiQuery(a.raw)) {
          return VoiceConfidence.high;
        }
        return VoiceConfidence.medium;
      case VoiceActionKind.musicPlay:
      case VoiceActionKind.musicPlayPause:
      case VoiceActionKind.musicOpen:
        return VoiceConfidence.medium;
      case VoiceActionKind.openScreen:
        return CarsoulCommandRegistry.matchOpenOrAction(a.raw) != null
            ? VoiceConfidence.high
            : VoiceConfidence.medium;
      default:
        return VoiceConfidence.medium;
    }
  }
}
