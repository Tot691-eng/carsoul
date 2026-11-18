import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_account_profile.dart';
import '../providers/auth_provider.dart';
import '../services/user_account_store.dart';

/// Настройки аккаунта / профиля: фото, имя, @ник, био, сайт.
class UserAccountScreen extends StatefulWidget {
  const UserAccountScreen({super.key});

  @override
  State<UserAccountScreen> createState() => _UserAccountScreenState();
}

class _UserAccountScreenState extends State<UserAccountScreen> {
  late TextEditingController _displayNameC;
  late TextEditingController _usernameC;
  late TextEditingController _bioC;
  late TextEditingController _websiteC;
  String? _avatarUrl;
  String? _avatarPhotoPath;
  String? _initialAvatarUrl;
  String? _initialAvatarPhotoPath;
  bool _loading = true;
  bool _saving = false;
  bool _profilePrivate = false;
  bool _useRemoteProfile = false;

  @override
  void initState() {
    super.initState();
    _displayNameC = TextEditingController();
    _usernameC = TextEditingController();
    _bioC = TextEditingController();
    _websiteC = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _displayNameC.dispose();
    _usernameC.dispose();
    _bioC.dispose();
    _websiteC.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final p = await UserAccountStore.load(prefs, auth.email);
    final useRemote = auth.isAuthenticated &&
        !auth.isDemoAccount &&
        !auth.isTestAccount &&
        !auth.isTest2Account;
    if (useRemote) {
      try {
        final me = await auth.apiService.getAuthMe();
        final serverName = (me['full_name'] ?? '').toString().trim();
        final serverUser = (me['username'] ?? '').toString().trim();
        final serverBio = (me['bio'] ?? '').toString();
        final serverWeb = (me['website'] ?? '').toString();
        final serverAvatar = (me['avatar'] ?? '').toString().trim();
        if (!mounted) return;
        setState(() {
          _displayNameC.text = serverName.isNotEmpty ? serverName : p.displayName;
          _usernameC.text = serverUser.isNotEmpty ? serverUser : p.username;
          _bioC.text = serverBio.isNotEmpty ? serverBio : p.bio;
          _websiteC.text = serverWeb.isNotEmpty ? serverWeb : p.website;
          _avatarUrl = serverAvatar.isNotEmpty ? serverAvatar : p.avatarUrl;
          _avatarPhotoPath = p.avatarPhotoPath;
          _initialAvatarUrl = _avatarUrl;
          _initialAvatarPhotoPath = _avatarPhotoPath;
          _profilePrivate = me['profile_private'] == true;
          _useRemoteProfile = true;
          _loading = false;
        });
        return;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _displayNameC.text = p.displayName;
      _usernameC.text = p.username;
      _bioC.text = p.bio;
      _websiteC.text = p.website;
      _avatarUrl = p.avatarUrl;
      _avatarPhotoPath = p.avatarPhotoPath;
      _initialAvatarUrl = _avatarUrl;
      _initialAvatarPhotoPath = _avatarPhotoPath;
      _profilePrivate = false;
      _useRemoteProfile = useRemote;
      _loading = false;
    });
  }

  Future<bool> _ensureCameraPermission() async {
    final r = await Permission.camera.request();
    return r.isGranted;
  }

  Future<bool> _ensureGalleryPermission() async {
    final st = await Permission.photos.status;
    if (st.isGranted) return true;
    final r = await Permission.photos.request();
    if (r.isGranted) return true;
    final legacy = await Permission.storage.request();
    return legacy.isGranted;
  }

