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
    backgroundColor: Colors.white,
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
  String? statusLine;
  List<String> menu = const [];
  bool recording = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMenu());
  }

  Future<void> _loadMenu() async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    if (id == null) return;
    final cmds = await session.api.driveMenuCommands(id);
    if (!mounted) return;
    setState(() => menu = cmds);
  }

  Future<void> _send(String command, {String? okLabel}) async {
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
      setState(() => statusLine = okLabel ?? 'Команда $command: $st');
      _toast(okLabel ?? 'Команда отправлена ($st)');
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

  Future<void> _sos() async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    setState(() => sending = true);
    try {
      // Координаты подтянет map/SOS; здесь — сигнал без координат если нет.
      double lat = 0;
      double lon = 0;
      final loc = id == null ? null : await session.api.carLocation(id);
      final parsed = ApiClient.parseLatLon(loc);
      if (parsed.$1 != null && parsed.$2 != null) {
        lat = parsed.$1!;
        lon = parsed.$2!;
      }
      if (lat == 0 && lon == 0) {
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
    final hasEngine = menu.isEmpty ||
        menu.any((c) => c.toLowerCase().contains('engine'));
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Управление',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.mic_none_rounded,
                    color: HubTheme.primary),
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
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: HubTheme.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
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
                      icon: Icon(
                        recording
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(
                        recording ? 'Стоп записи' : 'Запись маршрута',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: HubTheme.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: sending ? null : () => _sos(),
                    child: const Column(
                      children: [
                        Text(
                          'SOS',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        Text('Помощь', style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (hasEngine)
                _cmd(
                  context,
                  icon: Icons.vpn_key_outlined,
                  title: 'Запуск двигателя',
                  status: sending ? 'Отправка…' : 'Сейчас: заглушен',
                  onTap: sending
                      ? null
                      : () => _send(
                            'engine_start',
                            okLabel: 'Команда запуска отправлена',
                          ),
                ),
              for (final c in menu.where(
                (x) => !x.toLowerCase().contains('engine_start'),
              ))
                _cmd(
                  context,
                  icon: Icons.tune,
                  title: c,
                  status: 'Команда меню',
                  onTap: sending ? null : () => _send(c),
                ),
              _scale(
                context,
                icon: Icons.thermostat_outlined,
                title: 'Прогрев до температуры',
                value: warm,
                onChanged: (v) => setState(() => warm = v),
                onSend: sending
                    ? null
                    : () => _send(
                          warm == 0 ? 'heater_off' : 'heater_$warm',
                          okLabel: warm == 0
                              ? 'Прогрев выкл'
                              : 'Прогрев до $warm °C',
                        ),
              ),
              _scale(
                context,
                icon: Icons.device_thermostat_outlined,
                title: 'Поддержание температуры',
                value: keep,
                onChanged: (v) => setState(() => keep = v),
                onSend: sending
                    ? null
                    : () => _send(
                          keep == 0 ? 'climate_off' : 'climate_keep_$keep',
                          okLabel: keep == 0
                              ? 'Поддержание выкл'
                              : 'Держать $keep °C',
                        ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _cmd(
  BuildContext context, {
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

Widget _scale(
  BuildContext context, {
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
              : 'Цель: $value °C — нажмите строку',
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
