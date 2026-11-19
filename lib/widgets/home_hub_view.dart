import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/car_document.dart';
import '../providers/map_provider_settings.dart';
import '../services/avatar_manager.dart';
import '../services/car_soul_presence.dart';
import '../services/car_voice_wave.dart';
import '../services/document_scan_service.dart';
import '../services/music_player_ui.dart';
import '../services/my_garage_activity_service.dart';
import '../services/now_playing_media_service.dart';
import '../ui/hub_theme.dart';
import '../utils/constants.dart';
import 'document_scan_flow.dart';
import 'map_music_mini_player.dart';
import 'mood_car_illustration.dart';

/// Горизонтальный inset секций Карта/Экономика и карточки сообщения.
const double _kHubSideInset = 18;

/// Приветствие на Home — делегирует в [CarSoulPresence] (факты + настроение).
String hubGreetingForMood(String moodKey, String carName) {
  return CarSoulPresence.hubMessage(
    carName: carName,
    moodKey: moodKey,
    female: true,
    neglectedDays: 0,
    drivenToday: false,
    overdueCount: 0,
    daysTogether: 0,
    towAlert: false,
    batteryAlert: false,
    voltageV: null,
    ignitionOn: null,
    statusLine: '',
  );
}

class HomeHubView extends StatelessWidget {
  const HomeHubView({
    super.key,
    required this.carId,
    required this.carName,
    required this.moodKey,
    required this.moodLabel,
    required this.messageText,
    required this.feelingText,
    required this.alertText,
    required this.speedKmh,
    required this.voltageV,
    required this.ignitionOn,
    required this.statusLine,
    required this.onOpenChat,
    required this.onVoiceReply,
    required this.onVoiceDialogueTap,
    this.voiceDialogueActive = false,
    required this.onSendText,
    required this.onOpenAchievements,
    required this.onOpenMap,
    required this.onOpenService,
    required this.onOpenHistory,
    required this.onOpenTripHistory,
    required this.onOpenEconomy,
    required this.onEconomySave,
    required this.onDocuments,
    required this.onGarage,
    required this.chatOpen,
    required this.onStartStop,
    this.extraTexts = const <String>[],
    this.onAlertTap,
    this.showCloseDay = false,
    this.onCloseDay,
    this.odometerLabel,
    this.onOdometerTap,
    this.tourChatKey,
    this.tourCarKey,
    this.tourWaveKey,
    this.tourComposerKey,
    this.tourPlusKey,
    this.tourDockKey,
    this.tourMapKey,
    this.tourServiceKey,
    this.tourHistoryKey,
    this.tourEconomyKey,
    this.musicSnapshot,
    this.onMusicPlayPause,
    this.onMusicNext,
    this.onMusicPrev,
    this.onMusicSeek,
    this.onMusicClose,
  });

  final int carId;
  final String carName;
  final String moodKey;
  final String moodLabel;
  final String messageText;
  /// Пояснение настроения (из достижений) — чередуется с [messageText].
  final String feelingText;
  /// Доп. короткие факты (итог дня, документы, событие) — тоже в ротации.
  final List<String> extraTexts;
  final String? alertText;
  /// Тап по аларму в строке телематики (карта при буксировке / чат).
  final VoidCallback? onAlertTap;
  /// Вечернее окно и день ещё не закрыт — показать кнопку «Закрыть день».
  final bool showCloseDay;
  final VoidCallback? onCloseDay;
  /// Без телематики: пробег вместо скорости; тап — ввести пробег в чате.
  final String? odometerLabel;
  final VoidCallback? onOdometerTap;
  /// Ключи подсветки обучения.
  final GlobalKey? tourChatKey;
  final GlobalKey? tourCarKey;
  final GlobalKey? tourWaveKey;
  final GlobalKey? tourComposerKey;
  final GlobalKey? tourPlusKey;
  final GlobalKey? tourDockKey;
  final GlobalKey? tourMapKey;
  final GlobalKey? tourServiceKey;
  final GlobalKey? tourHistoryKey;
  final GlobalKey? tourEconomyKey;

  /// Общий мини-плеер (как на карте); крестик закрывает везде.
  final NowPlayingSnapshot? musicSnapshot;
  final VoidCallback? onMusicPlayPause;
  final VoidCallback? onMusicNext;
  final VoidCallback? onMusicPrev;
  final ValueChanged<int>? onMusicSeek;
  final VoidCallback? onMusicClose;
  final double? speedKmh;
  final double? voltageV;
  final bool? ignitionOn;
  final String statusLine;
  final VoidCallback onOpenChat;
  final VoidCallback onVoiceReply;
  /// То же, что кнопка голосового вызова в чате: нажатие вкл/выкл.
  final VoidCallback onVoiceDialogueTap;
  final bool voiceDialogueActive;
  final ValueChanged<String> onSendText;
  final VoidCallback onOpenAchievements;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenService;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenTripHistory;
  final VoidCallback onOpenEconomy;
  /// Меню «Давай экономить» (ОСАГО, заправки), как на вкладке экономики.
  final VoidCallback onEconomySave;
  final VoidCallback onDocuments;
  final VoidCallback onGarage;
  final bool chatOpen;
  final VoidCallback onStartStop;

  static Color _sceneColor(
    BuildContext context, {
    required String moodKey,
    required bool hasAlarm,
  }) {
    final page = HubTheme.pageOf(context);
    final hour = DateTime.now().hour;
    Color tint = const Color(0xFF8AA0B8);
    if (hasAlarm) {
      tint = HubTheme.primary;
    } else if (hour < 10) {
      tint = const Color(0xFFE7D7B8);
    } else if (moodKey == 'happy' || moodKey == 'joy' || moodKey == 'playful') {
      tint = const Color(0xFF8FBF8A);
    } else if (moodKey == 'sad' || moodKey == 'tired') {
      tint = const Color(0xFF9AA4B2);
    }
    return Color.alphaBlend(tint.withValues(alpha: 0.10), page);
  }

