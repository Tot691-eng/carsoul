import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_account_profile.dart';
import '../utils/constants.dart';

/// Локальное хранение профиля пользователя (ключи завязаны на email сессии).
class UserAccountStore {
  UserAccountStore._();

  /// Скоуп для ключей prefs и имён файлов (совпадает с email сессии).
  static String scopeForEmail(String? email) {
    final raw = (email ?? 'anon').trim();
    final e = raw.isEmpty ? 'anon' : raw;
    return e.replaceAll(RegExp(r'[^a-zA-Z0-9@._-]'), '_');
  }

  static String _scopeKey(String? email) => scopeForEmail(email);

  static String _kDisplay(String scope) => 'user_acc_${scope}_display_name';
  static String _kUser(String scope) => 'user_acc_${scope}_username';
  static String _kBio(String scope) => 'user_acc_${scope}_bio';
  static String _kWeb(String scope) => 'user_acc_${scope}_website';
  static String _kAvatarUrl(String scope) => 'user_acc_${scope}_avatar_url';
  static String _kAvatar(String scope) => 'user_acc_${scope}_avatar_photo_path';

  static Future<UserAccountProfile> load(SharedPreferences prefs, String? email) async {
    final scope = _scopeKey(email);
    var path = prefs.getString(_kAvatar(scope));
    if (path != null && path.isNotEmpty && !await File(path).exists()) {
      path = null;
    }
    return UserAccountProfile(
      displayName: prefs.getString(_kDisplay(scope)) ?? '',
      username: prefs.getString(_kUser(scope)) ?? '',
      bio: prefs.getString(_kBio(scope)) ?? '',
      website: prefs.getString(_kWeb(scope)) ?? '',
      avatarUrl: prefs.getString(_kAvatarUrl(scope)),
      avatarPhotoPath: path,
    );
  }

  static Future<UserAccountProfile> loadCurrent() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(AppConstants.userEmailKey);
    return load(prefs, email);
  }

  static Future<void> save(SharedPreferences prefs, String? email, UserAccountProfile p) async {
    final scope = _scopeKey(email);
    await prefs.setString(_kDisplay(scope), p.displayName.trim());
    await prefs.setString(_kUser(scope), p.username.trim().replaceFirst(RegExp(r'^@+'), ''));
    await prefs.setString(_kBio(scope), p.bio.trim());
    await prefs.setString(_kWeb(scope), p.website.trim());
    final avatarUrl = p.avatarUrl?.trim();
    if (avatarUrl == null || avatarUrl.isEmpty) {
      await prefs.remove(_kAvatarUrl(scope));
    } else {
      await prefs.setString(_kAvatarUrl(scope), avatarUrl);
    }
    final path = p.avatarPhotoPath?.trim();
    if (path == null || path.isEmpty) {
      await prefs.remove(_kAvatar(scope));
    } else {
      await prefs.setString(_kAvatar(scope), path);
    }
  }
}
