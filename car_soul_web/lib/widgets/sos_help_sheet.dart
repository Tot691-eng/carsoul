import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api_client.dart';
import '../local_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Экстренный SOS-sheet (паритет Android `sos_help_sheet.dart`).
/// SMS/`tel:` — через url_launcher; на десктоп-браузере SMS = BROWSER_LIMIT
/// (копируем текст в буфер).
Future<void> showSosHelpSheet({
  required BuildContext context,
  required String vehicleLabel,
  String? coordsLine,
  Future<void> Function(String? message)? onServerSos,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _SosHelpBody(
      vehicleLabel: vehicleLabel,
      initialCoords: coordsLine,
      onServerSos: onServerSos,
    ),
  );
}

class _SosHelpBody extends StatefulWidget {
  const _SosHelpBody({
    required this.vehicleLabel,
    this.initialCoords,
    this.onServerSos,
  });

  final String vehicleLabel;
  final String? initialCoords;
  final Future<void> Function(String? message)? onServerSos;

  @override
  State<_SosHelpBody> createState() => _SosHelpBodyState();
}

class _SosHelpBodyState extends State<_SosHelpBody> {
  List<Map<String, dynamic>> _contacts = const [];
  late String _coordsLine;
  final _msg = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _coordsLine = (widget.initialCoords ?? '').trim().isEmpty
        ? 'Координаты не переданы'
        : widget.initialCoords!.trim();
    _loadContacts();
  }

  Future<void> _loadContacts() async {
    final list = await LocalStore.loadSosContacts();
    if (!mounted) return;
    setState(() => _contacts = list);
  }

  String _smsBody() {
    final link = _coordsLine.contains(',')
        ? 'https://maps.google.com/?q=${_coordsLine.replaceAll(' ', '')}'
        : '';
    return 'SOS! Мне нужна помощь.'
        '${widget.vehicleLabel.isNotEmpty ? ' Техника: ${widget.vehicleLabel}.' : ''}'
        '${link.isNotEmpty ? ' Я здесь: $link' : ''}'
        ' — CarSoul';
  }

  List<String> get _phones {
    return _contacts
        .map((c) => '${c['phone'] ?? ''}'.trim())
        .where((p) => p.isNotEmpty)
        .toList();
  }

  Map<String, dynamic>? get _primary {
    for (final c in _contacts) {
      if (c['primary'] == true) return c;
    }
    return _contacts.isNotEmpty ? _contacts.first : null;
  }

  Future<void> _smsAll() async {
    final phones = _phones;
    final body = _smsBody();
    if (phones.isEmpty) return;

    // 1) Серверный SMS-шлюз (если включён).
    try {
      final api = context.read<Session>().api;
      final st = await api.smsGatewayStatus();
      if (st['enabled'] == true) {
        final res = await api.sendSmsBlast(text: body, phones: phones);
        final sent = (res['sent'] as num?)?.toInt() ?? 0;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                sent > 0
                    ? 'SMS-шлюз: отправлено $sent из ${phones.length}'
                    : 'SMS-шлюз не доставил сообщения',
              ),
            ),
          );
        }
        if (sent > 0) return;
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('SMS-шлюз: ${e.message}')),
        );
      }
    } catch (_) {}

    // 2) Системный sms: — часто BROWSER_LIMIT на desktop.
    final uri = Uri(
      scheme: 'sms',
      queryParameters: {
        'body': body,
        if (phones.isNotEmpty) 'addresses': phones.join(','),
      },
    );
    final ok = await launchUrl(uri);
    if (!ok && mounted) {
      await Clipboard.setData(ClipboardData(text: body));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'BROWSER_LIMIT: SMS-клиент недоступен. Текст SOS скопирован.',
          ),
        ),
      );
    }
  }

  Future<void> _dial(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri(scheme: 'tel', path: cleaned);
    final ok = await launchUrl(uri);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось набрать $phone')),
      );
    }
  }

  Future<void> _copySms() async {
    await Clipboard.setData(ClipboardData(text: _smsBody()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Текст SOS скопирован')),
    );
  }

  Future<void> _sendServer() async {
    final cb = widget.onServerSos;
    if (cb == null) return;
    setState(() => _sending = true);
    try {
      final raw = _msg.text.trim();
      await cb(raw.isEmpty ? null : raw);
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    final primary = _primary;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: HubTheme.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'SOS',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Экстренная помощь',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(_coordsLine, style: TextStyle(color: muted)),
              if (widget.onServerSos != null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _msg,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Сообщение на сервер / друзьям',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB71C1C),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _sending ? null : _sendServer,
                  child: Text(
                    _sending ? 'Отправка…' : 'Отправить SOS на сервер',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (_contacts.isEmpty)
                Text(
                  'Добавьте до 3 телефонов в Настройках → SOS.',
                  style: TextStyle(fontSize: 13, color: muted),
                )
              else ...[
                FilledButton.icon(
                  onPressed: _smsAll,
                  icon: const Icon(Icons.sms_outlined),
                  label: Text('SMS контактам (${_phones.length})'),
                ),
                if (primary != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _dial('${primary['phone'] ?? ''}'),
                    icon: const Icon(Icons.call_outlined),
                    label: Text(
                      'Позвонить: ${primary['name'] ?? primary['phone']}',
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _dial('112'),
                icon: const Icon(Icons.local_hospital_outlined),
                label: const Text('Позвонить 112'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _copySms,
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text('Скопировать текст SOS'),
              ),
              const SizedBox(height: 6),
              Text(
                'SMS: сначала шлюз сервера (SMS_GATEWAY_*), иначе sms:/буфер '
                '(BROWSER_LIMIT без клиента). Push друзьям — FCM + Web Push.',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
