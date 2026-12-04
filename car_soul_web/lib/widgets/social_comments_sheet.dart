import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';

Future<void> showSocialCommentsSheet({
  required BuildContext context,
  required int postId,
  int? initialCount,
  ValueChanged<int>? onCountChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CommentsBody(
      postId: postId,
      initialCount: initialCount,
      onCountChanged: onCountChanged,
    ),
  );
}

class _CommentsBody extends StatefulWidget {
  const _CommentsBody({
    required this.postId,
    this.initialCount,
    this.onCountChanged,
  });
  final int postId;
  final int? initialCount;
  final ValueChanged<int>? onCountChanged;

  @override
  State<_CommentsBody> createState() => _CommentsBodyState();
}

class _CommentsBodyState extends State<_CommentsBody> {
  final _input = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final api = context.read<Session>().api;
      final items = await api.socialPostComments(widget.postId);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
      widget.onCountChanged?.call(items.length);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final api = context.read<Session>().api;
      await api.addSocialPostComment(widget.postId, text);
      _input.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Комментарий: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.55,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Комментарии${widget.initialCount == null ? '' : ' (${widget.initialCount})'}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _items.isEmpty
                      ? Center(
                          child: Text(
                            'Пока нет комментариев',
                            style: TextStyle(
                              color: HubTheme.mutedTextOf(context),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _items.length,
                          itemBuilder: (_, i) {
                            final m = _items[i];
                            final author =
                                '${m['author_name'] ?? m['user_name'] ?? 'Участник'}';
                            final body = '${m['content'] ?? m['text'] ?? ''}';
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                author,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              subtitle: Text(body),
                            );
                          },
                        ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      decoration: const InputDecoration(
                        hintText: 'Написать…',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send),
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
