import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ui/hub_theme.dart';

/// Локальные данные полиса / URL страховой (slim Android InsuranceScreen).
class InsurancePrefsSection extends StatefulWidget {
  const InsurancePrefsSection({super.key, this.compact = false});

  final bool compact;

  @override
  State<InsurancePrefsSection> createState() => _InsurancePrefsSectionState();
}

class _InsurancePrefsSectionState extends State<InsurancePrefsSection> {
  static const _keyCompany = 'insurance_company';
  static const _keyPolicy = 'insurance_policy';
  static const _keyExpiry = 'insurance_expiry';
  static const _keyUrl = 'insurance_url';

  final _company = TextEditingController();
  final _policy = TextEditingController();
  final _expiry = TextEditingController();
  final _url = TextEditingController();
  bool _loaded = false;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _company.dispose();
    _policy.dispose();
    _expiry.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _company.text = prefs.getString(_keyCompany) ?? '';
    _policy.text = prefs.getString(_keyPolicy) ?? '';
    _expiry.text = prefs.getString(_keyExpiry) ?? '';
    _url.text = prefs.getString(_keyUrl) ?? 'https://lk.sogaz.ru';
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCompany, _company.text.trim());
    await prefs.setString(_keyPolicy, _policy.text.trim());
    await prefs.setString(_keyExpiry, _expiry.text.trim());
    final url = _url.text.trim();
    await prefs.setString(
      _keyUrl,
      url.isEmpty ? 'https://lk.sogaz.ru' : url,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Данные страховки сохранены')),
      );
    }
  }

  Future<void> _openInsurer() async {
    final raw = _url.text.trim();
    final url = raw.isEmpty ? 'https://lk.sogaz.ru' : raw;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось открыть: $url')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const SizedBox(
        height: 48,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (widget.compact) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HubTheme.panelOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HubTheme.hairlineOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Row(
                children: [
                  const Icon(Icons.policy_outlined, color: HubTheme.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Мой полис и личный кабинет',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                ],
              ),
            ),
            if (_expanded) ...[const SizedBox(height: 12), ..._fields(context)],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _fields(context),
    );
  }

  List<Widget> _fields(BuildContext context) {
    return [
      TextField(
        controller: _company,
        decoration: const InputDecoration(
          labelText: 'Страховая компания',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _policy,
        decoration: const InputDecoration(
          labelText: 'Номер полиса',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _expiry,
        decoration: const InputDecoration(
          labelText: 'Срок действия',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _url,
        decoration: const InputDecoration(
          labelText: 'Ссылка на личный кабинет',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: HubTheme.primary),
        onPressed: _save,
        child: const Text('Сохранить'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _openInsurer,
        icon: const Icon(Icons.open_in_browser),
        label: const Text('Открыть ЛК страховой'),
      ),
    ];
  }
}