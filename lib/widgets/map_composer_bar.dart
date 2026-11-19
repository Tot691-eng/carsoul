import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/map_provider_settings.dart';
import '../ui/hub_theme.dart';

/// Нижняя строка карты — тот же тонкий композер, что на главном экране:
/// «Спроси …», микрофон и «+» у края под большой палец.
class MapComposerBar extends StatefulWidget {
  const MapComposerBar({
    super.key,
    required this.controller,
    required this.toolsExpanded,
    required this.onToggleTools,
    required this.onSubmit,
    required this.onVoice,
    required this.carName,
    this.focusNode,
    this.hintOverride,
    this.voiceActive = false,
    this.showFocusCar = false,
    this.onFocusCar,
    this.onFocusChanged,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  /// Подмена подсказки (например «Куда ехать от точки?»).
  final String? hintOverride;
  final bool toolsExpanded;
  final VoidCallback onToggleTools;
  final VoidCallback onSubmit;
  final VoidCallback onVoice;
  final String carName;
  final bool voiceActive;

  /// «К машине» — рядом с «+», только когда камера ушла с ведения.
  final bool showFocusCar;
  final VoidCallback? onFocusCar;

  /// Фокус строки поиска — для панели «Последние места».
  final ValueChanged<bool>? onFocusChanged;

  @override
  State<MapComposerBar> createState() => _MapComposerBarState();
}

class _MapComposerBarState extends State<MapComposerBar> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void didUpdateWidget(MapComposerBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
      _hasText = widget.controller.text.trim().isNotEmpty;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final next = widget.controller.text.trim().isNotEmpty;
    if (next != _hasText && mounted) setState(() => _hasText = next);
  }

  /// Как на главной: «Птичка» → «Птичку» для «Спроси …».
  static String _accusativeHint(String raw) {
    final name = raw.trim();
    if (name.isEmpty) return 'Птичку';
    if (name == name.toUpperCase() &&
        RegExp(r'[A-ZА-Я0-9]').hasMatch(name)) {
      final lower = name.toLowerCase();
      return lower[0].toUpperCase() + lower.substring(1);
    }
    final last = name.substring(name.length - 1).toLowerCase();
    final stem = name.substring(0, name.length - 1);
    const keep = {'о', 'е', 'ё', 'э', 'и', 'у', 'ы', 'ю'};
    final acc = keep.contains(last)
        ? name.toLowerCase()
        : (stem +
                switch (last) {
                  'а' => 'у',
                  'я' => 'ю',
                  'й' || 'ь' => 'я',
                  _ => '$lastа',
                })
            .toLowerCase();
    if (acc.isEmpty) return 'Птичку';
    return acc[0].toUpperCase() + acc.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final override = (widget.hintOverride ?? '').trim();
    final hint = override.isNotEmpty
        ? override
        : 'Спроси ${_accusativeHint(widget.carName)}...';
    const noBorder = InputBorder.none;
    final buttonsOnRight =
        context.watch<MapProviderSettings>().mapCarMeFabOnRight;
    final bottom = MediaQuery.viewPaddingOf(context).bottom;

    final plusButton = IconButton(
      tooltip: widget.toolsExpanded ? 'Скрыть инструменты' : 'Ещё',
      onPressed: widget.onToggleTools,
      icon: AnimatedRotation(
        turns: widget.toolsExpanded ? 0.125 : 0,
        duration: const Duration(milliseconds: 220),
        child: const Icon(Icons.add_rounded),
      ),
      color: HubTheme.textOf(context),
    );
    final focusButton = AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: (widget.showFocusCar && widget.onFocusCar != null)
          ? IconButton(
              tooltip: 'К машине',
              onPressed: widget.onFocusCar,
              icon: const Icon(Icons.my_location_rounded),
              color: HubTheme.primary,
            )
          : const SizedBox.shrink(),
    );
    final voiceButton = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, anim) =>
          ScaleTransition(scale: anim, child: child),
      child: _hasText
          ? IconButton(
              key: const ValueKey('send'),
              tooltip: 'Отправить',
              onPressed: widget.onSubmit,
              icon: const Icon(Icons.send_rounded),
              color: HubTheme.primary,
            )
          : IconButton(
              key: const ValueKey('mic'),
              tooltip: widget.voiceActive
                  ? 'Выключить голосовой разговор'
                  : 'Голосовой разговор',
              onPressed: widget.onVoice,
              icon: const Icon(Icons.mic_none_rounded),
              color: widget.voiceActive
                  ? HubTheme.primary
                  : HubTheme.textOf(context),
            ),
    );
    // Справа: микрофон, фокус (если нужен), крайний плюс; слева зеркально.
    final sideButtons = buttonsOnRight
        ? <Widget>[voiceButton, focusButton, plusButton]
        : <Widget>[plusButton, focusButton, voiceButton];

    // Ширина строки всегда полная — не сужаем при открытом «+».
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, 8 + bottom),
        child: Material(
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
                  child: Focus(
                    onFocusChange: (focused) =>
                        widget.onFocusChanged?.call(focused),
                    child: TextField(
                      controller: widget.controller,
                      focusNode: widget.focusNode,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => widget.onSubmit(),
                      decoration: InputDecoration(
                        hintText: hint,
                        hintStyle: TextStyle(
                          color:
                              HubTheme.secondaryText.withValues(alpha: 0.55),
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
                ),
                if (buttonsOnRight) ...sideButtons,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
