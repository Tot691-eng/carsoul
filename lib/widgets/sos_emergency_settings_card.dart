import 'package:flutter/material.dart';

import '../services/sos_emergency_prefs.dart';

class SosEmergencyContactsSettingsCard extends StatefulWidget {
  const SosEmergencyContactsSettingsCard({super.key});

  @override
  State<SosEmergencyContactsSettingsCard> createState() =>
      _SosEmergencyContactsSettingsCardState();
}

class _SosEmergencyContactsSettingsCardState
    extends State<SosEmergencyContactsSettingsCard> {
  final _controllers = <TextEditingController>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await SosEmergencyPrefs.load();
    for (final c in _controllers) {
      c.dispose();
    }
    _controllers.clear();
    for (var i = 0; i < SosEmergencyPrefs.maxContacts; i++) {
      final e = i < list.length ? list[i] : null;
      _controllers.add(
        TextEditingController(text: e?.phone ?? ''),
      );
    }
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    final out = <EmergencyContactEntry>[];
    for (var i = 0; i < _controllers.length; i++) {
      final phone = _controllers[i].text.trim();
      if (phone.isEmpty) continue;
      out.add(
        EmergencyContactEntry(
          id: i + 1,
          name: 'Контакт ${i + 1}',
          phone: phone,
          primary: out.isEmpty,
        ),
      );
    }
    await SosEmergencyPrefs.save(out);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Контакты SOS сохранены')),
    );
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ListTile(
        title: Text('Экстренные телефоны SOS'),
        trailing: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Экстренные телефоны SOS',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'До ${SosEmergencyPrefs.maxContacts} номеров для SMS и звонка из меню «Старт» и с карты.',
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < _controllers.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _controllers[i],
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Телефон ${i + 1}${i == 0 ? ' (основной)' : ''}',
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          FilledButton(onPressed: _save, child: const Text('Сохранить')),
        ],
      ),
    );
  }
}
