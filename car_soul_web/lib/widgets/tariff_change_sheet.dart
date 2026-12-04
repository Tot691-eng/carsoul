import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../local_store.dart';
import '../screens/privacy_policy_screen.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

String tariffMoney(num? v) {
  if (v == null) return '—';
  return '${v.round()} ₽';
}

/// Паритет Android `showTariffChangeSheet`: заявка менеджеру через support.
Future<void> showTariffChangeSheet(BuildContext context) async {
  final session = context.read<Session>();
  List<Map<String, dynamic>> tariffs = [];
  try {
    final data = await session.api.billingTariffs();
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
  final me = session.me ?? const {};
  final currentKey =
      (me['tariff_key'] ?? me['subscription_tariff_key'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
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
                'Оплата — реальный YooKassa через POST /billing/create-payment '
                '(как в Настройки → Подписка). Заявка менеджеру — для тарифов '
                'с оборудованием/монтажом, где нужен ручной переход.',
                style: TextStyle(
                  color: HubTheme.mutedTextOf(context),
                  height: 1.35,
                ),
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
                            if (isCurrent)
                              const FilledButton(
                                onPressed: null,
                                child: Text('Уже выбран'),
                              )
                            else ...[
                              FilledButton.icon(
                                onPressed: () => unawaited(
                                  _payTariffYookassa(
                                    context: ctx,
                                    session: session,
                                    tariff: t,
                                  ),
                                ),
                                icon: const Icon(Icons.payment_outlined),
                                label: const Text('Оплатить в ЮKassa'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: () => _submitTariffChangeRequest(
                                  context: ctx,
                                  session: session,
                                  tariff: t,
                                ),
                                child: const Text('Заявка менеджеру'),
                              ),
                            ],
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

Future<void> _payTariffYookassa({
  required BuildContext context,
  required Session session,
  required Map<String, dynamic> tariff,
}) async {
  final key = (tariff['key'] ?? '').toString().trim();
  if (key.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('У тарифа нет ключа для оплаты')),
      );
    }
    return;
  }
  try {
    final data = await session.api.createBillingPayment(tariffKey: key);
    final paymentId =
        (data['payment_id'] ?? data['id'] ?? '').toString().trim();
    if (paymentId.isNotEmpty) {
      await LocalStore.saveLastYookassaPaymentId(paymentId);
    }
    final url = (data['confirmation_url'] ?? '').toString().trim();
    if (url.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Сервер не вернул ссылку оплаты')),
        );
      }
      return;
    }
    if (context.mounted) Navigator.of(context).maybePop();
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть оплату ЮKassa')),
      );
      return;
    }
    try {
      await session.api.syncBillingPayment(paymentId: paymentId);
      await session.refreshMe();
    } catch (_) {}
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Оплата: $e')),
      );
    }
  }
}

Future<void> _submitTariffChangeRequest({
  required BuildContext context,
  required Session session,
  required Map<String, dynamic> tariff,
}) async {
  final me = session.me ?? const {};
  final name =
      (tariff['short_name'] ?? tariff['name'] ?? tariff['key'] ?? '').toString();
  final key = (tariff['key'] ?? '').toString();
  final monthly = tariff['monthly_price'];
  final equip = tariff['equipment_price'];
  final install = tariff['install_price'];
  final currentName =
      (me['tariff_name'] ?? me['subscription_tariff_name'] ?? me['tariff_key'] ?? '—')
          .toString();
  final body = StringBuffer()
    ..writeln('Заявка на смену тарифа Car Soul')
    ..writeln()
    ..writeln('Клиент:')
    ..writeln('ID: ${me['id'] ?? '—'}')
    ..writeln(
      'Имя: ${(me['full_name'] ?? me['name'] ?? '').toString().trim().isEmpty ? '—' : (me['full_name'] ?? me['name'])}',
    )
    ..writeln(
      'Email: ${(me['email'] ?? '').toString().trim().isEmpty ? '—' : me['email']}',
    )
    ..writeln(
      'Телефон: ${(me['phone'] ?? '').toString().trim().isEmpty ? '—' : me['phone']}',
    )
    ..writeln()
    ..writeln('Текущий тариф: $currentName')
    ..writeln()
    ..writeln('Хочет перейти на:')
    ..writeln('$name (key: $key)')
    ..writeln('Подписка: ${tariffMoney(monthly is num ? monthly : null)}/мес')
    ..writeln('Оборудование: ${tariffMoney(equip is num ? equip : null)}')
    ..writeln('Монтаж: ${tariffMoney(install is num ? install : null)}')
    ..writeln()
    ..writeln('Пожалуйста, свяжитесь с клиентом для оформления перехода.');

  if (!context.mounted) return;
  Navigator.of(context).maybePop();
  final ok = await _sendTextToSupport(
    context: context,
    session: session,
    subject: 'Хочу перейти на другой тариф',
    body: body.toString(),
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
  required Session session,
  required String subject,
  required String body,
}) async {
  const version = '1.0.17+19';
  final token = session.api.accessToken;
  final canApi = token != null &&
      token.isNotEmpty &&
      token != 'demo_token' &&
      token != 'test2_token';
  if (canApi) {
    try {
      await session.api.sendSupportMessage(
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
    path: PrivacyPolicyScreen.supportEmail,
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
          'Не удалось открыть почту. Напишите на ${PrivacyPolicyScreen.supportEmail}',
        ),
      ),
    );
  }
  return false;
}