  @override
  Widget build(BuildContext context) {
    final alarm = (alertText ?? '').trim();
    final hasAlarm = alarm.isNotEmpty;
    final speed = speedKmh;
    final volt = voltageV;
    final name = carName.trim().isEmpty ? 'Машина' : carName.trim();
    final mood = moodLabel.isEmpty ? 'Спокойна' : moodLabel;

    return ColoredBox(
      color: _sceneColor(context, moodKey: moodKey, hasAlarm: hasAlarm),
      child: Column(
        children: [
          // Верх скроллится; сообщение всегда у кнопок секций.
          Expanded(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(_kHubSideInset, 4, _kHubSideInset, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TelematicsStrip(
                    speedLabel: speed == null ? '—' : '${speed.round()} км/ч',
                    voltageLabel:
                        volt == null ? '—' : '${volt.toStringAsFixed(1)} V',
                    statusLine:
                        statusLine.isNotEmpty ? statusLine : 'онлайн',
                    // Справа только алармы; без них — явная спокойная подпись.
                    alertText: hasAlarm ? alarm : 'предупреждений нет',
                    isAlert: hasAlarm,
                    onAlertTap: hasAlarm ? onAlertTap : null,
                    odometerLabel: odometerLabel,
                    onOdometerTap: onOdometerTap,
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final w = constraints.maxWidth;
                      final screenH = MediaQuery.sizeOf(context).height;
                      final shortScreen = screenH < 700;
                      final baseH =
                          (w * (shortScreen ? 0.38 : 0.46)).clamp(124.0, 210.0);
                      final carH = (baseH * 0.88).clamp(112.0, 188.0);
                      final drop = carH * (shortScreen ? 0.08 : 0.14);
                      return Padding(
                        padding: EdgeInsets.only(top: drop),
                        child: KeyedSubtree(
                          key: tourCarKey,
                          child: MoodCarIllustration(
                          moodKey: moodKey.isEmpty ? 'calm' : moodKey,
                          height: carH,
                          carId: carId > 0 ? carId : null,
                        ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  _MoodUnderCar(
                    moodLabel: mood,
                    moodKey: moodKey.isEmpty ? 'calm' : moodKey,
                  ),
                  const SizedBox(height: 10),
                  KeyedSubtree(
                    key: tourWaveKey,
                    child: _HubVoiceWave(
                      onTap: onVoiceDialogueTap,
                      voiceDialogueActive: voiceDialogueActive,
                      moodKey: moodKey,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              _kHubSideInset,
              4,
              _kHubSideInset,
              8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (musicSnapshot != null &&
                    MusicPlayerUi.instance.visible &&
                    musicSnapshot!.showPlayer &&
                    onMusicPlayPause != null &&
                    onMusicNext != null &&
                    onMusicPrev != null &&
                    onMusicClose != null) ...[
                  _HubMusicPlayerCard(
                    snapshot: musicSnapshot!,
                    onPlayPause: onMusicPlayPause!,
                    onNext: onMusicNext!,
                    onPrev: onMusicPrev!,
                    onSeek: onMusicSeek,
                    onClose: onMusicClose!,
                  ),
                  const SizedBox(height: 8),
                ],
                Semantics(
                  label: moodLabel.isEmpty ? name : moodLabel,
                  child: KeyedSubtree(
                  key: tourChatKey,
                    child: _MessageCard(
                    label: name,
                    moodKey: moodKey.isEmpty ? 'calm' : moodKey,
                    carId: carId > 0 ? carId : null,
                    chatText: messageText,
                    feelingText: feelingText,
                    extraTexts: extraTexts,
                    alertText: hasAlarm ? alarm : '',
                    onTap: onOpenChat,
                    showCloseDay: showCloseDay && onCloseDay != null,
                    onCloseDay: onCloseDay,
                  ),
                ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              _kHubSideInset,
              0,
              _kHubSideInset,
              8,
            ),
            child: KeyedSubtree(
              key: tourComposerKey,
              child: _HubComposer(
              carName: name,
              plusKey: tourPlusKey,
              onPlus: () => _openHubPlusMenu(
                context,
                onMap: onOpenMap,
                onService: onOpenService,
                onEconomy: onOpenEconomy,
                onHistory: onOpenHistory,
                onTripHistory: onOpenTripHistory,
                onAchievements: onOpenAchievements,
                onSave: onEconomySave,
                mapKey: tourMapKey,
                serviceKey: tourServiceKey,
                economyKey: tourEconomyKey,
                historyKey: tourHistoryKey,
              ),
              onSend: onSendText,
              onMic: onVoiceReply,
              micActive: voiceDialogueActive,
            ),
            ),
          ),
          KeyedSubtree(
            key: tourDockKey,
            child: HubBottomDock(
            chatOpen: chatOpen,
            onDocuments: onDocuments,
            onStartStop: onStartStop,
            onGarage: onGarage,
          ),
          ),
        ],
      ),
    );
  }
}

class _HubMusicPlayerCard extends StatelessWidget {
  const _HubMusicPlayerCard({
    required this.snapshot,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrev,
    required this.onClose,
    this.onSeek,
  });

  final NowPlayingSnapshot snapshot;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final VoidCallback onClose;
  final ValueChanged<int>? onSeek;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: HubTheme.panelRadius,
      elevation: 0,
      child: Container(
        decoration: BoxDecoration(
          color: HubTheme.panelOf(context),
          borderRadius: HubTheme.panelRadius,
          boxShadow: HubTheme.softShadowOf(context),
        ),
        padding: const EdgeInsets.fromLTRB(8, 4, 4, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: MapMusicMiniPlayer(
                snapshot: snapshot,
                onPlayPause: onPlayPause,
                onNext: onNext,
                onPrev: onPrev,
                onSeek: onSeek,
              ),
            ),
            IconButton(
              tooltip: 'Выключить музыку',
              onPressed: onClose,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              icon: Icon(
                Icons.close_rounded,
                color: HubTheme.mutedTextOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HubBottomDock extends StatelessWidget {
  const HubBottomDock({
    super.key,
    required this.chatOpen,
    required this.onDocuments,
    required this.onStartStop,
    required this.onGarage,
  });

  final bool chatOpen;
  final VoidCallback onDocuments;
  final VoidCallback onStartStop;
  final VoidCallback onGarage;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HubTheme.pageOf(context),
      elevation: 0,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(_kHubSideInset, 8, _kHubSideInset, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: _CapsuleAction(
                  icon: Icons.folder_outlined,
                  label: 'Всё под рукой',
                  onTap: onDocuments,
                ),
              ),
              const SizedBox(width: 8),
              _StartStopButton(chatOpen: chatOpen, onTap: onStartStop),
              const SizedBox(width: 8),
              Expanded(
                child: ValueListenableBuilder<int>(
                  valueListenable: MyGarageActivityService.badgeCount,
                  builder: (context, garageBadge, _) {
                    return Badge(
                      isLabelVisible: garageBadge > 0,
                      label: Text(garageBadge > 3 ? '3+' : '$garageBadge'),
                      offset: const Offset(-4, 4),
                      child: _CapsuleAction(
                        icon: Icons.garage_outlined,
                        label: 'Мой гараж',
                        onTap: onGarage,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Настроение под картинкой машины.
class _MoodUnderCar extends StatelessWidget {
  const _MoodUnderCar({
    required this.moodLabel,
    required this.moodKey,
  });

  final String moodLabel;
  final String moodKey;

  static IconData iconForMood(String moodKey) {
    switch (moodKey.trim().toLowerCase()) {
      case 'joyful':
      case 'happy':
      case 'joy':
      case 'playful':
        return Icons.sentiment_very_satisfied_outlined;
      case 'alert':
        return Icons.warning_amber_rounded;
      case 'tired':
        return Icons.sentiment_dissatisfied_outlined;
      case 'sleepy':
        return Icons.bedtime_outlined;
      case 'sad':
        return Icons.cloud_outlined;
      case 'calm':
      default:
        return Icons.spa_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAlertMood = moodKey.trim().toLowerCase() == 'alert';
    final badgeColor = isAlertMood ? HubTheme.primary : HubTheme.textOf(context);
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: HubTheme.panelOf(context).withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: HubTheme.hairlineOf(context)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              iconForMood(moodKey),
              size: 16,
              color: isAlertMood ? HubTheme.primary : HubTheme.mutedTextOf(context),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 420),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) {
                  return Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      ...previousChildren,
                      if (currentChild != null) currentChild,
                    ],
                  );
                },
                child: Text(
                  moodLabel,
                  key: ValueKey(moodLabel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                    letterSpacing: -0.05,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusHintRow extends StatelessWidget {
  const _StatusHintRow({
    required this.text,
    required this.isAlert,
  });

  final String text;
  final bool isAlert;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: isAlert ? HubTheme.primary : const Color(0xFF2E7D32),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              child: Text(
                text,
                key: ValueKey(text),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isAlert ? HubTheme.primary : HubTheme.mutedTextOf(context),
                  fontSize: 12.5,
                  fontWeight: isAlert ? FontWeight.w500 : FontWeight.w400,
                  height: 1.25,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TelematicsStrip extends StatelessWidget {
  const _TelematicsStrip({
    required this.speedLabel,
    required this.voltageLabel,
    required this.statusLine,
    required this.alertText,
    required this.isAlert,
    this.onAlertTap,
    this.odometerLabel,
    this.onOdometerTap,
  });

  final String speedLabel;
  final String voltageLabel;
  final String statusLine;
  final String alertText;
  final bool isAlert;
  final VoidCallback? onAlertTap;
  final String? odometerLabel;
  final VoidCallback? onOdometerTap;

  @override
  Widget build(BuildContext context) {
    final panel = HubTheme.panelOf(context);
    final muted = HubTheme.mutedTextOf(context);
    final odo = (odometerLabel ?? '').trim();
    final firstMetric = odo.isNotEmpty
        ? InkWell(
            onTap: onOdometerTap,
            borderRadius: BorderRadius.circular(8),
            child: _Metric(icon: Icons.route_outlined, value: odo),
          )
        : _Metric(icon: Icons.speed_outlined, value: speedLabel);
    return Material(
      color: panel,
      elevation: 0,
      borderRadius: BorderRadius.circular(999),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isAlert
                ? HubTheme.primary.withValues(alpha: 0.25)
                : HubTheme.hairlineOf(context),
          ),
          boxShadow: HubTheme.softShadowOf(context),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Иконка + значение без подписей; справа — предупреждение (~2 строки).
              Flexible(
                flex: 5,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      firstMetric,
                      const SizedBox(width: 10),
                      _Metric(icon: Icons.bolt_outlined, value: voltageLabel),
                      const SizedBox(width: 10),
                      _Metric(icon: Icons.sensors_outlined, value: statusLine),
                    ],
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: muted.withValues(alpha: 0.2),
              ),
              Expanded(
                flex: 4,
                child: InkWell(
                  onTap: onAlertTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: isAlert ? HubTheme.primary : HubTheme.statusOk,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 380),
                          child: Text(
                            alertText,
                            key: ValueKey(alertText),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isAlert ? HubTheme.primary : muted,
                              fontSize: 11.5,
                              fontWeight: isAlert ? FontWeight.w600 : FontWeight.w400,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                      if (onAlertTap != null)
                        const Icon(Icons.chevron_right, size: 16, color: HubTheme.primary),
                    ],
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

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.value,
  });

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: muted),
        const SizedBox(width: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 12,
            letterSpacing: -0.1,
            color: text,
            height: 1.1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _MessageCard extends StatefulWidget {
  const _MessageCard({
    required this.label,
    required this.moodKey,
    required this.carId,
    required this.chatText,
    required this.feelingText,
    required this.onTap,
    this.extraTexts = const <String>[],
    this.alertText = '',
    this.showCloseDay = false,
    this.onCloseDay,
  });

  final String label;
  final String moodKey;
  final int? carId;
  final String chatText;
  final String feelingText;
  final List<String> extraTexts;
  final String alertText;
  final VoidCallback onTap;
  final bool showCloseDay;
  final VoidCallback? onCloseDay;

  @override
  State<_MessageCard> createState() => _MessageCardState();
}

class _MessageCardState extends State<_MessageCard> {
  /// Критика → последнее сообщение чата → настроение → факты.
  /// Ротация реже, когда на экране живой ответ из диалога.
  static const _rotateIdle = Duration(minutes: 1);
  static const _rotateAfterChat = Duration(minutes: 4);
  Timer? _timer;
  int _index = 0;
  DateTime? _preferChatUntil;

  @override
  void initState() {
    super.initState();
    _armTimer();
  }

  @override
  void didUpdateWidget(covariant _MessageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final chatChanged =
        oldWidget.chatText.trim() != widget.chatText.trim() &&
            widget.chatText.trim().isNotEmpty;
    final alertChanged =
        oldWidget.alertText.trim() != widget.alertText.trim() &&
            widget.alertText.trim().isNotEmpty;
    if (oldWidget.feelingText != widget.feelingText ||
        chatChanged ||
        alertChanged ||
        oldWidget.alertText != widget.alertText ||
        oldWidget.chatText != widget.chatText ||
        !_sameList(oldWidget.extraTexts, widget.extraTexts)) {
      if (alertChanged) {
        _index = 0;
        _preferChatUntil = null;
      } else if (chatChanged) {
        _preferChatUntil = DateTime.now().add(_rotateAfterChat);
        final texts = _texts;
        final chat = widget.chatText.trim();
        final i = texts.indexWhere((t) => t == chat);
        if (i >= 0) _index = i;
      }
      _armTimer();
    }
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Уникальные непустые тексты в порядке приоритета.
  List<String> get _texts {
    final out = <String>[];
    void add(String s) {
      final t = s.trim();
      if (t.isNotEmpty && !out.contains(t)) out.add(t);
    }
    add(widget.alertText);
    // Живой диалог выше «общего настроения» — иначе сутками висит feeling.
    add(widget.chatText);
    add(widget.feelingText);
    for (final e in widget.extraTexts) {
      add(e);
    }
    return out;
  }

  void _armTimer() {
    _timer?.cancel();
    final texts = _texts;
    if (_index >= texts.length) _index = 0;
    if (texts.length < 2) return;
    final preferChat = _preferChatUntil != null &&
        DateTime.now().isBefore(_preferChatUntil!);
    final every = preferChat ? _rotateAfterChat : _rotateIdle;
    _timer = Timer.periodic(every, (_) {
      if (!mounted) return;
      final n = _texts.length;
      if (n < 2) return;
      // Пока держим свежий ответ чата — не уходим на feeling.
      final until = _preferChatUntil;
      if (until != null && DateTime.now().isBefore(until)) {
        final chat = widget.chatText.trim();
        if (chat.isNotEmpty) {
          final i = _texts.indexWhere((t) => t == chat);
          if (i >= 0 && _index != i) {
            setState(() => _index = i);
          }
          return;
        }
      }
      setState(() => _index = (_index + 1) % n);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _displayText {
    final texts = _texts;
    if (texts.isEmpty) return '';
    return texts[_index < texts.length ? _index : 0];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = _displayText;
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: HubTheme.panelRadius,
      elevation: 0,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: HubTheme.panelRadius,
          boxShadow: HubTheme.softShadowOf(context),
          color: HubTheme.panelOf(context),
        ),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 340;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: widget.onTap,
                    borderRadius: BorderRadius.circular(10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ChatStyleAvatarCircle(
                          moodKey: widget.moodKey,
                          carId: widget.carId,
                          size: narrow ? 40 : 46,
                        ),
                        SizedBox(width: narrow ? 8 : 10),
                        Expanded(
                          child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: HubTheme.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: narrow ? 14 : 15,
                          ),
                        ),
                        const SizedBox(height: 6),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 520),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          layoutBuilder: (currentChild, previousChildren) {
                            return Stack(
                              alignment: Alignment.topLeft,
                              children: <Widget>[
                                ...previousChildren,
                                if (currentChild != null) currentChild,
                              ],
                            );
                          },
                          transitionBuilder: (child, anim) {
                            return FadeTransition(
                              opacity: anim,
                              child: child,
                            );
                          },
                          child: Text(
                            text,
                            key: ValueKey(text),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.35,
                              fontSize: narrow ? 13 : 14.5,
                              color: HubTheme.textOf(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.showCloseDay && widget.onCloseDay != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Material(
                        color: HubTheme.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          onTap: widget.onCloseDay,
                          borderRadius: BorderRadius.circular(999),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.nightlight_round,
                                    size: 15, color: HubTheme.primary),
                                SizedBox(width: 6),
                                Text(
                                  'Закрыть день',
                                  style: TextStyle(
                                    color: HubTheme.primary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Меню «+»: существующие разделы, сверху «Сканировать».
void _openHubPlusMenu(
  BuildContext context, {
  required VoidCallback onMap,
  required VoidCallback onService,
  required VoidCallback onEconomy,
  required VoidCallback onHistory,
  required VoidCallback onTripHistory,
  required VoidCallback onAchievements,
  required VoidCallback onSave,
  GlobalKey? mapKey,
  GlobalKey? serviceKey,
  GlobalKey? economyKey,
  GlobalKey? historyKey,
}) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    builder: (ctx) {
      Future<void> go(VoidCallback action) async {
        Navigator.of(ctx).pop();
        action();
      }

      Widget row({
        Key? key,
        required IconData icon,
        required String label,
        required VoidCallback onTap,
      }) {
        return ListTile(
          key: key,
          leading: Icon(icon, color: HubTheme.primary),
          title: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
              color: HubTheme.textOf(ctx),
            ),
          ),
          trailing: Icon(Icons.chevron_right, color: HubTheme.mutedTextOf(ctx)),
          onTap: () => go(onTap),
        );
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row(
              icon: Icons.document_scanner_outlined,
              label: 'Сканировать',
              onTap: () => unawaited(_pickScanKind(context)),
            ),
            row(
              icon: Icons.savings_outlined,
              label: 'Давай экономить',
              onTap: onSave,
            ),
            row(
              icon: Icons.emoji_events_outlined,
              label: 'Достижения',
              onTap: onAchievements,
            ),
            row(
              key: historyKey,
              icon: Icons.history_outlined,
              label: 'История ремонтов',
              onTap: onHistory,
            ),
            row(
              icon: Icons.route_outlined,
              label: 'История поездок',
              onTap: onTripHistory,
            ),
            row(
              key: economyKey,
              icon: Icons.account_balance_wallet_outlined,
              label: 'Экономика',
              onTap: onEconomy,
            ),
            row(
              key: serviceKey,
              icon: Icons.build_outlined,
              label: 'Сервис',
              onTap: onService,
            ),
            row(
              key: mapKey,
              icon: Icons.map_outlined,
              label: 'Карта',
              onTap: onMap,
            ),
          ],
        ),
      );
    },
  );
}

Future<void> _pickScanKind(BuildContext context) async {
  final kind = await showModalBottomSheet<DocumentScanKind>(
    context: context,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text(
              'Чек',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: HubTheme.textOf(ctx),
              ),
            ),
            onTap: () => Navigator.of(ctx).pop(DocumentScanKind.fuelReceipt),
          ),
          ListTile(
            leading: const Icon(Icons.assignment_outlined),
            title: Text(
              'Заказ-наряд',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: HubTheme.textOf(ctx),
              ),
            ),
            onTap: () => Navigator.of(ctx).pop(DocumentScanKind.workOrder),
          ),
        ],
      ),
    ),
  );
  if (kind == null || !context.mounted) return;
  await showDocumentScanFlow(context: context, kind: kind);
}

/// «Ласточка» → «ласточку» для «Спроси …».
String _carNameAccusative(String raw) {
  final name = raw.trim();
  if (name.isEmpty) return 'машину';
  if (name == name.toUpperCase() && RegExp(r'[A-ZА-Я0-9]').hasMatch(name)) {
    return name.toLowerCase();
  }
  final last = name.substring(name.length - 1).toLowerCase();
  final stem = name.substring(0, name.length - 1);
  // «о», «е», «и» уже звучат в винительном: «Порше», «Такси».
  const keep = {'о', 'е', 'ё', 'э', 'и', 'у', 'ы', 'ю'};
  if (keep.contains(last)) return name.toLowerCase();
  final ending = switch (last) {
    'а' => 'у',
    'я' => 'ю',
    'й' || 'ь' => 'я',
    // Согласную не отбрасывать: «Беляш» → «беляша», не «беляа».
    _ => '$lastа',
  };
  return (stem + ending).toLowerCase();
}

/// Винительный падеж с заглавной буквы для подсказки «Спроси …».
String _carNameAccusativeHint(String raw) {
  final acc = _carNameAccusative(raw);
  if (acc.isEmpty) return acc;
  return acc[0].toUpperCase() + acc.substring(1);
}

class _HubComposer extends StatefulWidget {
  const _HubComposer({
    required this.carName,
    required this.onPlus,
    required this.onSend,
    required this.onMic,
    this.micActive = false,
    this.plusKey,
  });

  final String carName;
  final GlobalKey? plusKey;
  final VoidCallback onPlus;
  final ValueChanged<String> onSend;
  final VoidCallback onMic;
  final bool micActive;

  @override
  State<_HubComposer> createState() => _HubComposerState();
}

class _HubComposerState extends State<_HubComposer> {
  final _controller = TextEditingController();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final next = _controller.text.trim().isNotEmpty;
    if (next != _hasText && mounted) setState(() => _hasText = next);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) {
    final hint = 'Спроси ${_carNameAccusativeHint(widget.carName)}...';
    const noBorder = InputBorder.none;
    final buttonsOnRight =
        context.watch<MapProviderSettings>().mapCarMeFabOnRight;
    final plusButton = IconButton(
      key: widget.plusKey,
      tooltip: 'Ещё',
      onPressed: widget.onPlus,
      icon: const Icon(Icons.add_rounded),
      color: HubTheme.textOf(context),
    );
    final voiceButton = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
      child: _hasText
          ? IconButton(
              key: const ValueKey('send'),
              tooltip: 'Отправить',
              onPressed: _submit,
              icon: const Icon(Icons.send_rounded),
              color: HubTheme.primary,
            )
          : IconButton(
              key: const ValueKey('mic'),
              tooltip: widget.micActive
                  ? 'Выключить голосовой разговор'
                  : 'Голосовой разговор',
              onPressed: widget.onMic,
              icon: const Icon(Icons.mic_none_rounded),
              color: widget.micActive
                  ? HubTheme.primary
                  : HubTheme.textOf(context),
            ),
    );
    // Справа: микрофон, крайний — плюс. Слева зеркально: крайний плюс, затем микрофон.
    final sideButtons = buttonsOnRight
        ? <Widget>[voiceButton, plusButton]
        : <Widget>[plusButton, voiceButton];
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: BorderRadius.circular(28),
      elevation: 0,
      child: Container(
        decoration: BoxDecoration(
          color: HubTheme.panelOf(context),
          borderRadius: BorderRadius.circular(28),
          boxShadow: HubTheme.softShadowOf(context),
        ),
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 0),
        child: Row(
          children: [
            if (!buttonsOnRight) ...sideButtons,
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: TextStyle(
                    color: HubTheme.secondaryText.withValues(alpha: 0.55),
                    fontWeight: FontWeight.w400,
                    fontSize: 15,
                  ),
                  filled: false,
                  border: noBorder,
                  enabledBorder: noBorder,
                  focusedBorder: noBorder,
                  disabledBorder: noBorder,
                  errorBorder: noBorder,
                  focusedErrorBorder: noBorder,
                  isDense: true,
                  contentPadding: EdgeInsets.fromLTRB(
                    buttonsOnRight ? 16 : 8,
                    5,
                    buttonsOnRight ? 8 : 16,
                    5,
                  ),
                ),
              ),
            ),
            if (buttonsOnRight) ...sideButtons,
          ],
        ),
      ),
    );
  }
}

/// Живая волна голоса под настроением машины (6 состояний по референсу).
class _HubVoiceWave extends StatefulWidget {
  const _HubVoiceWave({
    required this.onTap,
    this.voiceDialogueActive = false,
    this.moodKey = 'calm',
  });

  final VoidCallback onTap;
  final bool voiceDialogueActive;
  final String moodKey;

  @override
  State<_HubVoiceWave> createState() => _HubVoiceWaveState();
}

class _HubVoiceWaveState extends State<_HubVoiceWave>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration? _lastElapsed;
  /// Непрерывная фаза в оборотах (без % 1.0 — нецелые множители в волне не рвут цикл).
  double _phaseTurns = 0;
  double _smoothLevel = 0.22;

  @override
  void initState() {
    super.initState();
    CarVoiceWave.instance.addListener(_onVoice);
    _ticker = createTicker(_onFrame)..start();
  }

  void _onFrame(Duration elapsed) {
    if (!mounted) return;
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    final dt = prev == null
        ? 0.016
        : (elapsed - prev).inMicroseconds / 1000000.0;
    final clampedDt = dt.clamp(0.0, 0.05);

    final voice = CarVoiceWave.instance;
    // Оборотов в секунду — плавное движение без рывков.
    var turnsPerSec = switch (voice.phase) {
      CarVoiceWavePhase.speaking => 0.72,
      CarVoiceWavePhase.listening => 0.58,
      CarVoiceWavePhase.thinking => 0.45,
      CarVoiceWavePhase.error => 0.22,
      CarVoiceWavePhase.idle => 0.28,
    };
    if (widget.moodKey != 'calm' &&
        widget.moodKey != 'neutral' &&
        voice.phase == CarVoiceWavePhase.idle) {
      turnsPerSec *= 1.18;
    }
    _phaseTurns += clampedDt * turnsPerSec;

    final target = voice.level;
    final lerp = (clampedDt * 8.5).clamp(0.05, 0.28);
    _smoothLevel += (target - _smoothLevel) * lerp;
    setState(() {});
  }

  void _onVoice() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    CarVoiceWave.instance.removeListener(_onVoice);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final voice = CarVoiceWave.instance;
    final label = widget.voiceDialogueActive
        ? 'Голосовой вызов включён. Нажмите, чтобы выключить'
        : 'Голосовой вызов. Нажмите, чтобы начать';
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (widget.voiceDialogueActive) {
            HapticFeedback.mediumImpact();
          }
          widget.onTap();
        },
        child: SizedBox(
          height: 64,
          width: double.infinity,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _WavePainter(
                t: _phaseTurns,
                level: _smoothLevel,
                phase: voice.phase,
                moodKey: widget.moodKey,
                voiceDialogueActive: widget.voiceDialogueActive,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.t,
    required this.level,
    required this.phase,
    required this.moodKey,
    this.voiceDialogueActive = false,
  });

  final double t;
  final double level;
  final CarVoiceWavePhase phase;
  final String moodKey;
  final bool voiceDialogueActive;

  CarVoiceWavePhase get _drawPhase {
    if (voiceDialogueActive && phase == CarVoiceWavePhase.idle) {
      return CarVoiceWavePhase.listening;
    }
    return phase;
  }

  static const _redBright = Color(0xFFE31B23);
  static const _redDeep = Color(0xFFB10810);
  static const _redSoft = Color(0xFFFF6B6B);
  static const _smoke = Color(0xFF8C7E80);

  @override
  void paint(Canvas canvas, Size size) {
    switch (_drawPhase) {
      case CarVoiceWavePhase.speaking:
        _paintSpeakingBars(canvas, size);
      case CarVoiceWavePhase.listening:
        _paintListeningWave(canvas, size);
      case CarVoiceWavePhase.thinking:
        _paintRibbonWave(canvas, size, mode: _RibbonMode.thinking);
      case CarVoiceWavePhase.error:
        _paintRibbonWave(canvas, size, mode: _RibbonMode.error);
      case CarVoiceWavePhase.idle:
        final emotional = moodKey.isNotEmpty &&
            moodKey != 'calm' &&
            moodKey != 'neutral';
        _paintRibbonWave(
          canvas,
          size,
          mode: emotional ? _RibbonMode.mood : _RibbonMode.idle,
        );
    }
  }

  /// Речь автомобиля: плавные вертикальные капсулы (стиль голосового ИИ).
  void _paintSpeakingBars(Canvas canvas, Size size) {
    const count = 13;
    final midY = size.height / 2;
    final usableW = size.width * 0.68;
    final startX = (size.width - usableW) / 2;
    final step = usableW / (count - 1);
    final barW = (step * 0.42).clamp(3.6, 5.6);
    final omega = t * math.pi * 2;
    final energy = (0.48 + level * 0.52).clamp(0.42, 1.0);

    final glowPaint = Paint()
      ..color = _redBright.withValues(alpha: 0.14 * energy)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, midY),
        width: usableW * 0.58,
        height: size.height * 0.65 * energy,
      ),
      glowPaint,
    );

    for (var i = 0; i < count; i++) {
      final norm = (i / (count - 1)) * 2 - 1;
      final bell = math.exp(-norm * norm * 2.4);
      final w1 = math.sin(omega * 2.0 + i * 0.52);
      final w2 = math.sin(omega * 1.0 - i * 0.38);
      final wave = 0.66 + 0.22 * w1 + 0.12 * w2;
      final minH = barW * 1.35;
      final maxH = size.height * 0.78;
      final h = (maxH * bell * wave * energy).clamp(minH, maxH);
      final x = startX + i * step;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, midY), width: barW, height: h),
        Radius.circular(barW),
      );
      final alpha = (0.32 + 0.68 * bell).clamp(0.28, 1.0);
      final barPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _redSoft.withValues(alpha: alpha * 0.92),
            _redBright.withValues(alpha: alpha),
            _redDeep.withValues(alpha: alpha * 0.95),
          ],
        ).createShader(rect.outerRect);
      canvas.drawRRect(rect, barPaint);
    }
  }

