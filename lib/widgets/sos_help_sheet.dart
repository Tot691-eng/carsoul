import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/sos_emergency_prefs.dart';
import '../ui/hub_theme.dart';

Future<void> showSosHelpSheet({
  required BuildContext context,
  required String vehicleLabel,
  Future<void> Function(String? message)? onMapSos,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    builder: (ctx) => _SosHelpBody(
      vehicleLabel: vehicleLabel,
      onMapSos: onMapSos,
    ),
  );
}

class _SosHelpBody extends StatefulWidget {
  const _SosHelpBody({
    required this.vehicleLabel,
    this.onMapSos,
  });

  final String vehicleLabel;
  final Future<void> Function(String? message)? onMapSos;

  @override
  State<_SosHelpBody> createState() => _SosHelpBodyState();
}

class _SosHelpBodyState extends State<_SosHelpBody> {
  List<EmergencyContactEntry> _contacts = const [];
  String _coordsLine = 'Определяем координаты…';
  final _msg = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _contacts = await SosEmergencyPrefs.load();
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        setState(() => _coordsLine = 'Геолокация недоступна');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
      setState(() {
        _coordsLine =
            '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
      });
    } catch (_) {
      setState(() => _coordsLine = 'Координаты не определены');
    }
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

  Future<void> _smsAll() async {
    if (_contacts.isEmpty) return;
    final phones = _contacts.map((c) => c.phone.trim()).where((p) => p.isNotEmpty);
    final uri = Uri(scheme: 'sms', queryParameters: {
      if (phones.isNotEmpty) 'addresses': phones.join(','),
      'body': _smsBody(),
    });
    await launchUrl(uri);
  }

  Future<void> _dial(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone.replaceAll(' ', ''));
    await launchUrl(uri);
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = _contacts.cast<EmergencyContactEntry?>().firstWhere(
          (c) => c!.primary,
          orElse: () => _contacts.isNotEmpty ? _contacts.first : null,
        );
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: 16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
          Text(_coordsLine, style: TextStyle(color: HubTheme.mutedTextOf(context))),
          if (widget.onMapSos != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _msg,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Сообщение друзьям на карте',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB71C1C)),
              onPressed: () async {
                await widget.onMapSos!(_msg.text.trim().isEmpty ? null : _msg.text.trim());
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Сигнал друзьям на карте'),
            ),
          ],
          const SizedBox(height: 12),
          if (_contacts.isEmpty)
            Text(
              'Добавьте до ${SosEmergencyPrefs.maxContacts} телефонов в Настройках → SOS.',
              style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context)),
            )
          else ...[
            FilledButton.icon(
              onPressed: _smsAll,
              icon: const Icon(Icons.sms_outlined),
              label: Text('SMS контактам (${_contacts.length})'),
            ),
            if (primary != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _dial(primary.phone),
                icon: const Icon(Icons.call_outlined),
                label: Text('Позвонить: ${primary.name}'),
              ),
            ],
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _dial('112'),
            icon: const Icon(Icons.local_hospital_outlined),
            label: const Text('Позвонить 112'),
          ),
          const SizedBox(height: 6),
          Text(
            'SMS откроется в приложении сообщений — проверьте текст перед отправкой.',
            style: TextStyle(fontSize: 11, color: HubTheme.mutedTextOf(context)),
          ),
        ],
      ),
    );
  }
}
