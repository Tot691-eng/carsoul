import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';

/// Профиль пользователя — паритет Android UserAccountScreen (PATCH /auth/me).
class UserAccountScreen extends StatefulWidget {
  const UserAccountScreen({super.key});

  @override
  State<UserAccountScreen> createState() => _UserAccountScreenState();
}

class _UserAccountScreenState extends State<UserAccountScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _bio = TextEditingController();
  final _website = TextEditingController();
  String? _avatarUrl;
  bool _private = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    _website.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final session = context.read<Session>();
    try {
      final me = await session.api.me();
      session.me = me;
      if (!mounted) return;
      setState(() {
        _name.text = '${me['full_name'] ?? me['name'] ?? ''}';
        _username.text = '${me['username'] ?? ''}';
        _bio.text = '${me['bio'] ?? ''}';
        _website.text = '${me['website'] ?? ''}';
        _avatarUrl = (me['avatar'] ?? '').toString().trim().isEmpty
            ? null
            : me['avatar'].toString();
        _private = me['profile_private'] == true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _pickAvatar() async {
    if (_saving) return;
    final picker = ImagePicker();
    final x = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 88,
    );
    if (x == null || !mounted) return;
    final api = context.read<Session>().api;
    setState(() => _saving = true);
    try {
      final bytes = await x.readAsBytes();
      final url = await api.uploadMediaBytes(
        bytes,
        filename: x.name.isNotEmpty ? x.name : 'avatar.jpg',
        purpose: 'avatar',
        contentType: x.name.toLowerCase().endsWith('.png')
            ? 'image/png'
            : 'image/jpeg',
      );
      if (!mounted) return;
      setState(() => _avatarUrl = url);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить фото: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final session = context.read<Session>();
    try {
      final me = await session.api.updateMe({
        'full_name': _name.text.trim(),
        'username': _username.text.trim().replaceFirst(RegExp(r'^@'), ''),
        'bio': _bio.text.trim(),
        'website': _website.text.trim(),
        'avatar': _avatarUrl ?? '',
        'profile_private': _private,
      });
      session.me = me;
      await session.refreshMe();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Профиль сохранён')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('Аккаунт'),
        actions: [
          TextButton(
            onPressed: _saving || _loading ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Сохранить'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 40,
                        backgroundColor:
                            HubTheme.primary.withValues(alpha: 0.12),
                        backgroundImage: _avatarUrl != null
                            ? NetworkImage(_avatarUrl!)
                            : null,
                        child: _avatarUrl == null
                            ? const Icon(
                                Icons.person,
                                size: 40,
                                color: HubTheme.primary,
                              )
                            : null,
                      ),
                      TextButton(
                        onPressed: _saving ? null : _pickAvatar,
                        child: const Text('Сменить фото'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Имя',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _username,
                  decoration: const InputDecoration(
                    labelText: 'Ник (@username)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _bio,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'О себе',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _website,
                  decoration: const InputDecoration(
                    labelText: 'Сайт',
                    border: OutlineInputBorder(),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Закрытый профиль'),
                  subtitle: const Text('Писать могут только друзья'),
                  value: _private,
                  onChanged: _saving
                      ? null
                      : (v) => setState(() => _private = v),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
    );
  }
}
