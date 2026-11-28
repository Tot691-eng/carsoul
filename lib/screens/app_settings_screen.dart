import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_mode_provider.dart';
import '../providers/map_provider_settings.dart';
import '../utils/carsoul_distribution.dart';
import '../utils/constants.dart';
import '../utils/feature_flags.dart';
import '../services/feature_tour_service.dart';
import '../services/app_apk_download_service.dart';
import '../services/app_update_service.dart';
import '../services/app_icon_badge_service.dart';
import '../services/sos_client.dart';
import '../widgets/sos_emergency_settings_card.dart';
import '../widgets/voice_settings_card.dart';
import 'phases_screen.dart';
import 'privacy_policy_screen.dart';
import 'forgot_password_screen.dart';
import 'tracker_benefits_screen.dart';
import '../ui/hub_theme.dart';

/// Экран настроек приложения (тема, карта, стабилизация/релиз, версия)
class AppSettingsScreen extends StatelessWidget {
  const AppSettingsScreen({super.key});

  static Future<Map<String, String>> _loadOdometerBgDiagnostics() async {
    final prefs = await SharedPreferences.getInstance();
    final carId = prefs.getInt(AppConstants.selectedCarIdKey);
    final selectedCar = carId?.toString() ?? 'не выбрано';
    final globalStatus = prefs.getString('odometer_bg_status') ?? 'нет данных';
    final lastRunUtc = prefs.getString('odometer_bg_last_run_utc');

    String status = globalStatus;
    String? successUtc;
    String? error;
    if (carId != null && carId > 0) {
      status = prefs.getString('car_${carId}_odometer_bg_status') ?? globalStatus;
      successUtc = prefs.getString('car_${carId}_odometer_bg_last_success_utc');
      error = prefs.getString('car_${carId}_odometer_bg_last_error');
    }

    String formatUtc(String? raw) {
      if (raw == null || raw.isEmpty) return '—';
      final dt = DateTime.tryParse(raw);
      if (dt == null) return raw;
      final local = dt.toLocal();
      final dd = local.day.toString().padLeft(2, '0');
      final mm = local.month.toString().padLeft(2, '0');
      final yyyy = local.year.toString();
      final hh = local.hour.toString().padLeft(2, '0');
      final min = local.minute.toString().padLeft(2, '0');
      return '$dd.$mm.$yyyy $hh:$min';
    }

    return {
      'selected_car': selectedCar,
      'status': status,
      'last_run': formatUtc(lastRunUtc),
      'last_success': formatUtc(successUtc),
      'last_error': (error == null || error.isEmpty) ? '—' : error,
    };
  }

  /// Открытие URL без опоры на canLaunchUrl (на Android 11+ он часто врёт).
  static Future<bool> _launchExternalUrl(String url) async {
    final uri = Uri.parse(url);
    final path = uri.path.toLowerCase();
    final isApk = path.endsWith('.apk') ||
        path.endsWith('/apk') ||
        uri.toString().contains('/download/');
    final modes = isApk
        ? <LaunchMode>[
            LaunchMode.externalApplication,
            LaunchMode.platformDefault,
          ]
        : <LaunchMode>[
            LaunchMode.externalApplication,
            LaunchMode.platformDefault,
            LaunchMode.inAppBrowserView,
          ];
    for (final mode in modes) {
      try {
        final ok = await launchUrl(uri, mode: mode);
        if (ok) return true;
      } catch (_) {}
    }
    return false;
  }

  /// Открытие почтового клиента. Возвращает true, если получилось открыть, иначе false.
  static Future<bool> _launchMailto(String email, {String? subject, String? body}) async {
    // encodeComponent — иначе пробелы становятся «+» и часть клиентов (Яндекс.Почта) ломается.
    final parts = <String>[];
    if (subject != null && subject.isNotEmpty) {
      parts.add('subject=${Uri.encodeComponent(subject)}');
    }
    if (body != null && body.isNotEmpty) {
      parts.add('body=${Uri.encodeComponent(body)}');
    }
    final uri = Uri.parse(
      parts.isEmpty ? 'mailto:$email' : 'mailto:$email?${parts.join('&')}',
    );
    for (final mode in <LaunchMode>[
      LaunchMode.externalApplication,
      LaunchMode.platformDefault,
    ]) {
      try {
        final ok = await launchUrl(uri, mode: mode);
        if (ok) return true;
      } catch (_) {}
    }
    // Запасной путь: системный «Поделиться» — Яндекс.Почта обычно есть в списке.
    try {
      await Share.share(
        body == null || body.isEmpty
            ? 'Кому: $email${subject == null ? '' : '\nТема: $subject'}'
            : 'Кому: $email\nТема: ${subject ?? ''}\n\n$body',
        subject: subject ?? 'Car Soul',
        sharePositionOrigin: Rect.zero,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _launchUrl(String url) async {
    await _launchExternalUrl(url);
  }

  /// Сначала через сервер (SMTP), иначе mailto / «Поделиться».
  static Future<bool> _sendTextToSupport({
    required BuildContext context,
    required String kind,
    required String subject,
    required String body,
    required String version,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final api = auth.apiService;
    final token = api.token;
    final canApi = token != null &&
        token != 'demo_token' &&
        token != 'test2_token' &&
        !auth.isOfflineStyleAccount;
    if (canApi) {
      try {
        await api.sendSupportMessage(
          kind: kind,
          subject: subject,
          body: body,
          appVersion: version,
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Сообщение отправлено')),
          );
        }
        return true;
      } catch (e) {
        // fallback ниже — без пугающего snackbar про SMTP, просто пробуем клиент
      }
    }
    final fullBody = 'Версия: $version\n\n$body';
    final ok = await _launchMailto(
      AppConstants.supportEmail,
      subject: subject,
      body: fullBody,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Не удалось открыть почту. Напишите на ${AppConstants.supportEmail}',
          ),
        ),
      );
    }
    return ok;
  }

