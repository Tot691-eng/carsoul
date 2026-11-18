import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';

/// Кто ходит в облачный ассистент, кто получает только локальные ответы.
class AssistantTierPolicy {
  AssistantTierPolicy._();

  static const _freeAiHintKey = 'free_tier_ai_hint_shown_v1';

  /// Демо/test — без платных вызовов облака.
  static bool usesCloudAssistant(AuthProvider auth) =>
      !auth.isOfflineStyleAccount;

  static const String freeTierFooter =
      '\n\nℹ️ Тариф Free: здесь лёгкая версия ассистента — ответы короче. '
      'На платном тарифе диалог полноценнее и подробнее.';

  static String freeTierWelcomeNote() =>
      'На тарифе Free в чате работает лёгкая версия помощника — без длинных разборов. '
      'На платном тарифе машина отвечает развёрнутее; оформить можно в настройках.';

  static String appendFreeTierFooter(String text) {
    final t = text.trim();
    if (t.isEmpty || t.contains('тарифе Free')) return t;
    return '$t$freeTierFooter';
  }

  static Future<void> maybeShowFreeTierAiSnackBar(
    BuildContext context,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_freeAiHintKey) == true) return;
    await prefs.setBool(_freeAiHintKey, true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(freeTierWelcomeNote()),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: 'Понятно',
          onPressed: () {},
        ),
      ),
    );
  }
}
