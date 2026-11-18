import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../utils/chat_emotion_tags.dart';
import '../utils/diagnostic_prose_sanitize.dart';

/// Диагностическое сообщение из базы неисправностей.
bool isDiagnosticChatText(String text) {
  final t = text.trim();
  if (t.isEmpty) return false;
  return t.contains('🔧 Диагностика') ||
      t.contains('**Вариант 1**') ||
      RegExp(r'Вариант\s+\d', caseSensitive: false).hasMatch(t) ||
      t.contains('Разбираем') ||
      t.contains('Похожие жалобы:') ||
      t.contains('Вероятная причина') ||
      t.contains('Что проверить/сделать') ||
      t.contains('Что проверить и сделать по шагам') ||
      t.contains('перед вариантами из базы');
}

/// Восстанавливает переносы, если текст пришёл одной строкой.
String prepareDiagnosticText(String text) {
  final parsed = ChatEmotionTags.parse(text, fallback: ChatMessageEmotion.care);
  var t = DiagnosticProseSanitize.reply(parsed.text.trim());
  if (t.isEmpty) return t;

  if (!t.contains('\n')) {
    t = t.replaceAllMapped(
      RegExp(r'\s*\*\*Вариант\s+(\d+)'),
      (m) => '\n\n**Вариант ${m.group(1)}',
    );
    t = t.replaceAllMapped(
      RegExp(
        r'\s*\*\*(Срочность:|Сейчас самому|Что писали другие|Вероятная причина|'
        r'Что проверить и сделать|Подробнее из опыта|Запчасти и расходники|'
        r'Типичный пробег|Когда точно в сервис|Уточни:)',
      ),
      (m) => '\n\n**${m.group(1)}',
    );
    t = t.replaceAllMapped(
      RegExp(r'\s*(Разбираем\s+\*\*Вариант)'),
      (m) => '\n\n${m.group(1)}',
    );
    t = t.replaceAll(' • ', '\n• ');
  }
  return t.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

class DiagnosticMessageBody extends StatelessWidget {
  final String text;
  final bool onDarkBubble;

  const DiagnosticMessageBody({
    super.key,
    required this.text,
    this.onDarkBubble = false,
  });

  Color _primaryText(BuildContext context) =>
      onDarkBubble ? Colors.white : Colors.black87;

  Color _secondaryText(BuildContext context) =>
      onDarkBubble ? Colors.white.withValues(alpha: 0.82) : Colors.black54;

  Color _cardFill(BuildContext context) => onDarkBubble
      ? Colors.white.withValues(alpha: 0.12)
      : Colors.white.withValues(alpha: 0.65);

  Color _cardBorder(BuildContext context) => onDarkBubble
      ? Colors.white.withValues(alpha: 0.22)
      : Colors.black.withValues(alpha: 0.08);

  @override
  Widget build(BuildContext context) {
    final prepared = prepareDiagnosticText(text);
    final blocks = _parseBlocks(prepared);
  final children = <Widget>[];

    for (final block in blocks) {
      switch (block.type) {
        case _BlockType.header:
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: onDarkBubble
                          ? Colors.white.withValues(alpha: 0.18)
                          : Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      block.title ?? '🔧 Диагностика',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _primaryText(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        case _BlockType.paragraph:
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                block.body ?? '',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: _primaryText(context),
                ),
              ),
            ),
          );
        case _BlockType.sectionTitle:
          children.add(
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Text(
                block.title ?? '',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  color: _primaryText(context),
                ),
              ),
            ),
          );
        case _BlockType.variant:
          children.add(
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: _cardFill(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _cardBorder(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    block.title ?? '',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _primaryText(context),
                    ),
                  ),
                  if ((block.subtitle ?? '').isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      block.subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: _secondaryText(context),
                      ),
                    ),
                  ],
                  ...?block.items?.map(
                    (item) => _buildBullet(context, item),
                  ),
                  ...?block.steps?.map(
                    (step) => _buildNumberedStep(context, step),
                  ),
                ],
              ),
            ),
          );
        case _BlockType.bullets:
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: block.items!
                    .map((item) => _buildBullet(context, item))
                    .toList(),
              ),
            ),
          );
        case _BlockType.steps:
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: block.steps!
                    .map((step) => _buildNumberedStep(context, step))
                    .toList(),
              ),
            ),
          );
        case _BlockType.question:
          children.add(
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                block.title ?? '',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontStyle: FontStyle.italic,
                  height: 1.4,
                  color: _primaryText(context),
                ),
              ),
            ),
          );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _buildBullet(BuildContext context, _DiagItem item) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '• ',
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              color: _secondaryText(context),
            ),
          ),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: _primaryText(context),
                ),
                children: [
                  if (item.label.isNotEmpty)
                    TextSpan(
                      text: '${item.label} ',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  TextSpan(text: item.value),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNumberedStep(BuildContext context, _NumberedStep step) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '${step.index}.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.45,
                color: _secondaryText(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              step.text,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: _primaryText(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _BlockType {
  header,
  paragraph,
  sectionTitle,
  variant,
  bullets,
  steps,
  question,
}

class _ParsedBlock {
  final _BlockType type;
  final String? title;
  final String? subtitle;
  final String? body;
  final List<_DiagItem>? items;
  final List<_NumberedStep>? steps;

  const _ParsedBlock({
    required this.type,
    this.title,
    this.subtitle,
    this.body,
    this.items,
    this.steps,
  });
}

class _DiagItem {
  final String label;
  final String value;

  const _DiagItem({required this.label, required this.value});
}

class _NumberedStep {
  final int index;
  final String text;

  const _NumberedStep({required this.index, required this.text});
}

class _VariantBuilder {
  String? title;
  String? subtitle;
  final List<_DiagItem> items = [];
  final List<_NumberedStep> steps = [];

  _ParsedBlock build() {
    return _ParsedBlock(
      type: _BlockType.variant,
      title: title,
      subtitle: subtitle,
      items: List.from(items),
      steps: List.from(steps),
    );
  }
}

List<_ParsedBlock> _parseBlocks(String text) {
  final lines = text.split('\n');
  final blocks = <_ParsedBlock>[];
  _VariantBuilder? variant;
  final paragraphBuf = <String>[];
  List<_NumberedStep>? stepBuf;
  String? stepSectionTitle;

  void flushParagraph() {
    if (paragraphBuf.isEmpty) return;
    final body = paragraphBuf.join(' ').trim();
    paragraphBuf.clear();
    if (body.isEmpty) return;
    blocks.add(_ParsedBlock(type: _BlockType.paragraph, body: body));
  }

  void flushSteps() {
    if (stepBuf == null || stepBuf!.isEmpty) return;
    if (stepSectionTitle != null) {
      blocks.add(
        _ParsedBlock(type: _BlockType.sectionTitle, title: stepSectionTitle),
      );
      stepSectionTitle = null;
    }
    blocks.add(_ParsedBlock(type: _BlockType.steps, steps: List.from(stepBuf!)));
    stepBuf = null;
  }

  void flushVariant() {
    if (variant == null) return;
    blocks.add(variant!.build());
    variant = null;
  }

  for (var raw in lines) {
    var line = raw.trim();
    if (line.isEmpty) {
      flushParagraph();
      continue;
    }

    line = line.replaceAll('**', '');

    if (line.startsWith('🔧') || line.toLowerCase().startsWith('диагностика')) {
      flushParagraph();
      flushSteps();
      flushVariant();
      blocks.add(_ParsedBlock(type: _BlockType.header, title: line));
      continue;
    }

    final variantMatch =
        RegExp(r'^Вариант\s+(\d+)\s*[:\-—]?\s*(.*)$', caseSensitive: false)
            .firstMatch(line);
    if (variantMatch != null) {
      flushParagraph();
      flushSteps();
      flushVariant();
      final cause = (variantMatch.group(2) ?? '').trim();
      variant = _VariantBuilder()
        ..title = 'Вариант ${variantMatch.group(1)}'
        ..subtitle = cause.isNotEmpty ? null : variantMatch.group(2)?.trim();
      if (cause.isNotEmpty) {
        variant!.items.add(_DiagItem(label: '', value: cause));
      }
      continue;
    }

    const sectionTitles = {
      'Что писали другие владельцы',
      'Вероятная причина',
      'Подробнее из опыта владельцев',
      'Запчасти и расходники:',
      'Типичный пробег у похожих случаев:',
      'Когда точно в сервис',
      'Уточни:',
      'Кратко другие варианты:',
    };
    if (sectionTitles.contains(line) ||
        line.startsWith('Запчасти и расходники') ||
        line.startsWith('Типичный пробег')) {
      flushParagraph();
      flushVariant();
      flushSteps();
      blocks.add(_ParsedBlock(type: _BlockType.sectionTitle, title: line));
      continue;
    }

    if (line.startsWith('Срочность:') ||
        line.startsWith('Сейчас самому') ||
        line.startsWith('Пока сделай так:') ||
        line.startsWith('Что проверить и сделать по шагам')) {
      flushParagraph();
      flushVariant();
      flushSteps();
      stepSectionTitle = line;
      stepBuf = [];
      continue;
    }

    final numbered = RegExp(r'^(\d+)\.\s*(.+)$').firstMatch(line);
    if (numbered != null) {
      flushParagraph();
      final step = _NumberedStep(
        index: int.parse(numbered.group(1)!),
        text: numbered.group(2)!.trim(),
      );
      if (variant != null) {
        variant!.steps.add(step);
      } else {
        stepBuf ??= [];
        stepBuf!.add(step);
      }
      continue;
    }

    if (line.startsWith('•') || line.startsWith('-')) {
      flushParagraph();
      final content = line.replaceFirst(RegExp(r'^[•\-]\s*'), '').trim();
      final colon = content.indexOf(':');
      if (colon > 0 && colon < 40) {
        final label = content.substring(0, colon).trim();
        var value = content.substring(colon + 1).trim();
        if (label.toLowerCase() == 'вероятная причина') {
          value = DiagnosticProseSanitize.rootCause(value);
        }
        if (label == 'Что проверить/сделать') {
          continue;
        }
        final item = _DiagItem(label: label, value: value);
        if (variant != null) {
          variant!.items.add(item);
        } else {
          blocks.add(_ParsedBlock(type: _BlockType.bullets, items: [item]));
        }
      } else {
        final item = _DiagItem(label: '', value: content);
        if (variant != null) {
          variant!.items.add(item);
        } else {
          blocks.add(_ParsedBlock(type: _BlockType.bullets, items: [item]));
        }
      }
      continue;
    }

    if (line.endsWith('?') && line.length < 180) {
      flushParagraph();
      flushVariant();
      flushSteps();
      blocks.add(_ParsedBlock(type: _BlockType.question, title: line));
      continue;
    }

    paragraphBuf.add(line);
  }

  flushParagraph();
  flushSteps();
  flushVariant();
  return blocks;
}