  /// Диалог «Сообщить о проблеме»: текст + прикрепление фото
  static Future<void> _showFeedbackDialog(BuildContext context, String version) async {
    final bodyController = TextEditingController();
    List<String> photoPaths = [];
    final picker = ImagePicker();

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Сообщить о проблеме'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Опишите баг или ошибку. Сообщение уйдёт на ${AppConstants.feedbackEmail}',
                    style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bodyController,
                    decoration: const InputDecoration(
                      hintText: 'Опишите проблему...',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                    maxLines: 4,
                  ),
                  const SizedBox(height: 12),
                  Text('Приложить фото:', style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context))),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    children: [
                      ...photoPaths.map((p) => Chip(
                        label: Text( p.split(RegExp(r'[/\\]')).last.length > 12 ? '${p.split(RegExp(r'[/\\]')).last.substring(0, 12)}…' : p.split(RegExp(r'[/\\]')).last),
                        onDeleted: () => setDialogState(() => photoPaths = List.from(photoPaths)..remove(p)),
                      )),
                      ActionChip(
                        avatar: const Icon(Icons.add_photo_alternate, size: 20),
                        label: const Text('Добавить фото'),
                        onPressed: () async {
                          final x = await picker.pickImage(source: ImageSource.gallery);
                          if (x != null && context.mounted) setDialogState(() => photoPaths.add(x.path));
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () async {
                  final body = bodyController.text.trim();
                  final text = body.isEmpty ? 'Опишите проблему здесь.' : body;
                  Navigator.pop(ctx);
                  if (photoPaths.isEmpty) {
                    await _sendTextToSupport(
                      context: context,
                      kind: 'problem',
                      subject: 'Проблема в Car Soul',
                      body: text,
                      version: version,
                    );
                  } else {
                    try {
                      await Share.shareXFiles(
                        photoPaths.map((p) => XFile(p)).toList(),
                        text: 'Версия: $version\n\n$text',
                        subject: 'Проблема в Car Soul',
                        sharePositionOrigin: Rect.zero,
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Ошибка отправки: $e')),
                        );
                      }
                    }
                  }
                },
                child: const Text('Отправить'),
              ),
            ],
          );
        },
      ),
    );
    bodyController.dispose();
  }

  /// Диалог обращения в поддержку.
  static Future<void> _showSupportDialog(BuildContext context, String version) async {
    final bodyController = TextEditingController();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Написать в поддержку'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Опишите вопрос. Сообщение уйдёт на ${AppConstants.supportEmail}',
                style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bodyController,
                decoration: const InputDecoration(
                  hintText: 'Ваш вопрос…',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                maxLines: 5,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () async {
              final body = bodyController.text.trim();
              final text =
                  body.isEmpty ? 'Здравствуйте! Нужна помощь по Car Soul.' : body;
              Navigator.pop(ctx);
              await _sendTextToSupport(
                context: context,
                kind: 'support',
                subject: 'Поддержка Car Soul',
                body: text,
                version: version,
              );
            },
            child: const Text('Отправить'),
          ),
        ],
      ),
    );
    bodyController.dispose();
  }

  static Future<void> _showChangePasswordDialog(BuildContext context) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Сменить пароль'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: currentCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Текущий пароль',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: newCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Новый пароль',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Повторите новый пароль',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        final cur = currentCtrl.text;
                        final neu = newCtrl.text;
                        final conf = confirmCtrl.text;
                        if (neu.length < 6) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Новый пароль — не короче 6 символов'),
                            ),
                          );
                          return;
                        }
                        if (neu != conf) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Пароли не совпадают')),
                          );
                          return;
                        }
                        setDialogState(() => busy = true);
                        try {
                          final api =
                              Provider.of<AuthProvider>(context, listen: false)
                                  .apiService;
                          await api.changePassword(
                            currentPassword: cur,
                            newPassword: neu,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Пароль обновлён')),
                            );
                          }
                        } catch (e) {
                          setDialogState(() => busy = false);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('$e')),
                            );
                          }
                        }
                      },
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Сохранить'),
              ),
            ],
          );
        },
      ),
    );
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  /// Диалог «Отправить отзыв»: текст + прикрепление фото, отправка на feedbackEmail (как «Сообщить о проблеме»)
  static Future<void> _showReviewDialog(BuildContext context, String version) async {
    final bodyController = TextEditingController();
    List<String> photoPaths = [];
    final picker = ImagePicker();

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Отправить отзыв'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Расскажите, что понравилось в приложении. Письмо будет отправлено на ${AppConstants.feedbackEmail}',
                    style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bodyController,
                    decoration: const InputDecoration(
                      hintText: 'Напишите ваш отзыв...',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                    maxLines: 4,
                  ),
                  const SizedBox(height: 12),
                  Text('Приложить фото:', style: TextStyle(fontSize: 13, color: HubTheme.mutedTextOf(context))),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    children: [
                      ...photoPaths.map((p) => Chip(
                        label: Text( p.split(RegExp(r'[/\\]')).last.length > 12 ? '${p.split(RegExp(r'[/\\]')).last.substring(0, 12)}…' : p.split(RegExp(r'[/\\]')).last),
                        onDeleted: () => setDialogState(() => photoPaths = List.from(photoPaths)..remove(p)),
                      )),
                      ActionChip(
                        avatar: const Icon(Icons.add_photo_alternate, size: 20),
                        label: const Text('Добавить фото'),
                        onPressed: () async {
                          final x = await picker.pickImage(source: ImageSource.gallery);
                          if (x != null && context.mounted) setDialogState(() => photoPaths.add(x.path));
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () async {
                  final body = bodyController.text.trim();
                  final text = body.isEmpty ? 'Ваш отзыв здесь.' : body;
                  Navigator.pop(ctx);
                  if (photoPaths.isEmpty) {
                    await _sendTextToSupport(
                      context: context,
                      kind: 'feedback',
                      subject: 'Отзыв о Car Soul',
                      body: text,
                      version: version,
                    );
                  } else {
                    try {
                      await Share.shareXFiles(
                        photoPaths.map((p) => XFile(p)).toList(),
                        text: 'Версия: $version\n\n$text',
                        subject: 'Отзыв о Car Soul',
                        sharePositionOrigin: Rect.zero,
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Ошибка отправки: $e')),
                        );
                      }
                    }
                  }
                },
                child: const Text('Отправить'),
              ),
            ],
          );
        },
      ),
    );
    bodyController.dispose();
  }

  static Future<void> _openBetaSurvey(BuildContext context) async {
    final url = AppConstants.betaTesterSurveyUrl.trim();
    if (url.isNotEmpty && await _launchExternalUrl(url)) {
      return;
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Опрос для тестировщиков'),
        content: const Text(
          'Ссылку на Google Form пришлёт организатор теста на email или в чат.\n\n'
          'Полный текст вопросов: car_soul_flutter/docs/beta_tester_survey_ru.md',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: AppUpdateService.ensureLocalResolved(),
      builder: (context, _) {
        final version = AppUpdateService.localLabel;
        return Scaffold(
      appBar: AppBar(
        title: const Text('Настройки приложения'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Подписка',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          const _SubscriptionSettingsCard(),
          const SizedBox(height: 24),
          const Text(
            'Внешний вид',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Consumer<ThemeModeProvider>(
              builder: (context, themeProvider, _) {
                return ListTile(
                  leading: const Icon(Icons.brightness_6_outlined),
                  title: const Text('Тема'),
                  subtitle: DropdownButtonHideUnderline(
                    child: DropdownButton<ThemeMode>(
                      isExpanded: true,
                      value: themeProvider.themeMode,
                      items: const [
                        DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text('Как в системе'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text('Светлая'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.dark,
                          child: Text('Тёмная'),
                        ),
                      ],
                      onChanged: (mode) {
                        if (mode != null) themeProvider.setThemeMode(mode);
                      },
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Голос',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          const VoiceSettingsCard(),
          const SizedBox(height: 24),
          const Text(
            'Карта',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Consumer<MapProviderSettings>(
              builder: (context, mapProvider, _) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.map_outlined),
                      title: const Text('Провайдер карты'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: mapProvider.mapProvider,
                              items: const [
                                DropdownMenuItem(
                                  value: AppConstants.mapProviderYandex,
                                  child: Text('Яндекс (основная 2D/3D)'),
                                ),
                                DropdownMenuItem(
                                  value: AppConstants.mapProviderTwoGis,
                                  child: Text('2ГИС (3D → Libre резерв)'),
                                ),
                                DropdownMenuItem(
                                  value: AppConstants.mapProviderOsm,
                                  child: Text('OSM (3D → Libre резерв)'),
                                ),
                              ],
                              onChanged: (v) async {
                                if (v == null) return;
                                await mapProvider.setMapProvider(v);
                              },
                            ),
                          ),
                          Text(
                            'Кнопка 3D на Яндексе — плавный наклон камеры. '
                            'Libre Map — резерв для OSM/2ГИС.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: Icon(
                        Icons.swap_horiz,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: const Text('Кнопки под правую руку'),
                      subtitle: Text(
                        mapProvider.mapCarMeFabOnRight
                            ? 'Карта и строка сообщения — справа'
                            : 'Карта и строка сообщения — слева',
                      ),
                      value: mapProvider.mapCarMeFabOnRight,
                      onChanged: (onRight) {
                        mapProvider.setMapCarMeFabOnRight(onRight);
                      },
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          if (FeatureFlags.showIncompleteFeaturesWatch(context))
            FutureBuilder<Map<String, String>>(
              future: _loadOdometerBgDiagnostics(),
              builder: (context, snapshot) {
                final data = snapshot.data;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.speed_outlined),
                    title: const Text('Фоновая синхронизация одометра'),
                    subtitle: Text(
                      data == null
                          ? 'Загрузка...'
                          : 'Авто: ${data['selected_car']}\n'
                              'Статус: ${data['status']}\n'
                              'Последний запуск: ${data['last_run']}\n'
                              'Последний успешный sync: ${data['last_success']}\n'
                              'Ошибка: ${data['last_error']}',
                    ),
                    isThreeLine: true,
                  ),
                );
              },
            ),
          if (FeatureFlags.showIncompleteFeaturesWatch(context)) const SizedBox(height: 24),
          const Text(
            'Чат и телематика',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: const _EnhancedTelemetrySettingsTile(),
          ),
          const SizedBox(height: 8),
          Card(
            child: const _NotificationLevelSettingsTile(),
          ),
          const SizedBox(height: 8),
          Card(
            child: const _SosNotificationsSettingsTile(),
          ),
          const SizedBox(height: 8),
          Card(
            child: const SosEmergencyContactsSettingsCard(),
          ),
          const SizedBox(height: 24),
          const Text(
            'Обучение',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.school_outlined),
              title: const Text('Повторить знакомство с приложением'),
              subtitle: const Text(
                'Машина на связи: чат, карта, сервис, забота об авто',
              ),
              onTap: () async {
                await FeatureTourService.reset();
                if (context.mounted) {
                  Navigator.of(context).pop(true);
                }
              },
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Аккаунт',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Сменить пароль'),
                  subtitle: const Text('Задайте новый пароль для входа'),
                  onTap: () => _showChangePasswordDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.password_outlined),
                  title: const Text('Восстановить пароль'),
                  subtitle: const Text('Код придёт на email'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ForgotPasswordScreen(
                          initialEmail:
                              Provider.of<AuthProvider>(context, listen: false)
                                      .email ??
                                  '',
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Обратная связь',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                if (FeatureFlags.showIncompleteFeaturesWatch(context) &&
                    AppConstants.publicBetaRelease)
                  ListTile(
                    leading: const Icon(Icons.poll_outlined),
                    title: const Text('Опрос для тестировщиков'),
                    subtitle: const Text(
                      'Оценка приложения и готовность платить (1 раз в 1–2 недели)',
                    ),
                    onTap: () => _openBetaSurvey(context),
                  ),
                if (FeatureFlags.showIncompleteFeaturesWatch(context) &&
                    AppConstants.publicBetaRelease)
                  const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.thumb_up_outlined),
                  title: const Text('Отправить отзыв'),
                  subtitle: const Text('Расскажите, что понравилось'),
                  onTap: () => _showReviewDialog(context, version),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bug_report_outlined),
                  title: const Text('Сообщить о проблеме'),
                  subtitle: const Text('Опишите баг или ошибку, можно приложить фото'),
                  onTap: () => _showFeedbackDialog(context, version),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Поддержка',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.support_agent_outlined),
                  title: const Text('Поддержка'),
                  subtitle: Text(AppConstants.supportEmail),
                  onTap: () => _showSupportDialog(context, version),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Политика конфиденциальности'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('Поделиться приложением'),
                  subtitle: const Text('Рассказать друзьям о Car Soul'),
                  onTap: () async {
                    try {
                      await Share.share(
                        AppConstants.appSharePromoText(),
                        subject: 'Car Soul',
                        sharePositionOrigin: Rect.zero,
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Не удалось открыть меню отправки: $e')),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'О приложении',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('Версия приложения'),
                  trailing: Text(
                    version,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Divider(height: 1),
                const _AppUpdateSettingsTile(),
                if (FeatureFlags.showIncompleteFeaturesWatch(context)) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.timeline),
                    title: const Text('Фазы разработки'),
                    subtitle: const Text('Roadmap · только для тестировщиков'),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => const PhasesScreen(),
                        ),
                      );
                    },
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('О Car Soul'),
                  subtitle: const Text(
                    'Автомобиль, который заговорил: устройство на авто и приложение. '
                    'Диалог, сервис, расходы и диагностика — через чат с вашей машиной.',
                  ),
                  isThreeLine: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
      },
    );
  }
}

/// Остаток оплаченного периода + ссылка на оплату (лендинг / ЮKassa).
class _SubscriptionSettingsCard extends StatefulWidget {
  const _SubscriptionSettingsCard();

  @override
  State<_SubscriptionSettingsCard> createState() =>
      _SubscriptionSettingsCardState();
}

class _SubscriptionSettingsCardState extends State<_SubscriptionSettingsCard>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AuthProvider>().syncYookassaAndRefresh(attempts: 3);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<AuthProvider>().syncYookassaAndRefresh(attempts: 6);
    }
  }

  Future<void> _openPay(AuthProvider auth) async {
    // Сначала платёж через рабочий HTTP API → сразу ЮKassa (без хрупкого HTTPS sslip).
    try {
      final body = <String, dynamic>{};
      final tk = (auth.subscriptionTariffKey ?? '').trim();
      if (tk.isNotEmpty) body['tariff_key'] = tk;
      final data = await auth.apiService.post('/billing/create-payment', body);
      final paymentId =
          (data['payment_id'] ?? data['id'] ?? '').toString().trim();
      if (paymentId.isNotEmpty) {
        await auth.rememberYookassaPaymentId(paymentId);
      }
      final url = (data['confirmation_url'] ?? data['confirmation_url'] ?? '')
          .toString()
          .trim();
      if (url.isNotEmpty) {
        final ok = await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        );
        if (ok && mounted) {
          unawaited(auth.syncYookassaAndRefresh(attempts: 8));
        }
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось открыть оплату ЮKassa')),
          );
        }
        return;
      }
    } catch (_) {}

    final uri = Uri.parse(auth.subscriptionPayUrl);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть страницу оплаты')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          if (auth.isOfflineStyleAccount) {
            return const ListTile(
              leading: Icon(Icons.workspace_premium_outlined),
              title: Text('Подписка'),
              subtitle: Text('Демо / тест — без ограничений'),
            );
          }

          if (auth.isFreeTier) {
            final tariffName = (auth.subscriptionTariffName ?? '').trim();
            return Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: const Text('Тариф Free'),
                  subtitle: Text(
                    tariffName.isNotEmpty
                        ? '$tariffName · ежедневник без трекера'
                        : 'Ежедневник без трекера · без оплаты подписки',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.gps_fixed_outlined),
                  title: const Text('Возможности с трекером'),
                  subtitle: const Text(
                    'Местоположение автомобиля, пробег, телематика',
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => TrackerBenefitsScreen.open(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.swap_horiz_outlined),
                  title: const Text('Перейти на тариф с трекером'),
                  subtitle: const Text('Заявка менеджеру Car Soul'),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => _openChangeTariff(auth),
                ),
              ],
            );
          }

          final days = auth.subscriptionDaysLeft;
          final blocked = auth.subscriptionBlocked;
          final status = (auth.subscriptionStatus ?? '').trim();
          final amount = auth.subscriptionAmountRub;
          final tariffName = (auth.subscriptionTariffName ?? '').trim();
          String subtitle;
          if (blocked || status == 'expired') {
            subtitle = 'Срок истёк — продлите доступ';
          } else if (days != null) {
            subtitle = days == 1
                ? 'Остался 1 день до блокировки'
                : 'Осталось $days дн. до блокировки';
            if (status == 'expiring') {
              subtitle = '$subtitle · скоро закончится';
            }
          } else {
            subtitle = 'Статус подписки загружается…';
          }
          if (tariffName.isNotEmpty && amount != null && amount > 0) {
            subtitle =
                '$subtitle · $tariffName · ${amount.toStringAsFixed(0)} ₽/мес';
          } else if (tariffName.isNotEmpty) {
            subtitle = '$subtitle · $tariffName';
          } else if (amount != null && amount > 0) {
            subtitle = '$subtitle · ${amount.toStringAsFixed(0)} ₽/мес';
          }

          return Column(
            children: [
              ListTile(
                leading: Icon(
                  blocked
                      ? Icons.lock_outline
                      : Icons.workspace_premium_outlined,
                  color: blocked
                      ? Colors.redAccent
                      : (status == 'expiring' ? Colors.orange : null),
                ),
                title: Text(
                  blocked ? 'Подписка неактивна' : 'Подписка активна',
                ),
                subtitle: Text(subtitle),
                trailing: IconButton(
                  tooltip: 'Обновить',
                  onPressed: () =>
                      auth.syncYookassaAndRefresh(attempts: 3),
                  icon: const Icon(Icons.refresh),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.payment_outlined),
                title: const Text('Оплатить / продлить'),
                subtitle: const Text('Откроется оплата ЮKassa'),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => _openPay(auth),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.swap_horiz_outlined),
                title: const Text('Сменить тариф'),
                subtitle: const Text('Заявка менеджеру Car Soul'),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => _openChangeTariff(auth),
              ),
            ],
          );
        },
      ),
    );
  }

  String _money(num? v) {
    if (v == null) return '—';
    final n = v.round();
    return '$n ₽';
  }

  Future<void> _openChangeTariff(AuthProvider auth) async {
    List<Map<String, dynamic>> tariffs = [];
    try {
      final data = await auth.apiService.get('/billing/tariffs');
      final raw = data['tariffs'];
      if (raw is List) {
        tariffs = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    if (!mounted) return;
    if (tariffs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось загрузить тарифы')),
      );
      return;
    }
    tariffs.sort((a, b) {
      final sa = (a['sort_order'] is num) ? (a['sort_order'] as num).toInt() : 0;
      final sb = (b['sort_order'] is num) ? (b['sort_order'] as num).toInt() : 0;
      return sa.compareTo(sb);
    });
    final currentKey = (auth.subscriptionTariffKey ?? '').trim().toLowerCase();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Сменить тариф',
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Выберите тариф — заявка уйдёт менеджеру, он свяжется с вами.',
                  style: TextStyle(color: HubTheme.mutedTextOf(context), height: 1.35),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: MediaQuery.sizeOf(ctx).height * 0.62,
                  child: ListView.separated(
                    itemCount: tariffs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final t = tariffs[i];
                      final key = (t['key'] ?? '').toString();
                      final name = (t['short_name'] ?? t['name'] ?? key).toString();
                      final desc = (t['description'] ?? '').toString().trim();
                      final monthly = t['monthly_price'];
                      final equip = t['equipment_price'];
                      final promo = t['equipment_promo_price'];
                      final install = t['install_price'];
                      final installNote = (t['install_note'] ?? '').toString();
                      final isCurrent = key.toLowerCase() == currentKey;
                      return Material(
                        color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  if (isCurrent)
                                    Text(
                                      'текущий',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(ctx).colorScheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              if (desc.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(desc, style: const TextStyle(height: 1.35)),
                              ],
                              const SizedBox(height: 10),
                              Text('Подписка: ${_money(monthly is num ? monthly : null)}/мес'),
                              Text(
                                'Оборудование: ${_money(equip is num ? equip : null)}'
                                '${promo is num ? ' (акция: ${_money(promo)})' : ''}',
                              ),
                              Text(
                                'Монтаж: ${_money(install is num ? install : null)}'
                                '${installNote.isNotEmpty ? ' · $installNote' : ''}',
                              ),
                              const SizedBox(height: 10),
                              FilledButton(
                                onPressed: isCurrent
                                    ? null
                                    : () => _submitTariffChangeRequest(
                                          auth: auth,
                                          tariff: t,
                                        ),
                                child: Text(
                                  isCurrent ? 'Уже выбран' : 'Выбрать',
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submitTariffChangeRequest({
    required AuthProvider auth,
    required Map<String, dynamic> tariff,
  }) async {
    final name = (tariff['short_name'] ?? tariff['name'] ?? tariff['key'] ?? '')
        .toString();
    final key = (tariff['key'] ?? '').toString();
    final monthly = tariff['monthly_price'];
    final equip = tariff['equipment_price'];
    final install = tariff['install_price'];
    final body = StringBuffer()
      ..writeln('Заявка на смену тарифа Car Soul')
      ..writeln()
      ..writeln('Клиент:')
      ..writeln('ID: ${auth.userId ?? '—'}')
      ..writeln('Имя: ${(auth.userFullName ?? '').trim().isEmpty ? '—' : auth.userFullName}')
      ..writeln('Email: ${(auth.email ?? '').trim().isEmpty ? '—' : auth.email}')
      ..writeln('Телефон: ${(auth.userPhone ?? '').trim().isEmpty ? '—' : auth.userPhone}')
      ..writeln()
      ..writeln('Текущий тариф: ${(auth.subscriptionTariffName ?? auth.subscriptionTariffKey ?? '—')}')
      ..writeln()
      ..writeln('Хочет перейти на:')
      ..writeln('$name (key: $key)')
      ..writeln('Подписка: ${_money(monthly is num ? monthly : null)}/мес')
      ..writeln('Оборудование: ${_money(equip is num ? equip : null)}')
      ..writeln('Монтаж: ${_money(install is num ? install : null)}')
      ..writeln()
      ..writeln('Пожалуйста, свяжитесь с клиентом для оформления перехода.');

    final version = AppUpdateService.localLabel;
    if (!mounted) return;
    Navigator.of(context).maybePop();
    final ok = await AppSettingsScreen._sendTextToSupport(
      context: context,
      kind: 'support',
      subject: 'Хочу перейти на другой тариф',
      body: body.toString(),
      version: version,
    );
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Заявка отправлена. Менеджер свяжется с вами.'),
        ),
      );
    }
  }
}

/// Частый опрос телематики только на вкладке «Чат» и при включённой опции.
class _EnhancedTelemetrySettingsTile extends StatefulWidget {
  const _EnhancedTelemetrySettingsTile();

  @override
  State<_EnhancedTelemetrySettingsTile> createState() => _EnhancedTelemetrySettingsTileState();
}

class _EnhancedTelemetrySettingsTileState extends State<_EnhancedTelemetrySettingsTile> {
  bool _loading = true;
  bool _value = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _value = p.getBool(AppConstants.enhancedTelemetryControlKey) ?? false;
        _loading = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ListTile(
        leading: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('Усиленный контроль'),
        subtitle: Text('Загрузка…'),
      );
    }
    return SwitchListTile(
      secondary: Icon(
        Icons.shield_moon_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: const Text('Усиленный контроль'),
      subtitle: const Text(
        'На вкладке «Чат» чаще опрашивать телематику (удобно для безопасности). '
        'Увеличивает расход батареи и нагрузку на API; без опции — реже, раз в 2 минуты.',
      ),
      isThreeLine: true,
      value: _value,
      onChanged: (v) async {
        setState(() => _value = v);
        final p = await SharedPreferences.getInstance();
        await p.setBool(AppConstants.enhancedTelemetryControlKey, v);
      },
    );
  }
}

class _NotificationLevelSettingsTile extends StatefulWidget {
  const _NotificationLevelSettingsTile();

  @override
  State<_NotificationLevelSettingsTile> createState() =>
      _NotificationLevelSettingsTileState();
}

class _NotificationLevelSettingsTileState
    extends State<_NotificationLevelSettingsTile> {
  bool _loading = true;
  String _value = AppConstants.notificationLevelAll;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _value = prefs.getString(AppConstants.notificationLevelKey) ??
            AppConstants.notificationLevelAll;
        _loading = false;
      });
    });
  }

  String _subtitle(String value) {
    switch (value) {
      case AppConstants.notificationLevelAll:
        return 'Все авто-сообщения и плановые уведомления.';
      case AppConstants.notificationLevelOff:
        return 'Авто-уведомления и авто-сообщения отключены.';
      default:
        return 'Тревоги и редкие сообщения (новости, идеи поездок).';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ListTile(
        leading: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('Уведомления'),
        subtitle: Text('Загрузка…'),
      );
    }
    return ListTile(
      leading: Icon(
        Icons.notifications_active_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: const Text('Уведомления'),
      subtitle: Text(_subtitle(_value)),
      trailing: DropdownButton<String>(
        value: _value,
        underline: const SizedBox.shrink(),
        items: const [
          DropdownMenuItem(
            value: AppConstants.notificationLevelAll,
            child: Text('Все'),
          ),
          DropdownMenuItem(
            value: AppConstants.notificationLevelMedium,
            child: Text('Средние'),
          ),
          DropdownMenuItem(
            value: AppConstants.notificationLevelOff,
            child: Text('Выкл'),
          ),
        ],
        onChanged: (value) async {
          if (value == null) return;
          setState(() => _value = value);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(AppConstants.notificationLevelKey, value);
        },
      ),
    );
  }
}

