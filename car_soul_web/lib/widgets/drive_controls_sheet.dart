import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

Future<void> showDriveControlsSheet(
  BuildContext context, {
  required String carName,
  required String chatText,
  VoidCallback? onOpenChat,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return _DriveControlsBody(
        carName: carName,
        chatText: chatText,
        onOpenChat: onOpenChat,
      );
    },
  );
}

class _DriveControlsBody extends StatefulWidget {
  const _DriveControlsBody({
    required this.carName,
    required this.chatText,
    this.onOpenChat,
  });

  final String carName;
  final String chatText;
  final VoidCallback? onOpenChat;

  @override
  State<_DriveControlsBody> createState() => _DriveControlsBodyState();
}

class _DriveControlsBodyState extends State<_DriveControlsBody> {
  var warm = 0;
  var keep = 0;
  var sending = false;
  var engineRunning = false;
  var recording = false;
  var menuLoaded = false;
  String? statusLine;
  Set<String> menu = {};

  static const _sosRed = Color(0xFFB71C1C);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMenu());
  }

  Future<void> _loadMenu() async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    if (id == null) {
      setState(() => menuLoaded = true);
      return;
    }
    final cmds = await session.api.driveMenuCommands(id);
    if (!mounted) return;
    setState(() {
      menu = cmds.map((e) => e.toLowerCase()).toSet();
      menuLoaded = true;
    });
  }

  bool get _hasEngine =>
      menu.contains('engine_start') || menu.contains('start');
  bool get _hasWarmup => menu.contains('warmup');
  bool get _hasHotkeep => menu.contains('hotkeep');
  bool get _hasLock => menu.contains('engine_lock');

  Future<void> _send(String command, {required String okLabel}) async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    if (id == null) {
      _toast('Авто не выбрано');
      return;
    }
    setState(() {
      sending = true;
      statusLine = 'Отправка: $command…';
    });
    try {
      final res = await session.api.sendTelemetryCommand(id, command);
      final st = res['status']?.toString() ??
          res['state']?.toString() ??
          'отправлено';
      if (!mounted) return;
      setState(() => statusLine = '$okLabel ($st)');
      _toast(okLabel);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => statusLine = e.message);
      _toast(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => statusLine = '$e');
      _toast('$e');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _toggleEngine() async {
    final start = !engineRunning;
    await _send(
      start ? 'start' : 'stop',
      okLabel: start
          ? 'Команда запуска отправлена'
          : 'Команда остановки отправлена',
    );
    if (!mounted) return;
    // UI-переключение только после успешной отправки без исключения —
    // _send уже показал ошибку; здесь оптимистично, если statusLine без сбоя.
    if (statusLine != null &&
        !statusLine!.toLowerCase().contains('не удалось') &&
        !statusLine!.toLowerCase().contains('ошиб')) {
      setState(() => engineRunning = start);
    }
  }

  Future<void> _applyWarm() async {
    if (warm < 5) {
      _toast('Сначала выберите температуру на шкале (5–30 °C)');
      return;
    }
    await _send('hot$warm', okLabel: 'Прогреваю до $warm °C.');
  }

  Future<void> _applyKeep() async {
    if (keep < 5) {
      _toast('Сначала выберите температуру на шкале (5–30 °C)');
      return;
    }
    await _send('hotkeep$keep', okLabel: 'Поддерживаю температуру $keep °C.');
  }

  Future<void> _sos() async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    setState(() => sending = true);
    try {
      double? lat;
      double? lon;
      if (id != null) {
        final loc = await session.api.carLocation(id);
        final parsed = ApiClient.parseLatLon(loc);
        lat = parsed.$1;
        lon = parsed.$2;
      }
      if (lat == null || lon == null) {
        _toast('Нет координат для SOS. Открой карту и включи GPS.');
        return;
      }
      await session.api.postSos(
        latitude: lat,
        longitude: lon,
        message: 'SOS из управления',
        carId: id,
      );
      _toast('SOS отправлен');
      setState(() => statusLine = 'SOS активен');
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    final onlyVoice = !_hasEngine && !_hasWarmup && !_hasHotkeep && !_hasLock;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Управление',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: HubTheme.textOf(context),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.mic_none_rounded,
                  color: HubTheme.primary,
                ),
                title: const Text(
                  'Голосовое или текстовое управление',
                  style: TextStyle(
                    color: HubTheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  widget.onOpenChat?.call();
                },
              ),
              const Divider(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipOval(
                    child: Image.asset(
                      'assets/mood/mood_calm.png',
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.carName,
                          style: const TextStyle(
                            color: HubTheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          statusLine ??
                              (widget.chatText.isEmpty
                                  ? 'Команды управления появятся здесь.'
                                  : widget.chatText),
                          style: TextStyle(
                            color: HubTheme.textOf(context),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 68,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: recording
                            ? const Color(0xFF2E7D32)
                            : HubTheme.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      onPressed: sending
                          ? null
                          : () {
                              final next = !recording;
                              setState(() => recording = next);
                              _toast(
                                next
                                    ? 'Запись маршрута запущена (вкладка должна оставаться открытой)'
                                    : 'Запись маршрута остановлена',
                              );
                            },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            recording
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded,
                            size: 22,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              recording ? 'Стоп записи' : 'Запись маршрута',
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                      ),
                      onPressed: sending ? null : _sos,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'SOS',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          Text('Помощь', style: TextStyle(fontSize: 10)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (menuLoaded && onlyVoice) ...[
                const SizedBox(height: 12),
                Text(
                  'Команды кнопок пока не включены в админке.',
                  style: TextStyle(color: HubTheme.mutedTextOf(context)),
                ),
              ],
              if (!menuLoaded) ...[
                const SizedBox(height: 12),
                const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              if (_hasEngine)
                _cmd(
                  icon: engineRunning
                      ? Icons.stop_circle_outlined
                      : Icons.key_rounded,
                  title: engineRunning
                      ? 'Заглушить двигатель'
                      : 'Запуск двигателя',
                  status: sending
                      ? 'Отправка…'
                      : (engineRunning
                          ? 'Двигатель запущен'
                          : 'Сейчас: заглушен'),
                  onTap: sending ? null : _toggleEngine,
                ),
              if (_hasWarmup)
                _scale(
                  icon: Icons.device_thermostat,
                  title: 'Прогрев до температуры',
                  value: warm,
                  onChanged: (v) => setState(() => warm = v),
                  onSend: sending ? null : _applyWarm,
                ),
              if (_hasHotkeep)
                _scale(
                  icon: Icons.thermostat_auto,
                  title: 'Поддержание температуры',
                  value: keep,
                  onChanged: (v) => setState(() => keep = v),
                  onSend: sending ? null : _applyKeep,
                ),
              if (_hasLock)
                _cmd(
                  icon: Icons.lock_outline_rounded,
                  title: 'Заблокировать запуск',
                  status: 'Запуск разрешён',
                  onTap: sending
                      ? null
                      : () => _send(
                            'dtm:out0=1',
                            okLabel: 'Блокирую запуск двигателя.',
                          ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _cmd({
  required IconData icon,
  required String title,
  required String status,
  VoidCallback? onTap,
}) {
  return ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: HubTheme.primary),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(status, style: const TextStyle(color: HubTheme.primary)),
    trailing: const Icon(Icons.expand_more),
    onTap: onTap,
  );
}

Widget _scale({
  required IconData icon,
  required String title,
  required int value,
  required ValueChanged<int> onChanged,
  VoidCallback? onSend,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: HubTheme.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          value == 0
              ? 'Выберите температуру на шкале, затем нажмите строку'
              : 'Цель: $value °C — нажмите строку для отправки',
          style: const TextStyle(color: HubTheme.primary, fontSize: 12.5),
        ),
        trailing: const Icon(Icons.expand_more),
        onTap: onSend,
      ),
      Slider(
        value: value.toDouble(),
        min: 0,
        max: 30,
        divisions: 6,
        label: value == 0 ? 'выкл' : '$value',
        activeColor: HubTheme.primary,
        onChanged: (v) => onChanged(v.round()),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('выкл',
                style: TextStyle(fontSize: 11, color: HubTheme.primary)),
            Text('5', style: TextStyle(fontSize: 11)),
            Text('10', style: TextStyle(fontSize: 11)),
            Text('15', style: TextStyle(fontSize: 11)),
            Text('20', style: TextStyle(fontSize: 11)),
            Text('25', style: TextStyle(fontSize: 11)),
            Text('30', style: TextStyle(fontSize: 11)),
          ],
        ),
      ),
      const SizedBox(height: 8),
    ],
  );
}
