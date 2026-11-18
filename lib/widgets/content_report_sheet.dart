import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../utils/constants.dart';

/// Жалоба на пост / объявление → письмо в поддержку.
Future<void> showContentReportSheet({
  required BuildContext context,
  required ApiService api,
  required String contentType,
  required String contentId,
  String? contentTitle,
  String? ownerName,
}) async {
  final reasonCtrl = TextEditingController();
  var sending = false;
  String reason = 'spam';

  const reasons = <(String, String)>[
    ('spam', 'Спам / реклама'),
    ('fraud', 'Мошенничество'),
    ('illegal', 'Запрещённый товар / услуга'),
    ('abuse', 'Оскорбления / травля'),
    ('other', 'Другое'),
  ];

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setModal) {
          final bottom = MediaQuery.viewInsetsOf(context).bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Пожаловаться',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  contentTitle?.trim().isNotEmpty == true
                      ? contentTitle!.trim()
                      : '$contentType #$contentId',
                  style: TextStyle(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (id, label) in reasons)
                      ChoiceChip(
                        label: Text(label),
                        selected: reason == id,
                        onSelected:
                            sending ? null : (_) => setModal(() => reason = id),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  minLines: 3,
                  maxLines: 6,
                  enabled: !sending,
                  decoration: InputDecoration(
                    labelText: 'Комментарий (необязательно)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: sending
                      ? null
                      : () async {
                          setModal(() => sending = true);
                          try {
                            final reasonLabel = reasons
                                .firstWhere(
                                  (e) => e.$1 == reason,
                                  orElse: () => reasons.last,
                                )
                                .$2;
                            final body = StringBuffer()
                              ..writeln('Жалоба на контент в «Мой гараж»')
                              ..writeln('Тип: $contentType')
                              ..writeln('ID: $contentId')
                              ..writeln('Заголовок: ${contentTitle ?? '—'}')
                              ..writeln('Автор: ${ownerName ?? '—'}')
                              ..writeln('Причина: $reasonLabel')
                              ..writeln()
                              ..writeln(reasonCtrl.text.trim());
                            await api.sendSupportMessage(
                              kind: 'problem',
                              subject: 'Жалоба: $contentType #$contentId',
                              body: body.toString(),
                              appVersion: AppConstants.appVersionLabel,
                            );
                            if (context.mounted) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content:
                                      Text('Жалоба отправлена в поддержку'),
                                ),
                              );
                            }
                          } catch (e) {
                            setModal(() => sending = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Не удалось отправить: $e'),
                                ),
                              );
                            }
                          }
                        },
                  child: Text(sending ? 'Отправка…' : 'Отправить'),
                ),
              ],
            ),
          );
        },
      );
    },
  );
  reasonCtrl.dispose();
}