  /// Речь пользователя: частая живая осциллограмма с полупрозрачными шлейфами.
  void _paintListeningWave(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final phaseShift = t * math.pi * 2 * 4;
    final amp = size.height * (0.16 + 0.30 * level);

    final glow = Paint()
      ..color = _redBright.withValues(alpha: 0.14)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.48, midY),
        width: size.width * 0.55,
        height: amp * 2.1,
      ),
      glow,
    );

    void drawOsc({
      required double freq,
      required double speed,
      required double scale,
      required double stroke,
      required double alpha,
      required bool fill,
    }) {
      const steps = 72;
      final path = Path();
      final fillPath = Path();
      for (var i = 0; i <= steps; i++) {
        final u = i / steps;
        final x = size.width * (0.08 + 0.84 * u);
        final centered = (u - 0.47) / 0.42;
        final env = math.exp(-centered * centered * 2.6);
        final carrier = math.sin(u * math.pi * 2 * freq + phaseShift * speed);
        final mod = 0.65 + 0.35 * math.cos(u * math.pi * 5 - phaseShift * 0.7);
        final y = midY - amp * scale * env * carrier * mod;
        if (i == 0) {
          path.moveTo(x, y);
          fillPath.moveTo(x, midY);
          fillPath.lineTo(x, y);
        } else {
          path.lineTo(x, y);
          fillPath.lineTo(x, y);
        }
      }
      fillPath.lineTo(size.width * 0.92, midY);
      fillPath.close();

      final bounds = Offset.zero & size;
      if (fill) {
        canvas.drawPath(
          fillPath,
          Paint()
            ..shader = LinearGradient(
              colors: [
                _redBright.withValues(alpha: 0),
                _redBright.withValues(alpha: alpha * 0.38),
                _smoke.withValues(alpha: alpha * 0.18),
                _smoke.withValues(alpha: 0),
              ],
              stops: const [0.08, 0.45, 0.75, 0.94],
            ).createShader(bounds),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [
              _redBright.withValues(alpha: 0),
              _redBright.withValues(alpha: alpha),
              _redDeep.withValues(alpha: alpha * 0.9),
              _smoke.withValues(alpha: alpha * 0.45),
              _smoke.withValues(alpha: 0),
            ],
            stops: const [0.06, 0.38, 0.56, 0.78, 0.94],
          ).createShader(bounds),
      );
    }

    drawOsc(
      freq: 6.5,
      speed: -0.8,
      scale: 0.72,
      stroke: 1.3,
      alpha: 0.36,
      fill: true,
    );
    drawOsc(
      freq: 8.0,
      speed: 1.25,
      scale: 0.88,
      stroke: 1.6,
      alpha: 0.52,
      fill: true,
    );
    drawOsc(
      freq: 7.2,
      speed: 1.0,
      scale: 1.0,
      stroke: 2.4,
      alpha: 0.95,
      fill: false,
    );
  }

  /// Многослойные шёлковые волны: ожидание, мышление, ошибка, эмоция.
  void _paintRibbonWave(
    Canvas canvas,
    Size size, {
    required _RibbonMode mode,
  }) {
    final midY = size.height / 2;
    final w = size.width;
    final phaseShift = t * math.pi * 2;
    final breathe = 0.22 * level.clamp(0.0, 1.0);
    final (ampScale, speed, peaks, errFlat) = switch (mode) {
      _RibbonMode.idle => (0.28 + breathe, 1.15, 1.75, false),
      _RibbonMode.thinking => (0.33 + breathe * 0.6, 2.15, 2.2, false),
      _RibbonMode.error => (0.11, 0.5, 1.4, true),
      _RibbonMode.mood => (0.40 + breathe * 0.5, 1.45, 2.5, false),
    };
    final maxAmp = size.height * ampScale;
    final bounds = Offset.zero & size;

    if (!errFlat) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.46, midY),
          width: w * 0.52,
          height: maxAmp * 2.2,
        ),
        Paint()
          ..color = _redBright.withValues(
            alpha: mode == _RibbonMode.mood ? 0.16 : 0.11,
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }

    double sample(double u, double shift, double freqMul, double heightMul) {
      final edge = math.sin(u * math.pi).clamp(0.0, 1.0);
      final env = math.pow(edge, 1.7).toDouble();
      final w1 = math.sin((u * peaks * freqMul * math.pi * 2) + shift);
      final w2 = 0.45 * math.cos((u * (peaks + 1.1) * math.pi * 2) - shift * 0.7);
      return midY - maxAmp * heightMul * env * (w1 + w2) * 0.72;
    }

    void drawLayer({
      required double shift,
      required double freqMul,
      required double heightMul,
      required double stroke,
      required double fillAlpha,
      required double strokeAlpha,
    }) {
      final steps = mode == _RibbonMode.idle ? 56 : 72;
      final line = Path();
      final ribbon = Path();
      for (var i = 0; i <= steps; i++) {
        final u = i / steps;
        final x = w * (0.06 + 0.88 * u);
        final y = sample(u, shift, freqMul, heightMul);
        if (i == 0) {
          line.moveTo(x, y);
          ribbon.moveTo(x, midY);
          ribbon.lineTo(x, y);
        } else {
          line.lineTo(x, y);
          ribbon.lineTo(x, y);
        }
      }
      for (var i = steps; i >= 0; i--) {
        final u = i / steps;
        final x = w * (0.06 + 0.88 * u);
        final y = sample(u, shift + 0.55, freqMul, heightMul * 0.38);
        ribbon.lineTo(x, y);
      }
      ribbon.close();

      canvas.drawPath(
        ribbon,
        Paint()
          ..shader = LinearGradient(
            colors: [
              _redBright.withValues(alpha: 0),
              _redBright.withValues(alpha: fillAlpha),
              _smoke.withValues(alpha: fillAlpha * 0.75),
              _smoke.withValues(alpha: 0),
            ],
            stops: const [0.06, 0.42, 0.74, 0.94],
          ).createShader(bounds),
      );

      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [
              _redBright.withValues(alpha: 0),
              _redBright.withValues(alpha: strokeAlpha),
              _redDeep.withValues(alpha: strokeAlpha),
              _smoke.withValues(alpha: strokeAlpha * 0.65),
              _smoke.withValues(alpha: 0),
            ],
            stops: const [0.06, 0.36, 0.55, 0.78, 0.94],
          ).createShader(bounds),
      );
    }

    final s = phaseShift * speed;
    drawLayer(
      shift: s - 0.9,
      freqMul: 1.08,
      heightMul: 1.05,
      stroke: 1.1,
      fillAlpha: 0.14,
      strokeAlpha: 0.28,
    );
    drawLayer(
      shift: -s * 0.75 + 0.6,
      freqMul: 0.94,
      heightMul: 0.82,
      stroke: 1.4,
      fillAlpha: 0.20,
      strokeAlpha: 0.48,
    );
    drawLayer(
      shift: s,
      freqMul: 1.0,
      heightMul: 0.92,
      stroke: 2.5,
      fillAlpha: 0.28,
      strokeAlpha: 0.95,
    );
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.level != level ||
      oldDelegate.phase != phase ||
      oldDelegate.moodKey != moodKey ||
      oldDelegate.voiceDialogueActive != voiceDialogueActive;
}

