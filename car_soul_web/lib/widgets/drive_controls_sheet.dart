import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../screens/map_screen.dart';
import '../screens/tracker_benefits_screen.dart';
import '../services/engine_run_web.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import 'sos_help_sheet.dart';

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
  var menuLoaded = false;
  String? statusLine;
  String engineStatus = 'Сейчас: нет свежих данных о двигателе';
  Set<String> menu = {};

  static const _sosRed = Color(0xFFB71C1C);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadMenu();
      await _refreshEngineDisplay();
    });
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

  Future<void> _refreshEngineDisplay() async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    if (id == null) return;
    final loc = await session.api.carLocation(id);
    final sensors = await session.api.carSensors(id);
    final supply = _supplyFromCar(session.selectedCar);
    final refreshed = await EngineRunWeb.refreshDisplay(
      carId: id,
      location: loc,
      sensors: sensors,
      supplyVoltageV: supply,
    );
    if (!mounted) return;
    final display = refreshed.display;
    final transition = refreshed.transition;
    setState(() {
      engineRunning = display.tapStops;
      engineStatus = display.status;
      if (transition != null && transition.isNotEmpty) {
        statusLine = transition;
      }
    });
  }

  int _supplyFromCar(Map<String, dynamic>? car) {
    final v = car?['supply_voltage_v'] ?? car?['supplyVoltageV'];
    if (v is num && v >= 24) return 24;
    final p = int.tryParse('$v');
    return (p != null && p >= 24) ? 24 : 12;
  }

  bool get _hasEngine =>
      menu.contains('engine_start') || menu.contains('start');
  bool get _hasWarmup => menu.contains('warmup');
  bool get _hasHotkeep => menu.contains('hotkeep');
  bool get _hasLock => menu.contains('engine_lock');

  Future<bool> _send(String command, {required String okLabel}) async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    if (id == null) {
      _toast('Авто не выбрано');
      return false;
    }
    setState(() {
      sending = true;
      statusLine = 'Отправка: $command…';
    });
    try {
      final res = await session.api.sendTelemetryCommand(id, command);
      var st = (res['status'] ?? res['state'] ?? 'ok').toString().toLowerCase();
      final okFlag = res['ok'];
      final failed = okFlag == false ||
          st.contains('fail') ||
          st.contains('error') ||
          st.contains('denied') ||
          st == 'false';
      if (!mounted) return false;
      if (failed) {
        final msg = 'Команда не принята: ${res['status'] ?? res['detail'] ?? st}';
        setState(() => statusLine = msg);
        _toast(msg);
        return false;
      }
      // Не считаем queued/ok «двигатель заведён» — опрос статуса как Android.
      final cmdId = (res['id'] as num?)?.toInt() ??
          (res['command_id'] as num?)?.toInt() ??
          int.tryParse('${res['id'] ?? res['command_id'] ?? ''}');
      if (cmdId != null && cmdId > 0) {
        setState(() => statusLine = 'В очереди… #$cmdId');
        st = await _pollCommandStatus(session.api, id, cmdId) ?? st;
      }
      final preferSms = res['prefer_sms'] == true ||
          res['delivery']?.toString().toLowerCase().contains('sms') == true;
      final reached = st.contains('reach') ||
          st.contains('done') ||
          st.contains('ok') ||
          st.contains('sent') ||
          st.contains('success');
      final failedPoll = st.contains('fail') ||
          st.contains('error') ||
          st.contains('timeout') ||
          st.contains('denied');
      final line = reached
          ? '$okLabel ($st)'
          : 'Команда принята ($st). Ждём подтверждение с машины.';
      setState(() => statusLine = line);
      _toast(line);
      if (!reached && (preferSms || failedPoll || cmdId != null)) {
        await _offerSmsFallbackHonesty(command: command);
      }
      return true;
    } on ApiException catch (e) {
      if (!mounted) return false;
      setState(() => statusLine = e.message);
      _toast(e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      setState(() => statusLine = '$e');
      _toast('$e');
      return false;
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  /// SMS-шлюз сервера, иначе честный BROWSER_LIMIT (нет системного sms:).
  Future<void> _offerSmsFallbackHonesty({required String command}) async {
    if (!mounted) return;
    final session = context.read<Session>();
    var gatewayOn = false;
    try {
      final st = await session.api.smsGatewayStatus();
      gatewayOn = st['enabled'] == true;
    } catch (_) {}
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Доставка команды'),
        content: Text(
          gatewayOn
              ? 'Подтверждение с трекера не получено для «$command».\n\n'
                  'Можно отправить ту же команду через SMS-шлюз на SIM трекера.'
              : 'Подтверждение с трекера не получено для «$command».\n\n'
                  'SMS-шлюз на сервере выключен. Системный sms: в браузере — '
                  'BROWSER_LIMIT; включите SMS_GATEWAY_* на API или используйте '
                  'приложение с SIM.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Закрыть'),
          ),
          if (gatewayOn)
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _sendViaSmsGateway(command);
              },
              child: const Text('SMS-шлюз'),
            ),
        ],
      ),
    );
  }

  Future<void> _sendViaSmsGateway(String command) async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    if (id == null) {
      _toast('Авто не выбрано');
      return;
    }
    setState(() {
      sending = true;
      statusLine = 'SMS-шлюз: $command…';
    });
    try {
      final res = await session.api.sendSmsCommand(carId: id, text: command);
      if (!mounted) return;
      final ok = res['ok'] == true;
      final line = ok
          ? 'SMS-команда отправлена'
          : 'SMS не ушло: ${res['detail'] ?? res['result'] ?? res}';
      setState(() => statusLine = line);
      _toast(line);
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

  Future<String?> _pollCommandStatus(
    ApiClient api,
    int carId,
    int commandId,
  ) async {
    String? last;
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      try {
        final s = await api.getTelemetryCommandStatus(carId, commandId);
        last = (s['status'] ?? s['state'] ?? s['result'] ?? '')
            .toString()
            .toLowerCase();
        final reached = s['reached_device'] == true ||
            last.contains('reach') ||
            last.contains('done') ||
            last.contains('success') ||
            last.contains('ack');
        final failed = last.contains('fail') ||
            last.contains('error') ||
            last.contains('timeout') ||
            last.contains('denied');
        if (!mounted) return last;
        setState(() {
          statusLine = failed
              ? 'Команда: $last'
              : (reached
                  ? 'Доставлено на устройство ($last)'
                  : 'Статус: $last');
        });
        if (reached || failed) return last;
      } catch (_) {
        break;
      }
    }
    return last;
  }

  Future<void> _toggleEngine() async {
    final session = context.read<Session>();
    final id = session.selectedCarId;
    if (id == null) {
      _toast('Авто не выбрано');
      return;
    }
    final loc = await session.api.carLocation(id);
    final sensors = await session.api.carSensors(id);
    final supply = _supplyFromCar(session.selectedCar);
    // Актуальный display (не устаревший engineRunning из setState).
    final before = await EngineRunWeb.refreshDisplay(
      carId: id,
      location: loc,
      sensors: sensors,
      supplyVoltageV: supply,
    );
    final start = !before.display.tapStops;
    final ok = await _send(
      start ? 'start' : 'stop',
      okLabel: start
          ? 'Команда запуска отправлена'
          : 'Команда остановки отправлена',
    );
    if (!mounted || !ok) return;
    await EngineRunWeb.applyCommand(
      carId: id,
      start: start,
      location: loc,
      sensors: sensors,
      supplyVoltageV: supply,
    );
    final after = await EngineRunWeb.refreshDisplay(
      carId: id,
      location: loc,
      sensors: sensors,
      supplyVoltageV: supply,
    );
    if (!mounted) return;
    final display = after.display;
    final transition = after.transition;
    setState(() {
      engineRunning = display.tapStops;
      engineStatus = display.status;
      if (transition != null && transition.isNotEmpty) {
        statusLine = transition;
      }
    });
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
    final label = widget.carName;
    double? lat;
    double? lon;
    if (id != null) {
      try {
        final loc = await session.api.carLocation(id);
        final parsed = ApiClient.parseLatLon(loc);
        lat = parsed.$1;
        lon = parsed.$2;
      } catch (_) {}
    }
    if (!mounted) return;
    final coords = (lat != null && lon != null)
        ? '${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}'
        : null;
    final latFixed = lat;
    final lonFixed = lon;
    await showSosHelpSheet(
      context: context,
      vehicleLabel: label,
      coordsLine: coords,
      onServerSos: (message) async {
        if (latFixed == null || lonFixed == null) {
          throw Exception(
            'Нет координат для SOS. Открой карту и включи GPS.',
          );
        }
        await session.api.postSos(
          latitude: latFixed,
          longitude: lonFixed,
          message: message ?? 'SOS из управления',
          carId: id,
        );
        if (!mounted) return;
        _toast('SOS отправлен');
        setState(() => statusLine = 'SOS активен');
      },
    );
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
                        backgroundColor: HubTheme.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      onPressed: sending
                          ? null
                          : () {
                              Navigator.of(context).pop();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const MapScreen(
                                    startRecording: true,
                                  ),
                                ),
                              );
                            },
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.play_arrow_rounded, size: 22),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Запись маршрута',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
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
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    TrackerBenefitsScreen.open(context);
                  },
                  child: const Text('Возможности с трекером'),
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
                  status: sending ? 'Отправка…' : engineStatus,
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
