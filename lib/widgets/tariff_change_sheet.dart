import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/auth_provider.dart';
import '../services/app_update_service.dart';
import '../utils/constants.dart';
import '../ui/hub_theme.dart';

String tariffMoney(num? v) {
  if (v == null) return '—';
  final n = v.round();
  return '$n ₽';
}

/// Лист выбора тарифа (как «Сменить тариф» в настройках).
Future<void> showTariffChangeSheet(BuildContext context) async {
  final auth = Provider.of<AuthProvider>(context, listen: false);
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
  if (!context.mounted) return;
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
  final sheetHeight = MediaQuery.sizeOf(context).height;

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
                'Выбор тарифа',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Выберите тариф с трекером — заявка уйдёт менеджеру, он свяжется с вами.',
                style: TextStyle(color: HubTheme.mutedTextOf(context), height: 1.35),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: sheetHeight * (sheetHeight < 640 ? 0.55 : 0.62),
                child: ListView.separated(
                  itemCount: tariffs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final t = tariffs[i];
                    final key = (t['key'] ?? '').toString();
                    if (key.toLowerCase() == 'free') {
                      return const SizedBox.shrink();
                    }
                    final name =
                        (t['short_name'] ?? t['name'] ?? key).toString();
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
                            Text(
                              'Подписка: ${tariffMoney(monthly is num ? monthly : null)}/мес',
                            ),
                            Text(
                              'Оборудование: ${tariffMoney(equip is num ? equip : null)}'
                              '${promo is num ? ' (акция: ${tariffMoney(promo)})' : ''}',
                            ),
                            Text(
                              'Монтаж: ${tariffMoney(install is num ? install : null)}'
                              '${installNote.isNotEmpty ? ' · $installNote' : ''}',
                            ),
                            const SizedBox(height: 10),
                            FilledButton(
                              onPressed: isCurrent
                                  ? null
                                  : () => _submitTariffChangeRequest(
                                        context: ctx,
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
  required BuildContext context,
  required AuthProvider auth,
  required Map<String, dynamic> tariff,
}) async {
  final name =
      (tariff['short_name'] ?? tariff['name'] ?? tariff['key'] ?? '').toString();
  final key = (tariff['key'] ?? '').toString();
  final monthly = tariff['monthly_price'];
  final equip = tariff['equipment_price'];
  final install = tariff['install_price'];
  final body = StringBuffer()
    ..writeln('Заявка на смену тарифа Car Soul')
    ..writeln()
    ..writeln('Клиент:')
    ..writeln('ID: ${auth.userId ?? '—'}')
    ..writeln(
      'Имя: ${(auth.userFullName ?? '').trim().isEmpty ? '—' : auth.userFullName}',
    )
    ..writeln(
      'Email: ${(auth.email ?? '').trim().isEmpty ? '—' : auth.email}',
    )
    ..writeln(
      'Телефон: ${(auth.userPhone ?? '').trim().isEmpty ? '—' : auth.userPhone}',
    )
    ..writeln()
    ..writeln(
      'Текущий тариф: ${auth.subscriptionTariffName ?? auth.subscriptionTariffKey ?? '—'}',
    )
    ..writeln()
    ..writeln('Хочет перейти на:')
    ..writeln('$name (key: $key)')
    ..writeln('Подписка: ${tariffMoney(monthly is num ? monthly : null)}/мес')
    ..writeln('Оборудование: ${tariffMoney(equip is num ? equip : null)}')
    ..writeln('Монтаж: ${tariffMoney(install is num ? install : null)}')
    ..writeln()
    ..writeln('Пожалуйста, свяжитесь с клиентом для оформления перехода.');

  final version = AppUpdateService.localLabel;
  if (!context.mounted) return;
  Navigator.of(context).maybePop();
  final ok = await _sendTextToSupport(
    context: context,
    auth: auth,
    subject: 'Хочу перейти на другой тариф',
    body: body.toString(),
    version: version,
  );
  if (!context.mounted) return;
  if (ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Заявка отправлена. Менеджер свяжется с вами.'),
      ),
    );
  }
}

Future<bool> _sendTextToSupport({
  required BuildContext context,
  required AuthProvider auth,
  required String subject,
  required String body,
  required String version,
}) async {
  final api = auth.apiService;
  final token = api.token;
  final canApi = token != null &&
      token != 'demo_token' &&
      token != 'test2_token' &&
      !auth.isOfflineStyleAccount;
  if (canApi) {
    try {
      await api.sendSupportMessage(
        kind: 'support',
        subject: subject,
        body: body,
        appVersion: version,
      );
      return true;
    } catch (_) {}
  }
  final fullBody = 'Версия: $version\n\n$body';
  final uri = Uri(
    scheme: 'mailto',
    path: AppConstants.supportEmail,
    queryParameters: {
      'subject': subject,
      'body': fullBody,
    },
  );
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri);
    return true;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Не удалось открыть почту. Напишите на ${AppConstants.supportEmail}',
        ),
      ),
    );
  }
  return false;
}
