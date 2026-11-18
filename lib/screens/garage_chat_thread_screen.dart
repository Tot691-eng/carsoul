import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'garage_user_profile_screen.dart';

class GarageChatThreadScreen extends StatefulWidget {
  final int peerUserId;
  final String peerName;
  final String? peerAvatarUrl;
  final bool peerOnline;
  final String? initialDraft;
  final bool showMarketplaceDisclaimer;

  const GarageChatThreadScreen({
    super.key,
    required this.peerUserId,
    required this.peerName,
    this.peerAvatarUrl,
    this.peerOnline = false,
    this.initialDraft,
    this.showMarketplaceDisclaimer = false,
  });

  @override
  State<GarageChatThreadScreen> createState() => _GarageChatThreadScreenState();
}

class _GarageChatThreadScreenState extends State<GarageChatThreadScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  bool _searchOpen = false;
  String _searchQuery = '';
  Timer? _poll;
  Map<String, dynamic>? _replyTo;

  @override
  void initState() {
    super.initState();
    if ((widget.initialDraft ?? '').trim().isNotEmpty) {
      _controller.text = widget.initialDraft!.trim();
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    }
    _load();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.dispose();
    _searchController.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final items = await api.getSocialMessageThread(widget.peerUserId);
      if (!mounted) return;
      final jumped = items.length != _messages.length;
      setState(() {
        _messages = items;
        _loading = false;
      });
      if (jumped) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      }
    } catch (_) {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  void _startReply(Map<String, dynamic> message) {
    setState(() => _replyTo = message);
    _focus.requestFocus();
  }

  void _cancelReply() {
    setState(() => _replyTo = null);
  }

  int? _messageId(Map<String, dynamic> m) {
    final id = m['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final replyId = _replyTo == null ? null : _messageId(_replyTo!);
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.sendSocialMessage(widget.peerUserId, text, replyToId: replyId);
      _controller.clear();
      setState(() => _replyTo = null);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить: $e')),
        );
      }
    }
    if (mounted) setState(() => _sending = false);
  }

  Widget _replyQuote({
    required ColorScheme cs,
    required bool mine,
    required Map<String, dynamic> reply,
  }) {
    final preview = (reply['text'] ?? '').toString();
    final replyMine = reply['is_mine'] == true;
    final label = replyMine ? 'Вы' : widget.peerName;
    final bar = mine ? cs.onPrimary.withValues(alpha: 0.85) : cs.primary;
    final bg = mine ? cs.onPrimary.withValues(alpha: 0.14) : cs.primary.withValues(alpha: 0.10);
    final fg = mine ? cs.onPrimary.withValues(alpha: 0.92) : cs.onSurface.withValues(alpha: 0.82);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: bar, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: bar),
          ),
          const SizedBox(height: 2),
          Text(
            preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, height: 1.25, color: fg),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Свои — фирменный красный, чужие — заметный светло-серый
    // (белый / #F0F0F0 почти сливались с фоном).
    const mineBubble = Color(0xFFB30000);
    const peerBubble = Color(0xFFE0E0E0);
    final q = _searchQuery.trim().toLowerCase();
    final visibleMessages = q.isEmpty
        ? _messages
        : _messages
            .where((m) => (m['text'] ?? '').toString().toLowerCase().contains(q))
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (value) => setState(() => _searchQuery = value),
                decoration: const InputDecoration(
                  hintText: 'Поиск по сообщениям',
                  border: InputBorder.none,
                ),
              )
            : GestureDetector(
                onTap: () {
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(
                      builder: (_) => GarageUserProfileScreen(
                        userId: widget.peerUserId,
                        initialName: widget.peerName,
                      ),
                    ),
                  );
                },
                child: Row(
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundImage: (widget.peerAvatarUrl != null &&
                                  widget.peerAvatarUrl!.trim().isNotEmpty)
                              ? NetworkImage(widget.peerAvatarUrl!.trim())
                              : null,
                          child: (widget.peerAvatarUrl == null ||
                                  widget.peerAvatarUrl!.trim().isEmpty)
                              ? Text(
                                  widget.peerName.isNotEmpty
                                      ? widget.peerName[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(fontSize: 14),
                                )
                              : null,
                        ),
                        if (widget.peerOnline)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: const Color(0xFF2E7D32),
                                shape: BoxShape.circle,
                                border: Border.all(color: cs.surface, width: 1.5),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.peerName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            widget.peerOnline ? 'в сети' : 'не в сети',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurface.withOpacity(0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        actions: [
          IconButton(
            tooltip: _searchOpen ? 'Закрыть поиск' : 'Поиск по сообщениям',
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) {
                  _searchQuery = '';
                  _searchController.clear();
                }
              });
            },
            icon: Icon(_searchOpen ? Icons.close : Icons.search),
          ),
        ],
      ),
      body: Column(
        children: [
          if (widget.showMarketplaceDisclaimer)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Вы переходите в личный чат по объявлению. Car Soul предоставляет только площадку и не несет ответственность за предложения, оплату и договоренности между пользователями.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: cs.onSurface,
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : visibleMessages.isEmpty
                    ? Center(
                        child: Text(
                          q.isEmpty
                              ? 'Пока нет сообщений'
                              : 'Ничего не найдено',
                          style: TextStyle(color: cs.onSurface.withOpacity(0.55)),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        itemCount: visibleMessages.length,
                        itemBuilder: (context, i) {
                          final m = visibleMessages[i];
                          final mine = m['is_mine'] == true;
                          final reply = m['reply_to'];
                          final replyMap = reply is Map
                              ? Map<String, dynamic>.from(reply)
                              : null;
                          final bubbleColor = mine ? mineBubble : peerBubble;
                          final textColor = mine ? Colors.white : cs.onSurface;
                          final prev = i > 0 ? visibleMessages[i - 1] : null;
                          final dateLabel = _dateSeparatorLabel(m, prev);
                          return Column(
                            crossAxisAlignment: mine
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              if (dateLabel != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Center(
                                    child: Text(
                                      dateLabel,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurface.withValues(alpha: 0.45),
                                      ),
                                    ),
                                  ),
                                ),
                          Align(
                            alignment: mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: GestureDetector(
                              onLongPress: () => _startReply(m),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.78,
                                ),
                                decoration: BoxDecoration(
                                  color: bubbleColor,
                                  border: mine
                                      ? null
                                      : Border.all(
                                          color: const Color(0xFFCFCFCF),
                                        ),
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(16),
                                    topRight: const Radius.circular(16),
                                    bottomLeft:
                                        Radius.circular(mine ? 16 : 4),
                                    bottomRight:
                                        Radius.circular(mine ? 4 : 16),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (replyMap != null)
                                      _replyQuote(
                                        cs: cs,
                                        mine: mine,
                                        reply: replyMap,
                                      ),
                                    SelectableText(
                                      (m['text'] ?? '').toString(),
                                      style: TextStyle(
                                        color: textColor,
                                        height: 1.3,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Text(
                                          _formatMessageTime(m),
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: textColor.withValues(alpha: 0.7),
                                          ),
                                        ),
                                        if (mine) ...[
                                          const SizedBox(width: 6),
                                          Icon(
                                            (m['read_at'] != null &&
                                                    '${m['read_at']}'.trim().isNotEmpty)
                                                ? Icons.done_all
                                                : Icons.done,
                                            size: 15,
                                            color: (m['read_at'] != null &&
                                                    '${m['read_at']}'.trim().isNotEmpty)
                                                ? const Color(0xFF90CAF9)
                                                : textColor.withValues(alpha: 0.65),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            (m['read_at'] != null &&
                                                    '${m['read_at']}'.trim().isNotEmpty)
                                                ? 'прочитано'
                                                : 'доставлено',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: textColor.withValues(alpha: 0.7),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 28,
                                            minHeight: 28,
                                          ),
                                          tooltip: 'Ответить',
                                          onPressed: () => _startReply(m),
                                          icon: Icon(
                                            Icons.reply_rounded,
                                            size: 18,
                                            color: textColor.withValues(
                                              alpha: 0.7,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                            ],
                          );
                        },
                      ),
          ),
          if (_replyTo != null)
            Material(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.9),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 36,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ответ ${_replyTo!['is_mine'] == true ? 'себе' : widget.peerName}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: cs.primary,
                            ),
                          ),
                          Text(
                            (_replyTo!['text'] ?? '').toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurface.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Отменить',
                      onPressed: _cancelReply,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: _replyTo == null ? 'Сообщение…' : 'Ваш ответ…',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(22)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  DateTime? _messageDateTime(Map<String, dynamic> m) {
    final raw = m['created_at'] ?? m['createdAt'] ?? m['timestamp'];
    if (raw == null) return null;
    return DateTime.tryParse(raw.toString())?.toLocal();
  }

  String _formatMessageTime(Map<String, dynamic> m) {
    final dt = _messageDateTime(m);
    if (dt == null) return '';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String? _dateSeparatorLabel(
    Map<String, dynamic> current,
    Map<String, dynamic>? previous,
  ) {
    final cur = _messageDateTime(current);
    if (cur == null) return null;
    final prev = previous == null ? null : _messageDateTime(previous);
    if (prev != null &&
        prev.year == cur.year &&
        prev.month == cur.month &&
        prev.day == cur.day) {
      return null;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(cur.year, cur.month, cur.day);
    if (day == today) return 'Сегодня';
    if (day == today.subtract(const Duration(days: 1))) return 'Вчера';
    final dd = cur.day.toString().padLeft(2, '0');
    final mm = cur.month.toString().padLeft(2, '0');
    return '$dd.$mm.${cur.year}';
  }
}