  Future<void> _pickAvatarPhoto(ImageSource source) async {
    if (_saving) return;
    if (source == ImageSource.camera) {
      if (!await _ensureCameraPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Нужен доступ к камере (разрешите в настройках).')),
          );
        }
        return;
      }
    } else {
      if (!await _ensureGalleryPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Нужен доступ к фото (разрешите в настройках).')),
          );
        }
        return;
      }
    }

    final picker = ImagePicker();
    final xfile = await picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 88,
    );
    if (xfile == null || !mounted) return;

    try {
      final dir = await getApplicationDocumentsDirectory();
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final scope = UserAccountStore.scopeForEmail(auth.email);
      final dest = File(
        '${dir.path}/user_${scope}_avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await dest.writeAsBytes(await xfile.readAsBytes(), flush: true);
      final prefs = await SharedPreferences.getInstance();
      final k = 'user_acc_${scope}_avatar_photo_path';
      final prevPath = prefs.getString(k);
      if (prevPath != null && prevPath.isNotEmpty && prevPath != dest.path) {
        try {
          final prev = File(prevPath);
          if (await prev.exists()) await prev.delete();
        } catch (_) {}
      }
      await prefs.setString(k, dest.path);
      try {
        await FileImage(dest).evict();
      } catch (_) {}
      if (mounted) setState(() => _avatarPhotoPath = dest.path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Фото профиля сохранено')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось сохранить фото: $e')),
        );
      }
    }
  }

  Future<void> _showAvatarPickerSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Выбрать из галереи'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAvatarPhoto(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Сфотографировать'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAvatarPhoto(ImageSource.camera);
              },
            ),
            if (_avatarPhotoPath != null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Убрать фото'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final prefs = await SharedPreferences.getInstance();
                  final auth = Provider.of<AuthProvider>(context, listen: false);
                  final scope = UserAccountStore.scopeForEmail(auth.email);
                  await prefs.remove('user_acc_${scope}_avatar_photo_path');
                  try {
                    final f = File(_avatarPhotoPath!);
                    if (await f.exists()) await f.delete();
                  } catch (_) {}
                  if (mounted) {
                    setState(() {
                      _avatarPhotoPath = null;
                      _avatarUrl = null;
                    });
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final auth = Provider.of<AuthProvider>(context, listen: false);
      String? avatarUrl = _avatarUrl?.trim();
      final avatarChanged = _avatarPhotoPath != null &&
          _avatarPhotoPath!.trim().isNotEmpty &&
          _avatarPhotoPath != _initialAvatarPhotoPath;
      final avatarRemoved =
          (_avatarPhotoPath == null || _avatarPhotoPath!.trim().isEmpty) &&
          (_initialAvatarUrl?.isNotEmpty == true);
      if (_useRemoteProfile && avatarChanged) {
        avatarUrl = await auth.apiService.uploadGarageMedia(
          _avatarPhotoPath!,
          purpose: 'avatar',
        );
      }
      final p = UserAccountProfile(
        displayName: _displayNameC.text,
        username: _usernameC.text,
        bio: _bioC.text,
        website: _websiteC.text,
        avatarUrl: avatarUrl,
        avatarPhotoPath: _avatarPhotoPath,
      );
      await UserAccountStore.save(prefs, auth.email, p);
      if (_useRemoteProfile) {
        try {
          if (avatarRemoved && (_initialAvatarUrl?.isNotEmpty ?? false)) {
            await auth.apiService.deleteGarageMedia(_initialAvatarUrl!);
          }
          await auth.apiService.updateAuthMe({
            'full_name': _displayNameC.text.trim(),
            'username': _usernameC.text.trim().replaceFirst(RegExp(r'^@'), ''),
            'bio': _bioC.text.trim(),
            'website': _websiteC.text.trim(),
            'avatar': avatarUrl ?? '',
            'profile_private': _profilePrivate,
          });
          _avatarUrl = avatarUrl;
          _initialAvatarUrl = avatarUrl;
          _initialAvatarPhotoPath = _avatarPhotoPath;
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Сохранено локально, синхронизация не удалась')),
            );
          }
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Профиль сохранён')),
        );
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Аккаунт'),
        actions: [
          if (!_loading)
            TextButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary),
                    )
                  : Text('Готово', style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary)),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Center(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _showAvatarPickerSheet,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: cs.surfaceContainerHighest,
                                border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: _avatarPhotoPath != null && _avatarPhotoPath!.isNotEmpty
                                  ? Image.file(
                                      File(_avatarPhotoPath!),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          Icon(Icons.person_rounded, size: 48, color: cs.primary),
                                    )
                                  : (_avatarUrl != null && _avatarUrl!.isNotEmpty)
                                      ? Image.network(
                                          _avatarUrl!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Icon(
                                            Icons.person_rounded,
                                            size: 48,
                                            color: cs.primary,
                                          ),
                                        )
                                      : Icon(Icons.person_rounded, size: 48, color: cs.primary),
                            ),
                            Positioned(
                              right: -4,
                              bottom: -4,
                              child: Material(
                                color: cs.primary,
                                shape: const CircleBorder(),
                                elevation: 2,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _showAvatarPickerSheet,
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Icon(Icons.camera_alt_outlined, size: 18, color: cs.onPrimary),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _showAvatarPickerSheet,
                        child: const Text('Изменить фото профиля'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text('Имя', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: 0.65))),
                const SizedBox(height: 6),
                TextField(
                  controller: _displayNameC,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'Имя',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 16),
                Text('Имя пользователя', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: 0.65))),
                const SizedBox(height: 6),
                TextField(
                  controller: _usernameC,
                  decoration: InputDecoration(
                    hintText: 'ник',
                    prefixText: '@',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 16),
                Text('О себе', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: 0.65))),
                const SizedBox(height: 6),
                TextField(
                  controller: _bioC,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Расскажите о себе…',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),
                Text('Сайт', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: 0.65))),
                const SizedBox(height: 6),
                TextField(
                  controller: _websiteC,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    hintText: 'https://…',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (_useRemoteProfile) ...[
                  const SizedBox(height: 20),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Закрытый аккаунт'),
                    subtitle: const Text(
                      'Профиль и посты видят только друзья. Для добавления нужно ваше согласие.',
                    ),
                    value: _profilePrivate,
                    onChanged: _saving
                        ? null
                        : (v) => setState(() => _profilePrivate = v),
                  ),
                ],
                const SizedBox(height: 28),
                Text(
                  _useRemoteProfile
                      ? 'Имя, ник, фото, био и приватность синхронизируются с Car Soul.'
                      : 'Данные хранятся только на этом устройстве.',
                  style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: 0.5)),
                ),
              ],
            ),
    );
  }
}