class _SosNotificationsSettingsTile extends StatefulWidget {
  const _SosNotificationsSettingsTile();

  @override
  State<_SosNotificationsSettingsTile> createState() =>
      _SosNotificationsSettingsTileState();
}

class _SosNotificationsSettingsTileState
    extends State<_SosNotificationsSettingsTile> {
  bool _enabled = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await SosClient.notificationsEnabled();
    if (!mounted) return;
    setState(() {
      _enabled = v;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const ListTile(
        title: Text('Уведомления SOS от друзей'),
        trailing: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return SwitchListTile(
      title: const Text('Уведомления SOS от друзей'),
      subtitle: const Text(
        'Пуш, когда друг просит помощь. Сигналы на карте и в чате остаются.',
      ),
      value: _enabled,
      onChanged: (v) async {
        setState(() => _enabled = v);
        await SosClient.setNotificationsEnabled(v);
      },
    );
  }
}

class _AppUpdateSettingsTile extends StatefulWidget {
  const _AppUpdateSettingsTile();

  @override
  State<_AppUpdateSettingsTile> createState() => _AppUpdateSettingsTileState();
}

class _AppUpdateSettingsTileState extends State<_AppUpdateSettingsTile> {
  bool _loading = true;
  bool _downloading = false;
  AppRemoteVersion? _remote;
  bool _available = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check({bool force = false}) async {
    setState(() => _loading = true);
    final remote = await AppUpdateService.fetchLatest(force: force);
    final available = await AppUpdateService.isUpdateAvailable(force: force);
    if (!mounted) return;
    setState(() {
      _remote = remote;
      _available = available;
      _loading = false;
    });
  }

  Future<void> _openDownload() async {
    if (_downloading) return;
    if (CarsoulDistribution.isPlayStore) {
      final play = AppConstants.playStoreUrl.trim();
      if (play.isNotEmpty) {
        await AppSettingsScreen._launchExternalUrl(play);
      }
      return;
    }
    final remoteUrl = (_remote?.apkUrl ?? '').trim();
    final url = remoteUrl.isNotEmpty ? remoteUrl : AppConstants.appDownloadUrl;

    setState(() => _downloading = true);

    // Как раньше: сначала браузер / системная загрузка (все старые сборки так же).
    final ok = await AppSettingsScreen._launchExternalUrl(url);
    if (ok) {
      if (mounted) {
        setState(() => _downloading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Загрузка должна начаться в браузере. Проверьте шторку '
              'уведомлений или папку «Загрузки». '
              'Если файла нет — нажмите «Скачать» ещё раз (встроенная загрузка).',
            ),
            duration: Duration(seconds: 8),
          ),
        );
      }
      return;
    }

    final result = await showDialog<({bool ok, String message})>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ApkDownloadProgressDialog(
        apkUrl: url.contains('/api/v1/app/apk')
            ? AppConstants.appDownloadUrl
            : url,
      ),
    );
    if (mounted) setState(() => _downloading = false);

    if (result != null && result.ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message)),
        );
      }
      return;
    }

    try {
      await Share.share(
        url,
        subject: 'Car Soul — обновление ${_remote?.label ?? ''}'.trim(),
        sharePositionOrigin: Rect.zero,
      );
      return;
    } catch (_) {}

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result != null && result.message.isNotEmpty
              ? '${result.message}\n$url'
              : 'Не удалось скачать. Ссылка:\n$url',
        ),
        duration: const Duration(seconds: 10),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    if (_loading) {
      return const ListTile(
        leading: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('Проверка обновлений…'),
      );
    }
    final play = CarsoulDistribution.isPlayStore;
    final actionLabel = play ? 'Google Play' : 'Скачать';
    if (_available && _remote != null) {
      return ListTile(
        leading: Badge(
          smallSize: 10,
          child: Icon(Icons.system_update_alt, color: primary),
        ),
        title: const Text('Доступна новая версия'),
        subtitle: Text(
          _remote!.notes.isNotEmpty
              ? '${_remote!.label}\n${_remote!.notes}'
              : play
                  ? 'Версия ${_remote!.label} — обновите в Google Play'
                  : 'Версия ${_remote!.label} — скачайте и установите APK',
        ),
        isThreeLine: _remote!.notes.isNotEmpty,
        trailing: FilledButton(
          onPressed: _openDownload,
          child: Text(actionLabel),
        ),
        onTap: _openDownload,
        onLongPress: () async {
          await AppUpdateService.dismissUntilBuild(_remote!.build);
          await AppIconBadgeService.setUpdateAvailable(false);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Напоминание скрыто до следующего релиза')),
            );
          }
        },
      );
    }
    return ListTile(
      leading: const Icon(Icons.check_circle_outline),
      title: const Text('Обновления'),
      subtitle: Text(
        _remote == null
            ? 'Не удалось проверить. У вас ${AppUpdateService.localLabel}'
            : 'У вас актуальная версия (${AppUpdateService.localLabel})',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: _openDownload,
            child: Text(actionLabel),
          ),
          IconButton(
            tooltip: 'Проверить снова',
            icon: const Icon(Icons.refresh),
            onPressed: () => _check(force: true),
          ),
        ],
      ),
    );
  }
}

class _ApkDownloadProgressDialog extends StatefulWidget {
  const _ApkDownloadProgressDialog({required this.apkUrl});

  final String apkUrl;

  @override
  State<_ApkDownloadProgressDialog> createState() =>
      _ApkDownloadProgressDialogState();
}

class _ApkDownloadProgressDialogState extends State<_ApkDownloadProgressDialog> {
  double? _progress;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final r = await AppApkDownloadService.downloadAndPromptInstall(
      widget.apkUrl,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );
    if (!mounted) return;
    Navigator.of(context).pop(r);
  }

  @override
  Widget build(BuildContext context) {
    final p = _progress;
    final label = p == null
        ? 'Подключение к серверу…'
        : p >= 1
            ? 'Запуск установки…'
            : 'Загрузка ${(p * 100).clamp(0, 100).toStringAsFixed(0)} %';
    return AlertDialog(
      title: const Text('Загрузка CarSoul'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: p == null ? null : p.clamp(0.0, 1.0),
          ),
        ],
      ),
    );
  }
}