enum _RibbonMode { idle, thinking, error, mood }

/// То же окно сообщения, что на главной: аватар, имя и последний текст.
/// В меню команд оно закреплено сверху и обновляется сразу.
class HubChatPeek extends StatelessWidget {
  const HubChatPeek({
    super.key,
    required this.label,
    required this.text,
    required this.moodKey,
    required this.carId,
    this.onControlTap,
    this.onMessageTap,
    this.controlTitle = 'Голосовое или текстовое управление',
  });

  final String label;
  final String text;
  final String moodKey;
  final int? carId;

  /// Верхняя строка в той же карточке — полный чат (голос или текст).
  final VoidCallback? onControlTap;

  /// Превью последнего сообщения — тоже вход в чат (меню «Управление»).
  final VoidCallback? onMessageTap;
  final String controlTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = text.trim().isEmpty
        ? 'Ответ на команду появится здесь.'
        : text.trim();
    final radius = HubTheme.panelRadius;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: HubTheme.pageOf(context),
          borderRadius: radius,
          boxShadow: HubTheme.softShadowOf(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onControlTap != null) ...[
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onControlTap,
                  borderRadius: BorderRadius.only(
                    topLeft: radius.topLeft,
                    topRight: radius.topRight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
                    child: Row(
                      children: [
                        Icon(
                          Icons.mic_none_rounded,
                          size: 22,
                          color: HubTheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            controlTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: HubTheme.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              height: 1.25,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: HubTheme.mutedTextOf(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Divider(
                height: 1,
                thickness: 1,
                indent: 12,
                endIndent: 12,
                color: HubTheme.mutedTextOf(context).withValues(alpha: 0.2),
              ),
            ],
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onMessageTap,
                borderRadius: BorderRadius.only(
                  bottomLeft: radius.bottomLeft,
                  bottomRight: radius.bottomRight,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    onControlTap != null ? 8 : 10,
                    12,
                    10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ChatStyleAvatarCircle(
                        moodKey: moodKey.isEmpty ? 'calm' : moodKey,
                        carId: carId,
                        size: 46,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: HubTheme.primary,
                                fontWeight: FontWeight.w500,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              body,
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.32,
                                fontSize: 13.5,
                                color: HubTheme.textOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Аватар как в чате: фото → мультяшный mood → иконка машины (не mood PNG).
class _ChatStyleAvatarCircle extends StatefulWidget {
  const _ChatStyleAvatarCircle({
    required this.moodKey,
    required this.carId,
    this.size = 48,
  });

  final String moodKey;
  final int? carId;
  final double size;

  @override
  State<_ChatStyleAvatarCircle> createState() => _ChatStyleAvatarCircleState();
}

class _ChatStyleAvatarCircleState extends State<_ChatStyleAvatarCircle> {
  String? _photoPath;
  String? _cartoonPath;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _ChatStyleAvatarCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.carId != widget.carId ||
        oldWidget.moodKey != widget.moodKey) {
      _load();
    }
  }

  Future<void> _load() async {
    final carId = widget.carId;
    if (carId == null || carId <= 0) {
      if (mounted) {
        setState(() {
          _photoPath = null;
          _cartoonPath = null;
        });
      }
      return;
    }
    final token = ++_loadToken;
    String? photo;
    final prefs = await SharedPreferences.getInstance();
    final key = 'car_${carId}_${AppConstants.avatarPhotoPathSuffix}';
    final path = prefs.getString(key);
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      photo = path;
    }
    final cartoon =
        await AvatarManager.getMoodAvatarPath(carId, widget.moodKey);
    if (!mounted || token != _loadToken) return;
    setState(() {
      _photoPath = photo;
      _cartoonPath = cartoon;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cache = (widget.size * dpr).round().clamp(64, 256);
    final path = _photoPath ?? _cartoonPath;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipOval(
          child: path != null
              ? Image.file(
                  File(path),
                  key: ValueKey(path),
                  fit: BoxFit.cover,
                  width: widget.size,
                  height: widget.size,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.medium,
                  cacheWidth: cache,
                  cacheHeight: cache,
                  errorBuilder: (_, __, ___) => _iconFallback(),
                )
              : _iconFallback(),
        ),
      ),
    );
  }

  Widget _iconFallback() {
    return ColoredBox(
      color: Colors.white,
      child: Center(
        child: Icon(
          Icons.directions_car_rounded,
          size: widget.size * 0.52,
          color: HubTheme.primary,
        ),
      ),
    );
  }
}

class _SectionCell extends StatelessWidget {
  const _SectionCell({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shortScreen = MediaQuery.sizeOf(context).height < 700;
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: HubTheme.cellRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: HubTheme.cellRadius,
        child: Ink(
          height: shortScreen ? 44 : 48,
          decoration: BoxDecoration(
            color: HubTheme.panelOf(context),
            borderRadius: HubTheme.cellRadius,
            border: Border.all(color: HubTheme.hairlineOf(context)),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Container(
                  width: shortScreen ? 26 : 28,
                  height: shortScreen ? 26 : 28,
                  decoration: BoxDecoration(
                    color: HubTheme.subtleFillOf(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: HubTheme.textOf(context), size: 16),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.02,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CapsuleAction extends StatelessWidget {
  const _CapsuleAction({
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
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: HubTheme.hairlineOf(context)),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: HubTheme.mutedTextOf(context)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: HubTheme.textOf(context),
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StartStopButton extends StatelessWidget {
  const _StartStopButton({
    required this.chatOpen,
    required this.onTap,
  });

  final bool chatOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shortScreen = MediaQuery.sizeOf(context).height < 700;
    final diameter = shortScreen ? 76.0 : 86.0;
    final label = chatOpen ? 'Стоп' : 'Старт';
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: diameter,
          height: diameter,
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
                label,
                style: TextStyle(
                  color: HubTheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: shortScreen ? 17.5 : 19.5,
                  height: 1.05,
                ),
              ),
              if (chatOpen) ...[
                const SizedBox(height: 2),
                Text(
                  'на главную',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: HubTheme.mutedTextOf(context),
                    fontSize: shortScreen ? 10 : 11,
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

/// Список документов для modal sheet с Home.
List<Widget> buildDocumentKindTiles({
  required BuildContext context,
  required Map<CarDocumentKind, String> subtitles,
  required ValueChanged<CarDocumentKind> onOpen,
}) {
  return [
    for (final kind in CarDocumentKind.values)
      ListTile(
        leading: Icon(_docIcon(kind), color: HubTheme.primary),
        title: Text(kind.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: (subtitles[kind] ?? '').isEmpty
            ? null
            : Text(subtitles[kind] ?? ''),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => onOpen(kind),
      ),
  ];
}

IconData _docIcon(CarDocumentKind kind) {
  switch (kind) {
    case CarDocumentKind.osago:
    case CarDocumentKind.kasko:
      return Icons.shield_outlined;
    case CarDocumentKind.license:
      return Icons.badge_outlined;
    case CarDocumentKind.sts:
      return Icons.directions_car_outlined;
    case CarDocumentKind.pts:
      return Icons.description_outlined;
  }
}
