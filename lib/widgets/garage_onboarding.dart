import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kGarageOnboardingSeen = 'garage_onboarding_seen_v1';

/// Первое открытие «Мой гараж» — приглашение показать машину.
Future<void> showGarageOnboardingIfNeeded(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_kGarageOnboardingSeen) == true) return;
  if (!context.mounted) return;

  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'onboarding',
    barrierColor: Colors.black.withOpacity(0.55),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (ctx, anim, secondary) {
      final cs = Theme.of(ctx).colorScheme;
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Material(
              color: cs.surface,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 140,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            cs.primary.withOpacity(0.92),
                            Color.lerp(cs.primary, const Color(0xFF1A237E), 0.35)!,
                          ],
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            right: -20,
                            bottom: -30,
                            child: Icon(
                              Icons.directions_car_filled_rounded,
                              size: 140,
                              color: Colors.white.withOpacity(0.18),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'МОЙ ГАРАЖ',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.85),
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.4,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Место, где живёт\nваша машина',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 24,
                                    height: 1.15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Расскажите о своём авто так, чтобы другие захотели посмотреть и написать вам.',
                            style: TextStyle(
                              height: 1.4,
                              color: cs.onSurface.withOpacity(0.78),
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _tip(cs, Icons.photo_camera_outlined, 'Покажите машину — до 5 фото на историю'),
                          _tip(cs, Icons.edit_note_outlined, 'Напишите, чем она особенная для вас'),
                          _tip(cs, Icons.people_alt_outlined, 'Друзья, лента и личные сообщения — всё в одном месте'),
                          _tip(cs, Icons.storefront_outlined, 'А в магазине — запчасти и объявления рядом'),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text('Открыть гараж', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, secondary, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );

  await prefs.setBool(_kGarageOnboardingSeen, true);
}

Widget _tip(ColorScheme cs, IconData icon, String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: cs.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(height: 1.3, color: cs.onSurface.withOpacity(0.88), fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
