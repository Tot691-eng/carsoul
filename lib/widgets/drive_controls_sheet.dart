import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';
import 'home_hub_view.dart';

/// Команда в меню кнопки Старт/Стоп.
/// Список идёт сверху вниз: голосовое управление остаётся последней строкой.
class DriveControlCommand {
  const DriveControlCommand({
    required this.title,
    required this.explanation,
    required this.icon,
    required this.imageAsset,
    this.onTap,
    this.status,
    this.forAllKits = true,
    this.temperature,
    this.dismissOnTap = false,
  });

  final String title;
  final String? status;
  final String explanation;
  final IconData icon;
  final String imageAsset;

  /// Нажатие на название (для строк со шкалой — отправка команды с выбранной температурой).
  final VoidCallback? onTap;

  /// Доступна на любой комплектации. Позже сюда добавятся команды отдельных наборов.
  final bool forAllKits;

  /// Шкала 0…30 °C: только выбор цели; отправка — по onTap строки.
  final DriveTemperatureScale? temperature;

  /// Закрыть меню перед действием. Так открывается полный чат.
  final bool dismissOnTap;
}

class DriveRouteRecorderUi {
  const DriveRouteRecorderUi({
    required this.recording,
    required this.distanceLabel,
    required this.timeLabel,
  });

  final bool recording;
  final String distanceLabel;
  final String timeLabel;
}

/// Снимок меню: статус авто, запись маршрута, SOS и строки команд.
class DriveSheetSnapshot {
  const DriveSheetSnapshot({
    required this.carName,
    required this.moodKey,
    required this.carId,
    required this.chatText,
    required this.commands,
    this.onVoiceTap,
    this.recorder,
    this.onRecorderToggle,
    this.onRecorderSave,
    this.onSosTap,
  });

  final String carName;
  final String moodKey;
  final int? carId;
  final String chatText;
  final List<DriveControlCommand> commands;
  final VoidCallback? onVoiceTap;
  final DriveRouteRecorderUi? recorder;
  final VoidCallback? onRecorderToggle;
  final VoidCallback? onRecorderSave;
  final VoidCallback? onSosTap;

  static const empty = DriveSheetSnapshot(
    carName: '',
    moodKey: 'calm',
    carId: null,
    chatText: '',
    commands: <DriveControlCommand>[],
  );

  DriveSheetSnapshot copyWith({
    String? chatText,
    List<DriveControlCommand>? commands,
    DriveRouteRecorderUi? recorder,
  }) {
    return DriveSheetSnapshot(
      carName: carName,
      moodKey: moodKey,
      carId: carId,
      chatText: chatText ?? this.chatText,
      commands: commands ?? this.commands,
      onVoiceTap: onVoiceTap,
      recorder: recorder ?? this.recorder,
      onRecorderToggle: onRecorderToggle,
      onRecorderSave: onRecorderSave,
      onSosTap: onSosTap,
    );
  }
}

/// Шкала прогрева: 0…30 °C, шаг 5.
class DriveTemperatureScale {
  const DriveTemperatureScale({
    this.value = 0,
    required this.onSelected,
  });

  final int value;
  final ValueChanged<int> onSelected;

  static const int min = 0;
  static const int max = 30;
  static const int step = 5;
}

/// Одна строка как на главной Motorheart: запись GPS (~68 %) и SOS (~32 %).
class _DriveRecordSosRow extends StatelessWidget {
  const _DriveRecordSosRow({
    required this.recorder,
    required this.onRecorderToggle,
    required this.onSosTap,
  });

  final DriveRouteRecorderUi? recorder;
  final VoidCallback? onRecorderToggle;
  final VoidCallback? onSosTap;

  static const Color _sosRed = Color(0xFFB71C1C);

  @override
  Widget build(BuildContext context) {
    final rec = recorder;
    final recording = rec?.recording ?? false;
    final recordLabel = recording
        ? 'Стоп · ${rec!.timeLabel} · ${rec.distanceLabel}'
        : 'Запись маршрута';

    return Row(
      children: [
        Expanded(
          flex: 68,
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: recording
                  ? const Color(0xFF2E7D32)
                  : HubTheme.primary,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            onPressed: onRecorderToggle,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  recording ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  size: 22,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    recordLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 32,
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: _sosRed,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            ),
            onPressed: onSosTap,
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'SOS',
                  maxLines: 1,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                Text(
                  'Помощь',
                  maxLines: 1,
                  style: TextStyle(fontSize: 10),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> showDriveControlsSheet({
  required BuildContext context,
  required ValueListenable<DriveSheetSnapshot> snapshot,
}) {
  // Один route: повторный show при уже открытом sheet не создаём снаружи
  // (см. _driveSheetOpen в MainScreen).
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (ctx) {
      final maxList = MediaQuery.sizeOf(ctx).height * 0.58;
      return SafeArea(
        child: ValueListenableBuilder<DriveSheetSnapshot>(
          valueListenable: snapshot,
          builder: (context, snap, _) {
            final onlyVoice = snap.commands.isEmpty;
            final rec = snap.recorder;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Управление',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: HubTheme.textOf(context),
                      ),
                    ),
                  ),
                ),
                HubChatPeek(
                  label: snap.carName,
                  text: snap.chatText,
                  moodKey: snap.moodKey,
                  carId: snap.carId,
                  onControlTap: snap.onVoiceTap == null
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          snap.onVoiceTap!();
                        },
                  onMessageTap: snap.onVoiceTap == null
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          snap.onVoiceTap!();
                        },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _DriveRecordSosRow(
                    recorder: rec,
                    onRecorderToggle: snap.onRecorderToggle,
                    onSosTap: snap.onSosTap,
                  ),
                ),
                if (onlyVoice)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      'Команды кнопок пока не включены в админке.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: HubTheme.mutedTextOf(context),
                      ),
                    ),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxList),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(0, 0, 0, 28),
                    children: [
                      for (final command in snap.commands)
                        _DriveControlRow(command: command),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );
    },
  );
}

