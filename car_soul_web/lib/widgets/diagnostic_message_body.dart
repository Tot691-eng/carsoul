import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

bool isDiagnosticChatText(String text) {
  final t = text.trim();
  if (t.isEmpty) return false;
  return t.contains('🔧') ||
      RegExp(r'^#{1,3}\s', multiLine: true).hasMatch(t) ||
      RegExp(r'\*\*[^*]+\*\*').hasMatch(t) ||
      t.contains('Вариант 1') ||
      t.contains('Вероятная причина') ||
      t.contains('Что проверить');
}

/// Markdown-ish секции для длинных AI-ответов (slim Android DiagnosticMessageBody).
class DiagnosticMessageBody extends StatelessWidget {
  const DiagnosticMessageBody({
    super.key,
    required this.text,
    this.onDarkBubble = false,
  });

  final String text;
  final bool onDarkBubble;

  @override
  Widget build(BuildContext context) {
  final primary = onDarkBubble ? Colors.white : HubTheme.primaryText;
    final muted = onDarkBubble
        ? Colors.white.withValues(alpha: 0.78)
        : HubTheme.mutedTextOf(context);
    final sections = _splitSections(text.trim());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in sections) ...[
          if (s.isHeader)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Text(
                s.text,
                style: TextStyle(
                  fontSize: s.level == 1 ? 15 : 14,
                  fontWeight: FontWeight.w800,
                  height: 1.35,
                  color: primary,
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                s.text,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.42,
                  color: primary,
                ),
              ),
            ),
          if (s.isHeader && s.level == 1)
            Divider(height: 12, color: muted.withValues(alpha: 0.35)),
        ],
      ],
    );
  }
}

class _Section {
  _Section(this.text, {this.isHeader = false, this.level = 0});
  final String text;
  final bool isHeader;
  final int level;
}

List<_Section> _splitSections(String text) {
  final lines = text.split('\n');
  final out = <_Section>[];
  final buf = <String>[];

  void flushPara() {
    if (buf.isEmpty) return;
    out.add(_Section(buf.join(' ').trim()));
    buf.clear();
  }

  for (var raw in lines) {
    var line = raw.trimRight();
    if (line.trim().isEmpty) {
      flushPara();
      continue;
    }
    final hdr = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(line.trim());
    if (hdr != null) {
      flushPara();
      out.add(_Section(
        hdr.group(2)!.replaceAll('**', '').trim(),
        isHeader: true,
        level: hdr.group(1)!.length,
      ));
      continue;
    }
    if (line.trim().startsWith('**') && line.trim().endsWith('**')) {
      flushPara();
      out.add(_Section(
        line.trim().replaceAll('**', ''),
        isHeader: true,
        level: 2,
      ));
      continue;
    }
  line = line.replaceAll('**', '').trim();
    if (RegExp(r'^Вариант\s+\d', caseSensitive: false).hasMatch(line)) {
      flushPara();
      out.add(_Section(line, isHeader: true, level: 2));
      continue;
    }
    buf.add(line);
  }
  flushPara();
  if (out.isEmpty) return [_Section(text)];
  return out;
}