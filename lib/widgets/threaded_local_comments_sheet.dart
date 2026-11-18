import 'package:flutter/material.dart';

import '../models/local_comment.dart';

/// Нижняя панель комментариев с ответами (ветки).
class ThreadedLocalCommentsSheet extends StatefulWidget {
  final String title;
  final String inputHint;
  final String emptyMessage;
  final String authorName;
  final Future<List<LocalComment>> Function() loadComments;
  final Future<void> Function(String text, String? parentId) onAddComment;
  final VoidCallback onChanged;

  const ThreadedLocalCommentsSheet({
    super.key,
    required this.title,
    required this.inputHint,
    required this.emptyMessage,
    required this.authorName,
    required this.loadComments,
    required this.onAddComment,
    required this.onChanged,
  });

  @override
  State<ThreadedLocalCommentsSheet> createState() => _ThreadedLocalCommentsSheetState();
}

class _ThreadedLocalCommentsSheetState extends State<ThreadedLocalCommentsSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  List<LocalComment> _items = [];
  bool _loading = true;
  LocalComment? _replyTo;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final list = await widget.loadComments();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  Future<void> _send() async {
    final t = _controller.text.trim();
    if (t.isEmpty) return;
    final parent = _replyTo?.id;
    await widget.onAddComment(t, parent);
    _controller.clear();
    setState(() => _replyTo = null);
    await _reload();
    widget.onChanged();
  }

  static String _initial(String name) {
    final t = name.trim();
    if (t.isEmpty) return '?';
    return t.substring(0, 1).toUpperCase();
  }

  static String _shortTime(DateTime dt) {
    final now = DateTime.now();
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (now.difference(dt).inHours < 24 && now.day == dt.day) {
      return '$hh:$mm';
    }
    return '$d.$m $hh:$mm';
  }

  Widget _commentBlock(LocalComment c, List<LocalComment> all, int depth) {
    final cs = Theme.of(context).colorScheme;
    final replies = all.where((x) => x.parentId == c.id).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final line = depth > 0
        ? Border(
            left: BorderSide(color: cs.outline.withValues(alpha: 0.35), width: 2),
          )
        : null;

    return Container(
      margin: EdgeInsets.only(left: depth * 10.0),
      padding: EdgeInsets.only(left: depth > 0 ? 10 : 0, top: 6, bottom: 4),
      decoration: BoxDecoration(border: line),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: cs.primary.withValues(alpha: 0.12),
                child: Text(
                  _initial(c.authorName),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: cs.primary),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: cs.onSurface.withValues(alpha: 0.92),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _shortTime(c.createdAt),
                          style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: 0.45)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.text,
                      style: TextStyle(color: cs.onSurface.withValues(alpha: 0.9), height: 1.35, fontSize: 14),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () {
                          setState(() => _replyTo = c);
                          _focusNode.requestFocus();
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Ответить'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ...replies.map((r) => _commentBlock(r, all, depth + 1)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final roots = _items.where((c) => c.parentId == null).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.58,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : roots.isEmpty
                      ? Center(
                          child: Text(
                            widget.emptyMessage,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: cs.onSurface.withValues(alpha: 0.6)),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          itemCount: roots.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: cs.outline.withValues(alpha: 0.2)),
                          itemBuilder: (context, i) => _commentBlock(roots[i], _items, 0),
                        ),
            ),
            if (_replyTo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 8, 4),
                child: Material(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        Icon(Icons.reply_rounded, size: 20, color: cs.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Ответ для ${_replyTo!.authorName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: 0.85)),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _replyTo = null),
                          icon: const Icon(Icons.close, size: 20),
                          tooltip: 'Отменить ответ',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: _replyTo != null ? 'Ваш ответ…' : widget.inputHint,
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _send,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.all(14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Icon(Icons.send_rounded, size: 22),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