class _DriveControlRow extends StatefulWidget {
  const _DriveControlRow({required this.command});

  final DriveControlCommand command;

  @override
  State<_DriveControlRow> createState() => _DriveControlRowState();
}

class _DriveControlRowState extends State<_DriveControlRow> {
  bool _open = false;
  late double _celsius;

  @override
  void initState() {
    super.initState();
    _celsius = _snap(widget.command.temperature?.value ?? 0).toDouble();
  }

  @override
  void didUpdateWidget(covariant _DriveControlRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.command.temperature?.value;
    final prev = oldWidget.command.temperature?.value;
    if (next != null && next != prev) {
      _celsius = _snap(next).toDouble();
    }
  }

  int _snap(int raw) {
    final stepped = (raw / DriveTemperatureScale.step).round() *
        DriveTemperatureScale.step;
    return stepped.clamp(DriveTemperatureScale.min, DriveTemperatureScale.max);
  }

  void _onTitleTap() {
    final command = widget.command;
    if (command.onTap != null) {
      if (command.dismissOnTap) {
        Navigator.of(context).pop();
      }
      command.onTap!();
      return;
    }
    // Строки со шкалой: тап по названию открывает пояснение.
    setState(() => _open = !_open);
  }

  @override
  Widget build(BuildContext context) {
    final command = widget.command;
    final scale = command.temperature;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: _open ? 'Свернуть пояснение' : 'Пояснение',
              onPressed: () => setState(() => _open = !_open),
              icon: AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  Icons.keyboard_arrow_down,
                  color: HubTheme.mutedTextOf(context),
                ),
              ),
            ),
            Icon(command.icon, color: HubTheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: _onTitleTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        command.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: HubTheme.textOf(context),
                        ),
                      ),
                      if ((command.status ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          command.status!.trim(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: HubTheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        if (scale != null) _temperatureScale(context, scale),
        AnimatedCrossFade(
          firstChild: const SizedBox(width: double.infinity),
          secondChild: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: HubTheme.pageOf(context),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        command.imageAsset,
                        width: 92,
                        height: 92,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 92,
                          height: 92,
                          color: HubTheme.mutedTextOf(context).withValues(alpha: 0.12),
                          alignment: Alignment.center,
                          child: Icon(command.icon, color: HubTheme.primary),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        command.explanation,
                        maxLines: 8,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: HubTheme.textOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          crossFadeState:
              _open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 180),
        ),
      ],
    );
  }

  Widget _temperatureScale(BuildContext context, DriveTemperatureScale scale) {
    final muted = HubTheme.mutedTextOf(context);
    final celsius = _celsius.round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(52, 0, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              activeTrackColor: HubTheme.primary,
              inactiveTrackColor: muted.withValues(alpha: 0.35),
              thumbColor: HubTheme.primary,
              overlayColor: HubTheme.primary.withValues(alpha: 0.12),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 1.2),
              activeTickMarkColor: HubTheme.primary,
              inactiveTickMarkColor: muted.withValues(alpha: 0.45),
              valueIndicatorColor: HubTheme.primary,
              valueIndicatorTextStyle: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              showValueIndicator: ShowValueIndicator.onlyForDiscrete,
            ),
            child: Slider(
              min: DriveTemperatureScale.min.toDouble(),
              max: DriveTemperatureScale.max.toDouble(),
              divisions:
                  (DriveTemperatureScale.max - DriveTemperatureScale.min) ~/
                      DriveTemperatureScale.step,
              value: _celsius,
              label: celsius == 0 ? 'выкл' : '$celsius°',
              onChanged: (v) => setState(() => _celsius = v),
              onChangeEnd: (v) {
                final next = _snap(v.round());
                setState(() => _celsius = next.toDouble());
                scale.onSelected(next);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var t = DriveTemperatureScale.min;
                    t <= DriveTemperatureScale.max;
                    t += DriveTemperatureScale.step)
                  Text(
                    t == 0 ? 'выкл' : '$t',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight:
                          t == celsius ? FontWeight.w700 : FontWeight.w500,
                      color: t == celsius ? HubTheme.primary : muted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
