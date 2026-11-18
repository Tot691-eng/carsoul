import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Экран страховки: ввод данных и переход в ЛК страховой (например Согаз)
class InsuranceScreen extends StatefulWidget {
  const InsuranceScreen({super.key});

  @override
  State<InsuranceScreen> createState() => _InsuranceScreenState();
}

class _InsuranceScreenState extends State<InsuranceScreen> {
  static const _keyCompany = 'insurance_company';
  static const _keyPolicy = 'insurance_policy';
  static const _keyExpiry = 'insurance_expiry';
  static const _keyUrl = 'insurance_url';

  final _companyController = TextEditingController();
  final _policyController = TextEditingController();
  final _expiryController = TextEditingController();
  final _urlController = TextEditingController();

  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _companyController.dispose();
    _policyController.dispose();
    _expiryController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _companyController.text = prefs.getString(_keyCompany) ?? '';
    _policyController.text = prefs.getString(_keyPolicy) ?? '';
    _expiryController.text = prefs.getString(_keyExpiry) ?? '';
    _urlController.text = prefs.getString(_keyUrl) ?? 'https://lk.sogaz.ru';
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCompany, _companyController.text.trim());
    await prefs.setString(_keyPolicy, _policyController.text.trim());
    await prefs.setString(_keyExpiry, _expiryController.text.trim());
    await prefs.setString(_keyUrl, _urlController.text.trim().isEmpty ? 'https://lk.sogaz.ru' : _urlController.text.trim());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Данные страховки сохранены')));
    }
  }

  void _openInsurer() {
    final url = _urlController.text.trim().isEmpty ? 'https://lk.sogaz.ru' : _urlController.text.trim();
    // В реальном приложении: url_launcher.launchUrl(Uri.parse(url));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Открыть личный кабинет: $url (в приложении будет открыт браузер)')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Страховка'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Данные страховки (можно указать любую компанию)',
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _companyController,
              decoration: const InputDecoration(
                labelText: 'Страховая компания',
                hintText: 'Например: Согаз',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _policyController,
              decoration: const InputDecoration(
                labelText: 'Номер полиса',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _expiryController,
              decoration: const InputDecoration(
                labelText: 'Срок действия',
                hintText: 'Например: до 01.12.2025',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _urlController,
              decoration: const InputDecoration(
                labelText: 'Ссылка на личный кабинет',
                hintText: 'https://lk.sogaz.ru',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('Сохранить данные'),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _openInsurer,
              icon: const Icon(Icons.open_in_browser),
              label: const Text('Открыть личный кабинет страховой'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.primary,
                side: BorderSide(color: Theme.of(context).colorScheme.primary),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
