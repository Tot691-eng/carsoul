import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_state_widgets.dart';
import '../ui/hub_theme.dart';
import 'garage_user_profile_screen.dart';

/// Тред DM — паритет Android GarageChatThreadScreen (poll + reply + search).
class GarageChatThreadScreen extends StatefulWidget {
  const GarageChatThreadScreen({
    super.key,
    required this.peerUserId,
    required this.peerName,
    this.peerAvatarUrl,
    this.peerOnline = false,
    this.initialDraft,
  });

  final int peerUserId;
  final String peerName;
  final String? peerAvatarUrl;
  final bool peerOnline;
  final String? initialDraft;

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
  String? _pendingRetryText;
  bool _searchOpen = false;
  String _searchQuery = '';
  String? _error;
  Timer? _poll;
  Map<String, dynamic>? _replyTo;

  static const _mineBubble = HubTheme.primary;
  static const _peerBubble = Color(0xFFE0E0E0);

  @override
  void initState() {
    super.initState();
    final draft = (widget.initialDraft ?? '').trim();
    if (draft.isNotEmpty) {
      _controller.text = draft;
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: draft.length),
      );
    }
    _load();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) {
      _load(silent: true);
    });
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
      final api = context.read<Session>().api;
      final items = await api.socialMessageThread(widget.peerUserId);
      if (!mounted) return;
      final jumped = items.length != _messages.length;
      setState(() {
        _messages = items;
        _loading = false;
        _error = null;
      });
      if (jumped) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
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
      await context.read<Session>().api.sendSocialMessage(
            widget.peerUserId,
            text,
            replyToId: replyId,
          );
      _controller.clear();
      setState(() => _replyTo = null);
      await _load();
    } catch (e) {
      if (!mounted) return;
      _pendingRetryText = text;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось отправить: $e'),
          action: SnackBarAction(
            label: 'Повторить',
            onPressed: () {
              if (_pendingRetryText != null) {
                _controller.text = _pendingRetryText!;
                unawaited(_send());
              }
            },
          ),
        ),
      );
    }
    if (mounted) setState(() => _sending = false);
  }

  String _formatTime(Map<String, dynamic> m) {
    final raw = (m['created_at'] ?? m['timestamp'] ?? '').toString();
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return '';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Widget _replyQuote({
    required bool mine,
    required Map<String, dynamic> reply,
  }) {
    final preview = (reply['text'] ?? '').toString();
    final replyMine = reply['is_mine'] == true;
    final label = replyMine ? 'Вы' : widget.peerName;
    final bar = mine ? Colors.white70 : HubTheme.primary;
    final bg = mine
        ? Colors.white.withValues(alpha: 0.14)
        : HubTheme.primary.withValues(alpha: 0.10);
    final fg = mine ? Colors.white : HubTheme.textOf(context);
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
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: bar,
            ),
          ),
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
    final q = _searchQuery.trim().toLowerCase();
    final visible = q.isEmpty
        ? _messages
        : _messages
            .where(
              (m) => (m['text'] ?? '').toString().toLowerCase().contains(q),
            )
            .toList();
    final avatar = (widget.peerAvatarUrl ?? '').trim();

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: _searchOpen
            ? TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: const InputDecoration(
                  hintText: 'Поиск по сообщениям',
                  border: InputBorder.none,
                ),
              )
            : InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => GarageUserProfileScreen(
                        userId: widget.peerUserId,
                        initialName: widget.peerName,
                      ),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(10),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor:
                              HubTheme.primary.withValues(alpha: 0.12),
                          backgroundImage: avatar.isNotEmpty
                              ? NetworkImage(avatar)
                              : null,
                          child: avatar.isEmpty
                              ? Text(
                                  widget.peerName.isNotEmpty
                                      ? widget.peerName[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    color: HubTheme.primary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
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
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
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
                              color: HubTheme.mutedTextOf(context),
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
            tooltip: _searchOpen ? 'Закрыть поиск' : 'Поиск',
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
          if (_error != null)
            HubErrorBanner(
              message: _error!,
              onRetry: () => _load(),
            ),
          Expanded(
            child: _loading
                ? const HubLoading()
                : visible.isEmpty
                    ? HubEmptyState(
                        icon: Icons.forum_outlined,
                        title: q.isEmpty
                            ? 'Пока нет сообщений'
                            : 'Ничего не найдено',
                        subtitle: q.isEmpty
                            ? 'Напишите первое сообщение ниже.'
                            : null,
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        itemCount: visible.length,
                        itemBuilder: (context, i) {
                          final m = visible[i];
                          final mine = m['is_mine'] == true;
                          final reply = m['reply_to'];
                          final replyMap = reply is Map
                              ? Map<String, dynamic>.from(reply)
                              : null;
                          final readAt = (m['read_at'] ?? '').toString();
                          return Align(
                            alignment: mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: GestureDetector(
                              onLongPress: () {
                                setState(() => _replyTo = m);
                                _focus.requestFocus();
                              },
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width * 0.78,
                                ),
                                decoration: BoxDecoration(
                                  color: mine ? _mineBubble : _peerBubble,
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
                                      _replyQuote(mine: mine, reply: replyMap),
                                    SelectableText(
                                      (m['text'] ?? '').toString(),
                                      style: TextStyle(
                                        color: mine
                                            ? Colors.white
                                            : HubTheme.textOf(context),
                                        height: 1.3,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _formatTime(m),
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: (mine
                                                    ? Colors.white
                                                    : HubTheme.textOf(context))
                                                .withValues(alpha: 0.7),
                                          ),
                                        ),
                                        if (mine && readAt.isNotEmpty) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.done_all,
                                            size: 14,
                                            color: Colors.white
                                                .withValues(alpha: 0.85),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
          if (_replyTo != null)
            Material(
              color: HubTheme.subtleFillOf(context),
              child: ListTile(
                dense: true,
                title: const Text(
                  'Ответ',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                subtitle: Text(
                  (_replyTo!['text'] ?? '').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _replyTo = null),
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
                        hintText: 'Сообщение…',
                        filled: true,
                        fillColor: HubTheme.panelOf(context),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(
                            color: HubTheme.hairlineOf(context),
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: HubTheme.primary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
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
}
